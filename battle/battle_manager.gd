class_name BattleManager
extends Node
## Turn-based battle state machine managing player and enemy turns, skills,
## blocking, potions, round-end mana regeneration, victory, and defeat.

enum BattleState { INIT, PLAYER_TURN, ENEMY_TURN, VICTORY, DEFEAT }

const DELAY_AFTER_PLAYER_ACTION: float = 0.6
const DELAY_BETWEEN_ENEMY_ATTACKS: float = 0.5
const DELAY_BEFORE_NEXT_ROUND: float = 0.4

@export var player: PlayerController = null

var _state: BattleState = BattleState.INIT
var _character_state: CharacterState = null
var _enemies: Array[Dictionary] = []
var _round_number: int = 1
var _player_initiated: bool = true
var _player_blocking: bool = false
var _player_acted_this_round: bool = false
var _enemies_acted_this_round: bool = false
var _selected_target: int = 0
var _action_in_progress: bool = false
var _battle_session_id: int = 0
var last_victory_rewards: Dictionary = {}


func _ready() -> void:
	if EventBus != null:
		if not EventBus.battle_requested.is_connected(_on_battle_requested):
			EventBus.battle_requested.connect(_on_battle_requested)
		if not EventBus.battle_target_selected.is_connected(set_selected_target):
			EventBus.battle_target_selected.connect(set_selected_target)


## Updates the currently targeted enemy slot index.
func set_selected_target(target_index: int) -> void:
	if target_index < 0:
		return
	if _enemies.is_empty():
		_selected_target = target_index
		return
	if target_index < _enemies.size() and _is_enemy_alive(_enemies[target_index]):
		_selected_target = target_index


## Starts a battle using the assigned PlayerController's CharacterState.
func start_battle(enemies: Array[Dictionary], player_initiated: bool = true) -> void:
	if player == null or player.character_state == null:
		push_warning("BattleManager.start_battle called without a valid PlayerController or CharacterState.")
		return
	start_battle_with_state(player.character_state, enemies, player_initiated)


## Starts a battle directly against a CharacterState (supports headless testing).
func start_battle_with_state(
	state: CharacterState,
	enemies: Array[Dictionary],
	player_initiated: bool = true
) -> void:
	if _state == BattleState.PLAYER_TURN or _state == BattleState.ENEMY_TURN:
		push_warning("BattleManager: battle already in progress.")
		return
	if state == null:
		push_warning("BattleManager: cannot start battle with null CharacterState.")
		return
	if enemies.is_empty():
		push_warning("BattleManager: cannot start battle with empty enemy list.")
		return

	_character_state = state
	_enemies = _normalize_enemies(enemies)
	if _enemies.is_empty():
		push_warning("BattleManager: no valid alive enemies to start battle.")
		return

	_battle_session_id += 1
	var session_id: int = _battle_session_id
	_action_in_progress = false
	_round_number = 1
	_player_initiated = player_initiated
	_player_blocking = false
	_player_acted_this_round = false
	_enemies_acted_this_round = false
	_selected_target = 0
	last_victory_rewards = {}

	var max_hp: int = BattleCalculator.get_player_max_hp(_character_state)
	var max_mana: int = BattleCalculator.get_player_max_mana(_character_state)
	_character_state.current_hp = clampi(_character_state.current_hp, 1, max_hp)
	_character_state.current_mana = clampi(_character_state.current_mana, 0, max_mana)

	_state = BattleState.PLAYER_TURN if _player_initiated else BattleState.ENEMY_TURN

	if EventBus != null:
		EventBus.battle_started.emit(get_battle_snapshot())

	_emit_log("Savaş başladı! (%s)" % ("İlk hamle senin" if _player_initiated else "Düşman saldırdı"))

	if _state == BattleState.ENEMY_TURN:
		_action_in_progress = true
		if EventBus != null:
			EventBus.battle_turn_changed.emit(int(_state), _round_number, get_battle_snapshot())
		_run_enemy_phase_async(session_id, 0.4)
	else:
		if EventBus != null:
			EventBus.battle_turn_changed.emit(int(_state), _round_number, get_battle_snapshot())


## Executes a 0-Mana physical basic attack on the target enemy.
func submit_basic_attack(target_index: int = -1) -> bool:
	if not _can_player_act():
		return false
	var requested_target: int = _selected_target if target_index == -1 else target_index
	var resolved_index: int = _resolve_alive_target_index(requested_target)
	if resolved_index == -1:
		return false

	var target: Dictionary = _enemies[resolved_index]
	var power: int = BattleCalculator.get_player_physical_attack(_character_state)
	var target_def: int = target.get("phys_def", 0) as int
	var damage: int = BattleCalculator.calculate_physical_damage(power, target_def, 1.0, 0, false)
	var new_hp: int = maxi(0, (target.get("hp", 0) as int) - damage)
	target["hp"] = new_hp
	if target.has("current_hp"):
		target["current_hp"] = new_hp
	if new_hp <= 0:
		target["is_dead"] = true

	_emit_log("Düz Vuruş -> %s: %d hasar (Kalan HP: %d)" % [
		target.get("name", "Düşman") as String,
		damage,
		new_hp,
	])
	if EventBus != null:
		EventBus.battle_action_visual.emit({
			"type": "attack",
			"attacker": "player",
			"target_indices": [resolved_index],
			"damages": [damage],
			"damage_type": "PHYSICAL",
		})

	_player_acted_this_round = true
	_advance_turn()
	return true


## Executes a 0-Mana defensive block for incoming enemy turns and restores Mana.
func submit_block() -> bool:
	if not _can_player_act():
		return false

	_player_blocking = true
	var max_mana: int = BattleCalculator.get_player_max_mana(_character_state)
	var mana_gain: int = BattleCalculator.calculate_block_mana_gain(_character_state)
	var before_mana: int = _character_state.current_mana
	_character_state.current_mana = mini(max_mana, before_mana + mana_gain)
	var gained: int = _character_state.current_mana - before_mana

	_emit_log("Blok duruşu! +%d Mana kazanıldı." % gained)
	if EventBus != null:
		EventBus.battle_action_visual.emit({
			"type": "block",
			"mana_gained": gained,
		})

	_player_acted_this_round = true
	_advance_turn()
	return true


## Executes an equipped active skill (SINGLE or AOE, PHYSICAL or MAGIC).
func submit_skill(skill_index: int, target_index: int = -1) -> bool:
	if not _can_player_act():
		return false
	if skill_index < 0 or skill_index >= _character_state.active_skills.size():
		return false

	var skill: SkillData = _character_state.active_skills[skill_index]
	if skill == null:
		return false
	if not BattleCalculator.can_use_skill(_character_state.current_mana, skill):
		return false

	var hit_indices: Array[int] = []
	var hit_damages: Array[int] = []

	if skill.target_type == SkillData.TargetType.AOE:
		if _are_all_enemies_dead():
			return false
		_character_state.current_mana = maxi(0, _character_state.current_mana - maxi(0, skill.mana_cost))
		for i: int in range(_enemies.size()):
			var enemy: Dictionary = _enemies[i]
			if not _is_enemy_alive(enemy):
				continue
			var enemy_hp: int = enemy.get("hp", 0) as int
			var enemy_pdef: int = enemy.get("phys_def", 0) as int
			var enemy_mres: int = enemy.get("magic_res", 0) as int
			var dmg: int = BattleCalculator.calculate_skill_damage(
				_character_state,
				skill,
				enemy_pdef,
				enemy_mres,
				false
			)
			var new_hp: int = maxi(0, enemy_hp - dmg)
			enemy["hp"] = new_hp
			if enemy.has("current_hp"):
				enemy["current_hp"] = new_hp
			if new_hp <= 0:
				enemy["is_dead"] = true
			hit_indices.append(i)
			hit_damages.append(dmg)
			_emit_log("%s -> %s: %d hasar (Kalan HP: %d)" % [
				skill.display_name,
				enemy.get("name", "Düşman") as String,
				dmg,
				new_hp,
			])
		if hit_indices.is_empty():
			return false
	else:
		var requested_target: int = _selected_target if target_index == -1 else target_index
		var resolved_index: int = _resolve_alive_target_index(requested_target)
		if resolved_index == -1:
			return false
		var target: Dictionary = _enemies[resolved_index]
		var enemy_pdef: int = target.get("phys_def", 0) as int
		var enemy_mres: int = target.get("magic_res", 0) as int
		var dmg: int = BattleCalculator.calculate_skill_damage(
			_character_state,
			skill,
			enemy_pdef,
			enemy_mres,
			false
		)
		_character_state.current_mana = maxi(0, _character_state.current_mana - maxi(0, skill.mana_cost))
		var new_hp: int = maxi(0, (target.get("hp", 0) as int) - dmg)
		target["hp"] = new_hp
		if target.has("current_hp"):
			target["current_hp"] = new_hp
		if new_hp <= 0:
			target["is_dead"] = true
		hit_indices.append(resolved_index)
		hit_damages.append(dmg)
		_emit_log("%s -> %s: %d hasar (Kalan HP: %d)" % [
			skill.display_name,
			target.get("name", "Düşman") as String,
			dmg,
			new_hp,
		])

	if EventBus != null:
		var dmg_type_str: String = "MAGIC" if skill.damage_type == SkillData.DamageType.MAGIC else "PHYSICAL"
		EventBus.battle_action_visual.emit({
			"type": "attack",
			"attacker": "player",
			"target_indices": hit_indices,
			"damages": hit_damages,
			"damage_type": dmg_type_str,
		})

	_player_acted_this_round = true
	_advance_turn()
	return true


## Consumes 1 matching POTION from inventory, restores HP or Mana, and advances the turn.
func submit_potion(is_mana_potion: bool) -> bool:
	if not _can_player_act():
		return false
	if _character_state.inventory == null:
		return false

	var slot_index: int = _find_potion_slot(is_mana_potion)
	if slot_index == -1:
		return false

	var consumed: ItemInstance = _character_state.inventory.remove_at(slot_index, 1)
	if consumed == null or consumed.template == null:
		return false

	var gained: int = 0
	if is_mana_potion:
		var max_mana: int = BattleCalculator.get_player_max_mana(_character_state)
		var before_mana: int = _character_state.current_mana
		_character_state.current_mana = mini(max_mana, before_mana + maxi(0, consumed.template.restore_mana))
		gained = _character_state.current_mana - before_mana
		_emit_log("%s kullanıldı: +%d Mana." % [consumed.template.display_name, gained])
	else:
		var max_hp: int = BattleCalculator.get_player_max_hp(_character_state)
		var before_hp: int = _character_state.current_hp
		_character_state.current_hp = mini(max_hp, before_hp + maxi(0, consumed.template.heal_hp))
		gained = _character_state.current_hp - before_hp
		_emit_log("%s kullanıldı: +%d Can." % [consumed.template.display_name, gained])

	if EventBus != null:
		EventBus.inventory_updated.emit()
		EventBus.battle_action_visual.emit({
			"type": "heal",
			"is_mana": is_mana_potion,
			"amount": gained,
		})

	_player_acted_this_round = true
	_advance_turn()
	return true


## Returns the active CharacterState for the current battle, or null.
func get_character_state() -> CharacterState:
	return _character_state


## Returns the reward summary dictionary computed on the most recent victory.
func get_last_victory_rewards() -> Dictionary:
	return last_victory_rewards.duplicate(true)


## Returns a serializable snapshot of the current battle state for UI and tests.
func get_battle_snapshot() -> Dictionary:
	var skills_snapshot: Array[Dictionary] = []
	if _character_state != null:
		for skill: SkillData in _character_state.active_skills:
			if skill == null:
				continue
			skills_snapshot.append({
				"id": skill.id,
				"display_name": skill.display_name,
				"mana_cost": skill.mana_cost,
				"damage_type": skill.damage_type,
				"target_type": skill.target_type,
				"power_multiplier": skill.power_multiplier,
				"flat_bonus_damage": skill.flat_bonus_damage,
				"description": skill.description,
			})

	var enemies_snapshot: Array[Dictionary] = []
	for enemy: Dictionary in _enemies:
		enemies_snapshot.append(enemy.duplicate(true))

	var p_hp: int = _character_state.current_hp if _character_state != null else 0
	var p_max_hp: int = BattleCalculator.get_player_max_hp(_character_state) if _character_state != null else 0
	var p_mana: int = _character_state.current_mana if _character_state != null else 0
	var p_max_mana: int = BattleCalculator.get_player_max_mana(_character_state) if _character_state != null else 0

	return {
		"state": _state,
		"round": _round_number,
		"player_state": _character_state,
		"player_hp": p_hp,
		"player_max_hp": p_max_hp,
		"player_mana": p_mana,
		"player_max_mana": p_max_mana,
		"player_blocking": _player_blocking,
		"active_skills": skills_snapshot,
		"hp_potion_count": _count_potions(false),
		"mana_potion_count": _count_potions(true),
		"enemies": enemies_snapshot,
	}


func _on_battle_requested(enemies: Array[Dictionary], player_initiated: bool) -> void:
	start_battle(enemies, player_initiated)


func _can_player_act() -> bool:
	return _state == BattleState.PLAYER_TURN and (not _action_in_progress) and _character_state != null


func _advance_turn() -> void:
	if _state == BattleState.VICTORY or _state == BattleState.DEFEAT:
		return

	var session_id: int = _battle_session_id

	if _are_all_enemies_dead():
		_action_in_progress = true
		if EventBus != null:
			EventBus.battle_turn_changed.emit(int(_state), _round_number, get_battle_snapshot())
		_finish_victory_async(session_id)
		return

	if _character_state.current_hp <= 0:
		_handle_defeat()
		return

	if _player_acted_this_round and _enemies_acted_this_round:
		_action_in_progress = true
		_state = BattleState.ENEMY_TURN
		if EventBus != null:
			EventBus.battle_turn_changed.emit(int(_state), _round_number, get_battle_snapshot())
		_complete_round_async(session_id, DELAY_AFTER_PLAYER_ACTION)
		return

	if not _player_acted_this_round:
		_action_in_progress = false
		_state = BattleState.PLAYER_TURN
		if EventBus != null:
			EventBus.battle_turn_changed.emit(int(_state), _round_number, get_battle_snapshot())
		return

	if not _enemies_acted_this_round:
		_action_in_progress = true
		_state = BattleState.ENEMY_TURN
		if EventBus != null:
			EventBus.battle_turn_changed.emit(int(_state), _round_number, get_battle_snapshot())
		_run_enemy_phase_async(session_id, DELAY_AFTER_PLAYER_ACTION)


func _finish_victory_async(session_id: int) -> void:
	if is_inside_tree():
		await get_tree().create_timer(DELAY_BEFORE_NEXT_ROUND).timeout
		if not is_inside_tree() or _battle_session_id != session_id:
			return
	_action_in_progress = false
	_handle_victory()


func _run_enemy_phase_async(session_id: int, initial_delay: float) -> void:
	if is_inside_tree() and initial_delay > 0.0:
		await get_tree().create_timer(initial_delay).timeout
		if not is_inside_tree() or _battle_session_id != session_id:
			return

	if _state != BattleState.ENEMY_TURN or _character_state == null:
		return

	var alive_indices: Array[int] = []
	for enemy_idx: int in range(_enemies.size()):
		if _is_enemy_alive(_enemies[enemy_idx]):
			alive_indices.append(enemy_idx)

	for step: int in range(alive_indices.size()):
		var enemy_idx: int = alive_indices[step]
		var enemy: Dictionary = _enemies[enemy_idx]
		if _character_state.current_hp <= 0:
			break

		var current_hp: int = int(enemy.get("current_hp", enemy.get("hp", 0)))
		var hp_val: int = enemy.get("hp", 0) as int
		var is_dead: bool = bool(enemy.get("is_dead", false))
		if hp_val <= 0 or current_hp <= 0 or is_dead:
			continue

		var enemy_name: String = enemy.get("name", "Düşman") as String
		var dmg_type: String = (enemy.get("damage_type", "PHYSICAL") as String).to_upper()
		var damage: int = 0

		if dmg_type == "MAGIC":
			var magic_power: int = enemy.get("magic_attack", enemy.get("attack", 5)) as int
			var player_mres: int = BattleCalculator.get_player_magic_resistance(_character_state)
			damage = BattleCalculator.calculate_magic_damage(
				magic_power,
				player_mres,
				1.0,
				0,
				_player_blocking
			)
		else:
			var phys_power: int = enemy.get("attack", 5) as int
			var player_pdef: int = BattleCalculator.get_player_physical_defense(_character_state)
			damage = BattleCalculator.calculate_physical_damage(
				phys_power,
				player_pdef,
				1.0,
				0,
				_player_blocking
			)

		_character_state.current_hp = maxi(0, _character_state.current_hp - damage)
		var block_suffix: String = " (BLOKLANDI!)" if _player_blocking else ""
		_emit_log("%s saldırdı%s: %d hasar (Kalan HP: %d)" % [
			enemy_name,
			block_suffix,
			damage,
			_character_state.current_hp,
		])
		if EventBus != null:
			EventBus.battle_action_visual.emit({
				"type": "enemy_attack",
				"attacker_index": enemy_idx,
				"damage": damage,
				"blocked": _player_blocking,
			})
			EventBus.battle_turn_changed.emit(int(_state), _round_number, get_battle_snapshot())

		if _character_state.current_hp <= 0:
			if is_inside_tree():
				await get_tree().create_timer(DELAY_BEFORE_NEXT_ROUND).timeout
				if not is_inside_tree() or _battle_session_id != session_id:
					return
			_action_in_progress = false
			_handle_defeat()
			return

		if step < alive_indices.size() - 1 and is_inside_tree():
			await get_tree().create_timer(DELAY_BETWEEN_ENEMY_ATTACKS).timeout
			if not is_inside_tree() or _battle_session_id != session_id:
				return

	_player_blocking = false
	_enemies_acted_this_round = true

	if _player_acted_this_round:
		_complete_round_async(session_id, DELAY_BEFORE_NEXT_ROUND)
	else:
		if is_inside_tree():
			await get_tree().create_timer(DELAY_BEFORE_NEXT_ROUND).timeout
			if not is_inside_tree() or _battle_session_id != session_id:
				return
		_action_in_progress = false
		_state = BattleState.PLAYER_TURN
		if EventBus != null:
			EventBus.battle_turn_changed.emit(int(_state), _round_number, get_battle_snapshot())


func _complete_round_async(session_id: int, delay_seconds: float) -> void:
	if is_inside_tree() and delay_seconds > 0.0:
		await get_tree().create_timer(delay_seconds).timeout
		if not is_inside_tree() or _battle_session_id != session_id:
			return
	if _state == BattleState.VICTORY or _state == BattleState.DEFEAT or _character_state == null:
		return

	var regen: int = BattleCalculator.calculate_round_end_mana_regen(_character_state)
	var max_mana: int = BattleCalculator.get_player_max_mana(_character_state)
	var before_mana: int = _character_state.current_mana
	_character_state.current_mana = mini(max_mana, before_mana + regen)
	var actual_regen: int = _character_state.current_mana - before_mana
	_emit_log("Tur %d tamamlandı. +%d Mana yenilendi." % [_round_number, actual_regen])
	if EventBus != null:
		EventBus.battle_action_visual.emit({
			"type": "regen",
			"amount": actual_regen,
		})

	_round_number += 1
	_player_acted_this_round = false
	_enemies_acted_this_round = false

	if _player_initiated:
		_action_in_progress = false
		_state = BattleState.PLAYER_TURN
		if EventBus != null:
			EventBus.battle_turn_changed.emit(int(_state), _round_number, get_battle_snapshot())
	else:
		_action_in_progress = true
		_state = BattleState.ENEMY_TURN
		if EventBus != null:
			EventBus.battle_turn_changed.emit(int(_state), _round_number, get_battle_snapshot())
		_run_enemy_phase_async(session_id, DELAY_BEFORE_NEXT_ROUND)


func _handle_victory() -> void:
	_state = BattleState.VICTORY
	_player_blocking = false
	last_victory_rewards = BattleCalculator.grant_victory_rewards(_character_state, _enemies)

	var xp_gained: int = int(last_victory_rewards.get("xp_gained", 0))
	var gold_gained: int = int(last_victory_rewards.get("gold_gained", 0))
	var levels_gained: int = int(last_victory_rewards.get("levels_gained", 0))
	var new_level: int = int(last_victory_rewards.get("new_level", 1))
	var stat_points_gained: int = int(last_victory_rewards.get("stat_points_gained", 0))
	var added_items: Array = last_victory_rewards.get("added_items", []) as Array
	var overflow_items: Array = last_victory_rewards.get("overflow_items", []) as Array

	if not added_items.is_empty() and EventBus != null:
		EventBus.inventory_updated.emit()

	var summary_lines: Array[String] = [
		"Tüm düşmanlar yenildi!",
		"Kazanılan XP: +%d  |  Altın: +%d" % [xp_gained, gold_gained],
	]
	if levels_gained > 0:
		summary_lines.append("Seviye Atladın! Lv.%d (+%d Stat Puanı)" % [new_level, stat_points_gained])

	var added_parts: Array[String] = _format_reward_item_parts(added_items)
	if added_parts.is_empty():
		summary_lines.append("Ganimet: Eşya düşmedi")
	else:
		summary_lines.append("Ganimet: %s" % ", ".join(added_parts))

	var overflow_parts: Array[String] = _format_reward_item_parts(overflow_items)
	if not overflow_parts.is_empty():
		summary_lines.append("Çanta Dolu! Alınamayan: %s" % ", ".join(overflow_parts))

	var summary: String = "\n".join(summary_lines)

	var log_msg: String = "Zafer! Tüm düşmanlar yenildi. +%d XP, +%d Altın" % [xp_gained, gold_gained]
	if levels_gained > 0:
		log_msg += " | Seviye Atladın: Lv.%d (+%d Stat Puanı)" % [new_level, stat_points_gained]
	if not added_parts.is_empty():
		log_msg += " | Ganimet: %s" % ", ".join(added_parts)
	if not overflow_parts.is_empty():
		log_msg += " | Çanta Dolu! Alınamayan: %s" % ", ".join(overflow_parts)
	_emit_log(log_msg)

	if EventBus != null:
		EventBus.battle_turn_changed.emit(int(_state), _round_number, get_battle_snapshot())
		EventBus.battle_result_ready.emit(true, summary)


func _handle_defeat() -> void:
	_state = BattleState.DEFEAT
	_player_blocking = false
	last_victory_rewards = {}
	if _character_state != null:
		_character_state.current_hp = BattleCalculator.get_player_max_hp(_character_state)
		_character_state.current_mana = BattleCalculator.get_player_max_mana(_character_state)

	_emit_log("Yenilgi! Eşya ve XP kaybetmeden Şehir Meydanı'na dönülüyor.")
	if EventBus != null:
		EventBus.battle_turn_changed.emit(int(_state), _round_number, get_battle_snapshot())
		EventBus.battle_result_ready.emit(false, "Yenildin! Eşya ve XP kaybetmeden Şehir Meydanı'na döneceksin.")


## Finalizes battle exit after the player confirms the Victory/Defeat overlay.
func confirm_battle_exit() -> void:
	if _state != BattleState.VICTORY and _state != BattleState.DEFEAT:
		return
	var was_victory: bool = (_state == BattleState.VICTORY)
	_battle_session_id += 1
	_action_in_progress = false
	_state = BattleState.INIT
	_enemies.clear()
	_player_blocking = false
	_player_acted_this_round = false
	_enemies_acted_this_round = false
	_selected_target = 0

	if EventBus != null:
		EventBus.battle_ended.emit(was_victory)
		if not was_victory and player != null and is_inside_tree():
			EventBus.zone_change_requested.emit(
				WorldManager.CITY_SQUARE_SCENE,
				WorldManager.DEFAULT_SPAWN_NAME
			)


func _normalize_enemies(raw_enemies: Array[Dictionary]) -> Array[Dictionary]:
	var normalized: Array[Dictionary] = []
	for i: int in range(raw_enemies.size()):
		var raw: Dictionary = raw_enemies[i]
		if raw.is_empty():
			continue
		var enemy_name: String = str(raw.get("name", "Düşman %d" % (i + 1)))
		var max_hp: int = maxi(1, _read_int(raw, "max_hp", _read_int(raw, "hp", 30)))
		var hp: int = clampi(_read_int(raw, "hp", max_hp), 0, max_hp)
		if hp <= 0:
			continue
		var attack: int = maxi(1, _read_int(raw, "attack", _read_int(raw, "power", 6)))
		var magic_attack: int = maxi(0, _read_int(raw, "magic_attack", attack))
		var phys_def: int = maxi(0, _read_int(raw, "phys_def", _read_int(raw, "defense", 2)))
		var magic_res: int = maxi(0, _read_int(raw, "magic_res", 0))
		var damage_type: String = str(raw.get("damage_type", "PHYSICAL")).strip_edges().to_upper()
		if damage_type != "MAGIC":
			damage_type = "PHYSICAL"

		var drop_table: Array = []
		var raw_drops: Variant = raw.get("drop_table", null)
		if raw_drops is Array:
			drop_table = (raw_drops as Array).duplicate(true)

		var entry: Dictionary = {
			"monster_id": str(raw.get("monster_id", "")),
			"name": enemy_name,
			"level": maxi(0, _read_int(raw, "level", 0)),
			"hp": hp,
			"max_hp": max_hp,
			"is_dead": false,
			"attack": attack,
			"magic_attack": magic_attack,
			"phys_def": phys_def,
			"magic_res": magic_res,
			"damage_type": damage_type,
			"xp_reward": maxi(0, _read_int(raw, "xp_reward", 0)),
			"gold_reward": maxi(0, _read_int(raw, "gold_reward", 0)),
			"drop_table": drop_table,
		}
		if raw.get("visual_color", null) is Color:
			entry["visual_color"] = raw["visual_color"]
		normalized.append(entry)
	return normalized


func _are_all_enemies_dead() -> bool:
	for enemy: Dictionary in _enemies:
		if _is_enemy_alive(enemy):
			return false
	return true


func _resolve_alive_target_index(target_index: int) -> int:
	if target_index < 0 or target_index >= _enemies.size():
		return -1
	if _is_enemy_alive(_enemies[target_index]):
		return target_index
	for i: int in range(_enemies.size()):
		if _is_enemy_alive(_enemies[i]):
			return i
	return -1


func _is_enemy_alive(enemy: Dictionary) -> bool:
	var hp_val: int = enemy.get("hp", 0) as int
	var current_hp: int = int(enemy.get("current_hp", enemy.get("hp", 1)))
	var is_dead: bool = bool(enemy.get("is_dead", false))
	return hp_val > 0 and current_hp > 0 and not is_dead


func _find_potion_slot(is_mana_potion: bool) -> int:
	if _character_state == null or _character_state.inventory == null:
		return -1
	for i: int in range(_character_state.inventory.slots.size()):
		var item: ItemInstance = _character_state.inventory.slots[i]
		if item == null or item.template == null or item.quantity <= 0:
			continue
		if item.template.item_type != ItemTemplate.ItemType.POTION:
			continue
		if is_mana_potion and item.template.restore_mana > 0:
			return i
		if not is_mana_potion and item.template.heal_hp > 0:
			return i
	return -1


func _count_potions(is_mana_potion: bool) -> int:
	if _character_state == null or _character_state.inventory == null:
		return 0
	var total: int = 0
	for item: ItemInstance in _character_state.inventory.slots:
		if item == null or item.template == null or item.quantity <= 0:
			continue
		if item.template.item_type != ItemTemplate.ItemType.POTION:
			continue
		if is_mana_potion and item.template.restore_mana > 0:
			total += item.quantity
		elif not is_mana_potion and item.template.heal_hp > 0:
			total += item.quantity
	return total


func _format_reward_item_parts(items: Array) -> Array[String]:
	var parts: Array[String] = []
	for entry: Variant in items:
		if not (entry is Dictionary):
			continue
		var d: Dictionary = entry as Dictionary
		var item_name: String = str(d.get("name", "Eşya"))
		var qty: int = int(d.get("quantity", 1))
		parts.append("%s x%d" % [item_name, qty])
	return parts


func _emit_log(message: String) -> void:
	if EventBus != null and not message.is_empty():
		EventBus.combat_log_updated.emit(message)


static func _read_int(data: Dictionary, key: String, default_value: int) -> int:
	if not data.has(key):
		return default_value
	var val: Variant = data[key]
	if val is int or val is float:
		return int(val)
	return default_value

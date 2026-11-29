class_name CombatActionBar
extends Control
## Mobile-friendly turn-based combat HUD overlay with compact top vitals,
## slim 2-line notification strip, 3-zone bottom action bar, and result overlay.

const MAX_SKILL_BUTTONS: int = 10
const MAX_LOG_LINES: int = 2

@export var battle_manager: BattleManager = null

@onready var player_hp_bar: ProgressBar = %PlayerHpBar
@onready var player_hp_label: Label = %PlayerHpLabel
@onready var player_mana_bar: ProgressBar = %PlayerManaBar
@onready var player_mana_label: Label = %PlayerManaLabel
@onready var turn_round_label: Label = %TurnRoundLabel
@onready var target_indicator_label: Label = %TargetIndicatorLabel
@onready var recent_log_label: Label = %RecentLogLabel
@onready var basic_attack_button: Button = %BasicAttackButton
@onready var block_button: Button = %BlockButton
@onready var skill_grid: GridContainer = %SkillGrid
@onready var hp_potion_button: Button = %HpPotionButton
@onready var mana_potion_button: Button = %ManaPotionButton
@onready var result_overlay: Control = %ResultOverlay
@onready var result_title_label: Label = %ResultTitleLabel
@onready var result_summary_label: Label = %ResultSummaryLabel
@onready var continue_button: Button = %ContinueButton

var _selected_target: int = 0
var _log_lines: Array[String] = []
var _last_snapshot: Dictionary = {}
var _skill_buttons: Array[Button] = []
var _result_active: bool = false


func _ready() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE

	if result_overlay != null:
		result_overlay.visible = false
		result_overlay.mouse_filter = Control.MOUSE_FILTER_STOP

	_bind_buttons()

	if EventBus != null:
		if not EventBus.battle_started.is_connected(_on_battle_started):
			EventBus.battle_started.connect(_on_battle_started)
		if not EventBus.battle_turn_changed.is_connected(_on_battle_turn_changed):
			EventBus.battle_turn_changed.connect(_on_battle_turn_changed)
		if not EventBus.battle_ended.is_connected(_on_battle_ended):
			EventBus.battle_ended.connect(_on_battle_ended)
		if not EventBus.combat_log_updated.is_connected(_on_combat_log_updated):
			EventBus.combat_log_updated.connect(_on_combat_log_updated)
		if not EventBus.battle_target_selected.is_connected(_on_battle_target_selected):
			EventBus.battle_target_selected.connect(_on_battle_target_selected)
		if not EventBus.battle_result_ready.is_connected(_on_battle_result_ready):
			EventBus.battle_result_ready.connect(_on_battle_result_ready)
		if not EventBus.skills_updated.is_connected(_on_skills_updated):
			EventBus.skills_updated.connect(_on_skills_updated)
		if not EventBus.stats_updated.is_connected(_on_stats_updated):
			EventBus.stats_updated.connect(_on_stats_updated)

	refresh_loadout_from_state()


func _bind_buttons() -> void:
	_skill_buttons.clear()
	if skill_grid != null:
		for i: int in range(MAX_SKILL_BUTTONS):
			var btn: Button = skill_grid.get_node_or_null(NodePath("Skill%d" % i)) as Button
			if btn != null:
				_skill_buttons.append(btn)
				var bound_skill: Callable = _on_skill_pressed.bind(i)
				if not btn.pressed.is_connected(bound_skill):
					btn.pressed.connect(bound_skill)

	if basic_attack_button != null and not basic_attack_button.pressed.is_connected(_on_basic_attack_pressed):
		basic_attack_button.pressed.connect(_on_basic_attack_pressed)
	if block_button != null and not block_button.pressed.is_connected(_on_block_pressed):
		block_button.pressed.connect(_on_block_pressed)
	if hp_potion_button != null and not hp_potion_button.pressed.is_connected(_on_hp_potion_pressed):
		hp_potion_button.pressed.connect(_on_hp_potion_pressed)
	if mana_potion_button != null and not mana_potion_button.pressed.is_connected(_on_mana_potion_pressed):
		mana_potion_button.pressed.connect(_on_mana_potion_pressed)
	if continue_button != null and not continue_button.pressed.is_connected(_on_continue_pressed):
		continue_button.pressed.connect(_on_continue_pressed)


func _on_battle_started(snapshot: Dictionary) -> void:
	visible = true
	_result_active = false
	_selected_target = 0
	_log_lines.clear()
	if result_overlay != null:
		result_overlay.visible = false
	if recent_log_label != null:
		recent_log_label.text = ""
	_apply_snapshot(snapshot)


func _on_battle_turn_changed(turn_state: int, round_number: int, snapshot: Dictionary) -> void:
	_apply_snapshot(snapshot, turn_state, round_number)


func _on_battle_ended(_is_victory: bool) -> void:
	_result_active = false
	if result_overlay != null:
		result_overlay.visible = false
	visible = false
	_last_snapshot = {}


func _on_combat_log_updated(message: String) -> void:
	if message.is_empty():
		return
	_log_lines.append(message)
	while _log_lines.size() > MAX_LOG_LINES:
		_log_lines.remove_at(0)
	if recent_log_label != null:
		recent_log_label.text = "\n".join(_log_lines)


func _on_battle_target_selected(target_index: int) -> void:
	var enemies: Array = _get_snapshot_enemies(_last_snapshot)
	if enemies.is_empty():
		_selected_target = maxi(0, target_index)
		return
	if target_index < 0 or target_index >= enemies.size():
		return
	var enemy_var: Variant = enemies[target_index]
	if not (enemy_var is Dictionary):
		return
	if _read_int(enemy_var as Dictionary, "hp", 0) <= 0:
		return
	_selected_target = target_index
	_refresh_target_indicator(enemies)


func _on_battle_result_ready(is_victory: bool, summary: String) -> void:
	_result_active = true
	_disable_all_actions()
	if result_title_label != null:
		result_title_label.text = "ZAFER!" if is_victory else "YENİLGİ!"
		result_title_label.modulate = Color(1.0, 0.86, 0.34, 1.0) if is_victory else Color(1.0, 0.38, 0.36, 1.0)
	if result_summary_label != null:
		result_summary_label.text = summary
	if result_overlay != null:
		result_overlay.visible = true
	visible = true


func _on_continue_pressed() -> void:
	if battle_manager != null:
		battle_manager.confirm_battle_exit()


func _on_skills_updated() -> void:
	refresh_loadout_from_state()


func _on_stats_updated() -> void:
	refresh_loadout_from_state()


## Synchronizes the 10 combat skill buttons and player HP/MP vitals from CharacterState.
func refresh_loadout_from_state() -> void:
	if battle_manager != null and not _last_snapshot.is_empty():
		_apply_snapshot(battle_manager.get_battle_snapshot())
		return

	var state: CharacterState = _resolve_character_state()
	if state == null:
		return

	var player_max_hp: int = maxi(1, state.max_hp)
	var player_hp: int = clampi(state.current_hp, 0, player_max_hp)
	var player_max_mana: int = maxi(1, state.max_mp)
	var player_mana: int = clampi(state.current_mana, 0, player_max_mana)

	if player_hp_bar != null:
		player_hp_bar.max_value = float(player_max_hp)
		player_hp_bar.value = float(player_hp)
	if player_hp_label != null:
		player_hp_label.text = "HP: %d / %d" % [player_hp, player_max_hp]

	if player_mana_bar != null:
		player_mana_bar.max_value = float(player_max_mana)
		player_mana_bar.value = float(player_mana)
	if player_mana_label != null:
		player_mana_label.text = "MP: %d / %d" % [player_mana, player_max_mana]

	var equipped: Array[SkillData] = state.equipped_active_skills
	for i: int in range(_skill_buttons.size()):
		var btn: Button = _skill_buttons[i]
		if i < equipped.size() and equipped[i] != null:
			var skill: SkillData = equipped[i]
			var skill_name: String = skill.display_name if not skill.display_name.is_empty() else skill.id
			var mana_cost: int = maxi(0, skill.mana_cost)
			var is_magic: bool = (skill.damage_type == SkillData.DamageType.MAGIC)
			_apply_skill_slot_visual(btn, skill_name, mana_cost, false, is_magic)
			btn.tooltip_text = skill.description if not skill.description.is_empty() else skill_name
			btn.disabled = true
		else:
			_apply_skill_slot_visual(btn, "", 0, true, false)
			btn.tooltip_text = ""
			btn.disabled = true


func _resolve_character_state() -> CharacterState:
	if battle_manager != null:
		var active_state: CharacterState = battle_manager.get_character_state()
		if active_state != null:
			return active_state
		if battle_manager.player != null:
			return battle_manager.player.character_state
	var snapshot_state: Variant = _last_snapshot.get("player_state", null)
	if snapshot_state is CharacterState:
		return snapshot_state as CharacterState
	return null


func _on_basic_attack_pressed() -> void:
	if battle_manager == null:
		return
	battle_manager.submit_basic_attack(_selected_target)


func _on_block_pressed() -> void:
	if battle_manager == null:
		return
	battle_manager.submit_block()


func _on_skill_pressed(skill_index: int) -> void:
	if battle_manager == null:
		return
	battle_manager.submit_skill(skill_index, _selected_target)


func _on_hp_potion_pressed() -> void:
	if battle_manager == null:
		return
	battle_manager.submit_potion(false)


func _on_mana_potion_pressed() -> void:
	if battle_manager == null:
		return
	battle_manager.submit_potion(true)


func _apply_snapshot(snapshot: Dictionary, turn_override: int = -1, round_override: int = -1) -> void:
	_last_snapshot = snapshot

	var turn_state: int = turn_override if turn_override >= 0 else _read_int(snapshot, "state", BattleManager.BattleState.INIT)
	var round_number: int = round_override if round_override > 0 else _read_int(snapshot, "round", 1)
	var is_player_turn: bool = (turn_state == BattleManager.BattleState.PLAYER_TURN) and (not _result_active)

	var player_hp: int = _read_int(snapshot, "player_hp", 0)
	var player_max_hp: int = maxi(1, _read_int(snapshot, "player_max_hp", 100))
	var player_mana: int = _read_int(snapshot, "player_mana", 0)
	var player_max_mana: int = maxi(1, _read_int(snapshot, "player_max_mana", 50))
	var is_blocking: bool = bool(snapshot.get("player_blocking", false))

	if player_hp_bar != null:
		player_hp_bar.max_value = float(player_max_hp)
		player_hp_bar.value = float(clampi(player_hp, 0, player_max_hp))
	if player_hp_label != null:
		player_hp_label.text = "HP: %d / %d" % [player_hp, player_max_hp]

	if player_mana_bar != null:
		player_mana_bar.max_value = float(player_max_mana)
		player_mana_bar.value = float(clampi(player_mana, 0, player_max_mana))
	if player_mana_label != null:
		player_mana_label.text = "MP: %d / %d" % [player_mana, player_max_mana]

	if turn_round_label != null:
		var state_text: String = _get_turn_state_label(turn_state)
		var block_suffix: String = " [BLOK]" if is_blocking else ""
		turn_round_label.text = "Tur %d — %s%s" % [round_number, state_text, block_suffix]

	var enemies: Array = _get_snapshot_enemies(snapshot)
	_ensure_valid_selected_target(enemies)
	_refresh_target_indicator(enemies)

	var has_alive_enemy: bool = _has_alive_enemy(enemies)
	if basic_attack_button != null:
		basic_attack_button.text = "Düz Vuruş\n0 MP"
		basic_attack_button.disabled = (not is_player_turn) or (not has_alive_enemy)
	if block_button != null:
		block_button.text = "Blok\n0 MP"
		block_button.disabled = not is_player_turn

	var skills: Array = []
	var raw_skills: Variant = snapshot.get("active_skills", [])
	if raw_skills is Array:
		skills = raw_skills as Array

	for i: int in range(_skill_buttons.size()):
		var btn: Button = _skill_buttons[i]
		if i < skills.size() and skills[i] is Dictionary:
			var skill_dict: Dictionary = skills[i] as Dictionary
			var skill_name: String = str(skill_dict.get("display_name", "Skill %d" % (i + 1)))
			var mana_cost: int = maxi(0, _read_int(skill_dict, "mana_cost", 0))
			var dmg_type: int = _read_int(skill_dict, "damage_type", SkillData.DamageType.PHYSICAL)
			var is_magic: bool = (dmg_type == SkillData.DamageType.MAGIC)
			_apply_skill_slot_visual(btn, skill_name, mana_cost, false, is_magic)
			btn.tooltip_text = str(skill_dict.get("description", skill_name))
			btn.disabled = (not is_player_turn) or (not has_alive_enemy) or (player_mana < mana_cost)
		else:
			_apply_skill_slot_visual(btn, "", 0, true, false)
			btn.tooltip_text = ""
			btn.disabled = true

	var hp_potion_count: int = maxi(0, _read_int(snapshot, "hp_potion_count", 0))
	var mana_potion_count: int = maxi(0, _read_int(snapshot, "mana_potion_count", 0))

	if hp_potion_button != null:
		hp_potion_button.text = "Can İksiri\nx%d" % hp_potion_count
		hp_potion_button.disabled = (not is_player_turn) or (hp_potion_count <= 0)
	if mana_potion_button != null:
		mana_potion_button.text = "Mana İksiri\nx%d" % mana_potion_count
		mana_potion_button.disabled = (not is_player_turn) or (mana_potion_count <= 0)


func _apply_skill_slot_visual(
	btn: Button,
	skill_name: String,
	mana_cost: int,
	is_empty: bool,
	is_magic: bool
) -> void:
	var badge: ColorRect = btn.get_node_or_null(^"SlotMargin/SlotHBox/IconBadge") as ColorRect
	var label: Label = btn.get_node_or_null(^"SlotMargin/SlotHBox/SkillLabel") as Label

	if is_empty:
		if badge != null:
			badge.color = Color(0.24, 0.27, 0.34, 0.6)
		if label != null:
			label.text = "Boş"
			label.modulate = Color(0.6, 0.64, 0.72, 0.85)
		else:
			btn.text = "Boş"
		return

	if badge != null:
		badge.color = Color(0.38, 0.56, 0.96, 1.0) if is_magic else Color(0.92, 0.45, 0.28, 1.0)
	if label != null:
		label.text = "%s\n%d MP" % [skill_name, mana_cost]
		label.modulate = Color.WHITE
	else:
		btn.text = "%s\n%d MP" % [skill_name, mana_cost]


func _refresh_target_indicator(enemies: Array) -> void:
	if target_indicator_label == null:
		return
	if _selected_target >= 0 and _selected_target < enemies.size() and enemies[_selected_target] is Dictionary:
		var enemy: Dictionary = enemies[_selected_target] as Dictionary
		var enemy_name: String = str(enemy.get("name", "Düşman"))
		var hp: int = maxi(0, _read_int(enemy, "hp", 0))
		var max_hp: int = maxi(1, _read_int(enemy, "max_hp", 1))
		target_indicator_label.text = "Hedef: %s (%d/%d HP)" % [enemy_name, hp, max_hp]
	else:
		target_indicator_label.text = "Hedef: —"


func _disable_all_actions() -> void:
	if basic_attack_button != null:
		basic_attack_button.disabled = true
	if block_button != null:
		block_button.disabled = true
	for btn: Button in _skill_buttons:
		btn.disabled = true
	if hp_potion_button != null:
		hp_potion_button.disabled = true
	if mana_potion_button != null:
		mana_potion_button.disabled = true


func _ensure_valid_selected_target(enemies: Array) -> void:
	if _selected_target >= 0 and _selected_target < enemies.size():
		var current_var: Variant = enemies[_selected_target]
		if current_var is Dictionary and _read_int(current_var as Dictionary, "hp", 0) > 0:
			return
	for i: int in range(enemies.size()):
		var enemy_var: Variant = enemies[i]
		if enemy_var is Dictionary and _read_int(enemy_var as Dictionary, "hp", 0) > 0:
			_selected_target = i
			return
	_selected_target = 0


func _has_alive_enemy(enemies: Array) -> bool:
	for enemy_var: Variant in enemies:
		if enemy_var is Dictionary and _read_int(enemy_var as Dictionary, "hp", 0) > 0:
			return true
	return false


func _get_snapshot_enemies(snapshot: Dictionary) -> Array:
	var raw: Variant = snapshot.get("enemies", [])
	if raw is Array:
		return raw as Array
	return []


func _get_turn_state_label(turn_state: int) -> String:
	match turn_state:
		BattleManager.BattleState.PLAYER_TURN:
			return "Senin Sıran"
		BattleManager.BattleState.ENEMY_TURN:
			return "Düşman Sırası"
		BattleManager.BattleState.VICTORY:
			return "Zafer"
		BattleManager.BattleState.DEFEAT:
			return "Yenilgi"
		_:
			return "Hazırlanıyor"


static func _read_int(data: Dictionary, key: String, default_value: int) -> int:
	if not data.has(key):
		return default_value
	var val: Variant = data[key]
	if val is int or val is float:
		return int(val)
	return default_value

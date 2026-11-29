class_name BattleArena
extends CanvasLayer
## 2D visual battle stage displaying the modular PlayerRig, up to 3 clickable
## enemy slots, target highlight indicators, lunge/flash Tweens, and floating numbers.

const MAX_ENEMY_SLOTS: int = 3
const PLAYER_REST_POS: Vector2 = Vector2.ZERO
const PLAYER_REST_SCALE: Vector2 = Vector2(2.2, 2.2)
const ENEMY_BODY_REST_POS: Vector2 = Vector2(70.0, 82.0)
const FLOAT_DISTANCE: float = 48.0
const FLOAT_DURATION: float = 0.85

@onready var _arena_stage: Control = get_node_or_null(^"ArenaStage") as Control
@onready var _player_rig: PlayerRig = get_node_or_null(^"ArenaStage/PlayerAnchor/PlayerRig") as PlayerRig
@onready var _player_float_spawn: Control = get_node_or_null(^"ArenaStage/PlayerAnchor/PlayerFloatSpawn") as Control
@onready var _enemy_container: HBoxContainer = get_node_or_null(^"ArenaStage/EnemyContainer") as HBoxContainer

var _slot_nodes: Array[Control] = []
var _target_indicators: Array[CanvasItem] = []
var _enemy_bodies: Array[Node2D] = []
var _enemy_body_shapes: Array[Polygon2D] = []
var _enemy_buttons: Array[Button] = []
var _enemy_name_labels: Array[Label] = []
var _enemy_hp_bars: Array[ProgressBar] = []
var _enemy_hp_labels: Array[Label] = []
var _enemy_float_spawns: Array[Control] = []

var _player_state: CharacterState = null
var _enemies_data: Array[Dictionary] = []
var _enemy_dead_animated: Array[bool] = [false, false, false]
var _selected_target: int = 0

var _player_lunge_tween: Tween = null
var _player_flash_tween: Tween = null
var _enemy_lunge_tweens: Array[Tween] = [null, null, null]
var _enemy_flash_tweens: Array[Tween] = [null, null, null]
var _enemy_death_tweens: Array[Tween] = [null, null, null]
var _float_tweens: Array[Tween] = []
var _floating_labels: Array[Label] = []
var _float_stagger_index: int = 0


func _ready() -> void:
	layer = maxi(layer, 5)
	visible = false
	_cache_enemy_slots()

	if _player_state != null and _player_rig != null:
		_player_rig.set_character_state(_player_state)

	if EventBus != null:
		if not EventBus.battle_started.is_connected(_on_battle_started):
			EventBus.battle_started.connect(_on_battle_started)
		if not EventBus.battle_turn_changed.is_connected(_on_battle_turn_changed):
			EventBus.battle_turn_changed.connect(_on_battle_turn_changed)
		if not EventBus.battle_ended.is_connected(_on_battle_ended):
			EventBus.battle_ended.connect(_on_battle_ended)
		if not EventBus.battle_target_selected.is_connected(_on_battle_target_selected):
			EventBus.battle_target_selected.connect(_on_battle_target_selected)
		if not EventBus.battle_action_visual.is_connected(_on_battle_action_visual):
			EventBus.battle_action_visual.connect(_on_battle_action_visual)


## Assigns a CharacterState to the arena's PlayerRig.
func set_player_state(state: CharacterState) -> void:
	_player_state = state
	if _player_rig != null:
		_player_rig.set_character_state(state)


func _cache_enemy_slots() -> void:
	_slot_nodes.clear()
	_target_indicators.clear()
	_enemy_bodies.clear()
	_enemy_body_shapes.clear()
	_enemy_buttons.clear()
	_enemy_name_labels.clear()
	_enemy_hp_bars.clear()
	_enemy_hp_labels.clear()
	_enemy_float_spawns.clear()

	if _enemy_container == null:
		return

	for i: int in range(MAX_ENEMY_SLOTS):
		var slot: Control = _enemy_container.get_node_or_null(NodePath("EnemySlot%d" % i)) as Control
		_slot_nodes.append(slot)
		if slot == null:
			_target_indicators.append(null)
			_enemy_bodies.append(null)
			_enemy_body_shapes.append(null)
			_enemy_buttons.append(null)
			_enemy_name_labels.append(null)
			_enemy_hp_bars.append(null)
			_enemy_hp_labels.append(null)
			_enemy_float_spawns.append(null)
			continue

		_target_indicators.append(slot.get_node_or_null(^"TargetIndicator") as CanvasItem)
		var body: Node2D = slot.get_node_or_null(^"EnemyBody") as Node2D
		_enemy_bodies.append(body)
		var shape: Polygon2D = body.get_node_or_null(^"BodyShape") as Polygon2D if body != null else null
		_enemy_body_shapes.append(shape)

		var btn: Button = slot.get_node_or_null(^"EnemyClickButton") as Button
		_enemy_buttons.append(btn)
		if btn != null and not btn.pressed.is_connected(_on_enemy_slot_pressed):
			btn.pressed.connect(_on_enemy_slot_pressed.bind(i))

		_enemy_name_labels.append(slot.get_node_or_null(^"EnemyNameLabel") as Label)
		_enemy_hp_bars.append(slot.get_node_or_null(^"EnemyHpBar") as ProgressBar)
		_enemy_hp_labels.append(slot.get_node_or_null(^"EnemyHpLabel") as Label)
		_enemy_float_spawns.append(slot.get_node_or_null(^"EnemyFloatSpawn") as Control)


func _on_battle_started(snapshot: Dictionary) -> void:
	_kill_active_tweens()
	_reset_player_visuals()
	layer = maxi(layer, 5)
	visible = true

	var state_variant: Variant = snapshot.get("player_state", null)
	if state_variant is CharacterState:
		set_player_state(state_variant as CharacterState)

	_enemies_data = _extract_enemies(snapshot)
	_enemy_dead_animated = [false, false, false]
	_render_enemies_initial()

	_selected_target = _find_first_alive_enemy()
	if _selected_target < 0:
		_selected_target = 0
	_update_target_indicators()


func _on_battle_turn_changed(_turn_state: int, _round_number: int, snapshot: Dictionary) -> void:
	_enemies_data = _extract_enemies(snapshot)
	_update_enemies_state()

	if not _is_enemy_alive(_selected_target):
		var next_alive: int = _find_first_alive_enemy()
		_selected_target = next_alive
		_update_target_indicators()
		if next_alive != -1 and EventBus != null:
			EventBus.battle_target_selected.emit(next_alive)


func _on_battle_ended(_is_victory: bool) -> void:
	visible = false
	_kill_active_tweens()
	_reset_player_visuals()


func _on_enemy_slot_pressed(slot_index: int) -> void:
	if not _is_enemy_alive(slot_index):
		return
	_selected_target = slot_index
	_update_target_indicators()
	if EventBus != null:
		EventBus.battle_target_selected.emit(slot_index)


func _on_battle_target_selected(target_index: int) -> void:
	if target_index == _selected_target:
		return
	if _is_enemy_alive(target_index):
		_selected_target = target_index
		_update_target_indicators()


func _on_battle_action_visual(action_data: Dictionary) -> void:
	if not visible:
		return
	var action_type: String = str(action_data.get("type", ""))
	match action_type:
		"attack":
			_handle_player_attack_visual(action_data)
		"enemy_attack":
			_handle_enemy_attack_visual(action_data)
		"block":
			var gained: int = int(action_data.get("mana_gained", 0))
			_flash_player(Color(0.38, 1.35, 2.0, 1.0))
			_spawn_floating_text(_player_float_spawn, "+%d MP (Blok)" % gained, Color(0.45, 0.92, 1.0, 1.0))
		"heal":
			var is_mana: bool = bool(action_data.get("is_mana", false))
			var amount: int = int(action_data.get("amount", 0))
			if is_mana:
				_flash_player(Color(0.35, 1.15, 1.5, 1.0))
				_spawn_floating_text(_player_float_spawn, "+%d MP" % amount, Color(0.35, 0.85, 1.0, 1.0))
			else:
				_flash_player(Color(0.4, 1.35, 0.55, 1.0))
				_spawn_floating_text(_player_float_spawn, "+%d HP" % amount, Color(0.35, 1.0, 0.45, 1.0))
		"regen":
			var regen_amount: int = int(action_data.get("amount", 0))
			_flash_player(Color(0.35, 1.15, 1.5, 1.0))
			_spawn_floating_text(_player_float_spawn, "+%d MP" % regen_amount, Color(0.35, 0.85, 1.0, 1.0))


func _handle_player_attack_visual(action_data: Dictionary) -> void:
	_play_player_lunge()

	var target_indices: Array[int] = []
	var raw_targets: Variant = action_data.get("target_indices", null)
	if raw_targets is Array:
		for item: Variant in raw_targets as Array:
			target_indices.append(int(item))
	elif action_data.has("target_index"):
		target_indices.append(int(action_data.get("target_index", _selected_target)))
	elif _selected_target >= 0:
		target_indices.append(_selected_target)

	var damages: Array[int] = []
	var raw_damages: Variant = action_data.get("damages", null)
	if raw_damages is Array:
		for dmg_val: Variant in raw_damages as Array:
			damages.append(int(dmg_val))
	elif action_data.has("damage"):
		damages.append(int(action_data.get("damage", 0)))

	var dmg_type: String = str(action_data.get("damage_type", "PHYSICAL")).to_upper()
	var number_color: Color = Color(0.68, 0.58, 1.0, 1.0) if dmg_type == "MAGIC" else Color(1.0, 0.36, 0.28, 1.0)
	var flash_color: Color = Color(0.85, 0.7, 1.8, 1.0) if dmg_type == "MAGIC" else Color(1.85, 0.4, 0.4, 1.0)

	for i: int in range(target_indices.size()):
		var t_idx: int = target_indices[i]
		if t_idx < 0 or t_idx >= MAX_ENEMY_SLOTS:
			continue
		var dmg: int = damages[i] if i < damages.size() else 0
		_flash_enemy(t_idx, flash_color)
		_spawn_floating_text(_enemy_float_spawns[t_idx], "-%d" % dmg, number_color)


func _handle_enemy_attack_visual(action_data: Dictionary) -> void:
	var attacker_idx: int = int(action_data.get("attacker_index", 0))
	var dmg: int = int(action_data.get("damage", 0))
	var blocked: bool = bool(action_data.get("blocked", false))

	_play_enemy_lunge(attacker_idx)
	var flash_color: Color = Color(0.38, 1.35, 2.0, 1.0) if blocked else Color(1.85, 0.35, 0.35, 1.0)
	_flash_player(flash_color)

	var text: String = ""
	if blocked:
		text = "BLOKLANDI! (0 Hasar)" if dmg <= 0 else "BLOKLANDI! (-%d Hasar)" % dmg
	else:
		text = "-%d" % dmg
	var text_color: Color = Color(0.45, 0.92, 1.0, 1.0) if blocked else Color(1.0, 0.3, 0.28, 1.0)
	_spawn_floating_text(_player_float_spawn, text, text_color)


func _render_enemies_initial() -> void:
	for i: int in range(MAX_ENEMY_SLOTS):
		var slot: Control = _slot_nodes[i]
		if slot == null:
			continue
		if i >= _enemies_data.size():
			slot.visible = false
			continue

		var enemy: Dictionary = _enemies_data[i]
		slot.visible = true
		slot.modulate = Color.WHITE
		slot.scale = Vector2.ONE

		var body: Node2D = _enemy_bodies[i]
		if body != null:
			body.visible = true
			body.position = ENEMY_BODY_REST_POS
			body.scale = Vector2.ONE
			body.modulate = Color.WHITE

		var shape: Polygon2D = _enemy_body_shapes[i]
		if shape != null:
			shape.color = _resolve_enemy_color(enemy, i)

		var btn: Button = _enemy_buttons[i]
		if btn != null:
			btn.disabled = false
			btn.mouse_filter = Control.MOUSE_FILTER_STOP

		_apply_enemy_hud(i, enemy)
		var hp: int = int(enemy.get("hp", 0))
		if hp <= 0:
			_enemy_dead_animated[i] = true
			_apply_enemy_dead_immediate(i)


func _update_enemies_state() -> void:
	for i: int in range(MAX_ENEMY_SLOTS):
		var slot: Control = _slot_nodes[i]
		if slot == null:
			continue
		if i >= _enemies_data.size():
			slot.visible = false
			continue

		var enemy: Dictionary = _enemies_data[i]
		_apply_enemy_hud(i, enemy)
		var hp: int = int(enemy.get("hp", 0))
		if hp <= 0 and not _enemy_dead_animated[i]:
			_play_enemy_death(i)


func _apply_enemy_hud(slot_index: int, enemy: Dictionary) -> void:
	var name_label: Label = _enemy_name_labels[slot_index]
	var hp_bar: ProgressBar = _enemy_hp_bars[slot_index]
	var hp_label: Label = _enemy_hp_labels[slot_index]

	var enemy_name: String = str(enemy.get("name", "Düşman"))
	var raw_level: Variant = enemy.get("level", 0)
	var level: int = int(raw_level) if (raw_level is int or raw_level is float) else 0
	var display_title: String = "Lv.%d %s" % [level, enemy_name] if level > 0 else enemy_name
	var hp: int = maxi(0, int(enemy.get("hp", 0)))
	var max_hp: int = maxi(1, int(enemy.get("max_hp", 1)))

	if name_label != null:
		name_label.text = display_title
	if hp_bar != null:
		hp_bar.max_value = float(max_hp)
		hp_bar.value = float(hp)
	if hp_label != null:
		hp_label.text = "%d / %d" % [hp, max_hp]


func _update_target_indicators() -> void:
	for i: int in range(MAX_ENEMY_SLOTS):
		var indicator: CanvasItem = _target_indicators[i]
		if indicator == null:
			continue
		indicator.visible = (i == _selected_target) and _is_enemy_alive(i)


func _play_player_lunge() -> void:
	if _player_rig == null:
		return
	if _player_lunge_tween != null and _player_lunge_tween.is_valid():
		_player_lunge_tween.kill()
	_player_rig.position = PLAYER_REST_POS

	var tween: Tween = create_tween()
	_player_lunge_tween = tween
	tween.tween_property(_player_rig, "position", PLAYER_REST_POS + Vector2(68.0, 0.0), 0.10)\
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(_player_rig, "position", PLAYER_REST_POS, 0.14)\
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)


func _flash_player(flash_color: Color) -> void:
	if _player_rig == null:
		return
	if _player_flash_tween != null and _player_flash_tween.is_valid():
		_player_flash_tween.kill()
	_player_rig.modulate = flash_color

	var tween: Tween = create_tween()
	_player_flash_tween = tween
	tween.tween_property(_player_rig, "modulate", Color.WHITE, 0.22)\
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


func _play_enemy_lunge(slot_index: int) -> void:
	if slot_index < 0 or slot_index >= MAX_ENEMY_SLOTS:
		return
	var body: Node2D = _enemy_bodies[slot_index]
	if body == null:
		return
	var existing: Tween = _enemy_lunge_tweens[slot_index]
	if existing != null and existing.is_valid():
		existing.kill()
	body.position = ENEMY_BODY_REST_POS

	var tween: Tween = create_tween()
	_enemy_lunge_tweens[slot_index] = tween
	tween.tween_property(body, "position", ENEMY_BODY_REST_POS + Vector2(-56.0, 0.0), 0.10)\
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(body, "position", ENEMY_BODY_REST_POS, 0.14)\
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)


func _flash_enemy(slot_index: int, flash_color: Color) -> void:
	if slot_index < 0 or slot_index >= MAX_ENEMY_SLOTS:
		return
	var body: Node2D = _enemy_bodies[slot_index]
	if body == null:
		return
	var existing: Tween = _enemy_flash_tweens[slot_index]
	if existing != null and existing.is_valid():
		existing.kill()
	body.modulate = flash_color

	var tween: Tween = create_tween()
	_enemy_flash_tweens[slot_index] = tween
	tween.tween_property(body, "modulate", Color.WHITE, 0.22)\
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


func _play_enemy_death(slot_index: int) -> void:
	if slot_index < 0 or slot_index >= MAX_ENEMY_SLOTS:
		return
	_enemy_dead_animated[slot_index] = true

	var btn: Button = _enemy_buttons[slot_index]
	if btn != null:
		btn.disabled = true
		btn.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var indicator: CanvasItem = _target_indicators[slot_index]
	if indicator != null:
		indicator.visible = false

	var body: Node2D = _enemy_bodies[slot_index]
	if body == null:
		return
	var existing: Tween = _enemy_death_tweens[slot_index]
	if existing != null and existing.is_valid():
		existing.kill()

	var tween: Tween = create_tween()
	_enemy_death_tweens[slot_index] = tween
	tween.set_parallel(true)
	tween.tween_property(body, "scale", Vector2(0.35, 0.35), 0.28)\
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	tween.tween_property(body, "modulate:a", 0.0, 0.28)\
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


func _apply_enemy_dead_immediate(slot_index: int) -> void:
	var btn: Button = _enemy_buttons[slot_index]
	if btn != null:
		btn.disabled = true
		btn.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var indicator: CanvasItem = _target_indicators[slot_index]
	if indicator != null:
		indicator.visible = false
	var body: Node2D = _enemy_bodies[slot_index]
	if body != null:
		body.scale = Vector2(0.35, 0.35)
		body.modulate = Color(1.0, 1.0, 1.0, 0.0)


func _spawn_floating_text(anchor: Control, text: String, color: Color) -> void:
	if _arena_stage == null or anchor == null:
		return

	var label: Label = Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.custom_minimum_size = Vector2(140.0, 28.0)
	label.size = Vector2(140.0, 28.0)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", 22)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", Color(0.05, 0.05, 0.08, 0.95))
	label.add_theme_constant_override("outline_size", 4)
	_arena_stage.add_child(label)
	_floating_labels.append(label)

	var local_anchor: Vector2 = _arena_stage.get_global_transform().affine_inverse() * anchor.global_position
	var stagger_y: float = float(_float_stagger_index) * 22.0
	_float_stagger_index += 1
	call_deferred(&"_reset_float_stagger")

	var start_pos: Vector2 = local_anchor - Vector2(70.0, 16.0 + stagger_y)
	label.position = start_pos

	var tween: Tween = create_tween()
	_float_tweens.append(tween)
	tween.set_parallel(true)
	tween.tween_property(label, "position", start_pos + Vector2(0.0, -FLOAT_DISTANCE), FLOAT_DURATION)\
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.tween_property(label, "modulate:a", 0.0, FLOAT_DURATION)\
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.chain().tween_callback(_cleanup_floating_label.bind(label, tween))


func _cleanup_floating_label(label: Label, tween: Tween) -> void:
	_float_tweens.erase(tween)
	_floating_labels.erase(label)
	if is_instance_valid(label):
		label.queue_free()


func _reset_float_stagger() -> void:
	_float_stagger_index = 0


func _kill_active_tweens() -> void:
	if _player_lunge_tween != null and _player_lunge_tween.is_valid():
		_player_lunge_tween.kill()
	_player_lunge_tween = null

	if _player_flash_tween != null and _player_flash_tween.is_valid():
		_player_flash_tween.kill()
	_player_flash_tween = null

	for i: int in range(MAX_ENEMY_SLOTS):
		if _enemy_lunge_tweens[i] != null and _enemy_lunge_tweens[i].is_valid():
			_enemy_lunge_tweens[i].kill()
		_enemy_lunge_tweens[i] = null
		if _enemy_flash_tweens[i] != null and _enemy_flash_tweens[i].is_valid():
			_enemy_flash_tweens[i].kill()
		_enemy_flash_tweens[i] = null
		if _enemy_death_tweens[i] != null and _enemy_death_tweens[i].is_valid():
			_enemy_death_tweens[i].kill()
		_enemy_death_tweens[i] = null

	for tween: Tween in _float_tweens:
		if tween != null and tween.is_valid():
			tween.kill()
	_float_tweens.clear()

	for label: Label in _floating_labels:
		if is_instance_valid(label):
			label.queue_free()
	_floating_labels.clear()
	_float_stagger_index = 0


func _reset_player_visuals() -> void:
	if _player_rig == null:
		return
	_player_rig.position = PLAYER_REST_POS
	_player_rig.scale = PLAYER_REST_SCALE
	_player_rig.modulate = Color.WHITE


func _extract_enemies(snapshot: Dictionary) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var raw: Variant = snapshot.get("enemies", [])
	if raw is Array:
		for item: Variant in raw as Array:
			if item is Dictionary:
				result.append((item as Dictionary).duplicate(true))
	return result


func _is_enemy_alive(slot_index: int) -> bool:
	if slot_index < 0 or slot_index >= _enemies_data.size():
		return false
	return int(_enemies_data[slot_index].get("hp", 0)) > 0


func _find_first_alive_enemy() -> int:
	for i: int in range(mini(_enemies_data.size(), MAX_ENEMY_SLOTS)):
		if _is_enemy_alive(i):
			return i
	return -1


func _resolve_enemy_color(enemy: Dictionary, slot_index: int) -> Color:
	var raw_color: Variant = enemy.get("visual_color", null)
	if raw_color is Color:
		return raw_color as Color
	var dmg_type: String = str(enemy.get("damage_type", "PHYSICAL")).to_upper()
	if dmg_type == "MAGIC":
		return Color(0.55, 0.34, 0.78, 1.0)
	match slot_index:
		0:
			return Color(0.68, 0.28, 0.24, 1.0)
		1:
			return Color(0.45, 0.56, 0.26, 1.0)
		_:
			return Color(0.72, 0.48, 0.22, 1.0)

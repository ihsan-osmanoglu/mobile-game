class_name PlayerController
extends CharacterBody2D
## DragonFable-style 2D click/tap-to-move character controller.

## Movement speed in pixels per second.
@export var move_speed: float = 220.0
## Distance threshold in pixels at which the player stops at the target.
@export var arrival_threshold: float = 6.0

@onready var _player_rig: PlayerRig = get_node_or_null(^"PlayerRig") as PlayerRig

var character_state: CharacterState = CharacterState.new()
var _target_position: Vector2 = Vector2.ZERO
var _is_moving: bool = false
var _in_battle: bool = false


func _ready() -> void:
	if not is_in_group(&"player"):
		add_to_group(&"player")
	StarterGear.populate_test_items(character_state)
	if _player_rig != null:
		_player_rig.set_character_state(character_state)
	if EventBus != null:
		if not EventBus.battle_started.is_connected(_on_battle_started):
			EventBus.battle_started.connect(_on_battle_started)
		if not EventBus.battle_ended.is_connected(_on_battle_ended):
			EventBus.battle_ended.connect(_on_battle_ended)


func _unhandled_input(event: InputEvent) -> void:
	if _in_battle:
		return
	var viewport: Viewport = get_viewport()
	if viewport == null or viewport.is_input_handled():
		return

	var screen_pos: Vector2 = Vector2.ZERO
	var has_move_input: bool = false

	if event is InputEventScreenTouch:
		var touch_event: InputEventScreenTouch = event as InputEventScreenTouch
		if touch_event.pressed and touch_event.index == 0:
			screen_pos = touch_event.position
			has_move_input = true
	elif event is InputEventMouseButton:
		var mouse_event: InputEventMouseButton = event as InputEventMouseButton
		if mouse_event.button_index == MOUSE_BUTTON_LEFT and mouse_event.pressed:
			screen_pos = mouse_event.position
			has_move_input = true

	if not has_move_input:
		return

	var world_pos: Vector2 = get_canvas_transform().affine_inverse() * screen_pos
	var battle_trigger: BattleTrigger = _find_battle_trigger_at(world_pos)
	if battle_trigger != null:
		_stop_movement()
		viewport.set_input_as_handled()
		battle_trigger.trigger_battle()
		return

	_target_position = world_pos
	_is_moving = true
	viewport.set_input_as_handled()

	if EventBus != null:
		EventBus.player_moved_to.emit(_target_position)


func _physics_process(delta: float) -> void:
	if not _is_moving:
		return

	var to_target: Vector2 = _target_position - global_position
	var distance: float = to_target.length()
	if distance <= arrival_threshold:
		_stop_movement()
		return

	var max_step: float = move_speed * delta
	if max_step <= 0.0:
		_stop_movement()
		return

	var direction: Vector2 = to_target / distance
	if distance <= max_step:
		velocity = direction * (distance / delta)
	else:
		velocity = direction * move_speed

	move_and_slide()

	if global_position.distance_to(_target_position) <= arrival_threshold:
		_stop_movement()
	elif get_slide_collision_count() > 0 and get_real_velocity().length_squared() < 1.0:
		_stop_movement()


## Teleports the player to a zone spawn point and clears residual movement state.
func set_spawn_position(spawn_pos: Vector2) -> void:
	_is_moving = false
	velocity = Vector2.ZERO
	_target_position = spawn_pos
	global_position = spawn_pos
	force_update_transform()


func _stop_movement() -> void:
	_is_moving = false
	velocity = Vector2.ZERO


func _find_battle_trigger_at(world_pos: Vector2) -> BattleTrigger:
	var world_2d: World2D = get_world_2d()
	if world_2d == null:
		return null
	var query: PhysicsPointQueryParameters2D = PhysicsPointQueryParameters2D.new()
	query.position = world_pos
	query.collide_with_areas = true
	query.collide_with_bodies = false
	var hits: Array[Dictionary] = world_2d.direct_space_state.intersect_point(query, 8)
	for hit: Dictionary in hits:
		var collider: Object = hit.get("collider", null) as Object
		if collider is BattleTrigger:
			return collider as BattleTrigger
	return null


func _on_battle_started(_snapshot: Dictionary) -> void:
	_in_battle = true
	_stop_movement()


func _on_battle_ended(_is_victory: bool) -> void:
	_in_battle = false

class_name WorldManager
extends Node
## Manages loading and transitioning between city and hunting zone scenes.

const CITY_SQUARE_SCENE: String = "res://world/city/city_square.tscn"
const BLACKSMITH_MARKET_SCENE: String = "res://world/city/blacksmith_market.tscn"
const TRAINING_GROUNDS_SCENE: String = "res://world/city/training_grounds.tscn"
const WEST_GATE_SCENE: String = "res://world/city/west_gate.tscn"
const EAST_GATE_SCENE: String = "res://world/city/east_gate.tscn"

const DEFAULT_SPAWN_NAME: String = "DefaultSpawn"
const SPAWN_POINTS_NODE_NAME: NodePath = ^"SpawnPoints"

## Initial zone scene loaded on startup.
@export_file("*.tscn") var initial_scene_path: String = CITY_SQUARE_SCENE

## Spawn Marker2D name used when loading the initial zone.
@export var initial_spawn_point: String = DEFAULT_SPAWN_NAME

## Container node holding the active zone instance.
@export var zone_container: Node2D

## Persistent player instance repositioned on zone transitions.
@export var player: PlayerController

var current_zone_path: String = ""
var _current_zone: Node = null
var _is_transitioning: bool = false


func _ready() -> void:
	if not is_in_group(&"world_manager"):
		add_to_group(&"world_manager")
	if zone_container == null:
		push_error("WorldManager requires 'zone_container' to be assigned.")
		return
	if player == null:
		push_error("WorldManager requires 'player' to be assigned.")
		return

	if not EventBus.zone_change_requested.is_connected(_on_zone_change_requested):
		EventBus.zone_change_requested.connect(_on_zone_change_requested)
	if not EventBus.battle_started.is_connected(_on_battle_started):
		EventBus.battle_started.connect(_on_battle_started)
	if not EventBus.battle_ended.is_connected(_on_battle_ended):
		EventBus.battle_ended.connect(_on_battle_ended)

	if SaveManager != null and SaveManager.has_save():
		_load_saved_or_initial.call_deferred()
	elif not initial_scene_path.is_empty():
		load_zone.call_deferred(initial_scene_path, initial_spawn_point)


## Replaces the active zone with `target_scene_path` and places the player at `spawn_point_name`.
func load_zone(target_scene_path: String, spawn_point_name: String = DEFAULT_SPAWN_NAME) -> void:
	_load_zone_internal(target_scene_path, spawn_point_name, false, Vector2.ZERO)


## Replaces the active zone with `target_scene_path` and places the player directly at `world_pos`.
func load_zone_at_position(target_scene_path: String, world_pos: Vector2) -> void:
	_load_zone_internal(target_scene_path, DEFAULT_SPAWN_NAME, true, world_pos)


func _load_saved_or_initial() -> void:
	if SaveManager != null and SaveManager.load_game():
		return
	if not initial_scene_path.is_empty():
		load_zone(initial_scene_path, initial_spawn_point)


func _load_zone_internal(
	target_scene_path: String,
	spawn_point_name: String,
	use_world_pos: bool,
	world_pos: Vector2
) -> void:
	if _is_transitioning:
		return
	if zone_container == null or player == null:
		push_error("WorldManager cannot load zone: missing 'zone_container' or 'player'.")
		return
	if target_scene_path.is_empty():
		push_warning("WorldManager.load_zone called with empty target_scene_path.")
		return
	if not ResourceLoader.exists(target_scene_path):
		push_error("Zone scene does not exist: %s" % target_scene_path)
		return

	_is_transitioning = true

	var packed_scene: PackedScene = ResourceLoader.load(target_scene_path) as PackedScene
	if packed_scene == null:
		push_error("Failed to load PackedScene at: %s" % target_scene_path)
		_is_transitioning = false
		return

	var new_zone: Node = packed_scene.instantiate()
	if new_zone == null:
		push_error("Failed to instantiate zone scene: %s" % target_scene_path)
		_is_transitioning = false
		return

	if is_instance_valid(_current_zone):
		zone_container.remove_child(_current_zone)
		_current_zone.queue_free()
		_current_zone = null

	var spawn_pos: Vector2 = world_pos
	if not use_world_pos:
		var resolved_spawn: String = spawn_point_name if not spawn_point_name.is_empty() else DEFAULT_SPAWN_NAME
		spawn_pos = _get_spawn_world_position(new_zone, resolved_spawn, target_scene_path)
	# Reposition player before adding new_zone so Area2D portals never overlap at the previous zone's coordinates.
	player.set_spawn_position(spawn_pos)

	zone_container.add_child(new_zone)
	_current_zone = new_zone
	current_zone_path = target_scene_path
	_is_transitioning = false
	if EventBus != null:
		EventBus.zone_loaded.emit(target_scene_path)


func _on_zone_change_requested(target_scene_path: String, spawn_point_name: String) -> void:
	if _is_transitioning:
		return
	load_zone.call_deferred(target_scene_path, spawn_point_name)


func _on_battle_started(_snapshot: Dictionary) -> void:
	if zone_container != null:
		zone_container.visible = false
	if _current_zone is CanvasItem:
		(_current_zone as CanvasItem).visible = false
	if player != null:
		player.visible = false


func _on_battle_ended(_is_victory: bool) -> void:
	if zone_container != null:
		zone_container.visible = true
	if _current_zone is CanvasItem:
		(_current_zone as CanvasItem).visible = true
	if player != null:
		player.visible = true


func _get_spawn_world_position(zone_root: Node, spawn_point_name: String, scene_path: String) -> Vector2:
	var spawn_marker: Marker2D = _find_spawn_marker(zone_root, spawn_point_name)
	if spawn_marker == null:
		push_warning("Spawn point '%s' not found in '%s'; defaulting to zone origin." % [spawn_point_name, scene_path])
		return zone_container.global_position

	var local_pos: Vector2 = Vector2.ZERO
	var cursor: Node = spawn_marker
	while cursor != null:
		var node_2d: Node2D = cursor as Node2D
		if node_2d != null:
			local_pos = node_2d.transform * local_pos
		if cursor == zone_root:
			break
		cursor = cursor.get_parent()

	return zone_container.global_transform * local_pos


func _find_spawn_marker(zone_root: Node, spawn_point_name: String) -> Marker2D:
	var candidates: Array[Node] = []
	var spawn_points_node: Node = zone_root.get_node_or_null(SPAWN_POINTS_NODE_NAME)
	if spawn_points_node != null:
		candidates.append(spawn_points_node)
	candidates.append(zone_root)

	for container: Node in candidates:
		var exact: Marker2D = container.get_node_or_null(NodePath(spawn_point_name)) as Marker2D
		if exact != null:
			return exact
		if spawn_point_name != DEFAULT_SPAWN_NAME:
			var fallback: Marker2D = container.get_node_or_null(NodePath(DEFAULT_SPAWN_NAME)) as Marker2D
			if fallback != null:
				return fallback

	for container: Node in candidates:
		for child: Node in container.get_children():
			var marker: Marker2D = child as Marker2D
			if marker != null:
				return marker

	return null

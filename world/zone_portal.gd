class_name ZonePortal
extends Area2D
## Trigger area that requests a zone transition when the player enters.

## Target zone scene path (.tscn) to load when triggered.
@export_file("*.tscn") var target_scene_path: String = ""

## Name of the Marker2D spawn point in the target zone.
@export var target_spawn_point: String = "DefaultSpawn"

## Optional display label for this portal (e.g., "Demirci ve Pazar Sokağı").
@export var portal_label: String = ""

var _triggered: bool = false


func _ready() -> void:
	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)
	# Delay monitoring by one physics frame so newly added zones never trigger on stale player transforms.
	monitoring = false
	get_tree().physics_frame.connect(_enable_monitoring, CONNECT_ONE_SHOT)


func _enable_monitoring() -> void:
	if is_inside_tree():
		monitoring = true


func _on_body_entered(body: Node2D) -> void:
	if _triggered:
		return
	if not body.is_in_group(&"player"):
		return
	if target_scene_path.is_empty():
		push_warning("ZonePortal '%s' has an empty target_scene_path." % name)
		return

	_triggered = true
	EventBus.zone_change_requested.emit(target_scene_path, target_spawn_point)


func _on_body_exited(body: Node2D) -> void:
	if body.is_in_group(&"player"):
		_triggered = false

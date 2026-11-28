class_name BattleTrigger
extends Area2D
## World encounter trigger that starts a turn-based battle on touch or click.

@export var trigger_label: String = "Eğitim Kuklası"
@export var player_initiated: bool = true
@export var enemies_data: Array[Dictionary] = []


func _ready() -> void:
	input_pickable = true
	if not is_in_group(&"battle_trigger"):
		add_to_group(&"battle_trigger")
	if not input_event.is_connected(_on_input_event):
		input_event.connect(_on_input_event)


## Emits a battle request for this trigger's configured encounter.
func trigger_battle() -> void:
	if EventBus != null:
		EventBus.battle_requested.emit(enemies_data, player_initiated)


func _on_input_event(_viewport: Node, event: InputEvent, _shape_idx: int) -> void:
	var triggered: bool = false
	if event is InputEventScreenTouch:
		var touch_event: InputEventScreenTouch = event as InputEventScreenTouch
		if touch_event.pressed and touch_event.index == 0:
			triggered = true
	elif event is InputEventMouseButton:
		var mouse_event: InputEventMouseButton = event as InputEventMouseButton
		if mouse_event.button_index == MOUSE_BUTTON_LEFT and mouse_event.pressed:
			triggered = true

	if not triggered:
		return

	var vp: Viewport = get_viewport()
	if vp != null:
		vp.set_input_as_handled()

	trigger_battle()

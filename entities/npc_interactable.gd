class_name NpcInteractable
extends Area2D
## Interactive NPC area that triggers blacksmith or merchant UI when approached.

## Display name of the NPC shown on its world label.
@export var npc_name: String = "NPC"
## UI tab to open when interacting ("blacksmith" or "merchant").
@export var tab_mode: String = "blacksmith"
## Maximum distance in pixels at which the player can interact with this NPC.
@export var interaction_radius: float = 120.0

@onready var _name_label: Label = get_node_or_null(^"Label") as Label


func _ready() -> void:
	if _name_label != null and not npc_name.is_empty():
		_name_label.text = npc_name


## Triggers interaction with this NPC, opening the configured UI tab via EventBus.
func interact(_player_node: Node2D = null) -> void:
	if EventBus != null:
		EventBus.blacksmith_interaction_started.emit(tab_mode)

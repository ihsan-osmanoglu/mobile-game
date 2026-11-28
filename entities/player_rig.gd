class_name PlayerRig
extends Node2D
## Modular 2D paper-doll character rig that updates Sprite2D equipment sockets
## from CharacterState whenever equipment changes.

@onready var _helmet: Sprite2D = get_node_or_null(^"Helmet") as Sprite2D
@onready var _chest: Sprite2D = get_node_or_null(^"Chest") as Sprite2D
@onready var _pants: Sprite2D = get_node_or_null(^"Pants") as Sprite2D
@onready var _boots: Sprite2D = get_node_or_null(^"Boots") as Sprite2D
@onready var _shoulder_l: Sprite2D = get_node_or_null(^"ShoulderL") as Sprite2D
@onready var _shoulder_r: Sprite2D = get_node_or_null(^"ShoulderR") as Sprite2D
@onready var _bracer_l: Sprite2D = get_node_or_null(^"BracerL") as Sprite2D
@onready var _bracer_r: Sprite2D = get_node_or_null(^"BracerR") as Sprite2D
@onready var _hand_r: Sprite2D = get_node_or_null(^"HandR") as Sprite2D
@onready var _hand_l: Sprite2D = get_node_or_null(^"HandL") as Sprite2D

var _sockets: Dictionary = {}
var _default_textures: Dictionary = {}
var _character_state: CharacterState = null


func _ready() -> void:
	_sockets = {
		"Helmet": _helmet,
		"Chest": _chest,
		"Pants": _pants,
		"Boots": _boots,
		"ShoulderL": _shoulder_l,
		"ShoulderR": _shoulder_r,
		"BracerL": _bracer_l,
		"BracerR": _bracer_r,
		"HandR": _hand_r,
		"HandL": _hand_l,
	}
	for slot_key: Variant in _sockets.keys():
		var key_str: String = slot_key as String
		var socket: Sprite2D = _sockets[key_str] as Sprite2D
		if socket != null:
			_default_textures[key_str] = socket.texture

	if EventBus != null and not EventBus.equipment_changed.is_connected(refresh_equipment):
		EventBus.equipment_changed.connect(refresh_equipment)

	if _character_state != null:
		refresh_equipment()


## Assigns the active CharacterState and immediately syncs all equipment visuals.
func set_character_state(state: CharacterState) -> void:
	_character_state = state
	if is_node_ready():
		refresh_equipment()


## Syncs all 8 armor sockets and 2 weapon sockets from the bound CharacterState.
func refresh_equipment() -> void:
	if not is_node_ready():
		return

	for slot_key: String in CharacterState.ARMOR_SLOT_KEYS:
		var socket: Sprite2D = _sockets.get(slot_key, null) as Sprite2D
		if socket == null:
			continue
		var item: ItemInstance = null
		if _character_state != null:
			item = _character_state.armor_slots.get(slot_key, null) as ItemInstance
		if item != null and item.template != null and item.template.equip_texture != null:
			socket.texture = item.template.equip_texture
			socket.modulate = item.template.visual_color
			socket.visible = true
		else:
			socket.texture = _default_textures.get(slot_key, null) as Texture2D
			socket.modulate = Color.WHITE
			socket.visible = true

	var hand_r: Sprite2D = _sockets.get("HandR", null) as Sprite2D
	var hand_l: Sprite2D = _sockets.get("HandL", null) as Sprite2D
	if _character_state == null:
		_apply_weapon_socket(hand_r, null)
		_apply_weapon_socket(hand_l, null)
		return

	var right_item: ItemInstance = _character_state.weapon_slots.get("HandR", null) as ItemInstance
	var left_item: ItemInstance = _character_state.weapon_slots.get("HandL", null) as ItemInstance
	var is_two_handed: bool = right_item != null and (
		right_item == left_item
		or (right_item.template != null and right_item.template.item_type == ItemTemplate.ItemType.WEAPON_2H)
	)

	if is_two_handed:
		_apply_weapon_socket(hand_r, right_item)
		if hand_l != null:
			hand_l.visible = false
			hand_l.texture = null
			hand_l.modulate = Color.WHITE
	else:
		_apply_weapon_socket(hand_r, right_item)
		_apply_weapon_socket(hand_l, left_item)


func _apply_weapon_socket(socket: Sprite2D, item: ItemInstance) -> void:
	if socket == null:
		return
	if item != null and item.template != null and item.template.equip_texture != null:
		socket.texture = item.template.equip_texture
		socket.modulate = item.template.visual_color
		socket.visible = true
	else:
		socket.texture = null
		socket.modulate = Color.WHITE
		socket.visible = false

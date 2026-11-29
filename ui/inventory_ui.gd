class_name InventoryUI
extends Control
## Mobile-friendly inventory and equipment overlay with 48x48+ touch targets,
## 30-slot bag grid, 8 armor / 2 weapon / 5 necklace / 10 ring slots, and input blocking.

const ARMOR_LABELS_TR: Dictionary = {
	"Helmet": "Kask",
	"Chest": "Gövde",
	"Pants": "Pantolon",
	"Boots": "Ayakkabı",
	"ShoulderL": "Sol Omuz",
	"ShoulderR": "Sağ Omuz",
	"BracerL": "Sol Kol",
	"BracerR": "Sağ Kol",
}

const WEAPON_LABELS_TR: Dictionary = {
	"HandR": "Sağ El",
	"HandL": "Sol El",
}

@export var player: PlayerController = null

@onready var bag_toggle_button: Button = %BagToggleButton
@onready var inventory_window: Control = %InventoryWindow
@onready var dimmer: ColorRect = %Dimmer
@onready var close_button: Button = %CloseButton
@onready var stats_label: Label = %StatsLabel
@onready var feedback_label: Label = %FeedbackLabel
@onready var armor_grid: GridContainer = %ArmorGrid
@onready var weapon_grid: GridContainer = %WeaponGrid
@onready var necklace_header: Label = %NecklaceHeader
@onready var necklace_grid: GridContainer = %NecklaceGrid
@onready var ring_header: Label = %RingHeader
@onready var ring_grid: GridContainer = %RingGrid
@onready var bag_header: Label = %BagHeader
@onready var bag_grid: GridContainer = %BagGrid

var _character_state: CharacterState = null
var _armor_buttons: Dictionary = {}
var _weapon_buttons: Dictionary = {}
var _necklace_buttons: Array[Button] = []
var _ring_buttons: Array[Button] = []
var _bag_buttons: Array[Button] = []


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if inventory_window != null:
		inventory_window.visible = false
		inventory_window.mouse_filter = Control.MOUSE_FILTER_STOP
	if dimmer != null:
		dimmer.mouse_filter = Control.MOUSE_FILTER_STOP
	if bag_toggle_button != null:
		bag_toggle_button.mouse_filter = Control.MOUSE_FILTER_STOP
		if not bag_toggle_button.pressed.is_connected(_on_bag_toggle_pressed):
			bag_toggle_button.pressed.connect(_on_bag_toggle_pressed)
	if close_button != null:
		if not close_button.pressed.is_connected(_on_close_pressed):
			close_button.pressed.connect(_on_close_pressed)

	_bind_slot_buttons()

	if EventBus != null:
		if not EventBus.inventory_updated.is_connected(refresh_ui):
			EventBus.inventory_updated.connect(refresh_ui)
		if not EventBus.equipment_changed.is_connected(refresh_ui):
			EventBus.equipment_changed.connect(refresh_ui)
		if not EventBus.game_loaded.is_connected(_on_game_loaded):
			EventBus.game_loaded.connect(_on_game_loaded)
		if not EventBus.battle_started.is_connected(_on_battle_started):
			EventBus.battle_started.connect(_on_battle_started)
		if not EventBus.battle_ended.is_connected(_on_battle_ended):
			EventBus.battle_ended.connect(_on_battle_ended)

	if player != null and player.character_state != null:
		set_character_state(player.character_state)
	else:
		refresh_ui()


func _unhandled_input(event: InputEvent) -> void:
	if inventory_window == null or not inventory_window.visible:
		return
	if event is InputEventScreenTouch or event is InputEventScreenDrag or event is InputEventMouseButton:
		var viewport: Viewport = get_viewport()
		if viewport != null:
			viewport.set_input_as_handled()


## Binds a CharacterState instance to this UI and updates all visible slots and stats.
func set_character_state(state: CharacterState) -> void:
	_character_state = state
	refresh_ui()


## Toggles the inventory window visibility and clears stale feedback on open.
func set_window_open(is_open: bool) -> void:
	if inventory_window == null:
		return
	inventory_window.visible = is_open
	if is_open:
		_set_feedback("")
		refresh_ui()


## Refreshes stats summary, all 25 equipment slots, and all 30 bag slots.
func refresh_ui() -> void:
	_refresh_stats()
	_refresh_armor_slots()
	_refresh_weapon_slots()
	_refresh_necklace_slots()
	_refresh_ring_slots()
	_refresh_bag_slots()


func _bind_slot_buttons() -> void:
	_armor_buttons.clear()
	if armor_grid != null:
		for key: String in CharacterState.ARMOR_SLOT_KEYS:
			var btn: Button = armor_grid.get_node_or_null(NodePath(key)) as Button
			if btn != null:
				btn.custom_minimum_size = Vector2(maxf(btn.custom_minimum_size.x, 84.0), maxf(btn.custom_minimum_size.y, 58.0))
				_armor_buttons[key] = btn
				var bound_call: Callable = _on_armor_slot_pressed.bind(key)
				if not btn.pressed.is_connected(bound_call):
					btn.pressed.connect(bound_call)

	_weapon_buttons.clear()
	if weapon_grid != null:
		for hand: String in CharacterState.WEAPON_SLOT_KEYS:
			var btn: Button = weapon_grid.get_node_or_null(NodePath(hand)) as Button
			if btn != null:
				btn.custom_minimum_size = Vector2(maxf(btn.custom_minimum_size.x, 124.0), maxf(btn.custom_minimum_size.y, 58.0))
				_weapon_buttons[hand] = btn
				var bound_call: Callable = _on_weapon_slot_pressed.bind(hand)
				if not btn.pressed.is_connected(bound_call):
					btn.pressed.connect(bound_call)

	_necklace_buttons.clear()
	if necklace_grid != null:
		for i: int in range(CharacterState.MAX_NECKLACES):
			var btn: Button = necklace_grid.get_node_or_null(NodePath("Necklace%d" % i)) as Button
			if btn != null:
				btn.custom_minimum_size = Vector2(maxf(btn.custom_minimum_size.x, 80.0), maxf(btn.custom_minimum_size.y, 56.0))
				_necklace_buttons.append(btn)
				var bound_call: Callable = _on_necklace_slot_pressed.bind(i)
				if not btn.pressed.is_connected(bound_call):
					btn.pressed.connect(bound_call)

	_ring_buttons.clear()
	if ring_grid != null:
		for i: int in range(CharacterState.MAX_RINGS):
			var btn: Button = ring_grid.get_node_or_null(NodePath("Ring%d" % i)) as Button
			if btn != null:
				btn.custom_minimum_size = Vector2(maxf(btn.custom_minimum_size.x, 80.0), maxf(btn.custom_minimum_size.y, 56.0))
				_ring_buttons.append(btn)
				var bound_call: Callable = _on_ring_slot_pressed.bind(i)
				if not btn.pressed.is_connected(bound_call):
					btn.pressed.connect(bound_call)

	_bag_buttons.clear()
	if bag_grid != null:
		for i: int in range(bag_grid.get_child_count()):
			var btn: Button = bag_grid.get_child(i) as Button
			if btn != null:
				_bag_buttons.append(btn)
				var bound_call: Callable = _on_bag_slot_pressed.bind(i)
				if not btn.pressed.is_connected(bound_call):
					btn.pressed.connect(bound_call)


func _on_bag_toggle_pressed() -> void:
	if inventory_window == null:
		return
	set_window_open(not inventory_window.visible)


func _on_close_pressed() -> void:
	set_window_open(false)


func _on_bag_slot_pressed(slot_idx: int) -> void:
	if _character_state == null or _character_state.inventory == null:
		return
	var item: ItemInstance = _character_state.inventory.get_item(slot_idx)
	if item == null:
		_set_feedback("")
		return
	if item.template == null:
		_set_feedback("Eşya verisi geçersiz.")
		return

	var tmpl: ItemTemplate = item.template
	var item_name: String = tmpl.display_name if not tmpl.display_name.is_empty() else item.template_id

	match tmpl.item_type:
		ItemTemplate.ItemType.POTION:
			_set_feedback("İksirler kuşanılamaz; savaş sırasında kullanılır.")
			return
		ItemTemplate.ItemType.MATERIAL:
			_set_feedback("Materyaller kuşanılamaz.")
			return
		ItemTemplate.ItemType.NECKLACE:
			if _character_state.necklaces.size() >= CharacterState.MAX_NECKLACES:
				_set_feedback("Maksimum kolye sınırına ulaşıldı (%d/%d)!" % [CharacterState.MAX_NECKLACES, CharacterState.MAX_NECKLACES])
				return
		ItemTemplate.ItemType.RING:
			if _character_state.rings.size() >= CharacterState.MAX_RINGS:
				_set_feedback("Maksimum yüzük sınırına ulaşıldı (%d/%d)!" % [CharacterState.MAX_RINGS, CharacterState.MAX_RINGS])
				return

	var preferred_hand: String = "HandR"
	if tmpl.item_type == ItemTemplate.ItemType.WEAPON_1H:
		var right_weapon: ItemInstance = _character_state.weapon_slots.get("HandR", null) as ItemInstance
		var left_weapon: ItemInstance = _character_state.weapon_slots.get("HandL", null) as ItemInstance
		if right_weapon != null and right_weapon != left_weapon and left_weapon == null:
			preferred_hand = "HandL"

	var equipped: bool = _character_state.equip_from_inventory(slot_idx, preferred_hand)
	if not equipped:
		_set_feedback("Eşya kuşanılırken çanta alanı yetersiz kaldı.")
		return

	_set_feedback("%s kuşanıldı." % item_name)
	_emit_inventory_and_equipment_changed()


func _on_armor_slot_pressed(slot_key: String) -> void:
	if _character_state == null:
		return
	var current: ItemInstance = _character_state.armor_slots.get(slot_key, null) as ItemInstance
	if current == null:
		return
	if not _character_state.unequip_armor(slot_key):
		_set_feedback("Çanta dolu! Zırh çıkarılamadı.")
		return
	var slot_name: String = ARMOR_LABELS_TR.get(slot_key, slot_key) as String
	_set_feedback("%s çıkarıldı." % slot_name)
	_emit_inventory_and_equipment_changed()


func _on_weapon_slot_pressed(hand: String) -> void:
	if _character_state == null:
		return
	var current: ItemInstance = _character_state.weapon_slots.get(hand, null) as ItemInstance
	if current == null:
		return
	if not _character_state.unequip_weapon(hand):
		_set_feedback("Çanta dolu! Silah çıkarılamadı.")
		return
	var hand_name: String = WEAPON_LABELS_TR.get(hand, hand) as String
	_set_feedback("%s silahı çıkarıldı." % hand_name)
	_emit_inventory_and_equipment_changed()


func _on_necklace_slot_pressed(index: int) -> void:
	if _character_state == null:
		return
	if index < 0 or index >= _character_state.necklaces.size():
		return
	if not _character_state.unequip_necklace(index):
		_set_feedback("Çanta dolu! Kolye çıkarılamadı.")
		return
	_set_feedback("Kolye çıkarıldı.")
	_emit_inventory_and_equipment_changed()


func _on_ring_slot_pressed(index: int) -> void:
	if _character_state == null:
		return
	if index < 0 or index >= _character_state.rings.size():
		return
	if not _character_state.unequip_ring(index):
		_set_feedback("Çanta dolu! Yüzük çıkarılamadı.")
		return
	_set_feedback("Yüzük çıkarıldı.")
	_emit_inventory_and_equipment_changed()


func _emit_inventory_and_equipment_changed() -> void:
	if EventBus != null:
		EventBus.equipment_changed.emit()
		EventBus.inventory_updated.emit()
	else:
		refresh_ui()


func _refresh_stats() -> void:
	if stats_label == null:
		return
	if _character_state == null:
		stats_label.text = "Lv.1 (XP: 0/100)  |  Altın: 0  |  Puan: 0\nSTR: 0  |  INT: 0  |  VIT: 0  |  DEF: 0"
		return
	stats_label.text = "Lv.%d (XP: %d/%d)  |  Altın: %d  |  Puan: %d\nSTR: %d  |  INT: %d  |  VIT: %d  |  DEF: %d" % [
		_character_state.level,
		_character_state.current_xp,
		_character_state.max_xp,
		_character_state.gold,
		_character_state.unspent_stat_points,
		_character_state.get_total_stat("str"),
		_character_state.get_total_stat("int"),
		_character_state.get_total_stat("vit"),
		_character_state.get_total_stat("def"),
	]


func _refresh_armor_slots() -> void:
	for key: String in CharacterState.ARMOR_SLOT_KEYS:
		var btn: Button = _armor_buttons.get(key, null) as Button
		if btn == null:
			continue
		var item: ItemInstance = _character_state.armor_slots.get(key, null) as ItemInstance if _character_state != null else null
		var fallback_label: String = ARMOR_LABELS_TR.get(key, key) as String
		_apply_item_to_button(btn, item, fallback_label, false)


func _refresh_weapon_slots() -> void:
	var right_item: ItemInstance = _character_state.weapon_slots.get("HandR", null) as ItemInstance if _character_state != null else null
	var left_item: ItemInstance = _character_state.weapon_slots.get("HandL", null) as ItemInstance if _character_state != null else null

	for hand: String in CharacterState.WEAPON_SLOT_KEYS:
		var btn: Button = _weapon_buttons.get(hand, null) as Button
		if btn == null:
			continue
		var item: ItemInstance = right_item if hand == "HandR" else left_item
		var fallback_label: String = WEAPON_LABELS_TR.get(hand, hand) as String
		var is_two_handed_offhand: bool = (
			hand == "HandL"
			and left_item != null
			and left_item == right_item
		)
		_apply_item_to_button(btn, item, fallback_label, false, is_two_handed_offhand)


func _refresh_necklace_slots() -> void:
	var count: int = _character_state.necklaces.size() if _character_state != null else 0
	if necklace_header != null:
		necklace_header.text = "Kolyeler (%d/%d)" % [count, CharacterState.MAX_NECKLACES]
	for i: int in range(_necklace_buttons.size()):
		var item: ItemInstance = _character_state.necklaces[i] if (_character_state != null and i < _character_state.necklaces.size()) else null
		_apply_item_to_button(_necklace_buttons[i], item, "Kolye %d" % (i + 1), false)


func _refresh_ring_slots() -> void:
	var count: int = _character_state.rings.size() if _character_state != null else 0
	if ring_header != null:
		ring_header.text = "Yüzükler (%d/%d)" % [count, CharacterState.MAX_RINGS]
	for i: int in range(_ring_buttons.size()):
		var item: ItemInstance = _character_state.rings[i] if (_character_state != null and i < _character_state.rings.size()) else null
		_apply_item_to_button(_ring_buttons[i], item, "Yüzük %d" % (i + 1), false)


func _refresh_bag_slots() -> void:
	var used_slots: int = 0
	var total_slots: int = _bag_buttons.size()
	if _character_state != null and _character_state.inventory != null:
		total_slots = _character_state.inventory.slots.size()
		for i: int in range(_bag_buttons.size()):
			var item: ItemInstance = _character_state.inventory.get_item(i)
			if item != null:
				used_slots += 1
			_apply_item_to_button(_bag_buttons[i], item, "Boş", true)
	else:
		for btn: Button in _bag_buttons:
			_apply_item_to_button(btn, null, "Boş", true)

	if bag_header != null:
		bag_header.text = "Çanta (%d/%d)" % [used_slots, total_slots]


func _apply_item_to_button(
	btn: Button,
	item: ItemInstance,
	empty_label: String,
	show_stack_count: bool,
	is_two_handed_mirror: bool = false
) -> void:
	var swatch: ColorRect = btn.get_node_or_null(^"SlotMargin/SlotVBox/TopRow/ColorSwatch") as ColorRect
	var icon_rect: TextureRect = btn.get_node_or_null(^"SlotMargin/SlotVBox/TopRow/IconRect") as TextureRect
	var name_label: Label = btn.get_node_or_null(^"SlotMargin/SlotVBox/ShortLabel") as Label
	var count_label: Label = btn.get_node_or_null(^"SlotMargin/SlotVBox/CountLabel") as Label

	if item == null:
		if swatch != null:
			swatch.color = Color(0.18, 0.2, 0.24, 0.65)
			swatch.visible = true
		if icon_rect != null:
			icon_rect.texture = null
			icon_rect.visible = false
		if name_label != null:
			name_label.text = empty_label
			name_label.modulate = Color(0.68, 0.72, 0.78, 1.0)
			name_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			name_label.clip_text = false
			name_label.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
		if count_label != null:
			count_label.text = ""
			count_label.visible = false
		btn.self_modulate = Color.WHITE
		btn.tooltip_text = empty_label
		return

	var tmpl: ItemTemplate = item.template
	var display_name: String = item.template_id
	var visual_color: Color = Color.WHITE
	var icon_tex: Texture2D = null
	if tmpl != null:
		if not tmpl.display_name.is_empty():
			display_name = tmpl.display_name
		visual_color = tmpl.visual_color
		icon_tex = tmpl.icon_texture

	var prefix: String = "+%d " % item.upgrade_level if item.upgrade_level > 0 else ""
	if is_two_handed_mirror:
		prefix = "[2E] " + prefix

	if icon_rect != null and icon_tex != null:
		icon_rect.texture = icon_tex
		icon_rect.modulate = visual_color
		icon_rect.stretch_mode = TextureRect.STRETCH_SCALE
		icon_rect.visible = true
		if swatch != null:
			swatch.visible = false
	else:
		if icon_rect != null:
			icon_rect.texture = null
			icon_rect.visible = false
		if swatch != null:
			swatch.color = visual_color
			swatch.visible = true

	if name_label != null:
		name_label.text = prefix + display_name
		name_label.modulate = Color(0.75, 0.8, 0.88, 1.0) if is_two_handed_mirror else Color.WHITE
		name_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		name_label.clip_text = false
		name_label.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING

	if count_label != null:
		if show_stack_count:
			count_label.text = "%d/%d" % [item.quantity, item.get_max_stack()]
		elif is_two_handed_mirror:
			count_label.text = "2E"
		elif item.upgrade_level > 0:
			count_label.text = "+%d" % item.upgrade_level
		else:
			count_label.text = ""
		count_label.visible = not count_label.text.is_empty()

	btn.self_modulate = Color(0.88, 1.0, 0.92, 1.0) if not show_stack_count else Color.WHITE
	btn.tooltip_text = prefix + display_name


func _set_feedback(message: String) -> void:
	if feedback_label != null:
		feedback_label.text = message


func _on_game_loaded(_save_path: String) -> void:
	if player != null:
		_character_state = player.character_state
	refresh_ui()


func _on_battle_started(_snapshot: Dictionary) -> void:
	set_window_open(false)
	visible = false


func _on_battle_ended(_is_victory: bool) -> void:
	set_window_open(false)
	visible = true

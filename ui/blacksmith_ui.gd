class_name BlacksmithUI
extends Control
## Mobile-friendly Blacksmith & Merchant overlay with 48x48+ touch targets,
## item upgrading (+0 to +9), stat enchanting, necklace fusion, and shop buy/sell.

const MIN_TOUCH_SIZE: Vector2 = Vector2(48.0, 48.0)
const UPGRADE_STONE_ID: String = "upgrade_stone"
const ENCHANT_SCROLL_ID: String = "enchant_scroll"

@export var player: PlayerController = null

@onready var blacksmith_window: Control = %BlacksmithWindow
@onready var dimmer: ColorRect = %Dimmer
@onready var window_panel: PanelContainer = %WindowPanel
@onready var blacksmith_tab_button: Button = %BlacksmithTabButton
@onready var merchant_tab_button: Button = %MerchantTabButton
@onready var resources_label: Label = %ResourcesLabel
@onready var close_button: Button = %CloseButton
@onready var feedback_label: Label = %FeedbackLabel

@onready var blacksmith_panel: Control = %BlacksmithPanel
@onready var blacksmith_item_list: VBoxContainer = %BlacksmithItemList
@onready var selected_title_label: Label = %SelectedTitleLabel
@onready var selected_stats_label: Label = %SelectedStatsLabel
@onready var upgrade_info_label: Label = %UpgradeInfoLabel
@onready var enchant_info_label: Label = %EnchantInfoLabel
@onready var fusion_info_label: Label = %FusionInfoLabel
@onready var pair_cycle_button: Button = %PairCycleButton
@onready var upgrade_button: Button = %UpgradeButton
@onready var enchant_button: Button = %EnchantButton
@onready var fusion_button: Button = %FusionButton

@onready var merchant_panel: Control = %MerchantPanel
@onready var shop_list: VBoxContainer = %ShopList
@onready var sell_list: VBoxContainer = %SellList

var _character_state: CharacterState = null
var _active_tab: String = "blacksmith"
var _selected_slot: int = -1
var _paired_fusion_slot: int = -1
var _matching_necklace_slots: Array[int] = []
var _is_emitting_change: bool = false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if blacksmith_window != null:
		blacksmith_window.visible = false
		blacksmith_window.mouse_filter = Control.MOUSE_FILTER_STOP
	if dimmer != null:
		dimmer.mouse_filter = Control.MOUSE_FILTER_STOP
	if window_panel != null:
		window_panel.mouse_filter = Control.MOUSE_FILTER_STOP

	_enforce_min_button_size(blacksmith_tab_button)
	_enforce_min_button_size(merchant_tab_button)
	_enforce_min_button_size(close_button)
	_enforce_min_button_size(pair_cycle_button)
	_enforce_min_button_size(upgrade_button)
	_enforce_min_button_size(enchant_button)
	_enforce_min_button_size(fusion_button)

	if blacksmith_tab_button != null and not blacksmith_tab_button.pressed.is_connected(_on_blacksmith_tab_pressed):
		blacksmith_tab_button.pressed.connect(_on_blacksmith_tab_pressed)
	if merchant_tab_button != null and not merchant_tab_button.pressed.is_connected(_on_merchant_tab_pressed):
		merchant_tab_button.pressed.connect(_on_merchant_tab_pressed)
	if close_button != null and not close_button.pressed.is_connected(close_ui):
		close_button.pressed.connect(close_ui)
	if pair_cycle_button != null and not pair_cycle_button.pressed.is_connected(_on_pair_cycle_pressed):
		pair_cycle_button.pressed.connect(_on_pair_cycle_pressed)
	if upgrade_button != null and not upgrade_button.pressed.is_connected(_on_upgrade_pressed):
		upgrade_button.pressed.connect(_on_upgrade_pressed)
	if enchant_button != null and not enchant_button.pressed.is_connected(_on_enchant_pressed):
		enchant_button.pressed.connect(_on_enchant_pressed)
	if fusion_button != null and not fusion_button.pressed.is_connected(_on_fusion_pressed):
		fusion_button.pressed.connect(_on_fusion_pressed)

	if EventBus != null:
		if not EventBus.blacksmith_interaction_started.is_connected(_on_blacksmith_interaction_started):
			EventBus.blacksmith_interaction_started.connect(_on_blacksmith_interaction_started)
		if not EventBus.inventory_updated.is_connected(_on_external_refresh):
			EventBus.inventory_updated.connect(_on_external_refresh)
		if not EventBus.gold_updated.is_connected(_on_gold_updated):
			EventBus.gold_updated.connect(_on_gold_updated)
		if not EventBus.battle_started.is_connected(_on_battle_started):
			EventBus.battle_started.connect(_on_battle_started)
		if not EventBus.battle_ended.is_connected(_on_battle_ended):
			EventBus.battle_ended.connect(_on_battle_ended)
		if not EventBus.game_loaded.is_connected(_on_game_loaded):
			EventBus.game_loaded.connect(_on_game_loaded)

	if player != null and player.character_state != null:
		set_character_state(player.character_state)
	else:
		_set_active_tab("blacksmith")
		refresh_ui()


func _unhandled_input(event: InputEvent) -> void:
	if blacksmith_window == null or not blacksmith_window.visible:
		return
	if event is InputEventScreenTouch or event is InputEventScreenDrag or event is InputEventMouseButton:
		var viewport: Viewport = get_viewport()
		if viewport != null:
			viewport.set_input_as_handled()


## Binds a CharacterState instance to this UI and refreshes visible panels.
func set_character_state(state: CharacterState) -> void:
	_character_state = state
	_selected_slot = -1
	_paired_fusion_slot = -1
	refresh_ui()


## Opens the Blacksmith & Merchant window to either "blacksmith" or "merchant".
func open_tab(tab_mode: String) -> void:
	_resolve_state_from_player()
	var normalized: String = tab_mode.strip_edges().to_lower()
	if normalized != "merchant":
		normalized = "blacksmith"
	_set_active_tab(normalized)
	if blacksmith_window != null:
		blacksmith_window.visible = true
	_set_feedback("", false)
	refresh_ui()


## Closes the Blacksmith & Merchant overlay window.
func close_ui() -> void:
	if blacksmith_window != null:
		blacksmith_window.visible = false
	_set_feedback("", false)


## Refreshes header resources, blacksmith lists/details, and merchant buy/sell lists.
func refresh_ui() -> void:
	_resolve_state_from_player()
	_refresh_resources_header()
	_refresh_blacksmith_panel()
	_refresh_merchant_panel()


func _resolve_state_from_player() -> void:
	if _character_state == null and player != null:
		_character_state = player.character_state


func _set_active_tab(tab_mode: String) -> void:
	_active_tab = tab_mode
	var is_blacksmith: bool = (tab_mode == "blacksmith")
	if blacksmith_panel != null:
		blacksmith_panel.visible = is_blacksmith
	if merchant_panel != null:
		merchant_panel.visible = not is_blacksmith
	if blacksmith_tab_button != null:
		blacksmith_tab_button.button_pressed = is_blacksmith
	if merchant_tab_button != null:
		merchant_tab_button.button_pressed = not is_blacksmith


func _refresh_resources_header() -> void:
	if resources_label == null:
		return
	if _character_state == null or _character_state.inventory == null:
		resources_label.text = "Altın: 0  |  Yükseltme Taşı: 0  |  Efsun Kağıdı: 0"
		return
	var stones: int = BlacksmithLogic.count_item_in_inventory(_character_state.inventory, UPGRADE_STONE_ID)
	var scrolls: int = BlacksmithLogic.count_item_in_inventory(_character_state.inventory, ENCHANT_SCROLL_ID)
	resources_label.text = "Altın: %d  |  Taş: %d  |  Efsun Kağıdı: %d" % [
		_character_state.gold,
		stones,
		scrolls,
	]


func _refresh_blacksmith_panel() -> void:
	if blacksmith_item_list == null:
		return
	_clear_container(blacksmith_item_list)

	if _character_state == null or _character_state.inventory == null:
		_selected_slot = -1
		_paired_fusion_slot = -1
		_refresh_blacksmith_details()
		return

	var valid_slots: Array[int] = []
	var slots: Array[ItemInstance] = _character_state.inventory.slots
	for i: int in range(slots.size()):
		var item: ItemInstance = slots[i]
		if item == null:
			continue
		if not (BlacksmithLogic.is_upgradeable(item) or BlacksmithLogic.is_enchantable(item) or BlacksmithLogic.is_necklace(item)):
			continue
		valid_slots.append(i)
		var btn: Button = _create_blacksmith_item_button(i, item)
		blacksmith_item_list.add_child(btn)

	if valid_slots.is_empty():
		var empty_lbl: Label = Label.new()
		empty_lbl.text = "Çantada işlenebilir ekipman yok."
		empty_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		blacksmith_item_list.add_child(empty_lbl)
		_selected_slot = -1
	elif not (_selected_slot in valid_slots):
		_selected_slot = valid_slots[0]

	_refresh_blacksmith_details()


func _create_blacksmith_item_button(slot_index: int, item: ItemInstance) -> Button:
	var btn: Button = Button.new()
	btn.name = "BlacksmithSlot_%d" % slot_index
	btn.custom_minimum_size = Vector2(220.0, 52.0)
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	btn.toggle_mode = true
	btn.button_pressed = (slot_index == _selected_slot)

	var item_name: String = _get_item_display_name(item)
	var level_tag: String = " +%d" % item.upgrade_level if item.upgrade_level > 0 else ""
	var qty_tag: String = " x%d" % item.quantity if item.quantity > 1 else ""
	var enchant_tag: String = " [Efsunlu]" if not item.enchant_bonuses.is_empty() else ""
	btn.text = "[%d] %s%s%s%s" % [slot_index + 1, item_name, level_tag, qty_tag, enchant_tag]
	btn.pressed.connect(_on_blacksmith_item_selected.bind(slot_index))
	return btn


func _refresh_blacksmith_details() -> void:
	var selected_item: ItemInstance = _get_selected_item()
	if selected_item == null:
		if selected_title_label != null:
			selected_title_label.text = "Seçili Eşya: Yok"
		if selected_stats_label != null:
			selected_stats_label.text = "Soldan bir ekipman seçin."
		if upgrade_info_label != null:
			upgrade_info_label.text = "Yükseltme (+Bas): Eşya seçilmedi."
		if enchant_info_label != null:
			enchant_info_label.text = "Efsun: Eşya seçilmedi."
		if fusion_info_label != null:
			fusion_info_label.text = "Kolye Birleştirme: Eşya seçilmedi."
		if pair_cycle_button != null:
			pair_cycle_button.visible = false
		_set_action_buttons_disabled(true, true, true)
		return

	var item_name: String = _get_item_display_name(selected_item)
	if selected_title_label != null:
		selected_title_label.text = "%s (+%d / +%d)" % [
			item_name,
			selected_item.upgrade_level,
			BlacksmithLogic.MAX_UPGRADE_LEVEL,
		]

	if selected_stats_label != null:
		var enchant_text: String = _format_bonus_dict(selected_item.enchant_bonuses)
		selected_stats_label.text = "Mevcut Bonuslar -> STR: %d  |  INT: %d  |  VIT: %d  |  DEF: %d\nEfsun Bonusları: %s" % [
			selected_item.get_stat_bonus("str"),
			selected_item.get_stat_bonus("int"),
			selected_item.get_stat_bonus("vit"),
			selected_item.get_stat_bonus("def"),
			enchant_text,
		]

	var can_upgrade_item: bool = BlacksmithLogic.is_upgradeable(selected_item)
	if upgrade_info_label != null:
		var up_info: Dictionary = BlacksmithLogic.get_upgrade_info(selected_item.upgrade_level)
		if bool(up_info.get("can_upgrade", false)) and can_upgrade_item:
			upgrade_info_label.text = "Sonraki Seviye (+%d) -> Başarı: %%%.0f  |  Düşme Riski: %%%.0f  |  Yanma Riski: %%%.0f\nGerekli: %d Altın, %d Yükseltme Taşı" % [
				int(up_info.get("next_level", selected_item.upgrade_level + 1)),
				float(up_info.get("success_chance", 0.0)),
				float(up_info.get("downgrade_chance", 0.0)),
				float(up_info.get("destroy_chance", 0.0)),
				int(up_info.get("gold_cost", 0)),
				int(up_info.get("stone_cost", 0)),
			]
		else:
			upgrade_info_label.text = "Bu eşya maksimum yükseltme seviyesinde (+%d)." % BlacksmithLogic.MAX_UPGRADE_LEVEL

	var can_enchant_item: bool = BlacksmithLogic.is_enchantable(selected_item)
	if enchant_info_label != null:
		if can_enchant_item:
			var enc_cost: Dictionary = BlacksmithLogic.get_enchant_cost(selected_item)
			enchant_info_label.text = "Efsun Bas -> Maliyet: %d Altın, %d Efsun Kağıdı (1-2 rastgele stat yenilenir)" % [
				int(enc_cost.get("gold_cost", 0)),
				int(enc_cost.get("scroll_cost", 1)),
			]
		else:
			enchant_info_label.text = "Bu eşyaya efsun basılamaz."

	var is_neck: bool = BlacksmithLogic.is_necklace(selected_item)
	_update_matching_necklaces(selected_item)
	if fusion_info_label != null:
		if not is_neck:
			fusion_info_label.text = "Kolye Birleştirme: Sadece kolyeler birleştirilebilir."
		elif selected_item.upgrade_level >= BlacksmithLogic.MAX_UPGRADE_LEVEL:
			fusion_info_label.text = "Kolye Birleştirme: Kolye zaten maksimum seviyede (+%d)." % BlacksmithLogic.MAX_UPGRADE_LEVEL
		elif _matching_necklace_slots.is_empty():
			fusion_info_label.text = "Kolye Birleştirme: Çantada aynı türde ve +%d seviyesinde 2. bir kolye yok." % selected_item.upgrade_level
		else:
			var fusion_cost: int = BlacksmithLogic.get_fusion_cost(selected_item)
			if _paired_fusion_slot == _selected_slot:
				fusion_info_label.text = "Kolye Birleştirme: Aynı yuvadaki (%d) 2 kolye birleşip +%d kolye üretir. Maliyet: %d Altın" % [
					_selected_slot + 1,
					selected_item.upgrade_level + 1,
					fusion_cost,
				]
			else:
				fusion_info_label.text = "Kolye Birleştirme: Yuva %d ile birleşip +%d kolye üretir. Maliyet: %d Altın" % [
					_paired_fusion_slot + 1,
					selected_item.upgrade_level + 1,
					fusion_cost,
				]

	if pair_cycle_button != null:
		pair_cycle_button.visible = is_neck and _matching_necklace_slots.size() > 1
		if pair_cycle_button.visible:
			pair_cycle_button.text = "2. Kolye: Yuva %d" % (_paired_fusion_slot + 1)

	_set_action_buttons_disabled(not can_upgrade_item, not can_enchant_item, not is_neck)


func _update_matching_necklaces(selected_item: ItemInstance) -> void:
	_matching_necklace_slots.clear()
	if _character_state == null or _character_state.inventory == null or selected_item == null:
		_paired_fusion_slot = -1
		return
	if not BlacksmithLogic.is_necklace(selected_item):
		_paired_fusion_slot = -1
		return

	var slots: Array[ItemInstance] = _character_state.inventory.slots
	for i: int in range(slots.size()):
		var candidate: ItemInstance = slots[i]
		if candidate == null or not BlacksmithLogic.is_necklace(candidate):
			continue
		if i == _selected_slot:
			if candidate.quantity >= 2:
				_matching_necklace_slots.append(i)
			continue
		if candidate.template_id == selected_item.template_id and candidate.upgrade_level == selected_item.upgrade_level:
			_matching_necklace_slots.append(i)

	if _matching_necklace_slots.is_empty():
		_paired_fusion_slot = -1
	elif not (_paired_fusion_slot in _matching_necklace_slots):
		_paired_fusion_slot = _matching_necklace_slots[0]


func _refresh_merchant_panel() -> void:
	if shop_list == null or sell_list == null:
		return
	_clear_container(shop_list)
	_clear_container(sell_list)

	for entry: Dictionary in BlacksmithLogic.SHOP_CATALOG:
		var row: Control = _create_shop_row(entry)
		shop_list.add_child(row)

	if _character_state == null or _character_state.inventory == null:
		return

	var has_sellable: bool = false
	var slots: Array[ItemInstance] = _character_state.inventory.slots
	for i: int in range(slots.size()):
		var item: ItemInstance = slots[i]
		if item == null:
			continue
		has_sellable = true
		var row: Control = _create_sell_row(i, item)
		sell_list.add_child(row)

	if not has_sellable:
		var empty_lbl: Label = Label.new()
		empty_lbl.text = "Satılacak eşya yok."
		empty_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		sell_list.add_child(empty_lbl)


func _create_shop_row(entry: Dictionary) -> Control:
	var panel: PanelContainer = PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	var margin: MarginContainer = MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 8)
	margin.add_theme_constant_override("margin_top", 6)
	margin.add_theme_constant_override("margin_right", 8)
	margin.add_theme_constant_override("margin_bottom", 6)
	panel.add_child(margin)

	var hbox: HBoxContainer = HBoxContainer.new()
	hbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hbox.add_theme_constant_override("separation", 8)
	margin.add_child(hbox)

	var item_id: String = str(entry.get("id", ""))
	var item_name: String = str(entry.get("name", item_id))
	var buy_price: int = int(entry.get("buy_price", 0))

	var info_lbl: Label = Label.new()
	info_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	info_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info_lbl.text = "%s\nFiyat: %d Altın" % [item_name, buy_price]
	hbox.add_child(info_lbl)

	var buy_btn: Button = Button.new()
	buy_btn.name = "Buy_%s" % item_id
	buy_btn.custom_minimum_size = Vector2(132.0, 50.0)
	buy_btn.text = "Satın Al (%d)" % buy_price
	buy_btn.pressed.connect(_on_buy_pressed.bind(item_id, item_name))
	hbox.add_child(buy_btn)

	return panel


func _create_sell_row(slot_index: int, item: ItemInstance) -> Control:
	var panel: PanelContainer = PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	var margin: MarginContainer = MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 8)
	margin.add_theme_constant_override("margin_top", 6)
	margin.add_theme_constant_override("margin_right", 8)
	margin.add_theme_constant_override("margin_bottom", 6)
	panel.add_child(margin)

	var hbox: HBoxContainer = HBoxContainer.new()
	hbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hbox.add_theme_constant_override("separation", 8)
	margin.add_child(hbox)

	var item_name: String = _get_item_display_name(item)
	var level_tag: String = " +%d" % item.upgrade_level if item.upgrade_level > 0 else ""
	var qty_tag: String = " x%d" % item.quantity if item.quantity > 1 else ""
	var sell_price: int = BlacksmithLogic.get_item_sell_price(item)

	var info_lbl: Label = Label.new()
	info_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	info_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info_lbl.text = "[%d] %s%s%s\nSatış: %d Altın" % [slot_index + 1, item_name, level_tag, qty_tag, sell_price]
	hbox.add_child(info_lbl)

	var sell_btn: Button = Button.new()
	sell_btn.name = "SellSlot_%d" % slot_index
	sell_btn.custom_minimum_size = Vector2(124.0, 50.0)
	sell_btn.text = "Sat (+%d)" % sell_price
	sell_btn.pressed.connect(_on_sell_pressed.bind(slot_index))
	hbox.add_child(sell_btn)

	return panel


func _on_blacksmith_interaction_started(tab_mode: String) -> void:
	open_tab(tab_mode)


func _on_blacksmith_tab_pressed() -> void:
	_set_active_tab("blacksmith")
	_set_feedback("", false)
	refresh_ui()


func _on_merchant_tab_pressed() -> void:
	_set_active_tab("merchant")
	_set_feedback("", false)
	refresh_ui()


func _on_blacksmith_item_selected(slot_index: int) -> void:
	_selected_slot = slot_index
	_paired_fusion_slot = -1
	_set_feedback("", false)
	refresh_ui()


func _on_pair_cycle_pressed() -> void:
	if _matching_necklace_slots.size() <= 1:
		return
	var current_idx: int = _matching_necklace_slots.find(_paired_fusion_slot)
	var next_idx: int = (current_idx + 1) % _matching_necklace_slots.size()
	_paired_fusion_slot = _matching_necklace_slots[next_idx]
	_refresh_blacksmith_details()


func _on_upgrade_pressed() -> void:
	if _character_state == null or _selected_slot < 0:
		_set_feedback("Önce çantadan bir eşya seçin.", true)
		return
	var result: Dictionary = BlacksmithLogic.attempt_upgrade(_character_state, _selected_slot)
	if not bool(result.get("ok", false)):
		_set_feedback(_translate_reason(str(result.get("reason", "")), "Yükseltme yapılamadı."), true)
		refresh_ui()
		return

	var outcome: String = str(result.get("outcome", ""))
	var new_level: int = int(result.get("new_level", 0))
	match outcome:
		"success":
			_set_feedback("Başarılı! Eşya +%d seviyesine yükseltildi." % new_level, false)
		"downgrade":
			_set_feedback("Başarısız! Eşya +%d seviyesine düştü." % new_level, true)
		"destroyed":
			_selected_slot = -1
			_paired_fusion_slot = -1
			_set_feedback("Yandı! Eşya yükseltme sırasında yok oldu.", true)
		_:
			_set_feedback("Başarısız! Eşya +%d seviyesinde kaldı." % new_level, true)

	_emit_state_changed()
	if EventBus != null:
		EventBus.blacksmith_action_completed.emit("upgrade")


func _on_enchant_pressed() -> void:
	if _character_state == null or _selected_slot < 0:
		_set_feedback("Önce çantadan bir eşya seçin.", true)
		return
	var result: Dictionary = BlacksmithLogic.attempt_enchant(_character_state, _selected_slot)
	if not bool(result.get("ok", false)):
		_set_feedback(_translate_reason(str(result.get("reason", "")), "Efsun basılamadı."), true)
		refresh_ui()
		return

	var bonus_stats: Dictionary = result.get("bonus_stats", {}) as Dictionary
	_set_feedback("Efsun başarılı! Yeni bonuslar: %s" % _format_bonus_dict(bonus_stats), false)
	_emit_state_changed()
	if EventBus != null:
		EventBus.blacksmith_action_completed.emit("enchant")


func _on_fusion_pressed() -> void:
	if _character_state == null or _selected_slot < 0:
		_set_feedback("Önce bir kolye seçin.", true)
		return
	if _paired_fusion_slot < 0:
		_set_feedback("Birleştirmek için çantada aynı tür ve seviyede 2. bir kolye gerekli.", true)
		return

	var result: Dictionary = BlacksmithLogic.attempt_necklace_fusion(_character_state, _selected_slot, _paired_fusion_slot)
	if not bool(result.get("ok", false)):
		_set_feedback(_translate_reason(str(result.get("reason", "")), "Kolye birleştirilemedi."), true)
		refresh_ui()
		return

	var result_item: ItemInstance = result.get("result_item", null) as ItemInstance
	if result_item != null and _character_state.inventory != null:
		var found_idx: int = _character_state.inventory.slots.find(result_item)
		_selected_slot = found_idx
		_set_feedback("Kolye birleştirildi! Yeni kolye: %s +%d" % [_get_item_display_name(result_item), result_item.upgrade_level], false)
	else:
		_selected_slot = -1
		_set_feedback("Kolye birleştirildi!", false)
	_paired_fusion_slot = -1
	_emit_state_changed()
	if EventBus != null:
		EventBus.blacksmith_action_completed.emit("fusion")


func _on_buy_pressed(item_id: String, item_name: String) -> void:
	if _character_state == null:
		_set_feedback("Karakter durumu bulunamadı.", true)
		return
	var result: Dictionary = BlacksmithLogic.buy_shop_item(_character_state, item_id, 1)
	if not bool(result.get("ok", false)):
		_set_feedback(_translate_reason(str(result.get("reason", "")), "Satın alma başarısız."), true)
		refresh_ui()
		return
	_set_feedback("%s satın alındı (-%d Altın)." % [item_name, int(result.get("gold_spent", 0))], false)
	_emit_state_changed()


func _on_sell_pressed(slot_index: int) -> void:
	if _character_state == null:
		_set_feedback("Karakter durumu bulunamadı.", true)
		return
	var result: Dictionary = BlacksmithLogic.sell_inventory_item(_character_state, slot_index, 1)
	if not bool(result.get("ok", false)):
		_set_feedback(_translate_reason(str(result.get("reason", "")), "Satış başarısız."), true)
		refresh_ui()
		return
	if _selected_slot == slot_index and _character_state.inventory != null and _character_state.inventory.get_item(slot_index) == null:
		_selected_slot = -1
		_paired_fusion_slot = -1
	_set_feedback("Eşya satıldı (+%d Altın)." % int(result.get("gold_earned", 0)), false)
	_emit_state_changed()


func _emit_state_changed() -> void:
	_is_emitting_change = true
	if EventBus != null and _character_state != null:
		EventBus.gold_updated.emit(_character_state.gold)
		EventBus.inventory_updated.emit()
		EventBus.stats_updated.emit()
	_is_emitting_change = false
	refresh_ui()


func _on_external_refresh() -> void:
	if _is_emitting_change:
		return
	refresh_ui()


func _on_gold_updated(_new_gold: int) -> void:
	if _is_emitting_change:
		return
	refresh_ui()


func _on_battle_started(_snapshot: Dictionary) -> void:
	close_ui()
	visible = false


func _on_battle_ended(_is_victory: bool) -> void:
	close_ui()
	visible = true


func _on_game_loaded(_save_path: String) -> void:
	if player != null:
		_character_state = player.character_state
		_selected_slot = -1
		_paired_fusion_slot = -1
	refresh_ui()


func _get_selected_item() -> ItemInstance:
	if _character_state == null or _character_state.inventory == null:
		return null
	if _selected_slot < 0 or _selected_slot >= _character_state.inventory.slots.size():
		return null
	return _character_state.inventory.get_item(_selected_slot)


func _get_item_display_name(item: ItemInstance) -> String:
	if item == null:
		return ""
	if item.template != null and not item.template.display_name.is_empty():
		return item.template.display_name
	return item.template_id


func _format_bonus_dict(bonuses: Dictionary) -> String:
	if bonuses.is_empty():
		return "Yok"
	var parts: Array[String] = []
	for key: Variant in bonuses.keys():
		parts.append("%s +%d" % [str(key).to_upper(), int(bonuses[key])])
	return ", ".join(parts)


func _set_action_buttons_disabled(disable_upgrade: bool, disable_enchant: bool, disable_fusion: bool) -> void:
	if upgrade_button != null:
		upgrade_button.disabled = disable_upgrade
	if enchant_button != null:
		enchant_button.disabled = disable_enchant
	if fusion_button != null:
		fusion_button.disabled = disable_fusion


func _set_feedback(message: String, is_error: bool) -> void:
	if feedback_label == null:
		return
	feedback_label.text = message
	if message.is_empty():
		return
	feedback_label.modulate = Color(1.0, 0.55, 0.55, 1.0) if is_error else Color(0.68, 0.95, 0.72, 1.0)


func _enforce_min_button_size(btn: Button) -> void:
	if btn == null:
		return
	btn.custom_minimum_size = Vector2(
		maxf(btn.custom_minimum_size.x, MIN_TOUCH_SIZE.x),
		maxf(btn.custom_minimum_size.y, MIN_TOUCH_SIZE.y)
	)


func _clear_container(container: Control) -> void:
	for child: Node in container.get_children():
		container.remove_child(child)
		child.queue_free()


func _translate_reason(reason: String, fallback: String) -> String:
	match reason:
		"insufficient_gold":
			return "Yetersiz altın!"
		"insufficient_stones":
			return "Yetersiz Yükseltme Taşı!"
		"insufficient_scrolls":
			return "Yetersiz Efsun Kağıdı!"
		"max_upgrade_level_reached", "cannot_upgrade":
			return "Eşya zaten maksimum seviyede (+%d)!" % BlacksmithLogic.MAX_UPGRADE_LEVEL
		"inventory_full":
			return "Çantada yeterli boş yer yok!"
		"empty_slot":
			return "Seçili yuvada eşya bulunamadı."
		"not_upgradeable", "not_enchantable", "not_a_necklace":
			return "Bu eşya bu işlem için uygun değil."
		"template_mismatch", "level_mismatch":
			return "Kolyeler aynı tür ve seviyede olmalı."
		"same_slot":
			return "Aynı kolye kendisiyle birleştirilemez."
		_:
			return fallback if reason.is_empty() else "%s (%s)" % [fallback, reason]

class_name CharacterProgressionUI
extends Control
## Mobile-friendly character stat allocation, 3-branch skill tree, and 10-slot
## active skill loadout overlay with 48x48+ touch targets and battle auto-hide.

const STAT_ROWS: Array[Dictionary] = [
	{"key": "str", "title": "STR (Güç)"},
	{"key": "int", "title": "INT (Zeka)"},
	{"key": "vit", "title": "VIT (Canlılık)"},
	{"key": "def", "title": "DEF (Savunma)"},
]

@export var player: PlayerController = null

@onready var progression_toggle_button: Button = %ProgressionToggleButton
@onready var progression_window: Control = %ProgressionWindow
@onready var dimmer: ColorRect = %Dimmer
@onready var points_summary_label: Label = %PointsSummaryLabel
@onready var close_button: Button = %CloseButton
@onready var stat_tab_button: Button = %StatTabButton
@onready var skill_tab_button: Button = %SkillTabButton
@onready var feedback_label: Label = %FeedbackLabel
@onready var stat_panel: Control = %StatPanel
@onready var stat_points_label: Label = %StatPointsLabel
@onready var str_value_label: Label = %StrValueLabel
@onready var str_plus_button: Button = %StrPlusButton
@onready var int_value_label: Label = %IntValueLabel
@onready var int_plus_button: Button = %IntPlusButton
@onready var vit_value_label: Label = %VitValueLabel
@onready var vit_plus_button: Button = %VitPlusButton
@onready var def_value_label: Label = %DefValueLabel
@onready var def_plus_button: Button = %DefPlusButton
@onready var max_hp_label: Label = %MaxHpLabel
@onready var max_mp_label: Label = %MaxMpLabel
@onready var phys_atk_label: Label = %PhysAtkLabel
@onready var magic_atk_label: Label = %MagicAtkLabel
@onready var phys_def_label: Label = %PhysDefLabel
@onready var magic_def_label: Label = %MagicDefLabel
@onready var skill_panel: Control = %SkillPanel
@onready var skill_points_label: Label = %SkillPointsLabel
@onready var branches_hbox: HBoxContainer = %BranchesHBox
@onready var loadout_header: Label = %LoadoutHeader
@onready var loadout_grid: GridContainer = %LoadoutGrid

var _character_state: CharacterState = null
var _skill_tree: SkillTreeData = null
var _active_tab: String = "stat"
var _stat_labels: Dictionary = {}
var _stat_plus_buttons: Dictionary = {}
var _skill_buttons: Dictionary = {}
var _skill_by_id: Dictionary = {}
var _loadout_buttons: Array[Button] = []


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if progression_window != null:
		progression_window.visible = false
		progression_window.mouse_filter = Control.MOUSE_FILTER_STOP
	if dimmer != null:
		dimmer.mouse_filter = Control.MOUSE_FILTER_STOP
	if progression_toggle_button != null:
		progression_toggle_button.mouse_filter = Control.MOUSE_FILTER_STOP
		if not progression_toggle_button.pressed.is_connected(_on_toggle_pressed):
			progression_toggle_button.pressed.connect(_on_toggle_pressed)
	if close_button != null and not close_button.pressed.is_connected(_on_close_pressed):
		close_button.pressed.connect(_on_close_pressed)
	if stat_tab_button != null and not stat_tab_button.pressed.is_connected(_on_stat_tab_pressed):
		stat_tab_button.pressed.connect(_on_stat_tab_pressed)
	if skill_tab_button != null and not skill_tab_button.pressed.is_connected(_on_skill_tab_pressed):
		skill_tab_button.pressed.connect(_on_skill_tab_pressed)

	_bind_stat_controls()
	_bind_loadout_buttons()
	_ensure_skill_tree_built()
	_set_active_tab("stat")

	if EventBus != null:
		if not EventBus.stats_updated.is_connected(refresh_ui):
			EventBus.stats_updated.connect(refresh_ui)
		if not EventBus.skills_updated.is_connected(refresh_ui):
			EventBus.skills_updated.connect(refresh_ui)
		if not EventBus.equipment_changed.is_connected(refresh_ui):
			EventBus.equipment_changed.connect(refresh_ui)
		if not EventBus.battle_started.is_connected(_on_battle_started):
			EventBus.battle_started.connect(_on_battle_started)
		if not EventBus.battle_ended.is_connected(_on_battle_ended):
			EventBus.battle_ended.connect(_on_battle_ended)
		if not EventBus.game_loaded.is_connected(_on_game_loaded):
			EventBus.game_loaded.connect(_on_game_loaded)

	if player != null and player.character_state != null:
		set_character_state(player.character_state)
	else:
		refresh_ui()


func _unhandled_input(event: InputEvent) -> void:
	if progression_window == null or not progression_window.visible:
		return
	if event is InputEventScreenTouch or event is InputEventScreenDrag or event is InputEventMouseButton:
		var viewport: Viewport = get_viewport()
		if viewport != null:
			viewport.set_input_as_handled()


## Binds a CharacterState instance to this UI and refreshes all displayed stats and skills.
func set_character_state(state: CharacterState) -> void:
	_character_state = state
	refresh_ui()


## Opens or closes the progression overlay window.
func set_window_open(is_open: bool) -> void:
	if progression_window == null:
		return
	progression_window.visible = is_open
	if is_open:
		_set_feedback("")
		refresh_ui()


## Refreshes header summary, stat allocation panel, skill tree nodes, and 10-slot loadout bar.
func refresh_ui() -> void:
	_ensure_skill_tree_built()
	_refresh_header()
	_refresh_stat_panel()
	_refresh_skill_tree()
	_refresh_loadout_slots()


func _bind_stat_controls() -> void:
	_stat_labels = {
		"str": str_value_label,
		"int": int_value_label,
		"vit": vit_value_label,
		"def": def_value_label,
	}
	_stat_plus_buttons = {
		"str": str_plus_button,
		"int": int_plus_button,
		"vit": vit_plus_button,
		"def": def_plus_button,
	}
	for row: Dictionary in STAT_ROWS:
		var key: String = row["key"] as String
		var btn: Button = _stat_plus_buttons.get(key, null) as Button
		if btn != null:
			btn.custom_minimum_size = Vector2(maxf(btn.custom_minimum_size.x, 48.0), maxf(btn.custom_minimum_size.y, 48.0))
			var bound_call: Callable = _on_stat_plus_pressed.bind(key)
			if not btn.pressed.is_connected(bound_call):
				btn.pressed.connect(bound_call)


func _bind_loadout_buttons() -> void:
	_loadout_buttons.clear()
	if loadout_grid == null:
		return
	for i: int in range(CharacterState.MAX_ACTIVE_SKILLS):
		var btn: Button = loadout_grid.get_node_or_null(NodePath("LoadoutSlot%d" % i)) as Button
		if btn != null:
			btn.custom_minimum_size = Vector2(maxf(btn.custom_minimum_size.x, 48.0), maxf(btn.custom_minimum_size.y, 48.0))
			_loadout_buttons.append(btn)
			var bound_call: Callable = _on_loadout_slot_pressed.bind(i)
			if not btn.pressed.is_connected(bound_call):
				btn.pressed.connect(bound_call)


func _ensure_skill_tree_built() -> void:
	if _skill_tree == null:
		_skill_tree = SkillTreeData.load_default_tree()
	if branches_hbox == null or not _skill_buttons.is_empty():
		return

	for child: Node in branches_hbox.get_children():
		child.queue_free()

	var branches: Array[String] = _skill_tree.get_branches()
	for branch_name: String in branches:
		var branch_panel: PanelContainer = PanelContainer.new()
		branch_panel.name = "Branch_%s" % branch_name
		branch_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		branch_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
		branch_panel.add_theme_stylebox_override("panel", _make_subpanel_style())
		branches_hbox.add_child(branch_panel)

		var branch_margin: MarginContainer = MarginContainer.new()
		branch_margin.add_theme_constant_override("margin_left", 8)
		branch_margin.add_theme_constant_override("margin_top", 8)
		branch_margin.add_theme_constant_override("margin_right", 8)
		branch_margin.add_theme_constant_override("margin_bottom", 8)
		branch_panel.add_child(branch_margin)

		var branch_vbox: VBoxContainer = VBoxContainer.new()
		branch_vbox.add_theme_constant_override("separation", 6)
		branch_margin.add_child(branch_vbox)

		var branch_header: Label = Label.new()
		branch_header.text = branch_name
		branch_header.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		branch_header.add_theme_font_size_override("font_size", 16)
		branch_vbox.add_child(branch_header)

		var sep: HSeparator = HSeparator.new()
		branch_vbox.add_child(sep)

		var branch_scroll: ScrollContainer = ScrollContainer.new()
		branch_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		branch_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
		branch_vbox.add_child(branch_scroll)

		var nodes_vbox: VBoxContainer = VBoxContainer.new()
		nodes_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		nodes_vbox.add_theme_constant_override("separation", 6)
		branch_scroll.add_child(nodes_vbox)

		var branch_skills: Array[SkillData] = _skill_tree.get_skills_for_branch(branch_name)
		for skill: SkillData in branch_skills:
			if skill == null or skill.id.is_empty():
				continue
			var node_btn: Button = _create_skill_node_button(skill)
			nodes_vbox.add_child(node_btn)
			_skill_buttons[skill.id] = node_btn
			_skill_by_id[skill.id] = skill


func _create_skill_node_button(skill: SkillData) -> Button:
	var btn: Button = Button.new()
	btn.name = "SkillNode_%s" % skill.id
	btn.custom_minimum_size = Vector2(200, 108)
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.clip_contents = true

	var margin: MarginContainer = MarginContainer.new()
	margin.name = "NodeMargin"
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_theme_constant_override("margin_left", 8)
	margin.add_theme_constant_override("margin_top", 6)
	margin.add_theme_constant_override("margin_right", 8)
	margin.add_theme_constant_override("margin_bottom", 6)
	btn.add_child(margin)

	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.name = "NodeVBox"
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_theme_constant_override("separation", 2)
	margin.add_child(vbox)

	var title_lbl: Label = Label.new()
	title_lbl.name = "TitleLabel"
	title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title_lbl.add_theme_font_size_override("font_size", 13)
	vbox.add_child(title_lbl)

	var meta_lbl: Label = Label.new()
	meta_lbl.name = "MetaLabel"
	meta_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	meta_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	meta_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	meta_lbl.add_theme_font_size_override("font_size", 11)
	vbox.add_child(meta_lbl)

	var status_lbl: Label = Label.new()
	status_lbl.name = "StatusLabel"
	status_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	status_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	status_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status_lbl.add_theme_font_size_override("font_size", 11)
	vbox.add_child(status_lbl)

	btn.pressed.connect(_on_skill_node_pressed.bind(skill))
	return btn


func _set_active_tab(tab_name: String) -> void:
	_active_tab = tab_name
	var is_stat: bool = (tab_name == "stat")
	if stat_panel != null:
		stat_panel.visible = is_stat
	if skill_panel != null:
		skill_panel.visible = not is_stat
	if stat_tab_button != null:
		stat_tab_button.button_pressed = is_stat
	if skill_tab_button != null:
		skill_tab_button.button_pressed = not is_stat


func _on_toggle_pressed() -> void:
	if progression_window == null:
		return
	set_window_open(not progression_window.visible)


func _on_close_pressed() -> void:
	set_window_open(false)


func _on_stat_tab_pressed() -> void:
	_set_active_tab("stat")
	_set_feedback("")


func _on_skill_tab_pressed() -> void:
	_set_active_tab("skill")
	_set_feedback("")


func _on_battle_started(_snapshot: Dictionary) -> void:
	set_window_open(false)
	visible = false


func _on_battle_ended(_is_victory: bool) -> void:
	set_window_open(false)
	visible = true


func _on_game_loaded(_save_path: String) -> void:
	if player != null:
		_character_state = player.character_state
	refresh_ui()


func _on_stat_plus_pressed(stat_key: String) -> void:
	if _character_state == null:
		return
	if not _character_state.allocate_stat(stat_key, 1):
		_set_feedback("Yetersiz stat puanı!")
		return
	_set_feedback("%s +1 artırıldı." % stat_key.to_upper())
	_emit_stats_updated()


func _on_skill_node_pressed(skill: SkillData) -> void:
	if _character_state == null or skill == null:
		return
	if _character_state.is_skill_unlocked(skill.id):
		if _character_state.is_skill_equipped(skill.id):
			_set_feedback("%s zaten aktif yuvada." % skill.display_name)
			return
		if _character_state.equip_skill(skill):
			_set_feedback("%s aktif yuvaya eklendi." % skill.display_name)
			_emit_skills_updated()
		else:
			_set_feedback("Aktif skill yuvaları dolu (%d/%d)!" % [CharacterState.MAX_ACTIVE_SKILLS, CharacterState.MAX_ACTIVE_SKILLS])
		return

	if _character_state.unlock_skill(skill):
		_set_feedback("%s açıldı!" % skill.display_name)
		_emit_skills_updated()
	else:
		_set_feedback("Yetenek açılamadı: seviye, önkoşul veya puan yetersiz.")


func _on_loadout_slot_pressed(slot_index: int) -> void:
	if _character_state == null:
		return
	if slot_index < 0 or slot_index >= _character_state.equipped_active_skills.size():
		return
	var current: SkillData = _character_state.equipped_active_skills[slot_index]
	if _character_state.unequip_skill_at(slot_index):
		var sname: String = current.display_name if current != null else "Yetenek"
		_set_feedback("%s yuvadan çıkarıldı." % sname)
		_emit_skills_updated()


func _emit_stats_updated() -> void:
	if EventBus != null:
		EventBus.stats_updated.emit()
	else:
		refresh_ui()


func _emit_skills_updated() -> void:
	if EventBus != null:
		EventBus.skills_updated.emit()
	else:
		refresh_ui()


func _refresh_header() -> void:
	if points_summary_label == null:
		return
	if _character_state == null:
		points_summary_label.text = "Lv.1  |  Stat Puanı: 0  |  Yetenek Puanı: 0"
		return
	points_summary_label.text = "Lv.%d  |  Stat Puanı: %d  |  Yetenek Puanı: %d" % [
		_character_state.level,
		_character_state.unspent_stat_points,
		_character_state.unspent_skill_points,
	]


func _refresh_stat_panel() -> void:
	var unspent: int = _character_state.unspent_stat_points if _character_state != null else 0
	if stat_points_label != null:
		stat_points_label.text = "Kalan Stat Puanı: %d" % unspent

	var can_spend: bool = (_character_state != null and unspent > 0)
	for row: Dictionary in STAT_ROWS:
		var key: String = row["key"] as String
		var title: String = row["title"] as String
		var lbl: Label = _stat_labels.get(key, null) as Label
		var btn: Button = _stat_plus_buttons.get(key, null) as Button
		if lbl != null:
			var total_val: int = _character_state.get_total_stat(key) if _character_state != null else 0
			lbl.text = "%s: %d" % [title, total_val]
		if btn != null:
			btn.disabled = not can_spend

	if _character_state == null:
		if max_hp_label != null:
			max_hp_label.text = "Max HP: 100"
		if max_mp_label != null:
			max_mp_label.text = "Max MP: 50"
		if phys_atk_label != null:
			phys_atk_label.text = "Fiziksel Saldırı: 0"
		if magic_atk_label != null:
			magic_atk_label.text = "Büyü Saldırısı: 0"
		if phys_def_label != null:
			phys_def_label.text = "Fiziksel Savunma: 0"
		if magic_def_label != null:
			magic_def_label.text = "Büyü Direnci: 0"
		return

	if max_hp_label != null:
		max_hp_label.text = "Max HP: %d" % _character_state.max_hp
	if max_mp_label != null:
		max_mp_label.text = "Max MP: %d" % _character_state.max_mp
	if phys_atk_label != null:
		phys_atk_label.text = "Fiziksel Saldırı: %d" % _character_state.physical_attack
	if magic_atk_label != null:
		magic_atk_label.text = "Büyü Saldırısı: %d" % _character_state.magic_attack
	if phys_def_label != null:
		phys_def_label.text = "Fiziksel Savunma: %d" % _character_state.physical_defense
	if magic_def_label != null:
		magic_def_label.text = "Büyü Direnci: %d" % _character_state.magic_defense


func _refresh_skill_tree() -> void:
	var unspent_sp: int = _character_state.unspent_skill_points if _character_state != null else 0
	if skill_points_label != null:
		skill_points_label.text = "Kalan Yetenek Puanı: %d" % unspent_sp

	for skill_id_var: Variant in _skill_buttons.keys():
		var skill_id: String = str(skill_id_var)
		var btn: Button = _skill_buttons[skill_id] as Button
		var skill: SkillData = _skill_by_id.get(skill_id, null) as SkillData
		if btn == null or skill == null:
			continue

		var title_lbl: Label = btn.get_node_or_null(^"NodeMargin/NodeVBox/TitleLabel") as Label
		var meta_lbl: Label = btn.get_node_or_null(^"NodeMargin/NodeVBox/MetaLabel") as Label
		var status_lbl: Label = btn.get_node_or_null(^"NodeMargin/NodeVBox/StatusLabel") as Label

		var dmg_str: String = "Büyü" if skill.damage_type == SkillData.DamageType.MAGIC else "Fiziksel"
		var tgt_str: String = "Alan" if skill.target_type == SkillData.TargetType.AOE else "Tekli"
		var prereq_names: Array[String] = []
		for pid: String in skill.prerequisite_ids:
			var prereq_skill: SkillData = _skill_tree.get_skill_by_id(pid) if _skill_tree != null else null
			if prereq_skill != null and not prereq_skill.display_name.is_empty():
				prereq_names.append(prereq_skill.display_name)
			else:
				prereq_names.append(pid)
		var prereq_text: String = "Yok" if prereq_names.is_empty() else ", ".join(prereq_names)

		if title_lbl != null:
			title_lbl.text = skill.display_name if not skill.display_name.is_empty() else skill.id
		if meta_lbl != null:
			meta_lbl.text = "Lv.%d  |  %d MP  |  %s | %s" % [skill.required_level, skill.mana_cost, dmg_str, tgt_str]

		var is_unlocked: bool = _character_state != null and _character_state.is_skill_unlocked(skill.id)
		var is_equipped: bool = _character_state != null and _character_state.is_skill_equipped(skill.id)
		var can_unlock: bool = _character_state != null and (not is_unlocked) and _character_state.can_unlock_skill(skill)

		if is_unlocked:
			btn.disabled = false
			if status_lbl != null:
				if is_equipped:
					status_lbl.text = "Açık [Kuşanıldı]"
					status_lbl.modulate = Color(0.42, 0.94, 0.6, 1.0)
				else:
					status_lbl.text = "Açık — Kuşan"
					status_lbl.modulate = Color(0.54, 0.84, 1.0, 1.0)
		elif can_unlock:
			btn.disabled = false
			if status_lbl != null:
				status_lbl.text = "Açılabilir — Aç"
				status_lbl.modulate = Color(1.0, 0.86, 0.34, 1.0)
		else:
			btn.disabled = true
			if status_lbl != null:
				status_lbl.text = "Kilitli | Önkoşul: %s" % prereq_text
				status_lbl.modulate = Color(0.68, 0.72, 0.78, 1.0)

		btn.tooltip_text = "%s\n%s\nGerekli Seviye: %d | Önkoşul: %s" % [
			skill.display_name,
			skill.description,
			skill.required_level,
			prereq_text,
		]


func _refresh_loadout_slots() -> void:
	var equipped: Array[SkillData] = []
	if _character_state != null:
		equipped = _character_state.equipped_active_skills
	if loadout_header != null:
		loadout_header.text = "Aktif Skill Yuvaları (%d/%d) — Çıkarmak için yuvaya tıkla" % [
			equipped.size(),
			CharacterState.MAX_ACTIVE_SKILLS,
		]

	for i: int in range(_loadout_buttons.size()):
		var btn: Button = _loadout_buttons[i]
		var lbl: Label = btn.get_node_or_null(^"SlotMargin/SlotLabel") as Label
		if i < equipped.size() and equipped[i] != null:
			var skill: SkillData = equipped[i]
			var sname: String = skill.display_name if not skill.display_name.is_empty() else skill.id
			var text_val: String = "%d. %s\n%d MP" % [i + 1, sname, skill.mana_cost]
			if lbl != null:
				lbl.text = text_val
				lbl.modulate = Color.WHITE
			else:
				btn.text = text_val
			btn.disabled = false
			btn.tooltip_text = "%s (Çıkarmak için tıkla)" % sname
		else:
			var empty_val: String = "%d: Boş" % (i + 1)
			if lbl != null:
				lbl.text = empty_val
				lbl.modulate = Color(0.62, 0.66, 0.74, 0.85)
			else:
				btn.text = empty_val
			btn.disabled = true
			btn.tooltip_text = ""


func _set_feedback(message: String) -> void:
	if feedback_label != null:
		feedback_label.text = message


static func _make_subpanel_style() -> StyleBoxFlat:
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = Color(0.08, 0.1, 0.14, 0.92)
	style.border_width_left = 1
	style.border_width_top = 1
	style.border_width_right = 1
	style.border_width_bottom = 1
	style.border_color = Color(0.3, 0.38, 0.5, 0.9)
	style.corner_radius_top_left = 6
	style.corner_radius_top_right = 6
	style.corner_radius_bottom_right = 6
	style.corner_radius_bottom_left = 6
	return style

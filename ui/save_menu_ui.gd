class_name SaveMenuUI
extends Control
## Mobile-friendly Save/Load & System overlay with 48x48+ touch targets,
## save summary display, manual save/load/reset actions, and battle auto-hide.

const MIN_TOUCH_SIZE: Vector2 = Vector2(48.0, 48.0)

@export var player: PlayerController = null

@onready var system_toggle_button: Button = %SystemToggleButton
@onready var save_window: Control = %SaveWindow
@onready var dimmer: ColorRect = %Dimmer
@onready var window_panel: PanelContainer = %WindowPanel
@onready var summary_label: Label = %SummaryLabel
@onready var feedback_label: Label = %FeedbackLabel
@onready var manual_save_button: Button = %ManualSaveButton
@onready var load_save_button: Button = %LoadSaveButton
@onready var new_game_button: Button = %NewGameButton
@onready var close_button: Button = %CloseButton


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if save_window != null:
		save_window.visible = false
		save_window.mouse_filter = Control.MOUSE_FILTER_STOP
	if dimmer != null:
		dimmer.mouse_filter = Control.MOUSE_FILTER_STOP
	if window_panel != null:
		window_panel.mouse_filter = Control.MOUSE_FILTER_STOP

	if system_toggle_button != null:
		system_toggle_button.mouse_filter = Control.MOUSE_FILTER_STOP
		_enforce_min_button_size(system_toggle_button)
		if not system_toggle_button.pressed.is_connected(_on_system_toggle_pressed):
			system_toggle_button.pressed.connect(_on_system_toggle_pressed)

	_enforce_min_button_size(manual_save_button)
	_enforce_min_button_size(load_save_button)
	_enforce_min_button_size(new_game_button)
	_enforce_min_button_size(close_button)

	if manual_save_button != null and not manual_save_button.pressed.is_connected(_on_manual_save_pressed):
		manual_save_button.pressed.connect(_on_manual_save_pressed)
	if load_save_button != null and not load_save_button.pressed.is_connected(_on_load_save_pressed):
		load_save_button.pressed.connect(_on_load_save_pressed)
	if new_game_button != null and not new_game_button.pressed.is_connected(_on_new_game_pressed):
		new_game_button.pressed.connect(_on_new_game_pressed)
	if close_button != null and not close_button.pressed.is_connected(_on_close_pressed):
		close_button.pressed.connect(_on_close_pressed)

	if EventBus != null:
		if not EventBus.battle_started.is_connected(_on_battle_started):
			EventBus.battle_started.connect(_on_battle_started)
		if not EventBus.battle_ended.is_connected(_on_battle_ended):
			EventBus.battle_ended.connect(_on_battle_ended)
		if not EventBus.game_saved.is_connected(_on_game_saved):
			EventBus.game_saved.connect(_on_game_saved)
		if not EventBus.game_loaded.is_connected(_on_game_loaded):
			EventBus.game_loaded.connect(_on_game_loaded)

	_set_feedback("", false)
	refresh_summary()


func _unhandled_input(event: InputEvent) -> void:
	if save_window == null or not save_window.visible:
		return
	if event is InputEventScreenTouch or event is InputEventScreenDrag or event is InputEventMouseButton:
		var viewport: Viewport = get_viewport()
		if viewport != null:
			viewport.set_input_as_handled()


## Opens or closes the Save/Load overlay window and refreshes summary when opened.
func set_window_open(is_open: bool) -> void:
	if save_window == null:
		return
	save_window.visible = is_open
	if is_open:
		_set_feedback("", false)
		refresh_summary()


## Refreshes the save metadata summary and load button availability from SaveManager.
func refresh_summary() -> void:
	if summary_label == null:
		return
	if SaveManager == null:
		summary_label.text = "Kayıt yöneticisi hazır değil."
		if load_save_button != null:
			load_save_button.disabled = true
		return

	var has_file: bool = SaveManager.has_save()
	var summary: Dictionary = SaveManager.get_save_summary()
	var exists: bool = bool(summary.get("exists", has_file))
	var valid: bool = bool(summary.get("valid", false))

	if not exists:
		summary_label.text = "Henüz kayıt dosyası yok."
		if load_save_button != null:
			load_save_button.disabled = true
		return

	if not valid:
		summary_label.text = "Kayıt dosyası geçersiz veya bozuk."
		if load_save_button != null:
			load_save_button.disabled = true
		return

	var level: int = int(summary.get("level", 1))
	var gold: int = int(summary.get("gold", 0))
	var timestamp: String = str(summary.get("timestamp", "-"))
	var zone_path: String = str(summary.get("zone_path", ""))
	var zone_name: String = zone_path.get_file().get_basename() if not zone_path.is_empty() else "Bilinmiyor"

	summary_label.text = "Seviye: %d  |  Altın: %d\nKayıt Tarihi: %s\nBölge: %s" % [
		level,
		gold,
		timestamp,
		zone_name,
	]
	if load_save_button != null:
		load_save_button.disabled = false


func _on_system_toggle_pressed() -> void:
	if save_window == null:
		return
	set_window_open(not save_window.visible)


func _on_close_pressed() -> void:
	set_window_open(false)


func _on_manual_save_pressed() -> void:
	if SaveManager == null:
		_set_feedback("Kayıt yöneticisi bulunamadı.", true)
		return
	if SaveManager.save_game():
		_set_feedback("Oyun kaydedildi.", false)
	else:
		_set_feedback("Oyun kaydedilemedi!", true)
	refresh_summary()


func _on_load_save_pressed() -> void:
	if SaveManager == null:
		_set_feedback("Kayıt yöneticisi bulunamadı.", true)
		return
	if not SaveManager.has_save():
		_set_feedback("Henüz kayıt dosyası yok.", true)
		refresh_summary()
		return
	if SaveManager.load_game():
		_set_feedback("Kayıt yüklendi.", false)
	else:
		_set_feedback("Kayıt yüklenemedi!", true)
	refresh_summary()


func _on_new_game_pressed() -> void:
	if SaveManager == null:
		_set_feedback("Kayıt yöneticisi bulunamadı.", true)
		return
	if SaveManager.reset_to_new_game():
		_set_feedback("Yeni oyun başlatıldı.", false)
	else:
		_set_feedback("Yeni oyun başlatılamadı!", true)
	refresh_summary()


func _on_battle_started(_snapshot: Dictionary) -> void:
	set_window_open(false)
	visible = false


func _on_battle_ended(_is_victory: bool) -> void:
	set_window_open(false)
	visible = true


func _on_game_saved(_save_path: String) -> void:
	refresh_summary()


func _on_game_loaded(_save_path: String) -> void:
	refresh_summary()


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

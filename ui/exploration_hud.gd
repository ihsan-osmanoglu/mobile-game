class_name ExplorationHUD
extends Control
## Compact non-combat HUD in the top-left corner displaying Level, Gold,
## and live HP / MP bars during city and hunting-zone exploration.

@export var player: PlayerController = null

@onready var level_label: Label = %LevelLabel
@onready var gold_label: Label = %GoldLabel
@onready var hp_bar: ProgressBar = %HpBar
@onready var hp_label: Label = %HpLabel
@onready var mp_bar: ProgressBar = %MpBar
@onready var mp_label: Label = %MpLabel

var _character_state: CharacterState = null


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE

	if EventBus != null:
		if not EventBus.battle_started.is_connected(_on_battle_started):
			EventBus.battle_started.connect(_on_battle_started)
		if not EventBus.battle_ended.is_connected(_on_battle_ended):
			EventBus.battle_ended.connect(_on_battle_ended)
		if not EventBus.stats_updated.is_connected(refresh_hud):
			EventBus.stats_updated.connect(refresh_hud)
		if not EventBus.equipment_changed.is_connected(refresh_hud):
			EventBus.equipment_changed.connect(refresh_hud)
		if not EventBus.inventory_updated.is_connected(refresh_hud):
			EventBus.inventory_updated.connect(refresh_hud)
		if not EventBus.gold_updated.is_connected(_on_gold_updated):
			EventBus.gold_updated.connect(_on_gold_updated)
		if not EventBus.zone_change_requested.is_connected(_on_zone_change_requested):
			EventBus.zone_change_requested.connect(_on_zone_change_requested)
		if not EventBus.game_loaded.is_connected(_on_game_loaded):
			EventBus.game_loaded.connect(_on_game_loaded)

	if player != null and player.character_state != null:
		set_character_state(player.character_state)
	else:
		refresh_hud()


## Binds a CharacterState instance to this HUD and refreshes all bars and labels.
func set_character_state(state: CharacterState) -> void:
	_character_state = state
	refresh_hud()


## Updates Level, Gold, HP bar, and MP bar from the bound CharacterState.
func refresh_hud() -> void:
	if _character_state == null and player != null:
		_character_state = player.character_state

	if _character_state == null:
		if level_label != null:
			level_label.text = "Lv.1"
		if gold_label != null:
			gold_label.text = "Altın: 0"
		if hp_bar != null:
			hp_bar.max_value = 100.0
			hp_bar.value = 100.0
		if hp_label != null:
			hp_label.text = "HP: 100 / 100"
		if mp_bar != null:
			mp_bar.max_value = 50.0
			mp_bar.value = 50.0
		if mp_label != null:
			mp_label.text = "MP: 50 / 50"
		return

	var max_hp: int = maxi(1, BattleCalculator.get_player_max_hp(_character_state))
	var max_mp: int = maxi(1, BattleCalculator.get_player_max_mana(_character_state))
	var cur_hp: int = clampi(_character_state.current_hp, 0, max_hp)
	var cur_mp: int = clampi(_character_state.current_mana, 0, max_mp)

	if level_label != null:
		level_label.text = "Lv.%d" % _character_state.level
	if gold_label != null:
		gold_label.text = "Altın: %d" % _character_state.gold

	if hp_bar != null:
		hp_bar.max_value = float(max_hp)
		hp_bar.value = float(cur_hp)
	if hp_label != null:
		hp_label.text = "HP: %d / %d" % [cur_hp, max_hp]

	if mp_bar != null:
		mp_bar.max_value = float(max_mp)
		mp_bar.value = float(cur_mp)
	if mp_label != null:
		mp_label.text = "MP: %d / %d" % [cur_mp, max_mp]


func _on_battle_started(_snapshot: Dictionary) -> void:
	visible = false


func _on_battle_ended(_is_victory: bool) -> void:
	visible = true
	refresh_hud()


func _on_zone_change_requested(_target_scene_path: String, _spawn_point_name: String) -> void:
	refresh_hud()


func _on_gold_updated(_new_gold: int) -> void:
	refresh_hud()


func _on_game_loaded(_save_path: String) -> void:
	if player != null:
		_character_state = player.character_state
	refresh_hud()

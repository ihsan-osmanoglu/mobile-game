extends Node
## Autoload singleton managing JSON save/load persistence (`user://savegame.json`),
## resource resolution, new-game resets, and EventBus auto-save hooks.

const SAVE_PATH: String = "user://savegame.json"
const SAVE_VERSION: int = 1
const SAFE_CITY_SCENE: String = "res://world/city/city_square.tscn"
const DEFAULT_SPAWN_POS: Vector2 = Vector2(640.0, 360.0)

const ITEM_SCAN_DIRS: Array[String] = [
	"res://data/test_items",
	"res://data/items",
]
const SKILL_SCAN_DIRS: Array[String] = [
	"res://data/skills",
	"res://data/test_skills",
]

var _bound_state: CharacterState = null
var _in_battle: bool = false
var _current_zone_path: String = SAFE_CITY_SCENE
var _is_loading: bool = false
var _last_known_level: int = 1

var _caches_built: bool = false
var _template_cache: Dictionary = {}
var _skill_cache: Dictionary = {}


func _ready() -> void:
	if EventBus == null:
		return
	if not EventBus.battle_started.is_connected(_on_battle_started):
		EventBus.battle_started.connect(_on_battle_started)
	if not EventBus.battle_ended.is_connected(_on_battle_ended):
		EventBus.battle_ended.connect(_on_battle_ended)
	if not EventBus.level_up_achieved.is_connected(_on_level_up_achieved):
		EventBus.level_up_achieved.connect(_on_level_up_achieved)
	if not EventBus.stats_updated.is_connected(_on_stats_updated):
		EventBus.stats_updated.connect(_on_stats_updated)
	if not EventBus.blacksmith_action_completed.is_connected(_on_blacksmith_action_completed):
		EventBus.blacksmith_action_completed.connect(_on_blacksmith_action_completed)
	if not EventBus.zone_loaded.is_connected(_on_zone_loaded):
		EventBus.zone_loaded.connect(_on_zone_loaded)


## Binds a CharacterState directly for headless tests or contexts without a PlayerController in tree.
func bind_character_state(state: CharacterState) -> void:
	_bound_state = state
	if state != null:
		_last_known_level = state.level


## Returns the active PlayerController from the `"player"` group in the SceneTree, or null.
func get_active_player() -> PlayerController:
	var tree: SceneTree = get_tree()
	if tree == null:
		return null
	var node: Node = tree.get_first_node_in_group(&"player")
	if node is PlayerController:
		return node as PlayerController
	return null


## Returns the active CharacterState, preferring `player.character_state` over `_bound_state`.
func get_active_character_state() -> CharacterState:
	var player: PlayerController = get_active_player()
	if player != null and player.character_state != null:
		return player.character_state
	return _bound_state


## Returns true if `path` exists and parses into a valid save Dictionary with version and character data.
func has_save(path: String = SAVE_PATH) -> bool:
	if path.is_empty() or not FileAccess.file_exists(path):
		return false
	return not _read_and_validate_save(path).is_empty()


## Reads `path` and returns summary metadata:
## `{"exists": bool, "valid": bool, "level": int, "gold": int, "timestamp": String, "zone_path": String}`.
func get_save_summary(path: String = SAVE_PATH) -> Dictionary:
	var exists: bool = not path.is_empty() and FileAccess.file_exists(path)
	if not exists:
		return {
			"exists": false,
			"valid": false,
			"level": 0,
			"gold": 0,
			"timestamp": "",
			"zone_path": "",
		}

	var parsed: Dictionary = _read_and_validate_save(path)
	if parsed.is_empty():
		return {
			"exists": true,
			"valid": false,
			"level": 0,
			"gold": 0,
			"timestamp": "",
			"zone_path": "",
		}

	var char_dict: Dictionary = parsed.get("character", {}) as Dictionary
	var world_dict: Dictionary = parsed.get("world", {}) as Dictionary
	var zone_path: String = SAFE_CITY_SCENE
	var raw_zone: Variant = world_dict.get("scene_path", SAFE_CITY_SCENE)
	if raw_zone is String and not (raw_zone as String).strip_edges().is_empty():
		zone_path = (raw_zone as String).strip_edges()

	return {
		"exists": true,
		"valid": true,
		"level": maxi(1, _read_int(char_dict, "level", 1)),
		"gold": maxi(0, _read_int(char_dict, "gold", 0)),
		"timestamp": str(parsed.get("timestamp", "")),
		"zone_path": zone_path,
	}


## Serializes active character and world state to `path` as JSON. Returns true on success.
func save_game(path: String = SAVE_PATH) -> bool:
	if path.is_empty():
		return false
	var state: CharacterState = get_active_character_state()
	if state == null:
		return false

	var player: PlayerController = get_active_player()
	var world_manager: WorldManager = _get_world_manager()

	var zone_path: String = SAFE_CITY_SCENE
	var pos: Vector2 = DEFAULT_SPAWN_POS
	if not _in_battle:
		if world_manager != null and not world_manager.current_zone_path.is_empty():
			zone_path = world_manager.current_zone_path
		elif not _current_zone_path.is_empty():
			zone_path = _current_zone_path
		if player != null:
			pos = player.global_position

	var payload: Dictionary = {
		"save_version": SAVE_VERSION,
		"timestamp": Time.get_datetime_string_from_system(false, true),
		"character": state.to_dict(),
		"world": {
			"scene_path": zone_path,
			"position": {
				"x": pos.x,
				"y": pos.y,
			},
		},
	}

	var json_text: String = JSON.stringify(payload, "\t")
	var abs_dir: String = ProjectSettings.globalize_path(path).get_base_dir()
	if not abs_dir.is_empty() and not DirAccess.dir_exists_absolute(abs_dir):
		DirAccess.make_dir_recursive_absolute(abs_dir)

	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		push_warning("SaveManager: failed to open '%s' for writing (err=%d)." % [path, FileAccess.get_open_error()])
		return false

	file.store_string(json_text)
	file.close()

	_last_known_level = state.level
	if EventBus != null:
		EventBus.game_saved.emit(path)
	return true


## Loads saved JSON from `path`, restores CharacterState & world location, and notifies all systems.
## Returns false cleanly without crashing if the file is missing or corrupt.
func load_game(path: String = SAVE_PATH) -> bool:
	var player: PlayerController = get_active_player()
	var parsed: Dictionary = _read_and_validate_save(path)
	if parsed.is_empty():
		_ensure_player_starter_fallback(player)
		return false

	_ensure_resource_caches()
	_is_loading = true

	var char_dict: Dictionary = parsed.get("character", {}) as Dictionary
	var loaded: CharacterState = CharacterState.from_dict(
		char_dict,
		Callable(self, "_resolve_template"),
		Callable(self, "_resolve_skill")
	)
	loaded.recalculate_derived_stats(false)

	_bound_state = loaded
	_last_known_level = loaded.level

	if player != null:
		player.apply_character_state(loaded)

	var world_dict: Dictionary = parsed.get("world", {}) as Dictionary
	var saved_scene_path: String = SAFE_CITY_SCENE
	var raw_scene: Variant = world_dict.get("scene_path", SAFE_CITY_SCENE)
	if raw_scene is String:
		var candidate: String = (raw_scene as String).strip_edges()
		if not candidate.is_empty() and ResourceLoader.exists(candidate):
			saved_scene_path = candidate

	var saved_pos: Vector2 = DEFAULT_SPAWN_POS
	var raw_pos: Variant = world_dict.get("position", {})
	if raw_pos is Dictionary:
		var pos_dict: Dictionary = raw_pos as Dictionary
		var rx: Variant = pos_dict.get("x", DEFAULT_SPAWN_POS.x)
		var ry: Variant = pos_dict.get("y", DEFAULT_SPAWN_POS.y)
		if (rx is int or rx is float) and (ry is int or ry is float):
			saved_pos = Vector2(float(rx), float(ry))

	_current_zone_path = saved_scene_path
	var world_manager: WorldManager = _get_world_manager()
	if world_manager != null:
		world_manager.load_zone_at_position(saved_scene_path, saved_pos)
	elif player != null:
		player.set_spawn_position(saved_pos)

	_emit_full_state_refresh(loaded.gold, path)
	_is_loading = false
	return true


## Deletes the save file at `path` safely if it exists. Returns true if removed.
func delete_save(path: String = SAVE_PATH) -> bool:
	if path.is_empty() or not FileAccess.file_exists(path):
		return false
	var abs_path: String = ProjectSettings.globalize_path(path)
	return DirAccess.remove_absolute(abs_path) == OK


## Deletes existing save, initializes fresh CharacterState with StarterGear, resets world to City Square.
func reset_to_new_game(path: String = SAVE_PATH) -> bool:
	_is_loading = true
	if not path.is_empty() and FileAccess.file_exists(path):
		if not delete_save(path):
			_is_loading = false
			return false

	var fresh := CharacterState.new()
	StarterGear.populate_test_items(fresh)
	_bound_state = fresh
	_last_known_level = fresh.level
	_in_battle = false
	_current_zone_path = SAFE_CITY_SCENE

	var player: PlayerController = get_active_player()
	if player != null:
		player.apply_character_state(fresh)

	var world_manager: WorldManager = _get_world_manager()
	if world_manager != null:
		world_manager.load_zone(SAFE_CITY_SCENE, WorldManager.DEFAULT_SPAWN_NAME)
	elif player != null:
		player.set_spawn_position(DEFAULT_SPAWN_POS)

	_emit_full_state_refresh(fresh.gold, path)
	_is_loading = false
	return true


func _emit_full_state_refresh(gold_amount: int, save_path: String) -> void:
	if EventBus == null:
		return
	EventBus.inventory_updated.emit()
	EventBus.equipment_changed.emit()
	EventBus.stats_updated.emit()
	EventBus.skills_updated.emit()
	EventBus.gold_updated.emit(gold_amount)
	EventBus.game_loaded.emit(save_path)


func _read_and_validate_save(path: String) -> Dictionary:
	if path.is_empty() or not FileAccess.file_exists(path):
		return {}
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {}
	var raw_text: String = file.get_as_text()
	file.close()
	if raw_text.strip_edges().is_empty():
		return {}

	var json := JSON.new()
	if json.parse(raw_text) != OK:
		return {}
	if not (json.data is Dictionary):
		return {}
	var data: Dictionary = json.data as Dictionary
	if not data.has("save_version") or not data.has("character"):
		return {}
	if not (data.get("character") is Dictionary):
		return {}
	return data


func _ensure_player_starter_fallback(player: PlayerController) -> void:
	if player == null:
		return
	if player.character_state == null:
		var fresh := CharacterState.new()
		StarterGear.populate_test_items(fresh)
		player.apply_character_state(fresh)
		_bound_state = fresh
		_last_known_level = fresh.level
	elif _is_state_uninitialized(player.character_state):
		StarterGear.populate_test_items(player.character_state)
		player.apply_character_state(player.character_state)


func _is_state_uninitialized(state: CharacterState) -> bool:
	if state == null:
		return true
	if state.level != 1 or state.gold != 0 or state.current_xp != 0:
		return false
	if not state.necklaces.is_empty() or not state.rings.is_empty() or not state.equipped_active_skills.is_empty():
		return false
	for slot_key: String in CharacterState.ARMOR_SLOT_KEYS:
		if state.armor_slots.get(slot_key, null) != null:
			return false
	for hand: String in CharacterState.WEAPON_SLOT_KEYS:
		if state.weapon_slots.get(hand, null) != null:
			return false
	if state.inventory != null:
		for item: ItemInstance in state.inventory.slots:
			if item != null:
				return false
	return true


func _get_world_manager() -> WorldManager:
	var tree: SceneTree = get_tree()
	if tree == null:
		return null
	var grouped: Node = tree.get_first_node_in_group(&"world_manager")
	if grouped is WorldManager:
		return grouped as WorldManager
	if tree.current_scene != null:
		for child: Node in tree.current_scene.get_children():
			if child is WorldManager:
				return child as WorldManager
	return null


func _ensure_resource_caches() -> void:
	if _caches_built:
		return
	_caches_built = true
	for dir_path: String in ITEM_SCAN_DIRS:
		_scan_dir_for_resources(dir_path, true)
	for dir_path: String in SKILL_SCAN_DIRS:
		_scan_dir_for_resources(dir_path, false)


func _scan_dir_for_resources(dir_path: String, is_item_dir: bool) -> void:
	var dir: DirAccess = DirAccess.open(dir_path)
	if dir == null:
		return
	dir.list_dir_begin()
	var file_name: String = dir.get_next()
	while not file_name.is_empty():
		if file_name != "." and file_name != "..":
			var full_path: String = dir_path.path_join(file_name)
			if dir.current_is_dir():
				_scan_dir_for_resources(full_path, is_item_dir)
			else:
				var clean_name: String = file_name
				if clean_name.ends_with(".remap"):
					clean_name = clean_name.trim_suffix(".remap")
				if clean_name.ends_with(".tres") or clean_name.ends_with(".res"):
					var load_path: String = dir_path.path_join(clean_name)
					if ResourceLoader.exists(load_path):
						var res: Resource = ResourceLoader.load(load_path)
						if is_item_dir and res is ItemTemplate:
							var tmpl: ItemTemplate = res as ItemTemplate
							if not tmpl.id.is_empty():
								_template_cache[tmpl.id] = tmpl
						elif not is_item_dir and res is SkillData:
							var skill: SkillData = res as SkillData
							if not skill.id.is_empty():
								_skill_cache[skill.id] = skill
		file_name = dir.get_next()
	dir.list_dir_end()


func _resolve_template(template_id: String) -> ItemTemplate:
	_ensure_resource_caches()
	return _template_cache.get(template_id, null) as ItemTemplate


func _resolve_skill(skill_id: String) -> SkillData:
	_ensure_resource_caches()
	return _skill_cache.get(skill_id, null) as SkillData


static func _read_int(data: Dictionary, key: String, default_value: int) -> int:
	if not data.has(key):
		return default_value
	var val: Variant = data[key]
	if val is int or val is float:
		return int(val)
	return default_value


func _on_battle_started(_snapshot: Dictionary) -> void:
	_in_battle = true


func _on_battle_ended(is_victory: bool) -> void:
	_in_battle = false
	if not _is_loading and is_victory:
		save_game()


func _on_level_up_achieved(_new_level: int) -> void:
	if not _is_loading:
		save_game()


func _on_stats_updated() -> void:
	if _is_loading:
		return
	var state: CharacterState = get_active_character_state()
	if state != null and state.level > _last_known_level:
		_last_known_level = state.level
		save_game()


func _on_blacksmith_action_completed(_action_name: String) -> void:
	if not _is_loading:
		save_game()


func _on_zone_loaded(scene_path: String) -> void:
	if not scene_path.is_empty():
		_current_zone_path = scene_path
	if not _is_loading and scene_path.begins_with("res://world/city/"):
		save_game()

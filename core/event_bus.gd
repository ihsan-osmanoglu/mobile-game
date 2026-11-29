extends Node
## Global signal hub for decoupled cross-system events.
## Registered as the `EventBus` autoload singleton.

## Emitted when a portal or system requests transitioning to another zone scene.
signal zone_change_requested(target_scene_path: String, spawn_point_name: String)

## Emitted when the player sets a new click/tap movement target in world space.
signal player_moved_to(target_pos: Vector2)

## Emitted when inventory slot contents or quantities change.
signal inventory_updated()

## Emitted when equipped armor, weapons, necklaces, or rings change.
signal equipment_changed()

## Emitted when character stats, level, or derived attributes update.
signal stats_updated()

## Emitted when skill unlocks or active skill loadout change.
signal skills_updated()

## Emitted when a world trigger or monster initiates combat.
signal battle_requested(enemies: Array[Dictionary], player_initiated: bool)

## Emitted when a battle session begins with an initial state snapshot.
signal battle_started(snapshot: Dictionary)

## Emitted when turn state or round number changes during battle.
signal battle_turn_changed(turn_state: int, round_number: int, snapshot: Dictionary)

## Emitted when a battle finishes in victory or defeat.
signal battle_ended(is_victory: bool)

## Emitted whenever a combat action appends a log entry.
signal combat_log_updated(message: String)

## Emitted when combat actions trigger visual animations and floating numbers.
signal battle_action_visual(action_data: Dictionary)

## Emitted when battle concludes and awaits player confirmation on the result overlay.
signal battle_result_ready(is_victory: bool, summary: String)

## Emitted when the active enemy target slot changes in battle.
signal battle_target_selected(target_index: int)

## Emitted when the player interacts with the Blacksmith/Merchant NPC.
signal blacksmith_interaction_started(tab_mode: String)

## Emitted when the player's gold amount changes.
signal gold_updated(new_gold: int)

## Emitted after game state is successfully saved to disk.
signal game_saved(save_path: String)

## Emitted after game state is loaded or reset to a new game.
signal game_loaded(save_path: String)

## Emitted when a blacksmith upgrade, enchant, or fusion succeeds.
signal blacksmith_action_completed(action_name: String)

## Emitted when a character advances to a higher level.
signal level_up_achieved(new_level: int)

## Emitted when WorldManager finishes loading and adding a zone scene.
signal zone_loaded(scene_path: String)

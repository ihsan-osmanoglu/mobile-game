class_name MonsterData
extends Resource
## Static monster definition resource covering overworld AI, combat stats, and loot drops.

@export var id: String = ""
@export var monster_name: String = ""
@export var level: int = 1
@export var is_aggressive: bool = false
@export var aggro_radius: float = 180.0
@export var move_speed: float = 110.0
@export var max_hp: int = 30
@export var physical_attack: int = 5
@export var magic_attack: int = 0
@export var physical_defense: int = 1
@export var magic_resistance: int = 0
@export_enum("PHYSICAL", "MAGIC") var damage_type: String = "PHYSICAL"
@export var xp_reward: int = 10
@export var gold_reward: int = 5
## Each entry: {"item": ItemTemplate, "chance": float (0.0..100.0), optional "quantity": int}
@export var drop_table: Array[Dictionary] = []
@export var visual_color: Color = Color(0.8, 0.8, 0.8, 1.0)


func to_battle_dict() -> Dictionary:
	return {
		"monster_id": id,
		"name": monster_name if not monster_name.is_empty() else "Canavar",
		"level": level,
		"hp": max_hp,
		"max_hp": max_hp,
		"attack": physical_attack,
		"magic_attack": magic_attack,
		"phys_def": physical_defense,
		"magic_res": magic_resistance,
		"damage_type": damage_type,
		"xp_reward": xp_reward,
		"gold_reward": gold_reward,
		"drop_table": drop_table.duplicate(true),
		"visual_color": visual_color,
	}

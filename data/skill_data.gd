class_name SkillData
extends Resource
## Static skill definition resource used in character class trees and combat.

enum DamageType { PHYSICAL, MAGIC }
enum TargetType { SINGLE, AOE }

@export var id: String = ""
@export var display_name: String = ""
@export_multiline var description: String = ""
@export var mana_cost: int = 0
@export var damage_type: DamageType = DamageType.PHYSICAL
@export var target_type: TargetType = TargetType.SINGLE
@export var power_multiplier: float = 1.0
@export var flat_bonus_damage: int = 0
@export var required_level: int = 1
@export var branch_name: String = ""
@export var prerequisite_ids: Array[String] = []

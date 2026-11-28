class_name CharacterClassData
extends Resource
## Static starting class template defining base attributes, resources, and skills.

@export var id: String = ""
@export var display_name: String = ""
@export_multiline var lore_summary: String = ""

@export_group("Base Stats")
@export var base_str: int = 10
@export var base_int: int = 10
@export var base_vit: int = 10
@export var base_def: int = 10

@export_group("Vitals")
@export var base_hp: int = 100
@export var base_mana: int = 50
@export var mana_regen_per_round: int = 5

@export_group("Skills")
@export var starting_skills: Array[SkillData] = []

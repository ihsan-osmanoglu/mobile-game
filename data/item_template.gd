class_name ItemTemplate
extends Resource
## Static item definition resource for equipment, consumables, and materials.

enum ItemType { ARMOR, WEAPON_1H, WEAPON_2H, NECKLACE, RING, POTION, MATERIAL }
enum ArmorSlot { NONE, HELMET, CHEST, PANTS, BOOTS, SHOULDER_L, SHOULDER_R, BRACER_L, BRACER_R }
enum SizeClass { SMALL, MEDIUM, LARGE }

const STACK_LIMIT_SMALL: int = 25
const STACK_LIMIT_MEDIUM: int = 15
const STACK_LIMIT_LARGE: int = 5

@export var id: String = ""
@export var display_name: String = ""
@export var item_type: ItemType = ItemType.MATERIAL
@export var armor_slot: ArmorSlot = ArmorSlot.NONE
@export var size_class: SizeClass = SizeClass.SMALL
@export var required_level: int = 1
@export var max_upgrade_level: int = 9

@export_group("Stat Bonuses")
@export var bonus_str: int = 0
@export var bonus_int: int = 0
@export var bonus_vit: int = 0
@export var bonus_def: int = 0

@export_group("Combat & Consumable")
@export var base_attack: int = 0
@export var base_magic_attack: int = 0
@export var base_block: int = 0
@export var heal_hp: int = 0
@export var restore_mana: int = 0

@export_group("Economy")
@export var sell_price: int = 0

@export_group("Visuals")
@export var icon_texture: Texture2D = null
@export var equip_texture: Texture2D = null
@export var visual_color: Color = Color.WHITE


func get_max_stack() -> int:
	match size_class:
		SizeClass.SMALL:
			return STACK_LIMIT_SMALL
		SizeClass.MEDIUM:
			return STACK_LIMIT_MEDIUM
		SizeClass.LARGE:
			return STACK_LIMIT_LARGE
	return STACK_LIMIT_SMALL


func get_max_upgrade_level() -> int:
	return mini(9, maxi(0, max_upgrade_level))

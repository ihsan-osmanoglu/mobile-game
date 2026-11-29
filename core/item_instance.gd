class_name ItemInstance
extends RefCounted
## Pure runtime representation of an item stack or unique equipment piece.
## Decoupled from Scene/Node classes for headless validation and serialization.

const MAX_UPGRADE_LEVEL: int = 9

var template: ItemTemplate = null
var template_id: String = ""
var quantity: int = 1
var upgrade_level: int = 0:
	set(value):
		var cap: int = MAX_UPGRADE_LEVEL
		if template != null:
			cap = mini(MAX_UPGRADE_LEVEL, template.get_max_upgrade_level())
		upgrade_level = clampi(value, 0, cap)

var _bonus_stats: Dictionary = {}

## Primary enchant/bonus stat dictionary (synchronized with `enchant_bonuses`).
var bonus_stats: Dictionary:
	get:
		return _bonus_stats
	set(value):
		_bonus_stats = _sanitize_enchant_bonuses(value)

## Backward-compatible alias for `bonus_stats`.
var enchant_bonuses: Dictionary:
	get:
		return _bonus_stats
	set(value):
		_bonus_stats = _sanitize_enchant_bonuses(value)


func _init(
	p_template: ItemTemplate = null,
	p_quantity: int = 1,
	p_upgrade_level: int = 0,
	p_enchant_bonuses: Dictionary = {}
) -> void:
	template = p_template
	template_id = p_template.id if p_template != null else ""
	quantity = maxi(1, p_quantity)
	upgrade_level = p_upgrade_level
	_bonus_stats = _sanitize_enchant_bonuses(p_enchant_bonuses)


## Returns the maximum stack size allowed for this item instance.
func get_max_stack() -> int:
	if template != null:
		return maxi(1, template.get_max_stack())
	return 1


## Returns true if this instance can stack onto or merge with `other`.
func can_stack_with(other: ItemInstance) -> bool:
	if other == null:
		return false
	if template_id.is_empty() or other.template_id.is_empty():
		return false
	if template_id != other.template_id:
		return false
	if upgrade_level != other.upgrade_level:
		return false
	if enchant_bonuses != other.enchant_bonuses:
		return false
	return get_max_stack() > 1 and other.get_max_stack() > 1


## Splits `amount` units into a new ItemInstance, decrementing this stack.
## Returns null if `amount` is invalid (<= 0 or >= quantity).
func split_stack(amount: int) -> ItemInstance:
	if amount <= 0 or amount >= quantity:
		return null
	quantity -= amount
	return duplicate_instance(amount)


## Returns a deep copy of this ItemInstance with optional quantity override.
func duplicate_instance(new_quantity: int = -1) -> ItemInstance:
	var target_qty: int = quantity if new_quantity < 0 else maxi(1, new_quantity)
	var copy := ItemInstance.new(template, target_qty, upgrade_level, enchant_bonuses)
	copy.template_id = template_id
	return copy


## Returns the total stat bonus contributed by template, upgrade level, and bonus/enchant stats for `stat_key`.
func get_stat_bonus(stat_key: String) -> int:
	var normalized: String = stat_key.strip_edges().to_lower()
	if not (normalized in ["str", "int", "vit", "def"]):
		return 0
	var total: int = 0
	if template != null:
		var base_val: int = 0
		match normalized:
			"str":
				base_val = template.bonus_str
			"int":
				base_val = template.bonus_int
			"vit":
				base_val = template.bonus_vit
			"def":
				base_val = template.bonus_def
		total += base_val

		if upgrade_level > 0 and _is_upgradeable_type(template.item_type):
			if base_val > 0:
				total += upgrade_level
			elif (
				template.bonus_str <= 0
				and template.bonus_int <= 0
				and template.bonus_vit <= 0
				and template.bonus_def <= 0
				and normalized == _get_primary_stat_for_type(template.item_type)
			):
				total += upgrade_level

	for key: Variant in _bonus_stats.keys():
		if key is String and (key as String).strip_edges().to_lower() == normalized:
			var val: Variant = _bonus_stats[key]
			if val is int or val is float:
				total += int(val)
	return total


## Returns effective physical attack bonus including upgrade level scaling for weapons.
func get_effective_attack_bonus() -> int:
	if template == null:
		return 0
	var base: int = template.base_attack
	if upgrade_level > 0 and (
		template.item_type == ItemTemplate.ItemType.WEAPON_1H
		or template.item_type == ItemTemplate.ItemType.WEAPON_2H
	):
		return base + upgrade_level * 2
	return base


## Returns effective physical defense/block bonus including upgrade level scaling for armor.
func get_effective_defense_bonus() -> int:
	if template == null:
		return 0
	var base: int = template.base_block
	if upgrade_level > 0 and template.item_type == ItemTemplate.ItemType.ARMOR:
		return base + upgrade_level
	return base


## Serializes this ItemInstance into a JSON-safe Dictionary.
func to_dict() -> Dictionary:
	var serialized_bonuses: Dictionary = _bonus_stats.duplicate(true)
	return {
		"template_id": template_id,
		"resource_path": template.resource_path if template != null else "",
		"quantity": quantity,
		"stack_count": quantity,
		"upgrade_level": upgrade_level,
		"bonus_stats": serialized_bonuses,
		"enchant_bonuses": serialized_bonuses.duplicate(true),
	}


## Reconstructs an ItemInstance from serialized data, validating types and bounds.
static func from_dict(data: Dictionary, template_resolver: Callable = Callable()) -> ItemInstance:
	if data.is_empty():
		return null

	var raw_id: Variant = data.get("template_id", "")
	if not (raw_id is String):
		return null
	var tid: String = (raw_id as String).strip_edges()
	if tid.is_empty():
		return null

	var qty: int = 1
	if data.has("quantity"):
		var raw_qty: Variant = data.get("quantity")
		if not (raw_qty is int or raw_qty is float):
			return null
		qty = int(raw_qty)
		if qty <= 0:
			return null
	elif data.has("stack_count"):
		var raw_stack: Variant = data.get("stack_count")
		if not (raw_stack is int or raw_stack is float):
			return null
		qty = int(raw_stack)
		if qty <= 0:
			return null

	var upg: int = 0
	if data.has("upgrade_level"):
		var raw_upg: Variant = data.get("upgrade_level")
		if not (raw_upg is int or raw_upg is float):
			return null
		upg = clampi(int(raw_upg), 0, MAX_UPGRADE_LEVEL)

	var raw_enchants: Dictionary = {}
	if data.has("bonus_stats"):
		var bonus_variant: Variant = data.get("bonus_stats")
		if not (bonus_variant is Dictionary):
			return null
		raw_enchants = bonus_variant as Dictionary
	if raw_enchants.is_empty() and data.has("enchant_bonuses"):
		var enchant_variant: Variant = data.get("enchant_bonuses")
		if not (enchant_variant is Dictionary):
			return null
		raw_enchants = enchant_variant as Dictionary

	var resolved_template: ItemTemplate = null
	if template_resolver.is_valid():
		var resolved: Variant = template_resolver.call(tid)
		if resolved is ItemTemplate:
			resolved_template = resolved as ItemTemplate

	if resolved_template == null:
		var raw_res_path: Variant = data.get("resource_path", "")
		if raw_res_path is String:
			var res_path: String = (raw_res_path as String).strip_edges()
			if not res_path.is_empty() and ResourceLoader.exists(res_path):
				var loaded_res: Resource = ResourceLoader.load(res_path)
				if loaded_res is ItemTemplate:
					resolved_template = loaded_res as ItemTemplate

	if resolved_template != null:
		upg = mini(upg, mini(MAX_UPGRADE_LEVEL, resolved_template.get_max_upgrade_level()))
		qty = mini(qty, maxi(1, resolved_template.get_max_stack()))

	var instance := ItemInstance.new(resolved_template, qty, upg, raw_enchants)
	instance.template_id = tid
	return instance


static func _is_upgradeable_type(item_type: ItemTemplate.ItemType) -> bool:
	return item_type in [
		ItemTemplate.ItemType.ARMOR,
		ItemTemplate.ItemType.WEAPON_1H,
		ItemTemplate.ItemType.WEAPON_2H,
		ItemTemplate.ItemType.NECKLACE,
		ItemTemplate.ItemType.RING,
	]


static func _get_primary_stat_for_type(item_type: ItemTemplate.ItemType) -> String:
	match item_type:
		ItemTemplate.ItemType.WEAPON_1H, ItemTemplate.ItemType.WEAPON_2H:
			return "str"
		ItemTemplate.ItemType.ARMOR:
			return "def"
		ItemTemplate.ItemType.NECKLACE:
			return "int"
		ItemTemplate.ItemType.RING:
			return "vit"
	return ""


static func _sanitize_enchant_bonuses(raw: Dictionary) -> Dictionary:
	var clean: Dictionary = {}
	for key: Variant in raw.keys():
		if not (key is String):
			continue
		var k: String = (key as String).strip_edges()
		if k.is_empty():
			continue
		var val: Variant = raw[key]
		if val is int or val is float:
			clean[k] = int(val)
	return clean

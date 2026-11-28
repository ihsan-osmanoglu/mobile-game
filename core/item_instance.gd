class_name ItemInstance
extends RefCounted
## Pure runtime representation of an item stack or unique equipment piece.
## Decoupled from Scene/Node classes for headless validation and serialization.

var template: ItemTemplate = null
var template_id: String = ""
var quantity: int = 1
var upgrade_level: int = 0
var enchant_bonuses: Dictionary = {}


func _init(
	p_template: ItemTemplate = null,
	p_quantity: int = 1,
	p_upgrade_level: int = 0,
	p_enchant_bonuses: Dictionary = {}
) -> void:
	template = p_template
	template_id = p_template.id if p_template != null else ""
	quantity = maxi(1, p_quantity)
	upgrade_level = maxi(0, p_upgrade_level)
	enchant_bonuses = _sanitize_enchant_bonuses(p_enchant_bonuses)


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


## Returns the total stat bonus contributed by template and enchantments for `stat_key`.
func get_stat_bonus(stat_key: String) -> int:
	var normalized: String = stat_key.strip_edges().to_lower()
	var total: int = 0
	if template != null:
		match normalized:
			"str":
				total += template.bonus_str
			"int":
				total += template.bonus_int
			"vit":
				total += template.bonus_vit
			"def":
				total += template.bonus_def
	for key: Variant in enchant_bonuses.keys():
		if key is String and (key as String).strip_edges().to_lower() == normalized:
			var val: Variant = enchant_bonuses[key]
			if val is int or val is float:
				total += int(val)
	return total


## Serializes this ItemInstance into a JSON-safe Dictionary.
func to_dict() -> Dictionary:
	return {
		"template_id": template_id,
		"quantity": quantity,
		"upgrade_level": upgrade_level,
		"enchant_bonuses": enchant_bonuses.duplicate(true),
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

	var upg: int = 0
	if data.has("upgrade_level"):
		var raw_upg: Variant = data.get("upgrade_level")
		if not (raw_upg is int or raw_upg is float):
			return null
		upg = maxi(0, int(raw_upg))

	var raw_enchants: Dictionary = {}
	if data.has("enchant_bonuses"):
		var enchant_variant: Variant = data.get("enchant_bonuses")
		if not (enchant_variant is Dictionary):
			return null
		raw_enchants = enchant_variant as Dictionary

	var resolved_template: ItemTemplate = null
	if template_resolver.is_valid():
		var resolved: Variant = template_resolver.call(tid)
		if resolved is ItemTemplate:
			resolved_template = resolved as ItemTemplate

	if resolved_template != null:
		if resolved_template.max_upgrade_level >= 0:
			upg = mini(upg, resolved_template.max_upgrade_level)
		qty = mini(qty, maxi(1, resolved_template.get_max_stack()))

	var instance := ItemInstance.new(resolved_template, qty, upg, raw_enchants)
	instance.template_id = tid
	return instance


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

class_name BlacksmithLogic
extends RefCounted
## Pure static logic for Blacksmith upgrading (+0..+9), enchanting,
## necklace fusion, and merchant buy/sell economy with zero Node dependencies.

const MAX_UPGRADE_LEVEL: int = 9
const UPGRADE_STONE_ID: String = "upgrade_stone"
const ENCHANT_SCROLL_ID: String = "enchant_scroll"
const ENCHANTABLE_STATS: Array[String] = ["str", "int", "vit", "def"]

const SHOP_CATALOG: Array[Dictionary] = [
	{
		"id": "potion_health",
		"name": "Can İksiri",
		"template_path": "res://data/test_items/potion_health.tres",
		"buy_price": 50,
		"sell_price": 20,
	},
	{
		"id": "potion_mana",
		"name": "Mana İksiri",
		"template_path": "res://data/test_items/potion_mana.tres",
		"buy_price": 60,
		"sell_price": 25,
	},
	{
		"id": "upgrade_stone",
		"name": "Yükseltme Taşı",
		"template_path": "res://data/test_items/upgrade_stone.tres",
		"buy_price": 100,
		"sell_price": 25,
	},
	{
		"id": "enchant_scroll",
		"name": "Efsun Kağıdı",
		"template_path": "res://data/test_items/enchant_scroll.tres",
		"buy_price": 150,
		"sell_price": 40,
	},
]

## Tier table keyed by current upgrade level (0..8 -> upgrading to +1..+9).
const UPGRADE_TIERS: Array[Dictionary] = [
	{"gold_cost": 100, "stone_cost": 1, "success_chance": 100.0, "downgrade_chance": 0.0, "destroy_chance": 0.0},
	{"gold_cost": 150, "stone_cost": 1, "success_chance": 90.0, "downgrade_chance": 0.0, "destroy_chance": 0.0},
	{"gold_cost": 220, "stone_cost": 1, "success_chance": 80.0, "downgrade_chance": 0.0, "destroy_chance": 0.0},
	{"gold_cost": 300, "stone_cost": 2, "success_chance": 70.0, "downgrade_chance": 0.0, "destroy_chance": 0.0},
	{"gold_cost": 420, "stone_cost": 2, "success_chance": 60.0, "downgrade_chance": 15.0, "destroy_chance": 0.0},
	{"gold_cost": 560, "stone_cost": 2, "success_chance": 50.0, "downgrade_chance": 25.0, "destroy_chance": 0.0},
	{"gold_cost": 750, "stone_cost": 3, "success_chance": 40.0, "downgrade_chance": 30.0, "destroy_chance": 10.0},
	{"gold_cost": 1000, "stone_cost": 3, "success_chance": 30.0, "downgrade_chance": 35.0, "destroy_chance": 15.0},
	{"gold_cost": 1400, "stone_cost": 4, "success_chance": 20.0, "downgrade_chance": 40.0, "destroy_chance": 25.0},
]


## Returns true if `item` is equipment eligible for further upgrading (< MAX_UPGRADE_LEVEL).
static func is_upgradeable(item: ItemInstance) -> bool:
	if not is_enchantable(item):
		return false
	var item_cap: int = mini(MAX_UPGRADE_LEVEL, item.template.get_max_upgrade_level())
	return item.upgrade_level < item_cap


## Returns true if `item` is an equipment or accessory type (armor, weapons, necklace, ring).
static func is_enchantable(item: ItemInstance) -> bool:
	if item == null or item.template == null:
		return false
	return item.template.item_type in [
		ItemTemplate.ItemType.ARMOR,
		ItemTemplate.ItemType.WEAPON_1H,
		ItemTemplate.ItemType.WEAPON_2H,
		ItemTemplate.ItemType.NECKLACE,
		ItemTemplate.ItemType.RING,
	]


## Returns true if `item` is a necklace.
static func is_necklace(item: ItemInstance) -> bool:
	if item == null or item.template == null:
		return false
	return item.template.item_type == ItemTemplate.ItemType.NECKLACE


## Returns upgrade cost and risk breakdown for advancing from `current_level` to `current_level + 1`.
static func get_upgrade_info(current_level: int) -> Dictionary:
	if current_level < 0 or current_level >= MAX_UPGRADE_LEVEL or current_level >= UPGRADE_TIERS.size():
		return {
			"can_upgrade": false,
			"next_level": clampi(current_level, 0, MAX_UPGRADE_LEVEL),
			"gold_cost": 0,
			"stone_cost": 0,
			"success_chance": 0.0,
			"downgrade_chance": 0.0,
			"destroy_chance": 0.0,
		}
	var tier: Dictionary = UPGRADE_TIERS[current_level]
	return {
		"can_upgrade": true,
		"next_level": current_level + 1,
		"gold_cost": tier["gold_cost"] as int,
		"stone_cost": tier["stone_cost"] as int,
		"success_chance": tier["success_chance"] as float,
		"downgrade_chance": tier["downgrade_chance"] as float,
		"destroy_chance": tier["destroy_chance"] as float,
	}


## Attempts to upgrade the equipment at `state.inventory.slots[slot_index]`.
## Validates gold and upgrade stones atomically before mutating state.
static func attempt_upgrade(
	state: CharacterState,
	slot_index: int,
	rng: RandomNumberGenerator = null
) -> Dictionary:
	if state == null or state.inventory == null:
		return {"ok": false, "outcome": "invalid_state", "reason": "invalid_state", "new_level": 0, "gold_spent": 0, "stones_spent": 0}

	var item: ItemInstance = state.inventory.get_item(slot_index)
	if item == null or item.template == null:
		return {"ok": false, "outcome": "invalid_item", "reason": "empty_slot", "new_level": 0, "gold_spent": 0, "stones_spent": 0}

	if not is_enchantable(item):
		return {"ok": false, "outcome": "not_upgradeable", "reason": "not_upgradeable", "new_level": item.upgrade_level, "gold_spent": 0, "stones_spent": 0}

	if not is_upgradeable(item):
		return {"ok": false, "outcome": "max_level", "reason": "max_upgrade_level_reached", "new_level": item.upgrade_level, "gold_spent": 0, "stones_spent": 0}

	var info: Dictionary = get_upgrade_info(item.upgrade_level)
	if not (info.get("can_upgrade", false) as bool):
		return {"ok": false, "outcome": "max_level", "reason": "cannot_upgrade", "new_level": item.upgrade_level, "gold_spent": 0, "stones_spent": 0}

	var gold_cost: int = info["gold_cost"] as int
	var stone_cost: int = info["stone_cost"] as int
	if state.gold < gold_cost:
		return {"ok": false, "outcome": "insufficient_gold", "reason": "insufficient_gold", "new_level": item.upgrade_level, "gold_spent": 0, "stones_spent": 0}

	if count_item_in_inventory(state.inventory, UPGRADE_STONE_ID) < stone_cost:
		return {"ok": false, "outcome": "insufficient_stones", "reason": "insufficient_stones", "new_level": item.upgrade_level, "gold_spent": 0, "stones_spent": 0}

	var freed_by_stones: int = _count_slots_freed_by_consume(state.inventory, UPGRADE_STONE_ID, stone_cost)
	if item.quantity > 1 and state.inventory.get_free_slot_count() + freed_by_stones < 1:
		return {"ok": false, "outcome": "inventory_full", "reason": "inventory_full", "new_level": item.upgrade_level, "gold_spent": 0, "stones_spent": 0}

	if stone_cost > 0 and not consume_item_from_inventory(state.inventory, UPGRADE_STONE_ID, stone_cost):
		return {"ok": false, "outcome": "insufficient_stones", "reason": "insufficient_stones", "new_level": item.upgrade_level, "gold_spent": 0, "stones_spent": 0}

	state.gold -= gold_cost

	var local_rng: RandomNumberGenerator = rng
	if local_rng == null:
		local_rng = RandomNumberGenerator.new()
		local_rng.randomize()

	var success_chance: float = info["success_chance"] as float
	var destroy_chance: float = info["destroy_chance"] as float
	var downgrade_chance: float = info["downgrade_chance"] as float
	var roll: float = local_rng.randf_range(0.0, 100.0)

	var outcome: String = "unchanged"
	var new_level: int = item.upgrade_level

	if success_chance >= 100.0 or roll < success_chance:
		if item.quantity > 1:
			var unit: ItemInstance = state.inventory.remove_at(slot_index, 1)
			unit.upgrade_level += 1
			new_level = unit.upgrade_level
			state.inventory.add_item(unit)
		else:
			item.upgrade_level += 1
			new_level = item.upgrade_level
		outcome = "success"
	elif destroy_chance > 0.0 and roll < success_chance + destroy_chance:
		state.inventory.remove_at(slot_index, 1)
		new_level = 0
		outcome = "destroyed"
	elif downgrade_chance > 0.0 and roll < success_chance + destroy_chance + downgrade_chance and item.upgrade_level > 0:
		if item.quantity > 1:
			var unit: ItemInstance = state.inventory.remove_at(slot_index, 1)
			unit.upgrade_level -= 1
			new_level = unit.upgrade_level
			state.inventory.add_item(unit)
		else:
			item.upgrade_level -= 1
			new_level = item.upgrade_level
		outcome = "downgrade"
	else:
		outcome = "unchanged"

	state.recalculate_derived_stats(false)
	return {
		"ok": true,
		"outcome": outcome,
		"reason": "",
		"new_level": new_level,
		"gold_spent": gold_cost,
		"stones_spent": stone_cost,
	}


## Returns gold and scroll cost required to enchant `item`.
static func get_enchant_cost(item: ItemInstance) -> Dictionary:
	if item == null:
		return {"gold_cost": 0, "scroll_cost": 0}
	return {
		"gold_cost": 120 + item.upgrade_level * 30,
		"scroll_cost": 1,
	}


## Rolls 1-2 random positive stat bonuses onto `state.inventory.slots[slot_index]`.
static func attempt_enchant(
	state: CharacterState,
	slot_index: int,
	rng: RandomNumberGenerator = null
) -> Dictionary:
	if state == null or state.inventory == null:
		return {"ok": false, "reason": "invalid_state", "bonus_stats": {}, "gold_spent": 0}

	var item: ItemInstance = state.inventory.get_item(slot_index)
	if item == null or item.template == null:
		return {"ok": false, "reason": "empty_slot", "bonus_stats": {}, "gold_spent": 0}

	if not is_enchantable(item):
		return {"ok": false, "reason": "not_enchantable", "bonus_stats": {}, "gold_spent": 0}

	var cost_info: Dictionary = get_enchant_cost(item)
	var gold_cost: int = cost_info["gold_cost"] as int
	var scroll_cost: int = cost_info["scroll_cost"] as int

	if state.gold < gold_cost:
		return {"ok": false, "reason": "insufficient_gold", "bonus_stats": {}, "gold_spent": 0}

	if count_item_in_inventory(state.inventory, ENCHANT_SCROLL_ID) < scroll_cost:
		return {"ok": false, "reason": "insufficient_scrolls", "bonus_stats": {}, "gold_spent": 0}

	var freed_by_scrolls: int = _count_slots_freed_by_consume(state.inventory, ENCHANT_SCROLL_ID, scroll_cost)
	if item.quantity > 1 and state.inventory.get_free_slot_count() + freed_by_scrolls < 1:
		return {"ok": false, "reason": "inventory_full", "bonus_stats": {}, "gold_spent": 0}

	if scroll_cost > 0 and not consume_item_from_inventory(state.inventory, ENCHANT_SCROLL_ID, scroll_cost):
		return {"ok": false, "reason": "insufficient_scrolls", "bonus_stats": {}, "gold_spent": 0}

	state.gold -= gold_cost

	var local_rng: RandomNumberGenerator = rng
	if local_rng == null:
		local_rng = RandomNumberGenerator.new()
		local_rng.randomize()

	var pool: Array[String] = ENCHANTABLE_STATS.duplicate()
	for i: int in range(pool.size() - 1, 0, -1):
		var swap_idx: int = local_rng.randi_range(0, i)
		var tmp: String = pool[i]
		pool[i] = pool[swap_idx]
		pool[swap_idx] = tmp

	var stat_count: int = local_rng.randi_range(1, 2)
	var tier_bonus: int = int(item.upgrade_level / 3)
	var rolled_bonuses: Dictionary = {}
	for i: int in range(stat_count):
		var stat_key: String = pool[i]
		rolled_bonuses[stat_key] = local_rng.randi_range(1, 3) + tier_bonus

	var target_item: ItemInstance = item
	if item.quantity > 1:
		target_item = state.inventory.remove_at(slot_index, 1)
		target_item.bonus_stats = rolled_bonuses
		state.inventory.add_item(target_item)
	else:
		item.bonus_stats = rolled_bonuses
	state.recalculate_derived_stats(false)

	return {
		"ok": true,
		"reason": "",
		"bonus_stats": target_item.bonus_stats.duplicate(true),
		"gold_spent": gold_cost,
	}


## Returns the gold cost required to fuse two matching `necklace` items.
static func get_fusion_cost(necklace: ItemInstance) -> int:
	if necklace == null:
		return 0
	return 200 * (necklace.upgrade_level + 1)


## Validates whether necklaces at `slot_a` and `slot_b` can be fused.
## Supports fusing two stacked necklaces from the same slot when `quantity >= 2`.
static func can_fuse_necklaces(state: CharacterState, slot_a: int, slot_b: int) -> Dictionary:
	if state == null or state.inventory == null:
		return {"ok": false, "reason": "invalid_state", "gold_cost": 0}

	var item_a: ItemInstance = state.inventory.get_item(slot_a)
	var item_b: ItemInstance = state.inventory.get_item(slot_b)
	if item_a == null or item_b == null:
		return {"ok": false, "reason": "empty_slot", "gold_cost": 0}

	if slot_a == slot_b and item_a.quantity < 2:
		return {"ok": false, "reason": "same_slot", "gold_cost": 0}

	if not is_necklace(item_a) or not is_necklace(item_b):
		return {"ok": false, "reason": "not_a_necklace", "gold_cost": 0}

	if item_a.template_id.is_empty() or item_a.template_id != item_b.template_id:
		return {"ok": false, "reason": "template_mismatch", "gold_cost": 0}

	if item_a.upgrade_level != item_b.upgrade_level:
		return {"ok": false, "reason": "level_mismatch", "gold_cost": 0}

	var item_cap: int = mini(MAX_UPGRADE_LEVEL, item_a.template.get_max_upgrade_level())
	if item_a.upgrade_level >= item_cap:
		return {"ok": false, "reason": "max_upgrade_level_reached", "gold_cost": 0}

	var cost: int = get_fusion_cost(item_a)
	if state.gold < cost:
		return {"ok": false, "reason": "insufficient_gold", "gold_cost": cost}

	var freed_slots: int = 0
	if slot_a == slot_b:
		freed_slots = 1 if item_a.quantity == 2 else 0
	else:
		freed_slots = (1 if item_a.quantity <= 1 else 0) + (1 if item_b.quantity <= 1 else 0)

	var preview_result := ItemInstance.new(item_a.template, 1, item_a.upgrade_level + 1, item_a.bonus_stats)
	preview_result.template_id = item_a.template_id
	if not state.inventory.can_fit_items([preview_result], freed_slots):
		return {"ok": false, "reason": "inventory_full", "gold_cost": cost}

	return {"ok": true, "reason": "", "gold_cost": cost}


## Fuses two identical-level necklaces into one +1 higher necklace with merged bonus stats.
static func attempt_necklace_fusion(state: CharacterState, slot_a: int, slot_b: int) -> Dictionary:
	var check: Dictionary = can_fuse_necklaces(state, slot_a, slot_b)
	if not (check.get("ok", false) as bool):
		return {
			"ok": false,
			"reason": check.get("reason", "cannot_fuse") as String,
			"result_item": null,
			"gold_spent": 0,
		}

	var item_a: ItemInstance = state.inventory.get_item(slot_a)
	var item_b: ItemInstance = state.inventory.get_item(slot_b)
	var cost: int = check["gold_cost"] as int
	var base_level: int = item_a.upgrade_level
	var merged_bonuses: Dictionary = _merge_fusion_bonuses(item_a.bonus_stats, item_b.bonus_stats)
	var template_ref: ItemTemplate = item_a.template
	var template_id_ref: String = item_a.template_id

	state.gold -= cost
	if slot_a == slot_b:
		state.inventory.remove_at(slot_a, 2)
	else:
		state.inventory.remove_at(slot_a, 1)
		state.inventory.remove_at(slot_b, 1)

	var new_necklace := ItemInstance.new(template_ref, 1, base_level + 1, merged_bonuses)
	new_necklace.template_id = template_id_ref
	state.inventory.add_item(new_necklace)
	state.recalculate_derived_stats(false)

	return {
		"ok": true,
		"reason": "",
		"result_item": new_necklace,
		"gold_spent": cost,
	}


## Returns unit sell price for `item` using template sell_price or item_type fallback.
static func get_item_sell_price(item: ItemInstance) -> int:
	if item == null or item.template == null:
		return 0
	if item.template.sell_price > 0:
		return item.template.sell_price
	match item.template.item_type:
		ItemTemplate.ItemType.POTION:
			return 15
		ItemTemplate.ItemType.MATERIAL:
			return 20
		ItemTemplate.ItemType.ARMOR, ItemTemplate.ItemType.WEAPON_1H, ItemTemplate.ItemType.WEAPON_2H, ItemTemplate.ItemType.NECKLACE, ItemTemplate.ItemType.RING:
			return 40 + item.upgrade_level * 25
	return 0


## Purchases `quantity` units of `item_id` from SHOP_CATALOG if gold and inventory space allow.
static func buy_shop_item(state: CharacterState, item_id: String, quantity: int = 1) -> Dictionary:
	if state == null or state.inventory == null or quantity <= 0:
		return {"ok": false, "reason": "invalid_request", "gold_spent": 0}

	var entry: Dictionary = _find_catalog_entry(item_id)
	if entry.is_empty():
		return {"ok": false, "reason": "item_not_in_catalog", "gold_spent": 0}

	var unit_price: int = entry["buy_price"] as int
	var total_cost: int = unit_price * quantity
	if state.gold < total_cost:
		return {"ok": false, "reason": "insufficient_gold", "gold_spent": 0}

	var template_path: String = entry["template_path"] as String
	if not ResourceLoader.exists(template_path):
		return {"ok": false, "reason": "missing_template", "gold_spent": 0}

	var loaded: Resource = ResourceLoader.load(template_path)
	if not (loaded is ItemTemplate):
		return {"ok": false, "reason": "invalid_template", "gold_spent": 0}

	var tmpl: ItemTemplate = loaded as ItemTemplate
	var preview := ItemInstance.new(tmpl, quantity)
	if not state.inventory.can_fit_items([preview]):
		return {"ok": false, "reason": "inventory_full", "gold_spent": 0}

	state.gold -= total_cost
	state.inventory.add_item(preview)
	return {"ok": true, "reason": "", "gold_spent": total_cost}


## Sells up to `quantity` units from `state.inventory.slots[slot_index]` and awards gold.
static func sell_inventory_item(state: CharacterState, slot_index: int, quantity: int = 1) -> Dictionary:
	if state == null or state.inventory == null or quantity <= 0:
		return {"ok": false, "reason": "invalid_request", "gold_earned": 0, "quantity_sold": 0}

	var item: ItemInstance = state.inventory.get_item(slot_index)
	if item == null:
		return {"ok": false, "reason": "empty_slot", "gold_earned": 0, "quantity_sold": 0}

	var unit_price: int = get_item_sell_price(item)
	var actual_qty: int = mini(quantity, item.quantity)
	if actual_qty <= 0:
		return {"ok": false, "reason": "invalid_quantity", "gold_earned": 0, "quantity_sold": 0}

	var removed: ItemInstance = state.inventory.remove_at(slot_index, actual_qty)
	if removed == null:
		return {"ok": false, "reason": "remove_failed", "gold_earned": 0, "quantity_sold": 0}

	var gold_earned: int = unit_price * actual_qty
	state.add_gold(gold_earned)
	return {"ok": true, "reason": "", "gold_earned": gold_earned, "quantity_sold": actual_qty}


## Counts total quantity of `template_id` across all slots in `inv`.
static func count_item_in_inventory(inv: InventoryData, template_id: String) -> int:
	if inv == null or template_id.is_empty():
		return 0
	var total: int = 0
	for item: ItemInstance in inv.slots:
		if item != null and item.template_id == template_id:
			total += item.quantity
	return total


## Atomically removes `amount` units of `template_id` from `inv`; returns false without mutating if insufficient.
static func consume_item_from_inventory(inv: InventoryData, template_id: String, amount: int) -> bool:
	if amount <= 0:
		return true
	if inv == null or template_id.is_empty():
		return false
	if count_item_in_inventory(inv, template_id) < amount:
		return false

	var remaining: int = amount
	for i: int in range(inv.slots.size()):
		var item: ItemInstance = inv.slots[i]
		if item == null or item.template_id != template_id:
			continue
		var take: int = mini(remaining, item.quantity)
		inv.remove_at(i, take)
		remaining -= take
		if remaining <= 0:
			return true

	return remaining <= 0


static func _find_catalog_entry(item_id: String) -> Dictionary:
	for entry: Dictionary in SHOP_CATALOG:
		if (entry.get("id", "") as String) == item_id:
			return entry
	return {}


static func _merge_fusion_bonuses(bonuses_a: Dictionary, bonuses_b: Dictionary) -> Dictionary:
	var merged: Dictionary = {}
	for key: Variant in bonuses_a.keys():
		if key is String:
			var k: String = (key as String).strip_edges()
			var val: int = int(bonuses_a[key])
			if not k.is_empty() and val > 0:
				merged[k] = maxi(int(merged.get(k, 0)), val)
	for key: Variant in bonuses_b.keys():
		if key is String:
			var k: String = (key as String).strip_edges()
			var val: int = int(bonuses_b[key])
			if not k.is_empty() and val > 0:
				merged[k] = maxi(int(merged.get(k, 0)), val)
	if not merged.is_empty():
		var first_key: String = str(merged.keys()[0])
		merged[first_key] = int(merged[first_key]) + 1
	return merged


static func _count_slots_freed_by_consume(inv: InventoryData, template_id: String, amount: int) -> int:
	if inv == null or template_id.is_empty() or amount <= 0:
		return 0
	var remaining: int = amount
	var freed: int = 0
	for item: ItemInstance in inv.slots:
		if item == null or item.template_id != template_id:
			continue
		if item.quantity <= remaining:
			freed += 1
		remaining -= mini(remaining, item.quantity)
		if remaining <= 0:
			break
	return freed

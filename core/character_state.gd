class_name CharacterState
extends RefCounted
## Pure runtime character state: level, stats, modular equipment slots,
## accessory limits (5 necklaces, 10 rings), inventory, and serialization.

const MAX_LEVEL: int = 80
const STAT_POINTS_PER_LEVEL: int = 4
const SKILL_POINTS_PER_LEVEL: int = 1
const MAX_NECKLACES: int = 5
const MAX_RINGS: int = 10
const MAX_ACTIVE_SKILLS: int = 10
const STARTER_SKILL_IDS: Array[String] = [
	"power_strike",
	"fireball",
	"whirlwind",
]
const ARMOR_SLOT_KEYS: Array[String] = [
	"Helmet",
	"Chest",
	"Pants",
	"Boots",
	"ShoulderL",
	"ShoulderR",
	"BracerL",
	"BracerR",
]
const WEAPON_SLOT_KEYS: Array[String] = ["HandR", "HandL"]

var character_name: String = ""
var class_id: String = ""
var level: int = 1
var current_xp: int = 0
var max_xp: int = 100
var gold: int = 0

var base_str: int = 10
var base_int: int = 10
var base_vit: int = 10
var base_def: int = 10

var allocated_str: int = 0
var allocated_int: int = 0
var allocated_vit: int = 0
var allocated_def: int = 0

var unspent_stat_points: int = 0
var unspent_skill_points: int = 0
var current_hp: int = 200
var current_mana: int = 100

var max_hp: int = 200
var max_mp: int = 100
var physical_attack: int = 20
var magic_attack: int = 20
var physical_defense: int = 10
var magic_defense: int = 10

var armor_slots: Dictionary = {}
var weapon_slots: Dictionary = {}
var necklaces: Array[ItemInstance] = []
var rings: Array[ItemInstance] = []
var unlocked_skills: Array[String] = []
var equipped_active_skills: Array[SkillData] = []
var active_skills: Array[SkillData]:
	get:
		return equipped_active_skills
	set(value):
		set_active_skills(value)
var inventory: InventoryData = InventoryData.new(30)


func _init() -> void:
	for key: String in ARMOR_SLOT_KEYS:
		armor_slots[key] = null
	for hand: String in WEAPON_SLOT_KEYS:
		weapon_slots[hand] = null
	for sid: String in STARTER_SKILL_IDS:
		if not (sid in unlocked_skills):
			unlocked_skills.append(sid)
	recalculate_derived_stats(false)


## Initializes class identity and starting base stats/resources from a template.
func apply_class_data(class_data: CharacterClassData) -> void:
	if class_data == null:
		return
	class_id = class_data.id
	if character_name.is_empty():
		character_name = class_data.display_name
	base_str = class_data.base_str
	base_int = class_data.base_int
	base_vit = class_data.base_vit
	base_def = class_data.base_def
	current_hp = class_data.base_hp
	current_mana = class_data.base_mana
	recalculate_derived_stats(false)


## Recomputes cached derived combat stats from current base, allocated, and equipped values.
## When `adjust_current_resources` is true, increases current HP/MP by any positive max delta.
func recalculate_derived_stats(adjust_current_resources: bool = false) -> void:
	var prev_max_hp: int = max_hp
	var prev_max_mp: int = max_mp
	max_hp = BattleCalculator.get_player_max_hp(self)
	max_mp = BattleCalculator.get_player_max_mana(self)
	physical_attack = BattleCalculator.get_player_physical_attack(self)
	magic_attack = BattleCalculator.get_player_magic_attack(self)
	physical_defense = BattleCalculator.get_player_physical_defense(self)
	magic_defense = BattleCalculator.get_player_magic_resistance(self)
	if adjust_current_resources:
		var gained_hp: int = max_hp - prev_max_hp
		if gained_hp > 0:
			current_hp += gained_hp
		var gained_mp: int = max_mp - prev_max_mp
		if gained_mp > 0:
			current_mana += gained_mp
	current_hp = clampi(current_hp, 0, max_hp)
	current_mana = clampi(current_mana, 0, max_mp)


## Returns the XP threshold required to advance from `lvl` to `lvl + 1`.
static func calculate_max_xp_for_level(lvl: int) -> int:
	return maxi(100, lvl * 100)


## Adds XP, processes level-ups up to MAX_LEVEL, grants stat & skill points, and returns levels gained.
func add_xp(amount: int) -> int:
	if amount <= 0:
		return 0
	current_xp += amount
	var levels_gained: int = 0
	while level < MAX_LEVEL and current_xp >= max_xp:
		current_xp -= max_xp
		level += 1
		unspent_stat_points += STAT_POINTS_PER_LEVEL
		unspent_skill_points += SKILL_POINTS_PER_LEVEL
		max_xp = calculate_max_xp_for_level(level)
		levels_gained += 1
	return levels_gained


## Adds positive gold to the character's total.
func add_gold(amount: int) -> void:
	if amount <= 0:
		return
	gold += amount


## Spends `amount` unspent stat points onto `stat_name` ("STR", "INT", "VIT", "DEF").
func allocate_stat(stat_name: String, amount: int = 1) -> bool:
	if amount <= 0 or unspent_stat_points < amount:
		return false
	var key: String = stat_name.strip_edges().to_lower()
	match key:
		"str":
			allocated_str += amount
		"int":
			allocated_int += amount
		"vit":
			allocated_vit += amount
		"def":
			allocated_def += amount
		_:
			return false
	unspent_stat_points -= amount
	recalculate_derived_stats(true)
	return true


## Equips 1 unit from `inventory.slots[slot_index]`, returning any replaced equipment
## back into `inventory`. Aborts cleanly without mutation if inventory lacks space
## or accessory limits would be exceeded.
func equip_from_inventory(slot_index: int, preferred_hand: String = "HandR") -> bool:
	var inv_item: ItemInstance = inventory.get_item(slot_index)
	if inv_item == null or inv_item.template == null or inv_item.quantity <= 0:
		return false

	var hand: String = preferred_hand
	if not _can_equip_template(inv_item.template, hand):
		return false

	var to_unequip: Array[ItemInstance] = _preview_unequip(inv_item.template, hand)

	# Temporarily pull 1 unit so capacity check accounts for the slot freeing when quantity == 1.
	var original_slot_item: ItemInstance = inv_item
	var unit_to_equip: ItemInstance = inventory.remove_at(slot_index, 1)
	if unit_to_equip == null:
		return false

	if not inventory.can_fit_items(to_unequip, 0):
		# Restore the inventory slot exactly as it was.
		if inventory.slots[slot_index] == null:
			inventory.slots[slot_index] = original_slot_item
		else:
			original_slot_item.quantity += 1
		return false

	var result: Dictionary = equip_item(unit_to_equip, hand)
	if not (result.get("ok", false) as bool):
		if inventory.slots[slot_index] == null:
			inventory.slots[slot_index] = original_slot_item
		else:
			original_slot_item.quantity += 1
		return false

	var raw_unequipped: Variant = result.get("unequipped", [])
	if raw_unequipped is Array:
		for old_item: Variant in raw_unequipped as Array:
			if old_item is ItemInstance:
				inventory.add_item(old_item as ItemInstance)

	return true


## Programmatically equips 1 unit of `item` (splitting/consuming 1 unit cleanly).
## Returns {"ok": bool, "unequipped": Array[ItemInstance], "reason": String}.
func equip_item(item: ItemInstance, preferred_hand: String = "HandR") -> Dictionary:
	var empty_unequipped: Array[ItemInstance] = []
	if item == null or item.quantity <= 0:
		return {"ok": false, "unequipped": empty_unequipped, "reason": "invalid_item"}
	if item.template == null:
		return {"ok": false, "unequipped": empty_unequipped, "reason": "missing_template"}

	var tmpl: ItemTemplate = item.template
	match tmpl.item_type:
		ItemTemplate.ItemType.ARMOR:
			var slot_key: String = get_armor_slot_key(tmpl.armor_slot)
			if slot_key.is_empty():
				return {"ok": false, "unequipped": empty_unequipped, "reason": "invalid_armor_slot"}
			var unit: ItemInstance = _consume_one_unit(item)
			var unequipped: Array[ItemInstance] = []
			var prev_armor: ItemInstance = armor_slots.get(slot_key, null) as ItemInstance
			if prev_armor != null:
				unequipped.append(prev_armor)
			armor_slots[slot_key] = unit
			recalculate_derived_stats(false)
			return {"ok": true, "unequipped": unequipped, "reason": ""}

		ItemTemplate.ItemType.WEAPON_1H:
			if not (preferred_hand in WEAPON_SLOT_KEYS):
				return {"ok": false, "unequipped": empty_unequipped, "reason": "invalid_hand"}
			var unit: ItemInstance = _consume_one_unit(item)
			var unequipped: Array[ItemInstance] = []
			var current_in_hand: ItemInstance = weapon_slots.get(preferred_hand, null) as ItemInstance
			if current_in_hand != null:
				unequipped.append(current_in_hand)
				if weapon_slots.get("HandR", null) == current_in_hand:
					weapon_slots["HandR"] = null
				if weapon_slots.get("HandL", null) == current_in_hand:
					weapon_slots["HandL"] = null
			weapon_slots[preferred_hand] = unit
			recalculate_derived_stats(false)
			return {"ok": true, "unequipped": unequipped, "reason": ""}

		ItemTemplate.ItemType.WEAPON_2H:
			if not (preferred_hand in WEAPON_SLOT_KEYS):
				return {"ok": false, "unequipped": empty_unequipped, "reason": "invalid_hand"}
			var unit: ItemInstance = _consume_one_unit(item)
			var unequipped: Array[ItemInstance] = []
			var right_item: ItemInstance = weapon_slots.get("HandR", null) as ItemInstance
			var left_item: ItemInstance = weapon_slots.get("HandL", null) as ItemInstance
			if right_item != null:
				unequipped.append(right_item)
			if left_item != null and left_item != right_item:
				unequipped.append(left_item)
			weapon_slots["HandR"] = unit
			weapon_slots["HandL"] = unit
			recalculate_derived_stats(false)
			return {"ok": true, "unequipped": unequipped, "reason": ""}

		ItemTemplate.ItemType.NECKLACE:
			if necklaces.size() >= MAX_NECKLACES:
				return {"ok": false, "unequipped": empty_unequipped, "reason": "max_necklaces_reached"}
			var unit: ItemInstance = _consume_one_unit(item)
			necklaces.append(unit)
			recalculate_derived_stats(false)
			return {"ok": true, "unequipped": empty_unequipped, "reason": ""}

		ItemTemplate.ItemType.RING:
			if rings.size() >= MAX_RINGS:
				return {"ok": false, "unequipped": empty_unequipped, "reason": "max_rings_reached"}
			var unit: ItemInstance = _consume_one_unit(item)
			rings.append(unit)
			recalculate_derived_stats(false)
			return {"ok": true, "unequipped": empty_unequipped, "reason": ""}

		_:
			return {"ok": false, "unequipped": empty_unequipped, "reason": "not_equippable"}


## Unequips the armor piece in `slot_key` into `inventory` if space allows.
func unequip_armor(slot_key: String) -> bool:
	if not (slot_key in ARMOR_SLOT_KEYS):
		return false
	var current: ItemInstance = armor_slots.get(slot_key, null) as ItemInstance
	if current == null:
		return false
	var items_to_fit: Array[ItemInstance] = [current]
	if not inventory.can_fit_items(items_to_fit):
		return false
	armor_slots[slot_key] = null
	inventory.add_item(current)
	recalculate_derived_stats(false)
	return true


## Unequips the weapon in `hand` (clearing both hands for 2H weapons) into `inventory`.
func unequip_weapon(hand: String) -> bool:
	if not (hand in WEAPON_SLOT_KEYS):
		return false
	var current: ItemInstance = weapon_slots.get(hand, null) as ItemInstance
	if current == null:
		return false
	var items_to_fit: Array[ItemInstance] = [current]
	if not inventory.can_fit_items(items_to_fit):
		return false

	var is_two_handed: bool = (
		(weapon_slots.get("HandR", null) == current and weapon_slots.get("HandL", null) == current)
		or (current.template != null and current.template.item_type == ItemTemplate.ItemType.WEAPON_2H)
	)
	if is_two_handed:
		weapon_slots["HandR"] = null
		weapon_slots["HandL"] = null
	else:
		weapon_slots[hand] = null

	inventory.add_item(current)
	recalculate_derived_stats(false)
	return true


## Unequips the necklace at `index` into `inventory` if space allows.
func unequip_necklace(index: int) -> bool:
	if index < 0 or index >= necklaces.size():
		return false
	var current: ItemInstance = necklaces[index]
	if current == null:
		return false
	var items_to_fit: Array[ItemInstance] = [current]
	if not inventory.can_fit_items(items_to_fit):
		return false
	necklaces.remove_at(index)
	inventory.add_item(current)
	recalculate_derived_stats(false)
	return true


## Unequips the ring at `index` into `inventory` if space allows.
func unequip_ring(index: int) -> bool:
	if index < 0 or index >= rings.size():
		return false
	var current: ItemInstance = rings[index]
	if current == null:
		return false
	var items_to_fit: Array[ItemInstance] = [current]
	if not inventory.can_fit_items(items_to_fit):
		return false
	rings.remove_at(index)
	inventory.add_item(current)
	recalculate_derived_stats(false)
	return true


## Computes total value for `stat_key` ("str", "int", "vit", "def") including
## base, allocated, armor, weapons (without double-counting 2H), necklaces, and rings.
func get_total_stat(stat_key: String) -> int:
	var key: String = stat_key.strip_edges().to_lower()
	var total: int = 0
	match key:
		"str":
			total = base_str + allocated_str
		"int":
			total = base_int + allocated_int
		"vit":
			total = base_vit + allocated_vit
		"def":
			total = base_def + allocated_def
		_:
			return 0

	for slot_key: String in ARMOR_SLOT_KEYS:
		var armor_item: ItemInstance = armor_slots.get(slot_key, null) as ItemInstance
		if armor_item != null:
			total += armor_item.get_stat_bonus(key)

	var right_weapon: ItemInstance = weapon_slots.get("HandR", null) as ItemInstance
	var left_weapon: ItemInstance = weapon_slots.get("HandL", null) as ItemInstance
	if right_weapon != null:
		total += right_weapon.get_stat_bonus(key)
	if left_weapon != null and left_weapon != right_weapon:
		total += left_weapon.get_stat_bonus(key)

	for necklace: ItemInstance in necklaces:
		if necklace != null:
			total += necklace.get_stat_bonus(key)

	for ring: ItemInstance in rings:
		if ring != null:
			total += ring.get_stat_bonus(key)

	return total


## Returns true if `skill_id` is present in `unlocked_skills`.
func is_skill_unlocked(skill_id: String) -> bool:
	if skill_id.is_empty():
		return false
	return skill_id in unlocked_skills


## Returns true if `skill` can currently be unlocked (level, points, and prerequisites met).
func can_unlock_skill(skill: SkillData) -> bool:
	if skill == null or skill.id.is_empty():
		return false
	if is_skill_unlocked(skill.id):
		return false
	if unspent_skill_points <= 0:
		return false
	if level < skill.required_level:
		return false
	for req_id: String in skill.prerequisite_ids:
		if not is_skill_unlocked(req_id):
			return false
	return true


## Unlocks `skill` by spending 1 skill point if all requirements are satisfied.
func unlock_skill(skill: SkillData) -> bool:
	if not can_unlock_skill(skill):
		return false
	unspent_skill_points -= 1
	unlocked_skills.append(skill.id)
	return true


## Returns true if a skill with `skill_id` is currently in `equipped_active_skills`.
func is_skill_equipped(skill_id: String) -> bool:
	if skill_id.is_empty():
		return false
	for skill: SkillData in equipped_active_skills:
		if skill != null and skill.id == skill_id:
			return true
	return false


## Equips an unlocked `skill` to the active loadout (appending or replacing `slot_index`).
func equip_skill(skill: SkillData, slot_index: int = -1) -> bool:
	if skill == null or skill.id.is_empty():
		return false
	if not is_skill_unlocked(skill.id):
		return false
	if is_skill_equipped(skill.id):
		return false
	if slot_index >= 0:
		if slot_index >= MAX_ACTIVE_SKILLS:
			return false
		if slot_index < equipped_active_skills.size():
			equipped_active_skills[slot_index] = skill
			return true
		if equipped_active_skills.size() >= MAX_ACTIVE_SKILLS:
			return false
		equipped_active_skills.append(skill)
		return true
	if equipped_active_skills.size() >= MAX_ACTIVE_SKILLS:
		return false
	equipped_active_skills.append(skill)
	return true


## Unequips the skill matching `skill_id` from `equipped_active_skills`.
func unequip_skill(skill_id: String) -> bool:
	if skill_id.is_empty():
		return false
	for i: int in range(equipped_active_skills.size()):
		var skill: SkillData = equipped_active_skills[i]
		if skill != null and skill.id == skill_id:
			equipped_active_skills.remove_at(i)
			return true
	return false


## Unequips the skill at `slot_index` from `equipped_active_skills`.
func unequip_skill_at(slot_index: int) -> bool:
	if slot_index < 0 or slot_index >= equipped_active_skills.size():
		return false
	equipped_active_skills.remove_at(slot_index)
	return true


## Replaces equipped active combat skills, ignoring nulls and capping at MAX_ACTIVE_SKILLS.
func set_active_skills(skills: Array[SkillData]) -> void:
	equipped_active_skills.clear()
	for skill: SkillData in skills:
		if skill == null:
			continue
		if equipped_active_skills.size() >= MAX_ACTIVE_SKILLS:
			break
		equipped_active_skills.append(skill)


## Serializes the full character state into a JSON-safe Dictionary.
func to_dict() -> Dictionary:
	var serialized_armor: Dictionary = {}
	for slot_key: String in ARMOR_SLOT_KEYS:
		var item: ItemInstance = armor_slots.get(slot_key, null) as ItemInstance
		serialized_armor[slot_key] = item.to_dict() if item != null else null

	var serialized_weapons: Dictionary = {}
	for hand: String in WEAPON_SLOT_KEYS:
		var w_item: ItemInstance = weapon_slots.get(hand, null) as ItemInstance
		serialized_weapons[hand] = w_item.to_dict() if w_item != null else null

	var serialized_necklaces: Array[Dictionary] = []
	for necklace: ItemInstance in necklaces:
		if necklace != null:
			serialized_necklaces.append(necklace.to_dict())

	var serialized_rings: Array[Dictionary] = []
	for ring: ItemInstance in rings:
		if ring != null:
			serialized_rings.append(ring.to_dict())

	var serialized_skill_ids: Array[String] = []
	for skill: SkillData in equipped_active_skills:
		if skill != null and not skill.id.is_empty():
			serialized_skill_ids.append(skill.id)

	return {
		"character_name": character_name,
		"class_id": class_id,
		"level": level,
		"current_xp": current_xp,
		"max_xp": max_xp,
		"gold": gold,
		"base_str": base_str,
		"base_int": base_int,
		"base_vit": base_vit,
		"base_def": base_def,
		"allocated_str": allocated_str,
		"allocated_int": allocated_int,
		"allocated_vit": allocated_vit,
		"allocated_def": allocated_def,
		"unspent_stat_points": unspent_stat_points,
		"unspent_skill_points": unspent_skill_points,
		"current_hp": current_hp,
		"current_mp": current_mana,
		"current_mana": current_mana,
		"armor_slots": serialized_armor,
		"weapon_slots": serialized_weapons,
		"necklaces": serialized_necklaces,
		"rings": serialized_rings,
		"unlocked_skills": unlocked_skills.duplicate(),
		"active_skill_ids": serialized_skill_ids,
		"equipped_active_skills": serialized_skill_ids.duplicate(),
		"inventory": inventory.to_dict(),
	}


## Reconstructs a CharacterState from serialized data, enforcing bounds, accessory caps,
## 2H weapon hand consistency, and inventory validation.
static func from_dict(
	data: Dictionary,
	template_resolver: Callable = Callable(),
	skill_resolver: Callable = Callable()
) -> CharacterState:
	var state := CharacterState.new()
	if data.is_empty():
		return state

	var raw_name: Variant = data.get("character_name", "")
	if raw_name is String:
		state.character_name = raw_name as String

	var raw_class: Variant = data.get("class_id", "")
	if raw_class is String:
		state.class_id = raw_class as String

	state.level = clampi(_read_int(data, "level", 1), 1, MAX_LEVEL)
	if data.has("current_xp"):
		state.current_xp = maxi(0, _read_int(data, "current_xp", 0))
	else:
		state.current_xp = maxi(0, _read_int(data, "xp", 0))
	var default_max_xp: int = calculate_max_xp_for_level(state.level)
	if data.has("max_xp"):
		state.max_xp = maxi(100, _read_int(data, "max_xp", default_max_xp))
	else:
		state.max_xp = default_max_xp
	state.gold = maxi(0, _read_int(data, "gold", 0))

	state.base_str = maxi(0, _read_int(data, "base_str", 10))
	state.base_int = maxi(0, _read_int(data, "base_int", 10))
	state.base_vit = maxi(0, _read_int(data, "base_vit", 10))
	state.base_def = maxi(0, _read_int(data, "base_def", 10))

	state.allocated_str = maxi(0, _read_int(data, "allocated_str", 0))
	state.allocated_int = maxi(0, _read_int(data, "allocated_int", 0))
	state.allocated_vit = maxi(0, _read_int(data, "allocated_vit", 0))
	state.allocated_def = maxi(0, _read_int(data, "allocated_def", 0))

	state.unspent_stat_points = maxi(0, _read_int(data, "unspent_stat_points", 0))
	state.unspent_skill_points = maxi(0, _read_int(data, "unspent_skill_points", 0))
	state.current_hp = maxi(0, _read_int(data, "current_hp", 200))
	if data.has("current_mp"):
		state.current_mana = maxi(0, _read_int(data, "current_mp", 100))
	else:
		state.current_mana = maxi(0, _read_int(data, "current_mana", 100))

	# Restore 8 armor slots with type & slot consistency checks.
	var raw_armor: Variant = data.get("armor_slots", {})
	if raw_armor is Dictionary:
		var armor_dict: Dictionary = raw_armor as Dictionary
		for slot_key: String in ARMOR_SLOT_KEYS:
			var entry: Variant = armor_dict.get(slot_key, null)
			if entry is Dictionary:
				var item: ItemInstance = ItemInstance.from_dict(entry as Dictionary, template_resolver)
				if item != null:
					item.quantity = 1
					if item.template != null:
						if item.template.item_type != ItemTemplate.ItemType.ARMOR or get_armor_slot_key(item.template.armor_slot) != slot_key:
							item = null
					state.armor_slots[slot_key] = item

	# Restore 2 weapon slots with 2H hand consistency.
	var raw_weapons: Variant = data.get("weapon_slots", {})
	if raw_weapons is Dictionary:
		var weapon_dict: Dictionary = raw_weapons as Dictionary
		var right_item: ItemInstance = _parse_weapon_entry(weapon_dict.get("HandR", null), template_resolver)
		var left_item: ItemInstance = _parse_weapon_entry(weapon_dict.get("HandL", null), template_resolver)

		var right_is_2h: bool = right_item != null and right_item.template != null and right_item.template.item_type == ItemTemplate.ItemType.WEAPON_2H
		var left_is_2h: bool = left_item != null and left_item.template != null and left_item.template.item_type == ItemTemplate.ItemType.WEAPON_2H

		if right_is_2h:
			state.weapon_slots["HandR"] = right_item
			state.weapon_slots["HandL"] = right_item
		elif left_is_2h:
			if right_item == null:
				state.weapon_slots["HandR"] = left_item
				state.weapon_slots["HandL"] = left_item
			else:
				# Right hand already holds a valid 1H weapon; discard inconsistent 2H in left hand.
				state.weapon_slots["HandR"] = right_item
				state.weapon_slots["HandL"] = null
		else:
			state.weapon_slots["HandR"] = right_item
			state.weapon_slots["HandL"] = left_item

	# Restore necklaces (strict cap: MAX_NECKLACES).
	var raw_necklaces: Variant = data.get("necklaces", [])
	if raw_necklaces is Array:
		for entry: Variant in raw_necklaces as Array:
			if state.necklaces.size() >= MAX_NECKLACES:
				break
			if entry is Dictionary:
				var item: ItemInstance = ItemInstance.from_dict(entry as Dictionary, template_resolver)
				if item != null:
					item.quantity = 1
					if item.template != null and item.template.item_type != ItemTemplate.ItemType.NECKLACE:
						continue
					state.necklaces.append(item)

	# Restore rings (strict cap: MAX_RINGS).
	var raw_rings: Variant = data.get("rings", [])
	if raw_rings is Array:
		for entry: Variant in raw_rings as Array:
			if state.rings.size() >= MAX_RINGS:
				break
			if entry is Dictionary:
				var item: ItemInstance = ItemInstance.from_dict(entry as Dictionary, template_resolver)
				if item != null:
					item.quantity = 1
					if item.template != null and item.template.item_type != ItemTemplate.ItemType.RING:
						continue
					state.rings.append(item)

	var raw_inventory: Variant = data.get("inventory", null)
	if raw_inventory is Dictionary:
		state.inventory = InventoryData.from_dict(raw_inventory as Dictionary, template_resolver)

	var raw_unlocked: Variant = data.get("unlocked_skills", null)
	if raw_unlocked is Array:
		state.unlocked_skills.clear()
		for entry: Variant in raw_unlocked as Array:
			if entry is String:
				var sid: String = (entry as String).strip_edges()
				if not sid.is_empty() and not (sid in state.unlocked_skills):
					state.unlocked_skills.append(sid)

	var raw_skill_ids: Variant = data.get("active_skill_ids", data.get("equipped_active_skills", []))
	if raw_skill_ids is Array and skill_resolver.is_valid():
		var loaded_skills: Array[SkillData] = []
		for entry: Variant in raw_skill_ids as Array:
			if loaded_skills.size() >= MAX_ACTIVE_SKILLS:
				break
			if entry is String:
				var sid: String = (entry as String).strip_edges()
				if sid.is_empty():
					continue
				var resolved: Variant = skill_resolver.call(sid)
				if resolved is SkillData:
					var skill_res: SkillData = resolved as SkillData
					loaded_skills.append(skill_res)
					if not data.has("unlocked_skills") and not skill_res.id.is_empty() and not state.is_skill_unlocked(skill_res.id):
						state.unlocked_skills.append(skill_res.id)
		state.set_active_skills(loaded_skills)

	state.recalculate_derived_stats(false)
	return state


## Maps ItemTemplate.ArmorSlot enum to CharacterState armor slot dictionary key.
static func get_armor_slot_key(armor_slot: ItemTemplate.ArmorSlot) -> String:
	match armor_slot:
		ItemTemplate.ArmorSlot.HELMET:
			return "Helmet"
		ItemTemplate.ArmorSlot.CHEST:
			return "Chest"
		ItemTemplate.ArmorSlot.PANTS:
			return "Pants"
		ItemTemplate.ArmorSlot.BOOTS:
			return "Boots"
		ItemTemplate.ArmorSlot.SHOULDER_L:
			return "ShoulderL"
		ItemTemplate.ArmorSlot.SHOULDER_R:
			return "ShoulderR"
		ItemTemplate.ArmorSlot.BRACER_L:
			return "BracerL"
		ItemTemplate.ArmorSlot.BRACER_R:
			return "BracerR"
		_:
			return ""


func _can_equip_template(tmpl: ItemTemplate, hand: String) -> bool:
	if tmpl == null:
		return false
	match tmpl.item_type:
		ItemTemplate.ItemType.ARMOR:
			return not get_armor_slot_key(tmpl.armor_slot).is_empty()
		ItemTemplate.ItemType.WEAPON_1H, ItemTemplate.ItemType.WEAPON_2H:
			return hand in WEAPON_SLOT_KEYS
		ItemTemplate.ItemType.NECKLACE:
			return necklaces.size() < MAX_NECKLACES
		ItemTemplate.ItemType.RING:
			return rings.size() < MAX_RINGS
		_:
			return false


func _preview_unequip(tmpl: ItemTemplate, hand: String) -> Array[ItemInstance]:
	var result: Array[ItemInstance] = []
	if tmpl == null:
		return result
	match tmpl.item_type:
		ItemTemplate.ItemType.ARMOR:
			var slot_key: String = get_armor_slot_key(tmpl.armor_slot)
			var current: ItemInstance = armor_slots.get(slot_key, null) as ItemInstance
			if current != null:
				result.append(current)
		ItemTemplate.ItemType.WEAPON_1H:
			var current_hand: ItemInstance = weapon_slots.get(hand, null) as ItemInstance
			if current_hand != null:
				result.append(current_hand)
		ItemTemplate.ItemType.WEAPON_2H:
			var right_item: ItemInstance = weapon_slots.get("HandR", null) as ItemInstance
			var left_item: ItemInstance = weapon_slots.get("HandL", null) as ItemInstance
			if right_item != null:
				result.append(right_item)
			if left_item != null and left_item != right_item:
				result.append(left_item)
	return result


func _consume_one_unit(item: ItemInstance) -> ItemInstance:
	if item.quantity > 1:
		return item.split_stack(1)
	var unit: ItemInstance = item.duplicate_instance(1)
	item.quantity = 0
	return unit


static func _parse_weapon_entry(entry: Variant, template_resolver: Callable) -> ItemInstance:
	if not (entry is Dictionary):
		return null
	var item: ItemInstance = ItemInstance.from_dict(entry as Dictionary, template_resolver)
	if item == null:
		return null
	item.quantity = 1
	if item.template != null:
		var t: ItemTemplate.ItemType = item.template.item_type
		if t != ItemTemplate.ItemType.WEAPON_1H and t != ItemTemplate.ItemType.WEAPON_2H:
			return null
	return item


static func _read_int(data: Dictionary, key: String, default_value: int) -> int:
	if not data.has(key):
		return default_value
	var val: Variant = data[key]
	if val is int or val is float:
		return int(val)
	return default_value

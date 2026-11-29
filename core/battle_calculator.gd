class_name BattleCalculator
extends RefCounted
## Pure static combat formulas and stat derivations with zero Node or Control dependencies.

const MIN_DAMAGE: int = 1
const BLOCK_DAMAGE_REDUCTION: float = 0.8
const BLOCK_MANA_RESTORE: int = 15
const BASE_MANA_REGEN: int = 5


## Returns maximum HP derived from total Vitality (`100 + vit * 10`).
static func get_player_max_hp(state: CharacterState) -> int:
	if state == null:
		return 0
	return maxi(1, 100 + state.get_total_stat("vit") * 10)


## Returns maximum Mana derived from total Intelligence (`50 + int * 5`).
static func get_player_max_mana(state: CharacterState) -> int:
	if state == null:
		return 0
	return maxi(0, 50 + state.get_total_stat("int") * 5)


## Returns total physical attack power (`str * 2` + equipped `base_attack`, deduplicating 2H weapons).
static func get_player_physical_attack(state: CharacterState) -> int:
	if state == null:
		return 0
	var total: int = state.get_total_stat("str") * 2
	for item: ItemInstance in _get_unique_equipped_items(state):
		if item.template != null:
			total += item.template.base_attack
	return maxi(0, total)


## Returns total magic attack power (`int * 2` + equipped `base_magic_attack`, deduplicating 2H weapons).
static func get_player_magic_attack(state: CharacterState) -> int:
	if state == null:
		return 0
	var total: int = state.get_total_stat("int") * 2
	for item: ItemInstance in _get_unique_equipped_items(state):
		if item.template != null:
			total += item.template.base_magic_attack
	return maxi(0, total)


## Returns total physical defense (`def` + equipped `base_block`, deduplicating 2H weapons).
static func get_player_physical_defense(state: CharacterState) -> int:
	if state == null:
		return 0
	var total: int = state.get_total_stat("def")
	for item: ItemInstance in _get_unique_equipped_items(state):
		if item.template != null:
			total += item.template.base_block
	return maxi(0, total)


## Returns magic resistance derived from Intelligence and Defense.
static func get_player_magic_resistance(state: CharacterState) -> int:
	if state == null:
		return 0
	var int_stat: int = state.get_total_stat("int")
	var def_stat: int = state.get_total_stat("def")
	return maxi(0, int(int_stat * 0.5) + int(def_stat * 0.5))


## Calculates final physical damage against `target_phys_def`, applying block mitigation (80% reduction, <=1 becomes 0).
static func calculate_physical_damage(
	attacker_power: int,
	target_phys_def: int,
	multiplier: float = 1.0,
	flat_bonus: int = 0,
	is_target_blocking: bool = false
) -> int:
	var raw: float = float(maxi(0, attacker_power)) * maxf(0.0, multiplier) + float(flat_bonus)
	return _apply_mitigation(raw, target_phys_def, is_target_blocking)


## Calculates final magic damage against `target_magic_res`, applying block mitigation (80% reduction, <=1 becomes 0).
static func calculate_magic_damage(
	attacker_magic: int,
	target_magic_res: int,
	multiplier: float = 1.0,
	flat_bonus: int = 0,
	is_target_blocking: bool = false
) -> int:
	var raw: float = float(maxi(0, attacker_magic)) * maxf(0.0, multiplier) + float(flat_bonus)
	return _apply_mitigation(raw, target_magic_res, is_target_blocking)


static func _apply_mitigation(raw: float, defense: int, is_target_blocking: bool) -> int:
	var mitigated: float = maxf(0.0, raw - float(maxi(0, defense)))
	if is_target_blocking:
		var reduced: int = int(round(mitigated * (1.0 - BLOCK_DAMAGE_REDUCTION)))
		return 0 if reduced <= 1 else reduced
	return maxi(MIN_DAMAGE, int(round(mitigated)))


## Calculates damage for `skill` cast by `state` based on its DamageType.
static func calculate_skill_damage(
	state: CharacterState,
	skill: SkillData,
	target_phys_def: int,
	target_magic_res: int,
	is_target_blocking: bool = false
) -> int:
	if state == null or skill == null:
		return 0
	if skill.damage_type == SkillData.DamageType.MAGIC:
		return calculate_magic_damage(
			get_player_magic_attack(state),
			target_magic_res,
			skill.power_multiplier,
			skill.flat_bonus_damage,
			is_target_blocking
		)
	return calculate_physical_damage(
		get_player_physical_attack(state),
		target_phys_def,
		skill.power_multiplier,
		skill.flat_bonus_damage,
		is_target_blocking
	)


## Returns the Mana gained when choosing the Block combat action.
static func calculate_block_mana_gain(_state: CharacterState) -> int:
	return BLOCK_MANA_RESTORE


## Returns end-of-round Mana regeneration (`BASE_MANA_REGEN + floor(int * 0.5)`).
static func calculate_round_end_mana_regen(state: CharacterState) -> int:
	if state == null:
		return BASE_MANA_REGEN
	return BASE_MANA_REGEN + int(floor(float(state.get_total_stat("int")) * 0.5))


## Returns true if `current_mana` meets the skill's Mana cost.
static func can_use_skill(current_mana: int, skill: SkillData) -> bool:
	if skill == null:
		return false
	return current_mana >= maxi(0, skill.mana_cost)


## Rolls monster drop table entries and returns generated ItemInstance rewards.
static func roll_drops(drop_table: Array) -> Array[ItemInstance]:
	var drops: Array[ItemInstance] = []
	for entry: Variant in drop_table:
		if not (entry is Dictionary):
			continue
		var d: Dictionary = entry as Dictionary
		var tmpl: ItemTemplate = _resolve_drop_template(d)
		if tmpl == null:
			continue

		var raw_chance: Variant = d.get("chance", 0.0)
		var chance: float = float(raw_chance) if (raw_chance is float or raw_chance is int) else 0.0
		if chance <= 0.0:
			continue

		if chance >= 100.0 or (randf() * 100.0 <= chance):
			var raw_qty: Variant = d.get("quantity", 1)
			var qty: int = maxi(1, int(raw_qty)) if (raw_qty is int or raw_qty is float) else 1
			drops.append(ItemInstance.new(tmpl, qty))
	return drops


## Sums victory XP/gold and rolls drops from `enemies`, applying them to `state`.
static func grant_victory_rewards(state: CharacterState, enemies: Array[Dictionary]) -> Dictionary:
	var added_items: Array[Dictionary] = []
	var overflow_items: Array[Dictionary] = []
	if state == null:
		return {
			"xp_gained": 0,
			"gold_gained": 0,
			"levels_gained": 0,
			"new_level": 1,
			"stat_points_gained": 0,
			"added_items": added_items,
			"overflow_items": overflow_items,
		}

	var total_xp: int = 0
	var total_gold: int = 0
	var rolled_drops: Array[ItemInstance] = []

	for enemy: Dictionary in enemies:
		total_xp += _read_non_neg_int(enemy, "xp_reward")
		total_gold += _read_non_neg_int(enemy, "gold_reward")
		var raw_table: Variant = enemy.get("drop_table", null)
		if raw_table is Array:
			rolled_drops.append_array(roll_drops(raw_table as Array))

	for drop: ItemInstance in rolled_drops:
		if drop == null or drop.quantity <= 0:
			continue
		var item_name: String = drop.template_id
		if drop.template != null and not drop.template.display_name.is_empty():
			item_name = drop.template.display_name
		var original_qty: int = drop.quantity
		var leftover: int = state.inventory.add_item(drop) if state.inventory != null else original_qty
		var added_qty: int = maxi(0, original_qty - leftover)
		if added_qty > 0:
			added_items.append({"name": item_name, "quantity": added_qty})
		if leftover > 0:
			overflow_items.append({"name": item_name, "quantity": leftover})

	var levels_gained: int = state.add_xp(total_xp)
	state.add_gold(total_gold)

	return {
		"xp_gained": total_xp,
		"gold_gained": total_gold,
		"levels_gained": levels_gained,
		"new_level": state.level,
		"stat_points_gained": levels_gained * CharacterState.STAT_POINTS_PER_LEVEL,
		"added_items": added_items,
		"overflow_items": overflow_items,
	}


static func _resolve_drop_template(entry: Dictionary) -> ItemTemplate:
	var raw_item: Variant = entry.get("item", null)
	if raw_item is ItemTemplate:
		return raw_item as ItemTemplate
	var raw_path: Variant = entry.get("item_path", "")
	if raw_path is String:
		var path: String = (raw_path as String).strip_edges()
		if not path.is_empty() and ResourceLoader.exists(path):
			var loaded: Resource = ResourceLoader.load(path)
			if loaded is ItemTemplate:
				return loaded as ItemTemplate
	return null


static func _read_non_neg_int(data: Dictionary, key: String) -> int:
	if not data.has(key):
		return 0
	var val: Variant = data.get(key)
	if val is int or val is float:
		return maxi(0, int(val))
	return 0


static func _get_unique_equipped_items(state: CharacterState) -> Array[ItemInstance]:
	var items: Array[ItemInstance] = []
	if state == null:
		return items

	for slot_key: String in CharacterState.ARMOR_SLOT_KEYS:
		var armor_item: ItemInstance = state.armor_slots.get(slot_key, null) as ItemInstance
		if armor_item != null:
			items.append(armor_item)

	var right_weapon: ItemInstance = state.weapon_slots.get("HandR", null) as ItemInstance
	var left_weapon: ItemInstance = state.weapon_slots.get("HandL", null) as ItemInstance
	if right_weapon != null:
		items.append(right_weapon)
	if left_weapon != null and left_weapon != right_weapon:
		items.append(left_weapon)

	for necklace: ItemInstance in state.necklaces:
		if necklace != null:
			items.append(necklace)

	for ring: ItemInstance in state.rings:
		if ring != null:
			items.append(ring)

	return items

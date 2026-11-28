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

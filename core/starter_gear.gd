class_name StarterGear
extends RefCounted
## Pure helper that populates a CharacterState inventory with Stage 1 test items.

const TEST_ITEM_ENTRIES: Array[Dictionary] = [
	{"path": "res://data/test_items/helmet_iron.tres", "quantity": 1},
	{"path": "res://data/test_items/chest_leather.tres", "quantity": 1},
	{"path": "res://data/test_items/sword_1h_iron.tres", "quantity": 1},
	{"path": "res://data/test_items/axe_2h_war.tres", "quantity": 1},
	{"path": "res://data/test_items/necklace_ruby.tres", "quantity": 1},
	{"path": "res://data/test_items/ring_sapphire.tres", "quantity": 1},
	{"path": "res://data/test_items/potion_health.tres", "quantity": 30},
	{"path": "res://data/test_items/potion_mana.tres", "quantity": 10},
]

const STARTER_SKILL_PATHS: Array[String] = [
	"res://data/test_skills/skill_power_strike.tres",
	"res://data/test_skills/skill_fireball.tres",
	"res://data/test_skills/skill_whirlwind.tres",
]


## Loads test ItemTemplate resources and adds starter test items to `state.inventory`.
## Also populates `state.active_skills` with starter skills when currently empty.
static func populate_test_items(state: CharacterState) -> void:
	if state == null or state.inventory == null:
		return

	for entry: Dictionary in TEST_ITEM_ENTRIES:
		var path: String = entry.get("path", "") as String
		var quantity: int = entry.get("quantity", 1) as int
		if path.is_empty() or quantity <= 0:
			continue
		if not ResourceLoader.exists(path):
			push_warning("StarterGear: missing test item template at %s" % path)
			continue
		var loaded: Resource = ResourceLoader.load(path)
		if loaded is ItemTemplate:
			var tmpl: ItemTemplate = loaded as ItemTemplate
			var instance: ItemInstance = ItemInstance.new(tmpl, quantity)
			state.inventory.add_item(instance)

	var loaded_starters: Array[SkillData] = []
	for skill_path: String in STARTER_SKILL_PATHS:
		if not ResourceLoader.exists(skill_path):
			push_warning("StarterGear: missing starter skill at %s" % skill_path)
			continue
		var loaded_skill: Resource = ResourceLoader.load(skill_path)
		if loaded_skill is SkillData:
			var skill_res: SkillData = loaded_skill as SkillData
			loaded_starters.append(skill_res)
			if not skill_res.id.is_empty() and not state.is_skill_unlocked(skill_res.id):
				state.unlocked_skills.append(skill_res.id)

	if state.active_skills.is_empty() and not loaded_starters.is_empty():
		state.set_active_skills(loaded_starters)

	state.recalculate_derived_stats(false)
	state.current_hp = BattleCalculator.get_player_max_hp(state)
	state.current_mana = BattleCalculator.get_player_max_mana(state)

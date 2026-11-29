class_name SkillTreeData
extends Resource
## Static skill tree container organizing SkillData resources into 3 progression branches.

const BRANCHES: Array[String] = ["Savaşçı", "Büyücü", "Koruyucu"]
const DEFAULT_SKILLS_DIR: String = "res://data/skills/"
const STARTER_SKILL_PATHS: Array[String] = [
	"res://data/test_skills/skill_power_strike.tres",
	"res://data/test_skills/skill_fireball.tres",
	"res://data/test_skills/skill_whirlwind.tres",
]

@export var skills: Array[SkillData] = []


## Loads all SkillData `.tres` resources (starter skills + `res://data/skills/`), sorted by `required_level` then `id`.
static func load_default_tree() -> SkillTreeData:
	var tree := SkillTreeData.new()
	var seen_ids: Dictionary = {}
	var loaded_skills: Array[SkillData] = []

	for starter_path: String in STARTER_SKILL_PATHS:
		if ResourceLoader.exists(starter_path):
			var starter_res: Resource = ResourceLoader.load(starter_path)
			if starter_res is SkillData:
				var starter_skill: SkillData = starter_res as SkillData
				if not starter_skill.id.is_empty() and not seen_ids.has(starter_skill.id):
					seen_ids[starter_skill.id] = true
					loaded_skills.append(starter_skill)

	var dir: DirAccess = DirAccess.open(DEFAULT_SKILLS_DIR)
	if dir != null:
		var seen_paths: Dictionary = {}
		dir.list_dir_begin()
		var file_name: String = dir.get_next()
		while not file_name.is_empty():
			if not dir.current_is_dir():
				var normalized_name: String = file_name
				if normalized_name.ends_with(".tres.remap"):
					normalized_name = normalized_name.trim_suffix(".remap")
				if normalized_name.ends_with(".tres"):
					var full_path: String = DEFAULT_SKILLS_DIR + normalized_name
					if not seen_paths.has(full_path):
						seen_paths[full_path] = true
						var res: Resource = ResourceLoader.load(full_path)
						if res is SkillData:
							var s: SkillData = res as SkillData
							if s.id.is_empty() or not seen_ids.has(s.id):
								if not s.id.is_empty():
									seen_ids[s.id] = true
								loaded_skills.append(s)
			file_name = dir.get_next()
		dir.list_dir_end()

	loaded_skills.sort_custom(_sort_skills)
	tree.skills = loaded_skills
	return tree


## Returns the ordered branch names supported by this skill tree.
func get_branches() -> Array[String]:
	var result: Array[String] = BRANCHES.duplicate()
	for skill: SkillData in skills:
		if skill == null:
			continue
		var b: String = skill.branch_name.strip_edges()
		if not b.is_empty() and not (b in result):
			result.append(b)
	return result


## Returns all skills belonging to `branch`, sorted by `required_level` then `id`.
func get_skills_for_branch(branch: String) -> Array[SkillData]:
	var branch_skills: Array[SkillData] = []
	for skill: SkillData in skills:
		if skill != null and skill.branch_name == branch:
			branch_skills.append(skill)
	branch_skills.sort_custom(_sort_skills)
	return branch_skills


## Finds and returns a skill matching `skill_id`, or `null` if not found.
func get_skill_by_id(skill_id: String) -> SkillData:
	if skill_id.is_empty():
		return null
	for skill: SkillData in skills:
		if skill != null and skill.id == skill_id:
			return skill
	return null


static func _sort_skills(a: SkillData, b: SkillData) -> bool:
	if a.required_level != b.required_level:
		return a.required_level < b.required_level
	var a_starter: bool = a.id in CharacterState.STARTER_SKILL_IDS
	var b_starter: bool = b.id in CharacterState.STARTER_SKILL_IDS
	if a_starter != b_starter:
		return a_starter
	return a.id < b.id

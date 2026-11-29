class_name MonsterEntity
extends CharacterBody2D
## Overworld monster entity supporting passive click-to-engage, aggressive chasing, and group encounters.

const MAX_GROUP_SIZE: int = 3
const AGGRO_INDICATOR_COLOR: Color = Color(0.95, 0.22, 0.22, 1.0)
const PASSIVE_INDICATOR_COLOR: Color = Color(0.98, 0.84, 0.2, 1.0)
const ELITE_SCALE: Vector2 = Vector2(1.25, 1.25)
const ELITE_LEVEL_THRESHOLD: int = 8
const POST_BATTLE_GRACE_SECONDS: float = 1.5

@export var monster_data: MonsterData = null:
	set(value):
		monster_data = value
		if is_node_ready():
			apply_monster_data()
@export var group_join_radius: float = 200.0
@export var contact_distance: float = 42.0

var _body_visual: Polygon2D = null
var _aggro_indicator: Polygon2D = null
var _info_label: Label = null
var _aggro_area: Area2D = null
var _aggro_shape: CollisionShape2D = null
var _contact_area: Area2D = null

var _chase_target: Node2D = null
var _world_battle_active: bool = false
var _in_this_battle: bool = false
var _post_battle_grace: float = 0.0


func _ready() -> void:
	if not is_in_group(&"monster"):
		add_to_group(&"monster")

	_cache_nodes()

	if EventBus != null:
		if not EventBus.battle_started.is_connected(_on_battle_started):
			EventBus.battle_started.connect(_on_battle_started)
		if not EventBus.battle_ended.is_connected(_on_battle_ended):
			EventBus.battle_ended.connect(_on_battle_ended)

	if _aggro_area != null:
		if not _aggro_area.body_entered.is_connected(_on_aggro_body_entered):
			_aggro_area.body_entered.connect(_on_aggro_body_entered)
		if not _aggro_area.body_exited.is_connected(_on_aggro_body_exited):
			_aggro_area.body_exited.connect(_on_aggro_body_exited)
	if _contact_area != null:
		if not _contact_area.body_entered.is_connected(_on_contact_body_entered):
			_contact_area.body_entered.connect(_on_contact_body_entered)

	apply_monster_data()


func _physics_process(delta: float) -> void:
	if _post_battle_grace > 0.0:
		_post_battle_grace = maxf(0.0, _post_battle_grace - delta)
		velocity = Vector2.ZERO
		return

	if _world_battle_active or _in_this_battle or monster_data == null or not monster_data.is_aggressive:
		velocity = Vector2.ZERO
		return

	if _chase_target == null or not is_instance_valid(_chase_target):
		_chase_target = _find_player_in_aggro_range()
		if _chase_target == null:
			velocity = Vector2.ZERO
			return

	if global_position.distance_to(_chase_target.global_position) <= contact_distance:
		velocity = Vector2.ZERO
		_trigger_battle(false)
		return

	var direction: Vector2 = global_position.direction_to(_chase_target.global_position)
	velocity = direction * monster_data.move_speed
	move_and_slide()

	if _chase_target != null and is_instance_valid(_chase_target):
		if global_position.distance_to(_chase_target.global_position) <= contact_distance:
			velocity = Vector2.ZERO
			_trigger_battle(false)


## Applies current MonsterData stats, visuals, label, and aggro detection shape.
func apply_monster_data() -> void:
	if _body_visual == null:
		_cache_nodes()

	if monster_data == null:
		if _aggro_area != null:
			_aggro_area.monitoring = false
		return

	if _body_visual != null:
		_body_visual.color = monster_data.visual_color
		_body_visual.scale = ELITE_SCALE if monster_data.level >= ELITE_LEVEL_THRESHOLD else Vector2.ONE

	if _aggro_indicator != null:
		_aggro_indicator.color = AGGRO_INDICATOR_COLOR if monster_data.is_aggressive else PASSIVE_INDICATOR_COLOR

	if _info_label != null:
		_info_label.text = "Lv.%d %s" % [monster_data.level, monster_data.monster_name]

	var aggro_enabled: bool = monster_data.is_aggressive and monster_data.aggro_radius > 0.0
	if _aggro_shape != null:
		var base_shape: CircleShape2D = _aggro_shape.shape as CircleShape2D
		if base_shape != null:
			var unique_shape: CircleShape2D = base_shape.duplicate() as CircleShape2D
			if aggro_enabled:
				unique_shape.radius = monster_data.aggro_radius
			_aggro_shape.shape = unique_shape
		elif aggro_enabled:
			var created_shape: CircleShape2D = CircleShape2D.new()
			created_shape.radius = monster_data.aggro_radius
			_aggro_shape.shape = created_shape

	if _aggro_area != null:
		_aggro_area.monitoring = aggro_enabled


## Engages this monster from a player click/approach so the player acts first.
func engage_by_player() -> void:
	if _world_battle_active or _in_this_battle or monster_data == null:
		return
	_trigger_battle(true)


## Collects self and up to MAX_GROUP_SIZE - 1 nearby alive MonsterEntity nodes within group_join_radius.
func collect_group_monsters() -> Array[MonsterEntity]:
	var group: Array[MonsterEntity] = []
	if monster_data != null and not is_queued_for_deletion():
		group.append(self)

	if not is_inside_tree():
		return group
	var tree: SceneTree = get_tree()
	if tree == null:
		return group

	var candidates: Array[MonsterEntity] = []
	var nodes: Array[Node] = tree.get_nodes_in_group(&"monster")
	for node: Node in nodes:
		var other: MonsterEntity = node as MonsterEntity
		if other == null or other == self:
			continue
		if not is_instance_valid(other) or other.is_queued_for_deletion():
			continue
		if other.monster_data == null or other._in_this_battle:
			continue
		if global_position.distance_to(other.global_position) <= group_join_radius:
			candidates.append(other)

	candidates.sort_custom(func(a: MonsterEntity, b: MonsterEntity) -> bool:
		return global_position.distance_squared_to(a.global_position) < global_position.distance_squared_to(b.global_position)
	)

	for candidate: MonsterEntity in candidates:
		if group.size() >= MAX_GROUP_SIZE:
			break
		group.append(candidate)

	return group


## Builds the group encounter payload dictionary without mutating battle state.
func build_encounter_payload(player_initiated: bool = true) -> Dictionary:
	var group: Array[MonsterEntity] = collect_group_monsters()
	var enemies_payload: Array[Dictionary] = []
	for member: MonsterEntity in group:
		if member.monster_data != null:
			enemies_payload.append(member.monster_data.to_battle_dict())
	return {
		"monsters": group,
		"enemies": enemies_payload,
		"player_initiated": player_initiated,
	}


func _cache_nodes() -> void:
	_body_visual = get_node_or_null(^"BodyVisual") as Polygon2D
	_aggro_indicator = get_node_or_null(^"AggroIndicator") as Polygon2D
	_info_label = get_node_or_null(^"InfoLabel") as Label
	_aggro_area = get_node_or_null(^"AggroArea") as Area2D
	_aggro_shape = get_node_or_null(^"AggroArea/CollisionShape2D") as CollisionShape2D
	_contact_area = get_node_or_null(^"ContactArea") as Area2D


func _find_player_in_aggro_range() -> Node2D:
	if monster_data == null or not monster_data.is_aggressive or monster_data.aggro_radius <= 0.0:
		return null
	if not is_inside_tree():
		return null
	var tree: SceneTree = get_tree()
	if tree == null:
		return null
	var players: Array[Node] = tree.get_nodes_in_group(&"player")
	for node: Node in players:
		var player_node: Node2D = node as Node2D
		if player_node != null and is_instance_valid(player_node):
			if global_position.distance_to(player_node.global_position) <= monster_data.aggro_radius:
				return player_node
	return null


func _trigger_battle(player_initiated: bool) -> void:
	if _world_battle_active or _in_this_battle or monster_data == null:
		return

	var group: Array[MonsterEntity] = collect_group_monsters()
	var enemies_payload: Array[Dictionary] = []
	for member: MonsterEntity in group:
		member._in_this_battle = true
		member._chase_target = null
		member.velocity = Vector2.ZERO
		if member.monster_data != null:
			enemies_payload.append(member.monster_data.to_battle_dict())

	_world_battle_active = true
	if EventBus != null and not enemies_payload.is_empty():
		EventBus.battle_requested.emit(enemies_payload, player_initiated)


func _on_aggro_body_entered(body: Node2D) -> void:
	if _world_battle_active or _in_this_battle or _post_battle_grace > 0.0 or monster_data == null or not monster_data.is_aggressive:
		return
	if body != null and body.is_in_group(&"player"):
		_chase_target = body


func _on_aggro_body_exited(body: Node2D) -> void:
	if body != null and body == _chase_target:
		_chase_target = null
		velocity = Vector2.ZERO


func _on_contact_body_entered(body: Node2D) -> void:
	if _world_battle_active or _in_this_battle or _post_battle_grace > 0.0 or monster_data == null or not monster_data.is_aggressive:
		return
	if body != null and body.is_in_group(&"player"):
		_trigger_battle(false)


func _on_battle_started(_snapshot: Dictionary) -> void:
	_world_battle_active = true
	velocity = Vector2.ZERO


func _on_battle_ended(is_victory: bool) -> void:
	_world_battle_active = false
	_chase_target = null
	if _in_this_battle:
		_in_this_battle = false
		if is_victory:
			queue_free()
			return
	_post_battle_grace = POST_BATTLE_GRACE_SECONDS

class_name HumanAlly
extends CharacterBody3D
## Active 3D human companion unlocked via Shortwave Radio contact.
## Follows Eli on the navmesh, spots nearby threats, and provides suppressed cover fire.

const CHARACTER_MODEL := preload("res://actors/player/character_model.gd")
const MAYA_SCENE := preload("res://art/characters/maya.glb")
const ELI_SCENE := preload("res://art/characters/eli-hiker.glb")
const FEM_GAIT := preload("res://actors/shared/gaits/feminine.tres")

var ally_name := "Maya"
var ally_gender := "Girl"
var ally_role := "Navigator"
var following := true
var hidden_in_vehicle := false

var actor: Node3D
var agent: NavigationAgent3D
var protect_area: Area3D

var _fire_cd := 0.0
var _recoil := 0.0
var _heal_cd := 0.0
var _blocked_time := 0.0
var _speed_now := 0.0
var _aiming := false

func _ready() -> void:
	collision_layer = 0
	collision_mask = Layers.BLOCKING | Layers.SMALL_TREE
	floor_snap_length = 0.36

	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.28
	cap.height = 1.66
	col.shape = cap
	col.position.y = 0.84
	add_child(col)

	protect_area = Area3D.new()
	protect_area.name = "AllyProtectArea"
	protect_area.collision_layer = Layers.ANIMAL
	protect_area.collision_mask = 0
	protect_area.monitoring = false
	protect_area.monitorable = false
	var pcol := CollisionShape3D.new()
	var pbox := BoxShape3D.new()
	pbox.size = Vector3(0.60, 1.70, 0.60)
	pcol.shape = pbox
	pcol.position.y = 0.85
	protect_area.add_child(pcol)
	add_child(protect_area)

	agent = NavigationAgent3D.new()
	agent.radius = 0.32
	agent.height = 1.66
	agent.path_desired_distance = 0.6
	agent.target_desired_distance = 2.2
	add_child(agent)

	_rebuild_visual()
	add_to_group("human_allies")

func configure(p_name: String, p_gender: String, p_role: String) -> void:
	var rebuild := p_gender != ally_gender
	ally_name = p_name
	ally_gender = p_gender
	ally_role = p_role
	if rebuild and is_inside_tree():
		_rebuild_visual()

func _rebuild_visual() -> void:
	if is_instance_valid(actor):
		actor.queue_free()
	actor = CHARACTER_MODEL.new()
	actor.name = "AllyVisual"
	var scene: PackedScene = MAYA_SCENE if ally_gender == "Girl" else ELI_SCENE
	var gait: GaitStyle = FEM_GAIT if ally_gender == "Girl" else null
	actor.build(self, scene, gait)
	actor.use_weapon_kind(false, false, false)

func action_prompt() -> String:
	return "E  %s (%s): %s" % [ally_name, ally_role, "Hold Shelter" if following else "Follow Me"]

func toggle_follow() -> String:
	following = not following
	return "%s will follow you closely." % ally_name if following else "%s is holding watch at Shelter 07." % ally_name

func can_medic_patch() -> bool:
	return ally_role == "Medic" and _heal_cd <= 0.0

func use_medic_patch() -> void:
	_heal_cd = 45.0

func step(delta: float, leader_pos: Vector3, zombies: Array, feedback: Node3D, player_driving: bool) -> void:
	_fire_cd = maxf(0.0, _fire_cd - delta)
	_recoil = maxf(0.0, _recoil - delta * 4.0)
	_heal_cd = maxf(0.0, _heal_cd - delta)

	if player_driving and following:
		if not hidden_in_vehicle:
			hidden_in_vehicle = true
			visible = false
		global_position = leader_pos + Vector3(0.0, 0.2, 0.0)
		return
	elif hidden_in_vehicle:
		hidden_in_vehicle = false
		visible = true
		global_position = leader_pos + Vector3(-1.8, 0.05, 0.6)
		velocity = Vector3.ZERO

	# Look for closest live infected threat within 16m with line of sight.
	var target_enemy: Enemy = null
	var best_d := 16.0
	var space := get_world_3d().direct_space_state
	var eye := global_position + Vector3(0.0, 1.45, 0.0)
	for z in zombies:
		if not is_instance_valid(z) or not (z is Enemy):
			continue
		var walker := z as Enemy
		if walker.is_in_group("corpses") or walker.health.is_dead():
			continue
		var d := global_position.distance_to(walker.global_position)
		if d < best_d:
			var aim_pt := walker.global_position + Vector3(0.0, 1.05, 0.0)
			var ray := PhysicsRayQueryParameters3D.create(eye, aim_pt, Layers.SOLID)
			var hit := space.intersect_ray(ray)
			if hit.is_empty():
				best_d = d
				target_enemy = walker

	var desired_dir := Vector3.ZERO
	var leader_dist := Vector2(leader_pos.x - global_position.x, leader_pos.z - global_position.z).length()
	if following and leader_dist > 2.5:
		desired_dir = _next_step(leader_pos)

	var move_speed := 0.0
	if desired_dir.length_squared() > 0.01:
		move_speed = clampf(1.8 + leader_dist * 0.45, 2.0, 4.75)
		velocity.x = move_toward(velocity.x, desired_dir.x * move_speed, delta * 14.0)
		velocity.z = move_toward(velocity.z, desired_dir.z * move_speed, delta * 14.0)
	else:
		velocity.x = move_toward(velocity.x, 0.0, delta * 16.0)
		velocity.z = move_toward(velocity.z, 0.0, delta * 16.0)

	if is_on_floor():
		velocity.y = -0.04
	else:
		velocity.y -= 17.0 * delta

	var prior := global_position
	move_and_slide()
	_speed_now = Vector2(global_position.x - prior.x, global_position.z - prior.z).length() / maxf(delta, 0.001)

	if following and leader_dist > 14.0 and _speed_now < 0.25:
		_blocked_time += delta
		if _blocked_time > 3.2:
			_respawn_near(leader_pos)
	else:
		_blocked_time = 0.0

	_aiming = target_enemy != null
	if target_enemy != null:
		var look_vec := target_enemy.global_position - global_position
		look_vec.y = 0.0
		if look_vec.length_squared() > 0.01:
			rotation.y = lerp_angle(rotation.y, atan2(-look_vec.x, -look_vec.z), minf(1.0, delta * 11.0))
		if _fire_cd <= 0.0:
			_fire_cd = 2.6 if ally_role != "Navigator" else 2.2
			_recoil = 1.0
			var hit_pt := target_enemy.global_position + Vector3(0.0, 1.05, 0.0)
			var shot_dir := (hit_pt - eye).normalized()
			var barrel_node := actor.get("barrel") as Node3D if is_instance_valid(actor) else null
			var muzzle: Vector3 = barrel_node.global_position if barrel_node != null else eye
			if feedback != null:
				feedback.fired(muzzle, hit_pt, false, false)
				feedback.blood(hit_pt, -shot_dir, false, false)
			target_enemy.react_to_hit(hit_pt, shot_dir, false, target_enemy.health.current <= 1)
			target_enemy.health.damage(1, hit_pt, shot_dir)
	elif desired_dir.length_squared() > 0.01:
		rotation.y = lerp_angle(rotation.y, atan2(-desired_dir.x, -desired_dir.z), minf(1.0, delta * 9.0))

	if is_instance_valid(actor):
		var running := _speed_now > 2.85
		actor.animate(delta, _speed_now, running, _aiming, true, false, _recoil, 0.0, false)

func _next_step(goal: Vector3) -> Vector3:
	var straight := goal - global_position
	straight.y = 0.0
	if NavigationServer3D.map_get_iteration_id(agent.get_navigation_map()) == 0:
		return straight.normalized()
	agent.target_position = goal
	var next := agent.get_next_path_position() - global_position
	next.y = 0.0
	return next.normalized() if next.length_squared() > 0.0001 else straight.normalized()

func _respawn_near(leader_pos: Vector3) -> void:
	var map := agent.get_navigation_map()
	var target := leader_pos
	if NavigationServer3D.map_get_iteration_id(map) > 0:
		target = NavigationServer3D.map_get_closest_point(map, leader_pos)
	global_position = target + Vector3(1.4, 0.08, 0.0)
	velocity = Vector3.ZERO
	_blocked_time = 0.0

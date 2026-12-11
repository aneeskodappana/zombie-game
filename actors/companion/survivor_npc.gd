class_name SurvivorNPC
extends CharacterBody3D
## Autonomous surviving human neighbor (Lara Croft or Maya).
## Patrols her own shelter compound, engages nearby infected, greets/aids the player,
## and drives her Cruiser along Blackpine's road network.

const CHARACTER_MODEL := preload("res://actors/player/character_model.gd")
const LARA_SCENE := preload("res://art/characters/lara-croft.glb")
const MAYA_SCENE := preload("res://art/characters/maya.glb")
const FEM_GAIT := preload("res://actors/shared/gaits/feminine.tres")

enum State { BASE_PATROL, APPROACH_CAR, DRIVING }

var survivor_name := "Lara Croft"
var character_kind := "lara"  # "lara" or "maya"
var shelter_title := "Shelter 09 (West Ridge)"
var status_line := "Holding West Ridge perimeter."
var gift_cooldown := 0.0
var has_player_passenger := false
var player_wants_exit := false

var state := State.BASE_PATROL
var cruiser: Cruiser
var actor: Node3D
var body_col: CollisionShape3D
var protect_area: Area3D
var agent: NavigationAgent3D

var patrol_points: Array[Vector3] = []
var drive_route: Array[Vector2] = []
var car_pad_pos := Vector3.ZERO
var _patrol_idx := 0
var _patrol_pause := 0.0
var _drive_idx := 0
var _state_timer := 12.0
var _stuck_timer := 0.0
var _hard_stuck_timer := 0.0
var _reverse_timer := 0.0
var _reverse_steer := 1.0
var _fire_cd := 0.0
var _recoil := 0.0
var _speed_now := 0.0
var _aiming := false
var _scan_phase := 0.0
var _last_pos := Vector3.ZERO
var _foot_stuck := 0.0

func _ready() -> void:
	collision_layer = 0
	collision_mask = Layers.BLOCKING | Layers.SMALL_TREE
	floor_snap_length = 0.36

	body_col = CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.28
	cap.height = 1.66
	body_col.shape = cap
	body_col.position.y = 0.84
	add_child(body_col)

	protect_area = Area3D.new()
	protect_area.name = "SurvivorProtectArea"
	protect_area.collision_layer = Layers.ANIMAL
	protect_area.collision_mask = 0
	protect_area.monitoring = false
	protect_area.monitorable = false
	var pcol := CollisionShape3D.new()
	var pbox := BoxShape3D.new()
	pbox.size = Vector3(0.62, 1.72, 0.62)
	pcol.shape = pbox
	pcol.position.y = 0.86
	protect_area.add_child(pcol)
	add_child(protect_area)

	agent = NavigationAgent3D.new()
	agent.radius = 0.32
	agent.height = 1.66
	agent.path_desired_distance = 0.65
	agent.target_desired_distance = 1.35
	add_child(agent)

	_build_visual()
	add_to_group("survivor_neighbors")
	_last_pos = global_position

func configure(spec: Dictionary) -> void:
	survivor_name = str(spec.get("name", "Lara Croft"))
	character_kind = str(spec.get("kind", "lara"))
	shelter_title = str(spec.get("shelter", "Shelter 09"))
	status_line = str(spec.get("status", "Patrolling the pines."))
	patrol_points.clear()
	for p in spec.get("patrol_points", []):
		patrol_points.append(p)
	drive_route.clear()
	for wp in spec.get("drive_route", []):
		drive_route.append(wp)
	car_pad_pos = spec.get("car_pad_pos", Vector3.ZERO)
	_state_timer = float(spec.get("initial_drive_delay", 14.0))
	if is_inside_tree():
		_build_visual()

func _build_visual() -> void:
	if is_instance_valid(actor):
		actor.queue_free()
	actor = CHARACTER_MODEL.new()
	actor.name = "SurvivorVisual"
	var scene: PackedScene = LARA_SCENE if character_kind == "lara" else MAYA_SCENE
	actor.build(self, scene, FEM_GAIT)
	# Lara carries the revolver; Maya carries the tactical sidearm.
	actor.use_weapon_kind(character_kind == "lara", false, false)

func _process(delta: float) -> void:
	if state == State.DRIVING and is_instance_valid(cruiser) and not cruiser.destroyed and is_instance_valid(actor):
		actor.drive_pose(cruiser.driver_frame(), cruiser.driver_wheel(), cruiser.steering_pose, delta)

func step(delta: float, player_pos: Vector3, zombies: Array, feedback: Node3D, world: World, is_night: bool) -> void:
	_fire_cd = maxf(0.0, _fire_cd - delta)
	_recoil = maxf(0.0, _recoil - delta * 4.0)
	gift_cooldown = maxf(0.0, gift_cooldown - delta)
	_scan_phase += delta

	if state == State.DRIVING:
		_step_driving(delta, player_pos, world, is_night)
		return

	if state == State.APPROACH_CAR:
		_step_approach_car(delta, zombies, feedback)
		return

	_step_patrol(delta, player_pos, zombies, feedback, is_night)

func _step_patrol(delta: float, player_pos: Vector3, zombies: Array, feedback: Node3D, _is_night: bool) -> void:
	_state_timer -= delta
	if (has_player_passenger or _state_timer <= 0.0) and is_instance_valid(cruiser) and not cruiser.destroyed and not drive_route.is_empty():
		state = State.APPROACH_CAR
		_foot_stuck = 0.0
		return

	var threat := _find_visible_threat(zombies, 19.0)
	_aiming = threat != null

	var desired_dir := Vector3.ZERO
	var move_speed := 0.0
	if threat != null:
		var dist := global_position.distance_to(threat.global_position)
		if dist < 3.4:
			var away := global_position - threat.global_position
			away.y = 0.0
			desired_dir = away.normalized()
			move_speed = 2.1
		elif dist > 13.0:
			desired_dir = _next_step(threat.global_position)
			move_speed = 3.2
	elif not patrol_points.is_empty():
		var target := patrol_points[_patrol_idx % patrol_points.size()]
		var flat_off := Vector2(target.x - global_position.x, target.z - global_position.z)
		if flat_off.length() <= 1.25:
			_patrol_pause += delta
			if _patrol_pause >= 2.8:
				_patrol_pause = 0.0
				_patrol_idx = (_patrol_idx + 1) % patrol_points.size()
		else:
			_patrol_pause = 0.0
			desired_dir = _next_step(target)
			move_speed = 2.15

	_apply_pedestrian_motion(delta, desired_dir, move_speed, threat, player_pos, feedback)

func _step_approach_car(delta: float, zombies: Array, feedback: Node3D) -> void:
	if not is_instance_valid(cruiser) or cruiser.destroyed or drive_route.is_empty():
		state = State.BASE_PATROL
		_state_timer = 20.0
		return

	var threat := _find_visible_threat(zombies, 14.0)
	_aiming = threat != null
	var door_pos := cruiser.door_position()
	var flat_dist := Vector2(door_pos.x - global_position.x, door_pos.z - global_position.z).length()
	_foot_stuck += delta
	if flat_dist <= 2.4 or _foot_stuck > 12.0:
		_enter_cruiser()
		return

	var desired_dir := _next_step(door_pos)
	_apply_pedestrian_motion(delta, desired_dir, 3.65, threat, Vector3.INF, feedback)

func _enter_cruiser() -> void:
	if not is_instance_valid(cruiser) or cruiser.destroyed:
		state = State.BASE_PATROL
		return
	state = State.DRIVING
	_drive_idx = 0
	_stuck_timer = 0.0
	_hard_stuck_timer = 0.0
	_reverse_timer = 0.0
	if body_col != null:
		body_col.set_deferred("disabled", true)
	cruiser.headlight_mode = 1
	cruiser.set_occupied(true)
	global_position = cruiser.seat_position()
	rotation.y = cruiser.rotation.y
	velocity = Vector3.ZERO
	if is_instance_valid(actor):
		actor.drive_pose(cruiser.driver_frame(), cruiser.driver_wheel(), cruiser.steering_pose, 0.0)
		actor.reset_physics_interpolation()

func _exit_cruiser() -> void:
	if is_instance_valid(cruiser):
		cruiser.drive(0.016, 0.0, 0.0, true)
		cruiser.set_occupied(false)
		var exit_pt := cruiser.exit_position(body_col, get_rid())
		if exit_pt == Vector3.INF:
			exit_pt = cruiser.global_position + cruiser.global_basis.x * 1.9 + Vector3.UP * 0.1
		global_position = exit_pt
		rotation.y = cruiser.rotation.y
	if body_col != null:
		body_col.set_deferred("disabled", false)
	velocity = Vector3.ZERO
	state = State.BASE_PATROL
	_patrol_idx = 0
	_patrol_pause = 0.0
	_state_timer = randf_range(24.0, 36.0)
	reset_physics_interpolation()

func _step_driving(delta: float, player_pos: Vector3, world: World, is_night: bool) -> void:
	if not is_instance_valid(cruiser) or cruiser.destroyed:
		_exit_cruiser()
		return

	var want_mode := 2 if is_night else 1
	if cruiser.headlight_mode != want_mode:
		cruiser.headlight_mode = want_mode
		cruiser._apply_headlight_state()

	var target_xz: Vector2 = drive_route[_drive_idx % drive_route.size()]
	var car_xz := Vector2(cruiser.global_position.x, cruiser.global_position.z)
	var dist_to_wp := car_xz.distance_to(target_xz)
	var is_final_pad := (_drive_idx == drive_route.size() - 1)

	if not is_final_pad and dist_to_wp < 5.8:
		_drive_idx += 1
		target_xz = drive_route[_drive_idx % drive_route.size()]
		dist_to_wp = car_xz.distance_to(target_xz)
		is_final_pad = (_drive_idx == drive_route.size() - 1)

	if is_final_pad and dist_to_wp < 3.6:
		cruiser.drive(delta, 0.0, 0.0, true)
		global_position = cruiser.seat_position()
		rotation.y = cruiser.rotation.y
		if absf(cruiser.speed) < 0.75 and not has_player_passenger:
			_exit_cruiser()
		elif has_player_passenger and absf(cruiser.speed) < 0.45 and not player_wants_exit:
			# Start another patrol loop while the player is riding along.
			_drive_idx = 0
		return

	# Smooth lookahead across upcoming corners to avoid sharp overshoot.
	var aim_xz := target_xz
	if not is_final_pad and dist_to_wp < 11.5:
		var next_xz: Vector2 = drive_route[(_drive_idx + 1) % drive_route.size()]
		var blend := clampf(1.0 - dist_to_wp / 11.5, 0.0, 0.65)
		aim_xz = target_xz.lerp(next_xz, blend)

	var to_target := Vector3(aim_xz.x - cruiser.global_position.x, 0.0, aim_xz.y - cruiser.global_position.z)
	var to_dir := to_target.normalized() if to_target.length_squared() > 0.01 else -cruiser.global_basis.z
	var fwd := Vector3(-cruiser.global_basis.z.x, 0.0, -cruiser.global_basis.z.z).normalized()
	var right := Vector3(cruiser.global_basis.x.x, 0.0, cruiser.global_basis.x.z).normalized()

	var right_dot := right.dot(to_dir)
	var fwd_dot := fwd.dot(to_dir)
	var steer_input := clampf(right_dot * 1.75, -1.0, 1.0)
	if fwd_dot < 0.0:
		steer_input = 1.0 if right_dot >= 0.0 else -1.0

	var desired_speed := 9.2 if (dist_to_wp > 16.0 and fwd_dot > 0.78) else (6.0 if fwd_dot > 0.35 else 4.0)
	if is_final_pad and dist_to_wp < 12.0:
		desired_speed = 4.0
	if world != null and world.has_method("flood_depth_at"):
		var fdepth: float = float(world.call("flood_depth_at", cruiser.global_position))
		if fdepth > 0.06:
			desired_speed = minf(desired_speed, 4.4)

	var throttle := 0.0
	var braking := false

	# Check forward obstacles (walls, trunks, other cars, pedestrian player) tilted with car slope; ignore terrain.
	var space := get_world_3d().direct_space_state
	var yield_to_player := false
	var steer_bias := 0.0
	var fwd3 := (-cruiser.global_basis.z).normalized()
	var right3 := cruiser.global_basis.x.normalized()
	var origin_base := cruiser.global_position + cruiser.global_basis.y * 1.15 + fwd3 * 2.25
	var excl: Array[RID] = [cruiser.get_rid()]
	var session := get_parent()
	if has_player_passenger and session != null and is_instance_valid(session.get("eli")):
		excl.append((session.get("eli") as CollisionObject3D).get_rid())
	for side_sign: float in [-1.0, 1.0]:
		var ray_start: Vector3 = origin_base + right3 * (side_sign * 0.74)
		var ray_end: Vector3 = ray_start + fwd3 * 8.5
		var q := PhysicsRayQueryParameters3D.create(ray_start, ray_end, Layers.BLOCKING | Layers.VEHICLE | Layers.PLAYER, excl)
		var hit := space.intersect_ray(q)
		if not hit.is_empty():
			var col_obj: Object = hit.collider
			if col_obj is Node and (col_obj as Node).is_in_group("soft_ground"):
				continue
			var d: float = ray_start.distance_to(hit.position)
			if col_obj is Player or (col_obj is Cruiser and not bool(col_obj.get("ai_controlled"))):
				if not has_player_passenger and d < 7.5:
					yield_to_player = true
			elif d < 6.0:
				steer_bias -= side_sign * (1.0 - d / 6.0) * 1.45

	if not has_player_passenger and player_pos != Vector3.INF and cruiser.global_position.distance_to(player_pos) < 5.5 and fwd.dot((player_pos - cruiser.global_position).normalized()) > 0.4:
		yield_to_player = true

	steer_input = clampf(steer_input + steer_bias, -1.0, 1.0)

	# Smart backing-out when leaving a nose-in parking pad with target behind the car.
	var backing_out := fwd_dot < -0.25 and car_xz.distance_to(Vector2(car_pad_pos.x, car_pad_pos.z)) < 18.0 and _drive_idx <= 2
	if player_wants_exit:
		braking = true
		throttle = 0.0
		_stuck_timer = 0.0
		_hard_stuck_timer = 0.0
	elif _reverse_timer > 0.0:
		_reverse_timer -= delta
		throttle = -0.68
		steer_input = _reverse_steer
		braking = false
	elif yield_to_player:
		braking = true
		_stuck_timer = 0.0
		_hard_stuck_timer = 0.0
	elif backing_out:
		throttle = -0.68
		steer_input = clampf(-right_dot * 1.35, -0.80, 0.80)
		braking = false
		_stuck_timer = 0.0
		_hard_stuck_timer = 0.0
	else:
		if absf(cruiser.speed) < 0.40 or cruiser.global_basis.y.y < 0.72:
			_stuck_timer += delta
			_hard_stuck_timer += delta
			if _hard_stuck_timer > 7.5 and world != null:
				var next_wp: Vector2 = drive_route[(_drive_idx + 1) % drive_route.size()]
				var rec_y := world.surface_height(target_xz.x, target_xz.y) + 0.18
				var rec_pos := Vector3(target_xz.x, rec_y, target_xz.y)
				var look_dir := Vector3(next_xz_or(target_xz, next_wp).x - target_xz.x, 0.0, next_xz_or(target_xz, next_wp).y - target_xz.y)
				var yaw := atan2(-look_dir.x, -look_dir.z) if look_dir.length_squared() > 0.01 else cruiser.rotation.y
				cruiser.global_transform = Transform3D(Basis(Vector3.UP, yaw), rec_pos)
				cruiser.linear_velocity = Vector3.ZERO
				cruiser.angular_velocity = Vector3.ZERO
				_stuck_timer = 0.0
				_hard_stuck_timer = 0.0
			elif _stuck_timer > 2.2:
				_reverse_timer = 1.45
				_reverse_steer = -signf(steer_input) if absf(steer_input) > 0.1 else 1.0
				_stuck_timer = 0.0
		else:
			_stuck_timer = 0.0
			_hard_stuck_timer = 0.0

		if cruiser.speed < desired_speed - 0.5:
			throttle = 0.74 if cruiser.speed < desired_speed * 0.65 else 0.44
		elif cruiser.speed > desired_speed + 1.5:
			braking = true

	cruiser.drive(delta, steer_input, throttle, braking)
	global_position = cruiser.seat_position()
	rotation.y = cruiser.rotation.y

func next_xz_or(cur: Vector2, nxt: Vector2) -> Vector2:
	return cur if cur.distance_squared_to(nxt) < 0.1 else nxt

func _apply_pedestrian_motion(delta: float, desired_dir: Vector3, move_speed: float, threat: Enemy, player_pos: Vector3, feedback: Node3D) -> void:
	if desired_dir.length_squared() > 0.01 and move_speed > 0.05:
		var eff_move := move_speed
		var session := get_parent()
		var w: Variant = session.get("world") if session != null else null
		if w != null and w.has_method("flood_depth_at"):
			var fd: float = float(w.call("flood_depth_at", global_position))
			if fd > 0.08:
				eff_move *= lerpf(1.0, 0.70, clampf(fd / 0.45, 0.0, 1.0))
		velocity.x = move_toward(velocity.x, desired_dir.x * eff_move, delta * 14.0)
		velocity.z = move_toward(velocity.z, desired_dir.z * eff_move, delta * 14.0)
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

	if threat != null:
		var look_vec := threat.global_position - global_position
		look_vec.y = 0.0
		if look_vec.length_squared() > 0.01:
			rotation.y = lerp_angle(rotation.y, atan2(-look_vec.x, -look_vec.z), minf(1.0, delta * 11.0))
		if _fire_cd <= 0.0:
			_fire_cd = 1.95 if character_kind == "lara" else 2.25
			_recoil = 1.0
			var eye := global_position + Vector3(0.0, 1.45, 0.0)
			var hit_pt := threat.global_position + Vector3(0.0, 1.05, 0.0)
			var shot_dir := (hit_pt - eye).normalized()
			var barrel_node := actor.get("barrel") as Node3D if is_instance_valid(actor) else null
			var muzzle: Vector3 = barrel_node.global_position if barrel_node != null else eye
			if feedback != null:
				feedback.fired(muzzle, hit_pt, character_kind == "lara", false)
				feedback.blood(hit_pt, -shot_dir, false, false)
			threat.react_to_hit(hit_pt, shot_dir, false, threat.health.current <= 1)
			threat.health.damage(1, hit_pt, shot_dir)
	elif desired_dir.length_squared() > 0.01:
		rotation.y = lerp_angle(rotation.y, atan2(-desired_dir.x, -desired_dir.z), minf(1.0, delta * 8.5))
	elif player_pos != Vector3.INF and global_position.distance_to(player_pos) < 5.0:
		var toward_p := player_pos - global_position
		toward_p.y = 0.0
		if toward_p.length_squared() > 0.01:
			rotation.y = lerp_angle(rotation.y, atan2(-toward_p.x, -toward_p.z), minf(1.0, delta * 5.0))
	else:
		# Gentle idle perimeter look scan
		rotation.y += sin(_scan_phase * 0.45) * 0.12 * delta

	if is_instance_valid(actor):
		var running := _speed_now > 2.85
		actor.animate(delta, _speed_now, running, _aiming, true, false, _recoil, 0.0, false)

func _find_visible_threat(zombies: Array, max_range: float) -> Enemy:
	var best: Enemy = null
	var best_d := max_range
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
			if space.intersect_ray(ray).is_empty():
				best_d = d
				best = walker
	return best

func _next_step(goal: Vector3) -> Vector3:
	var straight := goal - global_position
	straight.y = 0.0
	if NavigationServer3D.map_get_iteration_id(agent.get_navigation_map()) == 0:
		return straight.normalized()
	agent.target_position = goal
	var next := agent.get_next_path_position() - global_position
	next.y = 0.0
	return next.normalized() if next.length_squared() > 0.0001 else straight.normalized()

func action_prompt() -> String:
	return "E  Talk to %s (%s)" % [survivor_name, "Driving" if state == State.DRIVING else shelter_title]

func interact(session) -> String:
	if gift_cooldown <= 0.0 and session != null and session.rules != null:
		gift_cooldown = 120.0
		if character_kind == "maya" and session.rules.health < 90.0:
			session.rules.health = minf(100.0, session.rules.health + 15.0)
			return "Maya: \"You're bruised up — take this bandage (+15 Health). Shelter 11 is open anytime.\""
		if character_kind == "lara":
			session.rules.reserve += 8
			return "Lara Croft: \"West Ridge is holding. Here's 8 spare rounds for the road.\""
		return "Maya: \"Just finished checking the east highway. Watch for infected near the timber bridge.\""
	if state == State.DRIVING:
		return "%s: \"Running highway patrol — stay sharp out there!\"" % survivor_name
	return "%s: \"%s\"" % [survivor_name, status_line]

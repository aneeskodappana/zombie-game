class_name Enemy
extends CharacterBody3D
## An infected or creature. What it looks like and how it behaves comes from an
## EnemyData resource; pathing uses Godot's navigation mesh (NavigationAgent3D)
## instead of hand-cast ray feelers.

signal died

const MOTION := preload("res://actors/shared/human_motion.gd")
const MESH_OPT := preload("res://core/mesh_opt.gd")
const CREATURE_GAIT := preload("res://actors/enemies/creature_gait.gd")
const FIRE_FX := preload("res://core/fire_fx.gd")
const SNEAK_SPOT_METERS := 3.0
const CORPSE_SECONDS := 65.0
const DOWN_SECONDS := 3.2
const CREATURE_FALL_SECONDS := 0.70
const TONGUE_LASH_SECONDS := 0.36
const VEHICLE_CONTACT_BREACH_SECONDS := 2.4

@export var data: EnemyData
## Below this height the enemy is returned home (keeps it out of the bunker). Set by the world.
var floor_height := -INF
var health: Health
var agent: NavigationAgent3D
var safe_velocity := Vector3.ZERO
## Push from the car's bumper; added to the walking velocity and decays quickly.
var shove_velocity := Vector3.ZERO
var stun := 0.0
var motion := MOTION.new()
var rng := RandomNumberGenerator.new()
var pace := 0.0
var alert := false
var breathing: AudioStreamPlayer3D
var breath_audio: AudioStream
var breath_bank: Dictionary = {}
var _groan_cd := 1.0
var _vocal_kind := &""
var _base_voice_pitch := 1.0
var home := Vector3.ZERO
var drift := Vector3.ZERO
var base_speed := 0.0
var strike_time := 0.0
var windup := 0.0
var attack_recovery := 0.0
var roam_time := 0.0
var bias := 0.0
var body_scale := 1.0
var detected_distance := 13.0
var investigate_pos := Vector3.INF
var investigate_timer := 0.0
var down_time := 0.0
var fall_time := 0.0
var standing_hitbox: CollisionShape3D
var head_hitbox: Area3D
var downed_hitbox: Area3D
var creature_visual: Node3D
var creature_gait: CREATURE_GAIT
var tongue_mesh: MeshInstance3D
var tongue_shapes := Vector3i(-1, -1, -1)
var tongue_lash_time := 0.0
var body_height := 1.69
var _hit_mats: Array[Dictionary] = []
var _hit_flash := 0.0
var _hit_flash_head := false
var _hit_lean := 0.0
var _hit_back := 0.0
var _hit_twist := 0.0
var _death_slide := Vector3.ZERO
var _corpse_jolt := 0.0
var _corpse_roll_sign := 1.0
var _fall_start := 0.0
var _idle_clip: StringName = &"infected_idle"
var _idle_switch_time := 0.0
var _walk_clip: StringName = &"shamble"
var _walk_ref_speed := 1.32
var _attack_clips: Array[StringName] = [&"strike"]
var _attack_clip: StringName = &"strike"
var _attack_rate := 1.7
var _attack_restart := false
var _death_clip: StringName = &"death"
var _stand_up_clip: StringName = &"stand_up"
var _feeding := false
var _crawling := false
var _has_screamed := false
var _scream_time := 0.0
var _scream_clip: StringName = &"scream"
var _scream_restart := false
var _stand_up_time := 0.0
var _stand_up_restart := false
var _hit_react_time := 0.0
var _hit_react_clip: StringName = &"hit_flinch"
var _hit_react_restart := false
var burn_time := 0.0
var fire_exposure := 0.0
var vehicle_contact_time := 0.0
var _in_fire := false
var _burn_tick := 0.0
var _fire_fx: GPUParticles3D

func _ready() -> void:
	set_process(false)
	collision_layer = Layers.ENEMY
	collision_mask = Layers.WALKERS
	floor_snap_length = 0.27
	rng.randomize()
	bias = rng.randf()
	base_speed = rng.randf_range(data.speed_range.x, data.speed_range.y)
	body_scale = rng.randf_range(data.scale_range.x, data.scale_range.y)
	health = Health.new()
	health.name = "Health"
	health.reset(mini(data.health, 3))
	health.died.connect(_on_died)
	add_child(health)
	motion.pace_factor = rng.randf_range(0.86, 1.13)
	detected_distance = rng.randf_range(data.notice_range.x, data.notice_range.y)
	body_height = data.body_height
	home = position
	standing_hitbox = CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = data.collision_radius * body_scale
	capsule.height = body_height * body_scale
	standing_hitbox.shape = capsule
	standing_hitbox.position.y = capsule.height * 0.50
	add_child(standing_hitbox)
	head_hitbox = Area3D.new()
	head_hitbox.name = "HeadHitbox"
	head_hitbox.collision_layer = Layers.ENEMY
	head_hitbox.collision_mask = 0
	head_hitbox.monitoring = false
	head_hitbox.monitorable = false
	var head_shape := CollisionShape3D.new()
	var head_sphere := SphereShape3D.new()
	head_sphere.radius = (0.30 if data.is_creature else 0.22) * body_scale
	head_shape.shape = head_sphere
	head_hitbox.add_child(head_shape)
	head_hitbox.position = Vector3(0.0, capsule.height * 0.86, 0.0)
	add_child(head_hitbox)
	downed_hitbox = Area3D.new()
	downed_hitbox.collision_layer = 0
	downed_hitbox.collision_mask = 0
	downed_hitbox.monitoring = false
	downed_hitbox.monitorable = false
	var prone_shape := CollisionShape3D.new()
	var prone_capsule := CapsuleShape3D.new()
	prone_capsule.radius = 0.28 * body_scale
	prone_capsule.height = 1.65 * body_scale
	prone_shape.shape = prone_capsule
	prone_shape.position = Vector3(0, 0.26, 0.42) * body_scale
	prone_shape.rotation.x = PI * 0.5
	if data.is_creature:
		prone_capsule.radius = capsule.radius * 0.73
		prone_capsule.height = capsule.height
		prone_shape.position = Vector3.UP * capsule.radius
		prone_shape.rotation = Vector3(0, 0, PI * 0.5)
	downed_hitbox.add_child(prone_shape)
	add_child(downed_hitbox)
	if data.is_creature:
		creature_visual = Node3D.new()
		creature_visual.position.y = standing_hitbox.position.y
		add_child(creature_visual)
		var model := data.model.instantiate() as Node3D
		model.rotation.y = PI
		model.scale = Vector3.ONE * body_scale
		creature_visual.add_child(model)
		creature_gait = CREATURE_GAIT.new(model, data.gait_style)
		for child in model.find_children("*", "MeshInstance3D", true, false):
			var mesh := child as MeshInstance3D
			var lash := mesh.find_blend_shape_by_name(&"TongueLash")
			if lash >= 0:
				tongue_mesh = mesh
				tongue_shapes = Vector3i(mesh.find_blend_shape_by_name(&"TongueLeft"), mesh.find_blend_shape_by_name(&"TongueRight"), lash)
				break
	else:
		motion.create(data.model, self, data.faces_positive_z, Color.WHITE.lerp(data.tint, rng.randf_range(0.24, 0.87)))
		motion.model.scale = Vector3.ONE * body_scale
		motion.install_zombie_pack()
		_init_zombie_profile()
	_collect_hit_materials(self)
	MESH_OPT.simplify_scene_meshes(self, 22000)
	_sync_head_hitbox()
	var overlap := Vector2.from_angle(rng.randf() * TAU)
	drift = home + Vector3(overlap.x, 0, overlap.y) * rng.randf_range(0.9, 3.1)
	_groan_cd = rng.randf_range(0.6, 3.4)
	_base_voice_pitch = rng.randf_range(0.64, 0.84) if (data != null and data.is_creature) else clampf(rng.randf_range(0.84, 1.14) / maxf(body_scale, 0.75), 0.72, 1.24)
	breathing = AudioStreamPlayer3D.new()
	breathing.stream = breath_audio
	breathing.max_distance = 18.0
	breathing.unit_size = 3.2
	breathing.panning_strength = 1.15
	breathing.pitch_scale = _base_voice_pitch
	breathing.volume_db = -12.0
	breathing.position.y = 1.34
	add_child(breathing)
	agent = NavigationAgent3D.new()
	agent.radius = maxf(0.3, data.collision_radius * body_scale)
	agent.height = body_height * body_scale
	agent.path_desired_distance = 0.6
	agent.target_desired_distance = 0.8
	agent.avoidance_enabled = true
	agent.max_speed = data.speed_range.y * 1.4
	agent.velocity_computed.connect(func(safe: Vector3) -> void: safe_velocity = safe)
	add_child(agent)
	add_to_group("wanderers")

func hear_sound(at: Vector3, radius: float, duration := 8.5, force_distract := false) -> void:
	if is_in_group("corpses") or down_time > 0.0:
		return
	var eff_radius := radius * (data.hearing_sensitivity if data != null else 1.0)
	if global_position.distance_to(at) <= eff_radius:
		investigate_pos = at
		investigate_timer = duration
		if _feeding:
			_wake_from_feeding()
		if force_distract:
			alert = false
			windup = 0.0
		_groan(false, &"groan")

func step(delta: float, target: Vector3, exposed: bool, noisy: bool, torch: bool, sneaking := false, siege_target := Vector3.INF, vehicle: Node3D = null, sight_multiplier := 1.0, is_night := false, hearing_multiplier := 1.0) -> bool:
	_update_fire(delta, vehicle)
	if is_in_group("corpses"):
		return false
	if down_time > 0.0:
		_advance_knockdown(delta)
		return false
	stun = maxf(0.0, stun - delta)
	attack_recovery = maxf(0, attack_recovery - delta)
	strike_time = maxf(0, strike_time - delta)
	_scream_time = maxf(0.0, _scream_time - delta)
	_stand_up_time = maxf(0.0, _stand_up_time - delta)
	_hit_react_time = maxf(0.0, _hit_react_time - delta)
	_idle_switch_time -= delta
	if investigate_timer > 0.0:
		investigate_timer = maxf(0.0, investigate_timer - delta)
		if investigate_timer <= 0.0 or (investigate_pos != Vector3.INF and global_position.distance_to(investigate_pos) < 1.35):
			investigate_timer = 0.0
			investigate_pos = Vector3.INF
	roam_time -= delta
	if roam_time <= 0:
		roam_time = rng.randf_range(2.8, 7.0)
		drift = home + Vector3(rng.randf_range(-3.2, 3.2), 0, rng.randf_range(-2.7, 2.3))
	var in_vehicle := vehicle != null and is_instance_valid(vehicle) and not bool(vehicle.get("destroyed")) and bool(vehicle.get("occupied"))
	var toward := target - global_position
	toward.y = 0
	var distance := _distance_to_vehicle_hull(vehicle) if in_vehicle else toward.length()
	var line_exclude: Array[RID] = []
	if in_vehicle and vehicle is CollisionObject3D:
		line_exclude.append((vehicle as CollisionObject3D).get_rid())
	var hearing := (data.hearing_sensitivity if data != null else 1.0) * hearing_multiplier
	if exposed and not alert:
		var sight_range := (SNEAK_SPOT_METERS if sneaking else detected_distance) * sight_multiplier
		if is_night and not sneaking:
			sight_range *= 1.15
		var range_m := sight_range + (5.7 if torch else 0.0)
		var direct_sight := distance < range_m and _has_line(target + Vector3(0, 1.07, 0), line_exclude)
		if direct_sight or (noisy and distance < 5.5):
			alert = true
			investigate_timer = 0.0
			investigate_pos = Vector3.INF
			if _feeding:
				_wake_from_feeding()
			else:
				_trigger_alert_reaction(target, distance)
		elif noisy and distance < 24.0 * hearing and investigate_timer <= 0.5:
			investigate_pos = target
			investigate_timer = 5.5
			if _feeding:
				_wake_from_feeding()
			_groan()
	elif not exposed:
		alert = false
		windup = 0.0
	elif alert and sneaking and distance > 18.0 and not _has_line(target + Vector3(0, 1.07, 0), line_exclude):
		# Breaking line of sight while sneaking drops aggro into investigation at last seen spot.
		alert = false
		investigate_pos = target
		investigate_timer = 4.5
	var reach := data.reach
	if in_vehicle and distance <= reach + 0.25:
		vehicle_contact_time += delta
		if burn_time > 0.0:
			vehicle.call("ignite", 5.5, true)
	else:
		vehicle_contact_time = maxf(0.0, vehicle_contact_time - delta * 1.5)
	var attack_landed := false
	var lunge := false
	var effective_reach := maxf(1.15, reach * 0.86) if _crawling else reach
	var strike_reach := effective_reach + (0.20 if in_vehicle else -0.16)
	if exposed and alert and distance < strike_reach and attack_recovery <= 0 and windup <= 0 and stun <= 0.0 and _stand_up_time <= 0.0 and _scream_time <= 0.0:
		_begin_attack_windup()
		_groan(true, &"snarl")
	_update_close_audio(delta, distance, exposed)
	if stun > 0:
		windup = 0.0
		strike_time = 0.0
	elif windup > 0:
		windup -= delta
		if windup <= 0:
			lunge = true
			var hit_reach := effective_reach + (0.30 if in_vehicle else 0.0)
			if exposed and distance < hit_reach and _has_line(target + Vector3(0, 1.0, 0), line_exclude):
				if in_vehicle:
					vehicle.call("take_damage", data.damage * 0.9, false)
					if vehicle_contact_time >= VEHICLE_CONTACT_BREACH_SECONDS:
						attack_landed = true
				else:
					attack_landed = true
	var approaching_fence := not exposed and siege_target != Vector3.INF
	var investigating := exposed and not alert and investigate_timer > 0.0 and investigate_pos != Vector3.INF
	var goal := target if alert else (investigate_pos if investigating else (siege_target if approaching_fence else drift))
	var offset := goal - global_position
	offset.y = 0
	var move := _path_direction(goal, offset)
	var settled_at_fence := approaching_fence and offset.length() <= 1.65
	if settled_at_fence or (_scream_time > 0.0 and alert):
		rotation.y = lerp_angle(rotation.y, atan2(-toward.x, -toward.z), minf(delta * 4.5, 1.0))
	elif offset.length() > 0.73 and not _feeding:
		rotation.y = lerp_angle(rotation.y, atan2(-move.x, -move.z), minf(delta * (5.5 if alert else 2.9), 1.0))
	var rush := 1.0 + sin(pace * 0.59 + bias * 6.8) * 0.14
	var approach_speed := clampf(base_speed * 0.65, 0.72, 1.15)
	var stun_scale := 1.0 if stun <= 0.0 else lerpf(0.28, 1.0, 1.0 - clampf(stun / 0.55, 0.0, 1.0))
	var speed := (base_speed * rush if alert else (base_speed * 0.84 if investigating else (approach_speed if approaching_fence else (0.66 + bias * 0.48)))) * stun_scale
	if _crawling:
		var crawl_cap := 1.48 if (data.speed_range.y >= 2.6 and motion.has_clip(&"crawl_fast")) else 0.82
		speed = minf(speed, crawl_cap * rush * stun_scale)
	if _feeding or _stand_up_time > 0.0:
		speed = 0.0
	elif _scream_time > 0.0:
		speed *= 0.18
	elif _hit_react_time > 0.0:
		speed *= 0.28
	elif windup > 0:
		speed *= 0.19
	elif lunge:
		speed *= 1.36
	elif strike_time > 0.32:
		speed *= 0.41
	if settled_at_fence or (in_vehicle and distance <= 0.48) or (not in_vehicle and offset.length() <= 0.84):
		speed = 0.0
	var desired := move * speed
	if agent.avoidance_enabled and _navigation_ready():
		agent.velocity = desired
		desired = Vector3(safe_velocity.x, 0.0, safe_velocity.z)
	if shove_velocity != Vector3.ZERO:
		# Being pushed: they can't keep walking into the bumper.
		var against := shove_velocity.normalized()
		desired -= against * minf(0.0, desired.dot(against))
	velocity.x = move_toward(velocity.x, desired.x, delta * 13.0)
	velocity.z = move_toward(velocity.z, desired.z, delta * 13.0)
	velocity.x += shove_velocity.x
	velocity.z += shove_velocity.z
	if is_on_floor():
		velocity.y = -0.02
	else:
		velocity.y -= get_gravity().length() * delta
	move_and_slide()
	velocity.x -= shove_velocity.x
	velocity.z -= shove_velocity.z
	shove_velocity = shove_velocity.move_toward(Vector3.ZERO, delta * 5.8)
	if global_position.y < floor_height:
		respawn()
	pace += delta * 4.2
	var travel_speed := Vector2(velocity.x, velocity.z).length()
	if creature_visual == null:
		_step_zombie_motion(delta, travel_speed, investigating)
	else:
		var actual_velocity := get_real_velocity()
		var ground_speed := Vector2(actual_velocity.x, actual_velocity.z).length()
		_pose_creature(delta, ground_speed)
		_pose_tongue(delta, ground_speed, lunge)
	_update_hit_fx(delta)
	_sync_head_hitbox()
	return attack_landed

func _pose_creature(delta: float, speed: float) -> void:
	var pitching := 0.0
	if stun > 0.0:
		pitching = 0.18
	elif windup > 0.0:
		pitching = 0.12
	elif strike_time > 0.32:
		pitching = -0.23
	var blend := minf(delta * 12.0, 1.0)
	creature_visual.rotation.x = lerpf(creature_visual.rotation.x, pitching, blend)
	var bob := creature_gait.step(delta, speed, body_scale)
	creature_visual.position.y = standing_hitbox.position.y + bob

func _pose_tongue(delta: float, speed: float, lunge: bool) -> void:
	if tongue_mesh == null:
		return
	if lunge:
		tongue_lash_time = TONGUE_LASH_SECONDS
	tongue_lash_time = maxf(0.0, tongue_lash_time - delta * (2.5 if stun > 0.0 else 1.0))
	var progress := 1.0 - tongue_lash_time / TONGUE_LASH_SECONDS
	var lash := smoothstep(0.0, 0.20, progress) * (1.0 - smoothstep(0.32, 1.0, progress))
	var sway := sin(pace * (1.25 + bias * 0.34) + bias * TAU)
	sway *= lerpf(0.40, 0.83, clampf(speed / 2.4, 0.0, 1.0)) * (1.0 - lash)
	_set_tongue_pose(sway, lash)

func _set_tongue_pose(sway: float, lash: float) -> void:
	tongue_mesh.set_blend_shape_value(tongue_shapes.x, maxf(0.0, -sway))
	tongue_mesh.set_blend_shape_value(tongue_shapes.y, maxf(0.0, sway))
	tongue_mesh.set_blend_shape_value(tongue_shapes.z, lash)

func _has_line(target: Vector3, exclude: Array[RID] = []) -> bool:
	var sight := PhysicsRayQueryParameters3D.create(global_position + Vector3(0, 1.38, 0), target, Layers.SOLID, exclude)
	return get_world_3d().direct_space_state.intersect_ray(sight).is_empty()

func _distance_to_vehicle_hull(vehicle: Node3D) -> float:
	if vehicle == null or not is_instance_valid(vehicle):
		return INF
	var local := vehicle.to_local(global_position)
	var half := Vector2(0.92, 1.96)
	var dx := maxf(0.0, absf(local.x) - half.x)
	var dz := maxf(0.0, absf(local.z) - half.y)
	return Vector2(dx, dz).length()

func ignite(duration := 5.5, in_source := false) -> void:
	if is_in_group("corpses"):
		return
	burn_time = maxf(burn_time, duration)
	if in_source:
		_in_fire = true
	if _fire_fx == null:
		_fire_fx = FIRE_FX.make_flame_particles(0.28 * body_scale, 16, Vector2(0.42, 0.58) * body_scale, 1.5)
		_fire_fx.position = Vector3(0.0, 0.9 * body_scale, 0.0)
		add_child(_fire_fx)
	_fire_fx.emitting = true

func _update_fire(delta: float, vehicle: Node3D = null) -> void:
	if FIRE_FX.in_fire_source(self, 0.30):
		ignite(5.5, true)
	if vehicle != null and is_instance_valid(vehicle) and bool(vehicle.get("burning")) and _distance_to_vehicle_hull(vehicle) <= 1.20:
		ignite(5.5, true)
	if burn_time > 0.0:
		burn_time = maxf(0.0, burn_time - delta)
		fire_exposure += delta * (1.6 if _in_fire else 1.0)
		if fire_exposure >= 0.4 and is_inside_tree():
			for node in get_tree().get_nodes_in_group("wanderers"):
				if node != self and is_instance_valid(node) and node is Enemy:
					var other := node as Enemy
					if other.burn_time <= 0.2 and global_position.distance_squared_to(other.global_position) <= 1.15:
						other.ignite(4.5, false)
		var interval := maxf(0.28, (0.52 if _in_fire else 1.10) - fire_exposure * 0.09)
		_burn_tick += delta
		if _burn_tick >= interval:
			_burn_tick = 0.0
			var dmg := 2 if (_in_fire and fire_exposure >= 3.0) else 1
			_hit_flash = 0.14
			_hit_flash_head = false
			_apply_hit_flash(0.75)
			health.damage(dmg, global_position + Vector3.UP * 0.85, Vector3.UP)
	else:
		fire_exposure = maxf(0.0, fire_exposure - delta * 0.5)
		if _fire_fx != null and _fire_fx.emitting:
			_fire_fx.emitting = false
	_in_fire = false

func _navigation_ready() -> bool:
	return NavigationServer3D.map_get_iteration_id(agent.get_navigation_map()) > 0

## Direction toward `goal` along the navigation mesh, or straight at it until the mesh is baked.
func _path_direction(goal: Vector3, offset: Vector3) -> Vector3:
	if not _navigation_ready():
		return offset.normalized()
	agent.target_position = goal
	if agent.is_navigation_finished():
		return offset.normalized()
	var next := agent.get_next_path_position() - global_position
	next.y = 0.0
	return next.normalized() if next.length_squared() > 0.0001 else offset.normalized()

func respawn() -> void:
	global_position = home
	velocity = Vector3.ZERO

func _update_close_audio(delta: float, distance: float, exposed: bool) -> void:
	if breathing == null or distance > 16.0:
		return
	var proximity := clampf(1.0 - distance / 16.0, 0.0, 1.0)
	var target_db := lerpf(-16.0, -2.5, proximity * proximity)
	if not exposed:
		target_db -= 4.5
	if _feeding:
		target_db -= 3.5
	breathing.volume_db = target_db
	if distance > 15.0:
		return
	_groan_cd -= delta * (1.35 if alert else 1.0)
	if _groan_cd <= 0.0 and not breathing.playing:
		var kind := &"groan"
		if alert and distance <= 7.5:
			var roll := rng.randf()
			kind = &"snarl" if roll < 0.55 else (&"groan" if roll < 0.90 else &"breath")
		elif distance <= 5.5:
			kind = &"breath" if rng.randf() < 0.55 else &"groan"
		else:
			kind = &"groan" if rng.randf() < 0.65 else &"breath"
		_groan(false, kind)
		_groan_cd = rng.randf_range(1.4, 3.0) if distance <= 6.0 else rng.randf_range(2.6, 5.4)

func _groan(force := false, kind := &"groan") -> void:
	if breathing == null:
		return
	if breathing.playing:
		if not force:
			return
		if _vocal_kind == &"scream" and kind != &"scream":
			return
	var chosen: AudioStream = breath_audio
	var key := String(kind)
	if breath_bank.has(key):
		var list: Array = breath_bank[key]
		if not list.is_empty():
			chosen = list[rng.randi_range(0, list.size() - 1)]
	elif breath_bank.has("groan"):
		var fallback: Array = breath_bank["groan"]
		if not fallback.is_empty():
			chosen = fallback[rng.randi_range(0, fallback.size() - 1)]
	if chosen == null:
		return
	breathing.stream = chosen
	var pitch_jit := rng.randf_range(1.04, 1.18) if kind in [&"snarl", &"scream"] else rng.randf_range(0.92, 1.08)
	breathing.pitch_scale = _base_voice_pitch * pitch_jit
	_vocal_kind = kind
	if DisplayServer.get_name() != "headless":
		breathing.play()

## Pushed by a vehicle: keeps the stronger of the current and new push and staggers briefly.
func shove(push: Vector3) -> void:
	push.y = 0.0
	if push.length_squared() > shove_velocity.length_squared():
		shove_velocity = push
	stun = maxf(stun, 0.2)

func knock_down(direction: Vector3) -> void:
	if down_time > 0.0:
		return
	# The fall moves backward, away from the bumper.
	rotation.y = atan2(direction.x, direction.z)
	velocity = Vector3.ZERO
	shove_velocity = Vector3.ZERO
	windup = 0.0
	strike_time = 0.0
	_scream_time = 0.0
	_stand_up_time = 0.0
	_hit_react_time = 0.0
	_feeding = false
	_death_clip = &"death_forward" if (creature_visual == null and motion.has_clip(&"death_forward") and rng.randf() < 0.32) else &"death"
	_stand_up_clip = &"stand_up" if _death_clip == &"death_forward" else (&"stand_up_back" if (creature_visual == null and motion.has_clip(&"stand_up_back")) else &"stand_up")
	collision_layer = 0
	head_hitbox.collision_layer = 0
	downed_hitbox.collision_layer = Layers.ENEMY
	down_time = DOWN_SECONDS
	_fall_start = 0.0
	fall_time = 0.0
	_sample_fall()

func _advance_knockdown(delta: float) -> void:
	var length := _fall_length()
	down_time = maxf(0.0, down_time - delta)
	var stand_window := 1.35 if (creature_visual == null and motion.has_clip(_stand_up_clip)) else 0.9
	if down_time <= stand_window and _vehicle_overhead():
		down_time = stand_window + 0.05
	if down_time <= stand_window and creature_visual == null and motion.has_clip(_stand_up_clip):
		var progress := 1.0 - clampf(down_time / stand_window, 0.0, 1.0)
		var stand_len := motion.clip_length(_stand_up_clip, 2.5)
		motion.sample_clip(_stand_up_clip, progress * stand_len, 0.16)
	else:
		var target_pose := length if down_time > stand_window else length * (down_time / stand_window)
		fall_time = move_toward(fall_time, target_pose, delta * length * 1.4)
		_sample_fall()
	if down_time == 0.0:
		downed_hitbox.collision_layer = 0
		collision_layer = Layers.ENEMY
		head_hitbox.collision_layer = Layers.ENEMY
		if creature_visual == null and not _crawling and health.current <= 1 and motion.has_clip(&"crawl") and rng.randf() < 0.45:
			_become_crawler()

func _vehicle_overhead() -> bool:
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = standing_hitbox.shape
	query.transform = standing_hitbox.global_transform
	query.collision_mask = Layers.VEHICLE
	return not get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty()

func die() -> void:
	if is_in_group("corpses"):
		return
	var carry := Vector3(velocity.x, 0.0, velocity.z) * 0.65
	if _death_slide.length_squared() > 0.0001:
		_death_slide += carry
	elif carry.length_squared() > 0.01:
		_death_slide = carry
	remove_from_group("wanderers")
	add_to_group("corpses")
	collision_layer = 0
	collision_mask = 0
	head_hitbox.collision_layer = 0
	downed_hitbox.collision_layer = Layers.ENEMY
	velocity = Vector3.ZERO
	breathing.stop()
	if _fire_fx != null:
		for entry in _hit_mats:
			var mat: StandardMaterial3D = entry.mat
			mat.albedo_color = Color(entry.albedo).darkened(0.55)
		get_tree().create_timer(2.2).timeout.connect(func() -> void:
			if is_instance_valid(_fire_fx):
				_fire_fx.emitting = false
		)
	if creature_visual == null:
		if down_time <= 0.0:
			_fall_start = motion.collapse_start_time(_death_clip)
			fall_time = _fall_start
			motion.begin_fall(_fall_start, 0.14, _death_clip)
			if absf(_hit_back) > 0.001 or absf(_hit_twist) > 0.001:
				motion._apply_hit_recoil(_hit_back, _hit_twist)
		else:
			_fall_start = fall_time
			_sample_fall()
	else:
		_fall_start = 0.0
		_sample_fall()
	get_tree().create_timer(CORPSE_SECONDS).timeout.connect(queue_free)
	set_process(true)
	died.emit()

func _on_died() -> void:
	die()

func react_to_corpse_shot(at: Vector3, shot_direction: Vector3, strength := 1.0) -> void:
	var flat_dir := Vector3(shot_direction.x, 0.0, shot_direction.z)
	if flat_dir.length_squared() > 0.0001:
		flat_dir = flat_dir.normalized()
		_death_slide += flat_dir * (2.35 * strength)
	var hit_side := clampf(to_local(at).x, -1.0, 1.0)
	_corpse_roll_sign = 1.0 if hit_side >= 0.0 else -1.0
	_corpse_jolt = 0.28
	rotation.y += _corpse_roll_sign * 0.09 * strength
	_hit_flash = 0.11
	_hit_flash_head = false
	_apply_hit_flash(0.6)
	set_process(true)

func _process(delta: float) -> void:
	var length := _fall_length()
	var fall_rate := 1.65 if creature_visual == null else 1.45
	var step_delta := delta * fall_rate
	fall_time = minf(length, fall_time + step_delta)
	if creature_visual == null:
		var collapse_elapsed := maxf(0.0, fall_time - _fall_start)
		var recoil_fade := 1.0 - smoothstep(0.0, 0.42, collapse_elapsed)
		motion.advance_fall(step_delta, fall_time, _hit_back * recoil_fade, _hit_twist * recoil_fade, _death_clip)
	else:
		_sample_fall()
	if _corpse_jolt > 0.0:
		_corpse_jolt = maxf(0.0, _corpse_jolt - delta)
		var j := sin((_corpse_jolt / 0.28) * PI)
		if creature_visual != null:
			creature_visual.position.y += j * 0.10
			creature_visual.rotation.x += _corpse_roll_sign * j * 0.18
		elif motion.model != null:
			motion.model.position.y = j * 0.09
			motion.model.rotation.z = _corpse_roll_sign * j * 0.18
	elif creature_visual == null and motion.model != null and is_in_group("corpses"):
		motion.model.position.y = 0.0
		motion.model.rotation.z = 0.0
	if _death_slide.length_squared() > 0.0001:
		var step_vec := _death_slide * delta
		var space := get_world_3d().direct_space_state
		var wall_ray := PhysicsRayQueryParameters3D.create(global_position + Vector3(0.0, 0.75, 0.0), global_position + Vector3(0.0, 0.75, 0.0) + step_vec.normalized() * (step_vec.length() + 0.35), Layers.SOLID | Layers.FENCE | Layers.GATE)
		if space.intersect_ray(wall_ray).is_empty():
			var next_xz := Vector3(global_position.x + step_vec.x, global_position.y, global_position.z + step_vec.z)
			var ground_ray := PhysicsRayQueryParameters3D.create(next_xz + Vector3.UP * 1.0, next_xz - Vector3.UP * 1.5, Layers.WORLD)
			var ground := space.intersect_ray(ground_ray)
			if not ground.is_empty():
				global_position = Vector3(next_xz.x, ground.position.y + 0.02, next_xz.z)
		_death_slide = _death_slide.move_toward(Vector3.ZERO, delta * 5.2)
	_update_hit_fx(delta)
	if fall_time >= length and _hit_flash <= 0.0 and _hit_lean <= 0.0 and _corpse_jolt <= 0.0 and _death_slide.length_squared() <= 0.0001:
		set_process(false)

func world_floor_ok(at: Vector3) -> bool:
	return at.y >= floor_height

func _head_local_center() -> Vector3:
	if creature_visual == null and motion.bones.get("head", -1) >= 0:
		return to_local(motion.bone_transform("head").origin + Vector3(0.0, 0.08 * body_scale, 0.0))
	return Vector3(0.0, body_height * body_scale * 0.85, 0.0)

func _sync_head_hitbox() -> void:
	if head_hitbox != null:
		head_hitbox.position = _head_local_center()

func is_headshot(at: Vector3, collider: Object = null) -> bool:
	if collider == head_hitbox:
		return true
	var center := to_global(_head_local_center())
	var horiz_dist := Vector2(at.x - center.x, at.z - center.z).length()
	if creature_visual != null:
		return at.y >= global_position.y + body_height * body_scale * 0.72 and horiz_dist <= 0.65 * body_scale
	var head_floor := minf(center.y - 0.13 * body_scale, global_position.y + body_height * body_scale * 0.78)
	return at.y >= head_floor and horiz_dist <= 0.56 * body_scale

func react_to_hit(at: Vector3, shot_direction: Vector3, headshot: bool, lethal: bool) -> void:
	_hit_flash = 0.22 if headshot else 0.16
	_hit_flash_head = headshot
	_hit_lean = 0.46 if headshot else 0.38
	var local_dir := (global_basis.inverse() * Vector3(shot_direction.x, 0.0, shot_direction.z)).normalized()
	var back_sign := 1.0 if local_dir.length_squared() < 0.01 else clampf(local_dir.z * 1.4, -1.0, 1.0)
	var hit_side := clampf(to_local(at).x / maxf(0.18, data.collision_radius * body_scale), -1.0, 1.0)
	_hit_back = back_sign * (1.15 if headshot else 0.95)
	_hit_twist = hit_side * (0.72 if headshot else 0.58)
	var flat_dir := Vector3(shot_direction.x, 0.0, shot_direction.z)
	if flat_dir.length_squared() > 0.0001:
		var knock := flat_dir.normalized() * (3.8 if headshot else (2.9 if lethal else 2.4))
		if lethal:
			_death_slide = knock * 0.75
		else:
			shove(knock)
	stun = maxf(stun, 0.55 if not lethal else 0.30)
	if creature_visual == null:
		if lethal:
			var charge_forward := alert and velocity.length() > 2.2
			if (_hit_back < -0.25 or (charge_forward and rng.randf() < 0.65)) and motion.has_clip(&"death_forward"):
				_death_clip = &"death_forward"
			elif absf(_hit_twist) > 0.35 and motion.has_clip(&"stumble_fall") and rng.randf() < 0.25:
				_death_clip = &"stumble_fall"
			else:
				_death_clip = &"death"
		else:
			if _feeding:
				_feeding = false
				_stand_up_time = 0.0
			if not _crawling:
				if (headshot or rng.randf() < 0.45) and motion.has_clip(&"hit_stumble"):
					_hit_react_clip = &"hit_stumble"
					_hit_react_time = 0.65
					_hit_react_restart = true
				elif motion.has_clip(&"hit_flinch"):
					_hit_react_clip = &"hit_flinch"
					_hit_react_time = 0.48
					_hit_react_restart = true
			if not _crawling and not headshot and health.current <= 2 and motion.has_clip(&"crawl") and rng.randf() < 0.35:
				_become_crawler()
	_groan(true, &"snarl" if rng.randf() < 0.5 else &"groan")
	_apply_hit_flash(1.0)
	_apply_hit_pose_immediate()

func _collect_hit_materials(node: Node) -> void:
	if node is MeshInstance3D and node.mesh != null:
		var mesh_inst := node as MeshInstance3D
		for i in range(mesh_inst.mesh.get_surface_count()):
			var mat := mesh_inst.get_surface_override_material(i) as StandardMaterial3D
			if mat == null:
				var src := mesh_inst.mesh.surface_get_material(i) as StandardMaterial3D
				if src == null:
					continue
				mat = src.duplicate() as StandardMaterial3D
				mesh_inst.set_surface_override_material(i, mat)
			_hit_mats.append({
				"mat": mat,
				"emission_enabled": mat.emission_enabled,
				"emission": mat.emission,
				"energy": mat.emission_energy_multiplier,
				"albedo": mat.albedo_color,
			})
	for child in node.get_children():
		_collect_hit_materials(child)

func _apply_hit_pose_immediate() -> void:
	if creature_visual != null:
		creature_visual.rotation.x += _hit_lean * 0.55
		return
	if motion.model != null:
		var dir := -1.0 if data.faces_positive_z else 1.0
		motion.model.rotation.x = dir * _hit_back * 0.50
		motion.model.position.z = _hit_back * 0.12
		if motion.skeleton != null:
			motion._apply_hit_recoil(_hit_back, _hit_twist)

func _update_hit_fx(delta: float) -> void:
	if _hit_flash > 0.0:
		var duration := 0.22 if _hit_flash_head else 0.16
		_hit_flash = maxf(0.0, _hit_flash - delta)
		_apply_hit_flash(_hit_flash / duration)
	if _hit_lean > 0.0:
		_hit_lean = maxf(0.0, _hit_lean - delta * 1.05)
		_hit_back = move_toward(_hit_back, 0.0, delta * 2.4)
		_hit_twist = move_toward(_hit_twist, 0.0, delta * 2.0)
		if creature_visual != null and fall_time <= 0.0:
			creature_visual.rotation.x += _hit_lean * 0.85
			creature_visual.rotation.y += _hit_twist * 0.40
		elif motion.model != null:
			var collapse_elapsed := maxf(0.0, fall_time - _fall_start)
			var collapsing := is_in_group("corpses") or down_time > 0.0
			var lean_fade := 1.0 - smoothstep(0.0, 0.42, collapse_elapsed) if collapsing else 1.0
			motion.model.rotation.x = (-1.0 if data.faces_positive_z else 1.0) * _hit_back * 0.50 * lean_fade
			motion.model.position.z = _hit_back * 0.12 * lean_fade
	elif motion.model != null and (motion.model.rotation.x != 0.0 or motion.model.position.z != 0.0):
		motion.model.rotation.x = 0.0
		motion.model.position.z = 0.0
		_hit_back = 0.0
		_hit_twist = 0.0

func _apply_hit_flash(weight: float) -> void:
	var t := clampf(weight, 0.0, 1.0)
	var flash_color := Color(0.62, 0.08, 0.06) if _hit_flash_head else Color(0.45, 0.06, 0.05)
	for entry in _hit_mats:
		var mat: StandardMaterial3D = entry.mat
		if t > 0.001:
			mat.emission_enabled = true
			mat.emission = Color(entry.emission).lerp(flash_color, t) if entry.emission_enabled else flash_color
			mat.emission_energy_multiplier = lerpf(entry.energy, 0.28 if _hit_flash_head else 0.16, t)
			mat.albedo_color = Color(entry.albedo).lerp(Color(0.82, 0.24, 0.20), t * 0.32)
		else:
			mat.emission_enabled = entry.emission_enabled
			mat.emission = entry.emission
			mat.emission_energy_multiplier = entry.energy
			mat.albedo_color = entry.albedo

func _fall_length() -> float:
	return motion.fall_length(_death_clip) if creature_visual == null else CREATURE_FALL_SECONDS

func _sample_fall() -> void:
	if creature_visual == null:
		motion.sample_fall(fall_time, _death_clip)
		return
	var progress := smoothstep(0.0, CREATURE_FALL_SECONDS, fall_time)
	creature_gait.collapse(progress)
	var style := data.gait_style if data != null else 0
	var prone_height := 0.34 * body_scale
	var target_rot := Vector3(progress * PI * 0.48, 0.0, 0.0)
	if style == 1:
		# Crawling creature rolls onto its side/chest close to ground.
		prone_height = 0.24 * body_scale
		target_rot = Vector3(progress * 0.16, 0.0, progress * PI * 0.47)
	elif style == 2:
		# Violet wraith pitches face-down flat along the floor.
		prone_height = 0.21 * body_scale
		target_rot = Vector3(-progress * PI * 0.49, 0.0, 0.0)
	creature_visual.position.y = lerpf(standing_hitbox.position.y, prone_height, progress)
	creature_visual.rotation = Vector3(_hit_lean * 0.75 * (1.0 - progress), 0.0, 0.0) + target_rot
	if tongue_mesh != null and tongue_lash_time > 0.0:
		tongue_lash_time = 0.0
		_set_tongue_pose(0.0, 0.0)

func _init_zombie_profile() -> void:
	var idle_pool: Array[StringName] = [&"infected_idle"]
	if data != null and data.speed_range.y <= 2.1:
		for c in [&"idle_agony", &"idle_scratch", &"idle_sway", &"idle_look"]:
			if motion.has_clip(c):
				idle_pool.append(c)
	elif data != null and data.speed_range.y >= 2.8:
		for c in [&"idle_twitch", &"idle_alert", &"idle_look"]:
			if motion.has_clip(c):
				idle_pool.append(c)
	else:
		for c in [&"idle_look", &"idle_scratch", &"idle_twitch", &"idle_sway"]:
			if motion.has_clip(c):
				idle_pool.append(c)
	_idle_clip = idle_pool[rng.randi_range(0, idle_pool.size() - 1)]
	_idle_switch_time = rng.randf_range(5.5, 10.5)

	if base_speed < 1.35 and motion.has_clip(&"walk_creep") and rng.randf() < 0.55:
		_walk_clip = &"walk_creep"
		_walk_ref_speed = 1.25
	elif base_speed >= 1.55 and motion.has_clip(&"walk_brisk") and rng.randf() < 0.65:
		_walk_clip = &"walk_brisk"
		_walk_ref_speed = 1.65
	else:
		_walk_clip = &"shamble"
		_walk_ref_speed = 1.32

	_attack_clips.clear()
	var heavy := data != null and (data.damage >= 10.0 or data.collision_radius >= 0.34)
	var feral := data != null and data.speed_range.y >= 2.8
	var desired := [&"strike_heavy", &"strike", &"strike_headbutt", &"strike_punch_wide"] if heavy else (
		[&"strike_bite", &"strike_punch", &"strike", &"strike_headbutt"] if feral else
		[&"strike", &"strike_punch", &"strike_headbutt", &"strike_bite", &"strike_kick"]
	)
	for c in desired:
		if motion.has_clip(c):
			_attack_clips.append(c)
	if _attack_clips.is_empty():
		_attack_clips.append(&"strike")
	_attack_clip = _attack_clips[0]

	if motion.has_clip(&"bite_ground") and rng.randf() < 0.16:
		_feeding = true
	var start_clip := &"bite_ground" if _feeding else _idle_clip
	motion.play_zombie_clip(start_clip, rng.randf_range(0.0, 2.0), 1.0, 0.0, true)

func _wake_from_feeding() -> void:
	_feeding = false
	if motion.has_clip(&"stand_up"):
		_stand_up_clip = &"stand_up"
		_stand_up_time = 0.95
		_stand_up_restart = true

func _trigger_alert_reaction(target: Vector3, distance: float) -> void:
	if _crawling or _has_screamed or distance <= 3.2:
		_groan(distance <= 5.5, &"snarl" if distance <= 7.5 else &"groan")
		return
	_has_screamed = true
	if motion.has_clip(&"scream") and rng.randf() < 0.55:
		_scream_clip = &"scream"
		_scream_time = 1.05
		_scream_restart = true
		_groan(true, &"scream")
		_alert_nearby_pack(target)
	elif motion.has_clip(&"alert_ready"):
		_scream_clip = &"alert_ready"
		_scream_time = 0.48
		_scream_restart = true
		_groan(distance <= 5.5, &"snarl" if distance <= 7.5 else &"groan")
	else:
		_groan(distance <= 5.5, &"snarl" if distance <= 7.5 else &"groan")

func _alert_nearby_pack(target: Vector3) -> void:
	if not is_inside_tree():
		return
	for node in get_tree().get_nodes_in_group("wanderers"):
		if node != self and is_instance_valid(node) and node is Enemy:
			var other := node as Enemy
			if not other.alert and global_position.distance_to(other.global_position) <= 14.0:
				other.hear_sound(target, 16.0, 7.0, false)

func _begin_attack_windup() -> void:
	_attack_clip = _pick_attack_clip()
	_attack_restart = true
	if _attack_clip == &"strike_punch":
		windup = rng.randf_range(0.26, 0.38)
		attack_recovery = rng.randf_range(1.15, 1.48)
		strike_time = 0.75 / motion.pace_factor
		_attack_rate = 1.4
	elif _attack_clip in [&"strike_heavy", &"strike_bite"]:
		windup = rng.randf_range(0.40, 0.56)
		attack_recovery = rng.randf_range(1.50, 1.88)
		strike_time = 1.12 / motion.pace_factor
		_attack_rate = 1.85
	else:
		windup = rng.randf_range(0.33, 0.52)
		attack_recovery = rng.randf_range(1.35, 1.73)
		strike_time = 0.96 / motion.pace_factor
		_attack_rate = 1.7

func _pick_attack_clip() -> StringName:
	if _attack_clips.is_empty():
		return &"strike"
	return _attack_clips[rng.randi_range(0, _attack_clips.size() - 1)]

func _become_crawler() -> void:
	_crawling = true
	_scream_time = 0.0
	_stand_up_time = 0.0
	var cap := standing_hitbox.shape as CapsuleShape3D
	if cap != null:
		cap.height = 0.62 * body_scale
		standing_hitbox.position.y = cap.height * 0.5

func _step_zombie_motion(delta: float, travel_speed: float, investigating: bool) -> void:
	if _stand_up_time > 0.0 and motion.has_clip(_stand_up_clip):
		var r := _stand_up_restart
		_stand_up_restart = false
		motion.play_zombie_clip(_stand_up_clip, delta, 1.85 * motion.pace_factor, 0.12, r, _hit_back, _hit_twist)
		return
	if strike_time > 0.0:
		if _crawling:
			var crawl_atk := &"crawl_fast" if motion.has_clip(&"crawl_fast") else &"crawl"
			motion.play_zombie_clip(crawl_atk, delta, 1.8 * motion.pace_factor, 0.09, false, _hit_back, _hit_twist)
		else:
			var r := _attack_restart
			_attack_restart = false
			motion.play_zombie_clip(_attack_clip, delta, _attack_rate * motion.pace_factor, 0.095, r, _hit_back, _hit_twist)
		return
	if _hit_react_time > 0.0 and motion.has_clip(_hit_react_clip):
		var r := _hit_react_restart
		_hit_react_restart = false
		motion.play_zombie_clip(_hit_react_clip, delta, 1.55 * motion.pace_factor, 0.08, r, _hit_back, _hit_twist)
		return
	if _scream_time > 0.0 and motion.has_clip(_scream_clip):
		var r := _scream_restart
		_scream_restart = false
		motion.play_zombie_clip(_scream_clip, delta, 1.5 * motion.pace_factor, 0.10, r, _hit_back, _hit_twist)
		return
	if _crawling:
		var use_fast := alert and data != null and data.speed_range.y >= 2.6 and motion.has_clip(&"crawl_fast")
		var cclip := &"crawl_fast" if use_fast else &"crawl"
		var crate := (clampf(travel_speed / 1.35, 0.45, 1.4) if use_fast else clampf(travel_speed / 0.72, 0.45, 1.55)) * motion.pace_factor
		if travel_speed <= 0.12:
			cclip = &"bite_ground" if motion.has_clip(&"bite_ground") else cclip
			crate = 0.6 * motion.pace_factor
		motion.play_zombie_clip(cclip, delta, crate, 0.16, false, _hit_back, _hit_twist)
		return
	if _feeding and motion.has_clip(&"bite_ground"):
		motion.play_zombie_clip(&"bite_ground", delta, 0.92 * motion.pace_factor, 0.20, false, _hit_back, _hit_twist)
		return
	var recoiling := stun > 0.0 or absf(_hit_back) > 0.08 or absf(_hit_twist) > 0.08
	if recoiling:
		motion.stagger(delta, travel_speed, alert, false, stun > 0.0, _hit_back, _hit_twist)
		return
	if travel_speed > 0.22:
		if alert and travel_speed > 2.45:
			var r := clampf(travel_speed / 3.55, 0.55, 1.42) * motion.pace_factor
			motion.play_zombie_clip(&"chase", delta, r, 0.16)
		else:
			var r := clampf(travel_speed / _walk_ref_speed, 0.46, 1.65) * motion.pace_factor
			motion.play_zombie_clip(_walk_clip, delta, r, 0.18)
		return
	if investigating and motion.has_clip(&"idle_look"):
		motion.play_zombie_clip(&"idle_look", delta, motion.pace_factor, 0.22)
		return
	if _idle_switch_time <= 0.0:
		_idle_switch_time = rng.randf_range(5.5, 10.5)
		var choices: Array[StringName] = [_idle_clip]
		for opt in [&"idle_look", &"idle_scratch", &"idle_twitch"]:
			if motion.has_clip(opt):
				choices.append(opt)
		_idle_clip = choices[rng.randi_range(0, choices.size() - 1)]
	motion.play_zombie_clip(_idle_clip, delta, motion.pace_factor, 0.24)

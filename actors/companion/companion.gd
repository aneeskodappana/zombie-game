class_name Companion
extends CharacterBody3D
## Dog that follows the player using the navigation mesh (NavigationAgent3D),
## so it walks around walls, stairs and trees instead of following a breadcrumb trail.

signal died

const CORPSE_SECONDS := 65.0
const MESH_OPT := preload("res://core/mesh_opt.gd")

@export var model: PackedScene = preload("res://art/characters/guardian-dog.glb")
@export var follow_distance := 1.7
@export var walk_speed := 2.2
@export var max_speed := 5.65
## Multiplies project gravity. 1.95 keeps the old 19 m/s² fall.
@export var gravity_scale := 1.95
## Seconds blocked before the dog jumps to a reachable spot near the player.
@export var stuck_seconds := 2.8

var health: Health
var dead := false
var waiting := false
var riding := false
var agent: NavigationAgent3D
var animation: AnimationPlayer
var dog_visual: Node3D
var skeleton: Skeleton3D
var head_bone := -1
var hit_area: Area3D
var head_area: Area3D
var yelp_audio: AudioStreamPlayer3D
var active_clip := &""
var blocked_time := 0.0
var idle_time := 4.0
var last_leader := Vector3.ZERO
var _hit_mats: Array[Dictionary] = []
var _hit_flash := 0.0
var _hit_flash_head := false
var _fall_progress := 0.0
var _terrain_basis := Basis.IDENTITY

var nearest_threat_dist := INF
var nearest_threat_pos := Vector3.INF
var _bark_cooldown := 0.0
var _scent_nodes: Array[MeshInstance3D] = []
var _scent_timer := 0.0
var _scent_target := Vector3.INF
var _happy_bounce := 0.0
var bark_audio: AudioStreamPlayer3D

func _ready() -> void:
	set_process(false)
	collision_layer = 0
	collision_mask = Layers.BLOCKING | Layers.SMALL_TREE
	floor_snap_length = 0.55
	floor_max_angle = deg_to_rad(52.0)
	health = Health.new()
	health.name = "Health"
	health.reset(2)
	health.died.connect(die)
	add_child(health)
	var collider := CollisionShape3D.new()
	var shape := CapsuleShape3D.new()
	shape.radius = 0.17
	shape.height = 0.48
	collider.shape = shape
	collider.position.y = 0.25
	add_child(collider)
	hit_area = Area3D.new()
	hit_area.name = "DogProtectArea"
	hit_area.collision_layer = Layers.ANIMAL
	hit_area.collision_mask = 0
	hit_area.monitoring = false
	hit_area.monitorable = false
	var body_shape := CollisionShape3D.new()
	var body_box := BoxShape3D.new()
	body_box.size = Vector3(0.44, 0.62, 0.80)
	body_shape.shape = body_box
	body_shape.position = Vector3(0.0, 0.34, 0.13)
	hit_area.add_child(body_shape)
	add_child(hit_area)
	head_area = Area3D.new()
	head_area.name = "DogHeadProtectArea"
	head_area.collision_layer = Layers.ANIMAL
	head_area.collision_mask = 0
	head_area.monitoring = false
	head_area.monitorable = false
	var head_shape := CollisionShape3D.new()
	var head_sphere := SphereShape3D.new()
	head_sphere.radius = 0.22
	head_shape.shape = head_sphere
	head_area.add_child(head_shape)
	head_area.position = Vector3(0.0, 0.66, -0.42)
	add_child(head_area)
	agent = NavigationAgent3D.new()
	agent.radius = 0.25
	agent.height = 0.5
	agent.path_desired_distance = 0.5
	agent.target_desired_distance = follow_distance
	add_child(agent)
	dog_visual = model.instantiate() as Node3D
	MESH_OPT.simplify_scene_meshes(dog_visual, 18000)
	dog_visual.rotation.y = PI
	add_child(dog_visual)
	var skeletons := dog_visual.find_children("*", "Skeleton3D", true, false)
	if not skeletons.is_empty():
		skeleton = skeletons[0] as Skeleton3D
		head_bone = skeleton.find_bone("Head")
	_collect_hit_materials(dog_visual)
	animation = dog_visual.find_children("*", "AnimationPlayer", true, false)[0] as AnimationPlayer
	for clip in animation.get_animation_list():
		animation.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
	yelp_audio = AudioStreamPlayer3D.new()
	yelp_audio.stream = _yelp_sample()
	yelp_audio.volume_db = -10.0
	yelp_audio.max_distance = 45.0
	add_child(yelp_audio)
	bark_audio = AudioStreamPlayer3D.new()
	bark_audio.stream = _bark_sample()
	bark_audio.volume_db = -12.0
	bark_audio.max_distance = 45.0
	add_child(bark_audio)
	_play(&"sit")
	_sync_head_area()

func follow(delta: float, leader: Vector3) -> void:
	if dead or riding:
		return
	_bark_cooldown = maxf(0.0, _bark_cooldown - delta)
	if _happy_bounce > 0.0:
		_happy_bounce = maxf(0.0, _happy_bounce - delta)
		dog_visual.position.y = absf(sin(_happy_bounce * 14.0)) * 0.10
	elif dog_visual != null:
		dog_visual.position.y = lerpf(dog_visual.position.y, 0.0, minf(1.0, delta * 12.0))
	_update_scent_trail(delta)
	last_leader = leader
	var heading := Vector3.ZERO
	var distance := flat_distance(leader)
	if _scent_timer > 0.0 and _scent_target != Vector3.INF and not waiting and distance < 10.5:
		var lead_dir := _scent_target - global_position
		lead_dir.y = 0.0
		if lead_dir.length() > 2.2:
			heading = _next_step(global_position + lead_dir.normalized() * minf(5.5, lead_dir.length()))
	elif not waiting and distance > follow_distance:
		heading = _next_step(leader)
	if heading.length_squared() > 0.01:
		var speed := clampf(1.9 + distance * 0.55, walk_speed, max_speed)
		rotation.y = lerp_angle(rotation.y, atan2(-heading.x, -heading.z), minf(1.0, delta * 10.0))
		velocity.x = move_toward(velocity.x, heading.x * speed, delta * 17.0)
		velocity.z = move_toward(velocity.z, heading.z * speed, delta * 17.0)
	else:
		velocity.x = move_toward(velocity.x, 0.0, delta * 20.0)
		velocity.z = move_toward(velocity.z, 0.0, delta * 20.0)
	if is_on_floor():
		velocity.y = -0.15
	else:
		velocity += get_gravity() * gravity_scale * delta
	var prior := global_position
	move_and_slide()
	if is_on_floor():
		apply_floor_snap()
	var pace := flat_distance(prior) / maxf(delta, 0.001)
	_align_to_terrain(delta, pace)
	if not waiting and distance > 6.0 and pace < 0.24:
		blocked_time += delta
		if blocked_time > stuck_seconds:
			respawn()
	else:
		blocked_time = 0.0
	if pace > 0.22:
		idle_time = 0.0
		var running := pace > 3.15
		var cadence := clampf(pace / (4.5 if running else 2.2), 0.70, 1.45)
		_play(&"run" if running else &"trot", cadence)
	else:
		idle_time += delta
		_play(&"sit" if waiting or idle_time > 3.2 else &"stand")
	_sync_head_area()
	if _hit_flash > 0.0:
		_update_hit_flash(delta)

func _next_step(leader: Vector3) -> Vector3:
	var straight := leader - global_position
	straight.y = 0.0
	if NavigationServer3D.map_get_iteration_id(agent.get_navigation_map()) == 0:
		return straight.normalized()
	agent.target_position = leader
	var next := agent.get_next_path_position() - global_position
	next.y = 0.0
	return next.normalized() if next.length_squared() > 0.0001 else straight.normalized()

func flat_distance(point: Vector3) -> float:
	return Vector2(point.x - global_position.x, point.z - global_position.z).length()

## Moves the dog to the closest reachable navmesh point near the player
## (used when stuck, or when a KillZone catches it).
func respawn() -> void:
	if dead:
		return
	var map := agent.get_navigation_map()
	var target := last_leader
	if NavigationServer3D.map_get_iteration_id(map) > 0:
		target = NavigationServer3D.map_get_closest_point(map, last_leader)
	global_position = target + Vector3.UP * 0.06
	velocity = Vector3.ZERO
	blocked_time = 0.0

func ride(seat: Transform3D) -> void:
	if dead:
		return
	if not riding:
		riding = true
		collision_mask = 0
		velocity = Vector3.ZERO
		_terrain_basis = Basis.IDENTITY
		if dog_visual != null:
			dog_visual.basis = Basis(Vector3.UP, PI)
		_play(&"sit")
	global_transform = seat
	_sync_head_area()

func leave_vehicle(preferred: Vector3, fallback: Vector3) -> void:
	if dead or not riding:
		return
	riding = false
	collision_mask = Layers.BLOCKING | Layers.SMALL_TREE
	global_rotation = Vector3(0, global_rotation.y, 0)
	var ray := PhysicsRayQueryParameters3D.create(preferred + Vector3.UP * 2.0, preferred - Vector3.UP * 1.5, Layers.WORLD)
	var floor_hit := get_world_3d().direct_space_state.intersect_ray(ray)
	global_position = floor_hit.position + Vector3.UP * 0.06 if not floor_hit.is_empty() and floor_hit.collider.is_in_group("soft_ground") else fallback
	_sync_head_area()

func _sample_ground_y(world_x: float, world_z: float) -> float:
	var space := get_world_3d().direct_space_state
	if space == null:
		return global_position.y
	var ray := PhysicsRayQueryParameters3D.create(Vector3(world_x, global_position.y + 1.2, world_z), Vector3(world_x, global_position.y - 1.6, world_z), Layers.WORLD, [get_rid()])
	var hit := space.intersect_ray(ray)
	return hit.position.y if not hit.is_empty() else global_position.y

func _align_to_terrain(delta: float, pace: float) -> void:
	if dog_visual == null:
		return
	const HALF_LEN := 0.34
	const HALF_W := 0.16
	var fwd := -global_basis.z
	fwd.y = 0.0
	fwd = fwd.normalized() if fwd.length_squared() > 0.001 else Vector3.FORWARD
	var right := global_basis.x
	right.y = 0.0
	right = right.normalized() if right.length_squared() > 0.001 else Vector3.RIGHT

	var h_c := _sample_ground_y(global_position.x, global_position.z)
	var p_f := global_position + fwd * HALF_LEN
	var p_b := global_position - fwd * HALF_LEN
	var p_r := global_position + right * HALF_W
	var p_l := global_position - right * HALF_W
	var h_f := _sample_ground_y(p_f.x, p_f.z)
	var h_b := _sample_ground_y(p_b.x, p_b.z)
	var h_r := _sample_ground_y(p_r.x, p_r.z)
	var h_l := _sample_ground_y(p_l.x, p_l.z)

	var stance_avg := (h_f + h_b + h_l + h_r) * 0.25
	var target_y := maxf(h_c, lerpf(h_c, stance_avg, 0.25))
	if global_position.y < h_c - 0.02:
		global_position.y = h_c + 0.01
		velocity.y = maxf(velocity.y, 0.0)
	elif not is_on_floor() and velocity.y <= 0.15 and global_position.y <= target_y + 0.42:
		global_position.y = move_toward(global_position.y, target_y, delta * maxf(7.0, pace * 1.6))
		if absf(global_position.y - target_y) < 0.02:
			velocity.y = 0.0

	var pitch := clampf(atan2(h_f - h_b, 2.0 * HALF_LEN), -deg_to_rad(30.0), deg_to_rad(30.0))
	var roll := clampf(atan2(h_l - h_r, 2.0 * HALF_W), -deg_to_rad(20.0), deg_to_rad(20.0))
	var target_basis := Basis.from_euler(Vector3(pitch, 0.0, roll)).orthonormalized()
	_terrain_basis = _terrain_basis.orthonormalized().slerp(target_basis, 1.0 - exp(-12.0 * delta)).orthonormalized()
	dog_visual.basis = _terrain_basis * Basis(Vector3.UP, PI)

func _play(clip: StringName, rate := 1.0) -> void:
	if active_clip != clip:
		animation.play(clip, 0.20)
		active_clip = clip
	animation.speed_scale = rate

func is_headshot(at: Vector3, collider: Object = null) -> bool:
	if collider == head_area:
		return true
	return head_area != null and at.distance_to(head_area.global_position) <= 0.26

func react_to_hit(_at: Vector3, _shot_direction: Vector3, _headshot: bool, _lethal: bool) -> void:
	## Friendly fire disabled around companions: never harmed.
	pass

func die() -> void:
	## Companions are protected and never die.
	pass

func comfort_react() -> void:
	_happy_bounce = 0.85
	if DisplayServer.get_name() != "headless" and bark_audio != null:
		bark_audio.pitch_scale = randf_range(1.12, 1.28)
		bark_audio.play()

func detect_threats(zombies: Array[Enemy], bonus_range := 0.0) -> bool:
	nearest_threat_dist = INF
	nearest_threat_pos = Vector3.INF
	var sense_range := 20.0 + bonus_range
	for walker in zombies:
		if not is_instance_valid(walker) or walker.is_in_group("corpses"):
			continue
		var d := global_position.distance_to(walker.global_position)
		if d < sense_range and d < nearest_threat_dist:
			nearest_threat_dist = d
			nearest_threat_pos = walker.global_position
	if nearest_threat_dist < sense_range and _bark_cooldown <= 0.0:
		_bark_cooldown = 11.0
		if DisplayServer.get_name() != "headless" and bark_audio != null and not riding:
			bark_audio.pitch_scale = randf_range(0.76, 0.88)
			bark_audio.play()
		return true
	return false

func start_scent_trail(target_pos: Vector3) -> void:
	_scent_target = target_pos
	_scent_timer = 14.0
	if DisplayServer.get_name() != "headless" and bark_audio != null:
		bark_audio.pitch_scale = 1.18
		bark_audio.play()
	_rebuild_scent_motes()

func _rebuild_scent_motes() -> void:
	for m in _scent_nodes:
		if is_instance_valid(m):
			m.queue_free()
	_scent_nodes.clear()
	if _scent_target == Vector3.INF or not is_inside_tree():
		return
	var origin := global_position + Vector3.UP * 0.45
	var delta_xz := Vector3(_scent_target.x - origin.x, 0.0, _scent_target.z - origin.z)
	var dist := delta_xz.length()
	if dist < 1.0:
		return
	var dir := delta_xz / dist
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(0.45, 0.92, 0.82, 0.82)
	mat.emission_enabled = true
	mat.emission = Color(0.32, 0.88, 0.78)
	mat.emission_energy_multiplier = 2.2
	var sphere := SphereMesh.new()
	sphere.radius = 0.09
	sphere.height = 0.18
	for i in range(1, 9):
		var step_dist := minf(dist, float(i) * 2.3)
		var mote := MeshInstance3D.new()
		mote.mesh = sphere
		mote.material_override = mat
		mote.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var pt := origin + dir * step_dist
		var ray := PhysicsRayQueryParameters3D.create(pt + Vector3.UP * 6.0, pt - Vector3.UP * 8.0, Layers.WORLD)
		var hit := get_world_3d().direct_space_state.intersect_ray(ray)
		if not hit.is_empty():
			pt.y = hit.position.y + 0.42
		get_parent().add_child(mote)
		mote.global_position = pt
		_scent_nodes.append(mote)

func _update_scent_trail(delta: float) -> void:
	if _scent_timer <= 0.0:
		return
	_scent_timer = maxf(0.0, _scent_timer - delta)
	var fade := clampf(_scent_timer / 3.0, 0.0, 1.0)
	for i in range(_scent_nodes.size()):
		var mote := _scent_nodes[i]
		if is_instance_valid(mote):
			mote.position.y += sin(_scent_timer * 3.5 + float(i)) * delta * 0.25
			mote.scale = Vector3.ONE * (0.75 + 0.3 * sin(_scent_timer * 4.5 + float(i))) * fade
	if _scent_timer <= 0.0:
		for m in _scent_nodes:
			if is_instance_valid(m):
				m.queue_free()
		_scent_nodes.clear()

func _bark_sample() -> AudioStreamWAV:
	const SAMPLE_RATE := 16000
	const DURATION := 0.22
	var count := int(SAMPLE_RATE * DURATION)
	var bytes := PackedByteArray()
	bytes.resize(count * 2)
	var phase := 0.0
	for i in range(count):
		var t := float(i) / SAMPLE_RATE
		var env := sin(PI * clampf(t / DURATION, 0.0, 1.0)) * exp(-t * 6.5)
		var freq := lerpf(320.0, 520.0, sin(PI * clampf(t / 0.10, 0.0, 1.0)))
		phase += TAU * freq / SAMPLE_RATE
		var wave := (sin(phase) * 0.62 + sin(phase * 2.02) * 0.28 + sin(phase * 3.0) * 0.14) * env
		bytes.encode_s16(i * 2, int(clampf(wave, -1.0, 1.0) * 25000.0))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = SAMPLE_RATE
	stream.data = bytes
	return stream

func _process(delta: float) -> void:
	if _hit_flash > 0.0:
		_update_hit_flash(delta)
	if dead and _fall_progress < 1.0:
		_fall_progress = minf(1.0, _fall_progress + delta / 0.42)
		var t := smoothstep(0.0, 1.0, _fall_progress)
		dog_visual.rotation.z = t * PI * 0.5
		dog_visual.position.y = lerpf(0.0, 0.17, t)
	if (not dead or _fall_progress >= 1.0) and _hit_flash <= 0.0:
		set_process(false)

func _sync_head_area() -> void:
	if head_area == null:
		return
	if skeleton != null and head_bone >= 0:
		head_area.global_position = skeleton.to_global(skeleton.get_bone_global_pose(head_bone).origin)
	else:
		head_area.position = Vector3(0.0, 0.66, -0.42)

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

func _update_hit_flash(delta: float) -> void:
	var duration := 0.22 if _hit_flash_head else 0.16
	_hit_flash = maxf(0.0, _hit_flash - delta)
	_apply_hit_flash(_hit_flash / duration)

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

func _yelp_sample() -> AudioStreamWAV:
	const SAMPLE_RATE := 16000
	const DURATION := 0.28
	var count := int(SAMPLE_RATE * DURATION)
	var bytes := PackedByteArray()
	bytes.resize(count * 2)
	var phase := 0.0
	for i in range(count):
		var t := float(i) / SAMPLE_RATE
		var freq := lerpf(780.0, 340.0, clampf(t / DURATION, 0.0, 1.0))
		phase += TAU * freq / SAMPLE_RATE
		var env := minf(1.0, t * 40.0) * exp(-t * 9.5)
		var wave := (sin(phase) * 0.65 + sin(phase * 2.0) * 0.25) * env
		bytes.encode_s16(i * 2, int(clampf(wave, -1.0, 1.0) * 24000.0))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = SAMPLE_RATE
	stream.data = bytes
	return stream

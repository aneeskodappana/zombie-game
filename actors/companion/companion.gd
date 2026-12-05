class_name Companion
extends CharacterBody3D
## Dog that follows the player using the navigation mesh (NavigationAgent3D),
## so it walks around walls, stairs and trees instead of following a breadcrumb trail.

signal died

const CORPSE_SECONDS := 65.0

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

func _ready() -> void:
	set_process(false)
	collision_layer = 0
	collision_mask = Layers.BLOCKING
	floor_snap_length = 0.36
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
	hit_area.name = "DogHitbox"
	hit_area.collision_layer = Layers.ENEMY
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
	head_area.name = "DogHeadHitbox"
	head_area.collision_layer = Layers.ENEMY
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
	_play(&"sit")
	_sync_head_area()

func follow(delta: float, leader: Vector3) -> void:
	if dead or riding:
		return
	last_leader = leader
	var heading := Vector3.ZERO
	var distance := flat_distance(leader)
	if not waiting and distance > follow_distance:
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
		velocity.y = -0.06
	else:
		velocity += get_gravity() * gravity_scale * delta
	var prior := global_position
	move_and_slide()
	var pace := flat_distance(prior) / maxf(delta, 0.001)
	if not waiting and distance > 6.0 and pace < 0.24:
		blocked_time += delta
		if blocked_time > stuck_seconds:
			respawn()
	else:
		blocked_time = 0.0
	if pace > 0.25:
		idle_time = 0.0
		var running := pace > 3.85
		var cadence := clampf(pace / (4.2 if running else 2.0), 0.58, 1.54)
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
		_play(&"sit")
	global_transform = seat
	_sync_head_area()

func leave_vehicle(preferred: Vector3, fallback: Vector3) -> void:
	if dead or not riding:
		return
	riding = false
	collision_mask = Layers.BLOCKING
	global_rotation = Vector3(0, global_rotation.y, 0)
	var ray := PhysicsRayQueryParameters3D.create(preferred + Vector3.UP * 2.0, preferred - Vector3.UP * 1.5, Layers.WORLD)
	var floor_hit := get_world_3d().direct_space_state.intersect_ray(ray)
	global_position = floor_hit.position + Vector3.UP * 0.06 if not floor_hit.is_empty() and floor_hit.collider.is_in_group("soft_ground") else fallback
	_sync_head_area()

func _play(clip: StringName, rate := 1.0) -> void:
	if active_clip != clip:
		animation.play(clip, 0.20)
		active_clip = clip
	animation.speed_scale = rate

func is_headshot(at: Vector3, collider: Object = null) -> bool:
	if collider == head_area:
		return true
	return head_area != null and at.distance_to(head_area.global_position) <= 0.26

func react_to_hit(at: Vector3, shot_direction: Vector3, headshot: bool, _lethal: bool) -> void:
	_hit_flash = 0.22 if headshot else 0.16
	_hit_flash_head = headshot
	waiting = false
	var flat_dir := Vector3(shot_direction.x, 0.0, shot_direction.z)
	if flat_dir.length_squared() > 0.0001 and not riding:
		velocity = flat_dir.normalized() * (3.2 if headshot else 2.2)
	_apply_hit_flash(1.0)
	set_process(true)
	if DisplayServer.get_name() != "headless" and yelp_audio != null:
		yelp_audio.pitch_scale = randf_range(0.92, 1.08)
		yelp_audio.play()

func die() -> void:
	if dead:
		return
	dead = true
	waiting = false
	riding = false
	collision_mask = 0
	hit_area.collision_layer = 0
	head_area.collision_layer = 0
	velocity = Vector3.ZERO
	animation.stop(false)
	set_process(true)
	get_tree().create_timer(CORPSE_SECONDS).timeout.connect(queue_free)
	died.emit()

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

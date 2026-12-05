class_name Crow
extends Node3D
## Forest crow: either perched on poles/fences/deadwoods or soaring in circles overhead.
## Startles and bursts into flapping flight when players, cars, or gunshots disturb it, and can be shot.

enum State { PERCHED, TAKING_OFF, FLYING, LANDING, DEAD }

var state: State = State.PERCHED
var has_perch := false
var perch_pos := Vector3.ZERO
var orbit_center := Vector3.ZERO
var orbit_radius := 14.0
var orbit_altitude := 15.0
var orbit_angle := 0.0
var orbit_dir := 1.0
var fly_speed := 7.2
var state_timer := 0.0
var wing_phase := 0.0
var rng := RandomNumberGenerator.new()

var body_pivot: Node3D
var head_pivot: Node3D
var left_wing: Node3D
var right_wing: Node3D
var hit_area: Area3D
var caw_audio: AudioStreamPlayer3D
var velocity := Vector3.ZERO
var dead := false

static var _caw_clip: AudioStreamWAV

func _ready() -> void:
	rng.randomize()
	wing_phase = rng.randf() * TAU
	orbit_dir = 1.0 if rng.randf() > 0.5 else -1.0
	fly_speed = rng.randf_range(6.4, 8.6)
	_build_crow_mesh()

	hit_area = Area3D.new()
	hit_area.name = "CrowHitbox"
	hit_area.collision_layer = Layers.ENEMY
	hit_area.collision_mask = 0
	hit_area.monitoring = false
	hit_area.monitorable = false
	var shape := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = 0.28
	shape.shape = sphere
	shape.position.y = 0.14
	hit_area.add_child(shape)
	add_child(hit_area)

	if DisplayServer.get_name() != "headless":
		if _caw_clip == null:
			_caw_clip = _make_caw_sample()
		caw_audio = AudioStreamPlayer3D.new()
		caw_audio.stream = _caw_clip
		caw_audio.max_distance = 45.0
		caw_audio.unit_size = 6.0
		caw_audio.volume_db = -11.0
		add_child(caw_audio)

	add_to_group("crows")

func setup_perched(at: Vector3, orbit_around: Vector3) -> void:
	has_perch = true
	perch_pos = at
	orbit_center = orbit_around
	global_position = at
	state = State.PERCHED
	rotation.y = randf() * TAU

func setup_soaring(center: Vector3, radius: float, altitude: float) -> void:
	has_perch = false
	orbit_center = center
	orbit_radius = radius
	orbit_altitude = altitude
	orbit_angle = randf() * TAU
	perch_pos = Vector3(center.x, center.y + altitude, center.z)
	state = State.FLYING
	global_position = center + Vector3(cos(orbit_angle) * radius, altitude, sin(orbit_angle) * radius)

func startle(from_pos: Vector3, radius := 36.0) -> void:
	if dead or state == State.FLYING or state == State.TAKING_OFF:
		return
	if global_position.distance_to(from_pos) <= radius:
		state = State.TAKING_OFF
		state_timer = rng.randf_range(2.2, 4.0)
		orbit_angle = atan2(global_position.z - orbit_center.z, global_position.x - orbit_center.x)
		_play_caw()

func shoot_down(shot_dir: Vector3) -> void:
	if dead:
		return
	dead = true
	state = State.DEAD
	remove_from_group("crows")
	hit_area.collision_layer = 0
	velocity = Vector3(shot_dir.x, 0.35, shot_dir.z).normalized() * 3.8

func step(delta: float, player_pos: Vector3, car_pos: Vector3, ground_world: World) -> void:
	if state == State.DEAD:
		velocity.y -= 14.0 * delta
		global_position += velocity * delta
		body_pivot.rotation.x += delta * 5.0
		body_pivot.rotation.z += delta * 6.5
		if ground_world != null:
			var floor_y := ground_world.surface_height(global_position.x, global_position.z)
			if global_position.y <= floor_y + 0.05:
				global_position.y = floor_y + 0.05
				velocity = Vector3.ZERO
				set_process(false)
		return

	if state == State.PERCHED:
		if global_position.distance_to(player_pos) < 11.5 or (car_pos != Vector3.INF and global_position.distance_to(car_pos) < 15.5):
			startle(player_pos if global_position.distance_to(player_pos) < 11.5 else car_pos, 20.0)
			return
		# Subtle idle head look & wing tuck.
		wing_phase += delta * 2.1
		left_wing.rotation.z = lerpf(left_wing.rotation.z, 0.95, minf(1.0, delta * 8.0))
		right_wing.rotation.z = lerpf(right_wing.rotation.z, -0.95, minf(1.0, delta * 8.0))
		body_pivot.rotation.x = lerpf(body_pivot.rotation.x, 0.0, minf(1.0, delta * 8.0))
		if head_pivot != null:
			head_pivot.rotation.y = sin(wing_phase * 0.7) * 0.45
			head_pivot.rotation.x = maxf(0.0, sin(wing_phase * 1.9)) * 0.25
		return

	# Flight flapping + occasional gliding intervals.
	wing_phase += delta * (19.0 if state == State.TAKING_OFF else 13.5)
	var glide := state == State.FLYING and sin(wing_phase * 0.09) > 0.45
	var flap := 0.12 if glide else sin(wing_phase) * 0.72
	left_wing.rotation.z = flap
	right_wing.rotation.z = -flap
	if head_pivot != null:
		head_pivot.rotation = Vector3.ZERO

	if state == State.TAKING_OFF:
		state_timer -= delta
		var target := orbit_center + Vector3(cos(orbit_angle) * orbit_radius, orbit_altitude, sin(orbit_angle) * orbit_radius)
		var to_target := (target - global_position)
		if to_target.length() < 2.5 or state_timer <= 0.0:
			state = State.FLYING
			state_timer = rng.randf_range(12.0, 22.0)
		else:
			var dir := to_target.normalized()
			global_position += dir * (fly_speed * 1.15) * delta
			rotation.y = lerp_angle(rotation.y, atan2(-dir.x, -dir.z), minf(1.0, delta * 6.0))
			body_pivot.rotation.x = clampf(dir.y * 0.65, -0.4, 0.45)
	elif state == State.FLYING:
		orbit_angle += orbit_dir * (fly_speed / maxf(orbit_radius, 4.0)) * delta
		var next_pos := orbit_center + Vector3(cos(orbit_angle) * orbit_radius, orbit_altitude + sin(orbit_angle * 2.0) * 1.4, sin(orbit_angle) * orbit_radius)
		var delta_vec := next_pos - global_position
		global_position = next_pos
		if delta_vec.length_squared() > 0.0001:
			var dir := delta_vec.normalized()
			rotation.y = lerp_angle(rotation.y, atan2(-dir.x, -dir.z), minf(1.0, delta * 5.0))
			body_pivot.rotation.x = 0.0
		if rng.randf() < delta * 0.08:
			_play_caw()
		# Perched birds settle back down once danger is far away.
		if has_perch:
			state_timer -= delta
			if state_timer <= 0.0 and perch_pos.distance_to(player_pos) > 18.0:
				state = State.LANDING
	elif state == State.LANDING:
		var to_perch := perch_pos - global_position
		var dist := to_perch.length()
		if dist < 0.35:
			global_position = perch_pos
			state = State.PERCHED
			return
		var dir := to_perch.normalized()
		global_position += dir * fly_speed * delta
		rotation.y = lerp_angle(rotation.y, atan2(-dir.x, -dir.z), minf(1.0, delta * 6.0))
		body_pivot.rotation.x = clampf(dir.y * 0.5, -0.45, 0.25)

func _build_crow_mesh() -> void:
	var feather := StandardMaterial3D.new()
	feather.albedo_color = Color("#16181d")
	feather.roughness = 0.72
	feather.metallic = 0.08
	var beak_mat := StandardMaterial3D.new()
	beak_mat.albedo_color = Color("#2d2f33")
	beak_mat.roughness = 0.62

	body_pivot = Node3D.new()
	add_child(body_pivot)

	var torso := MeshInstance3D.new()
	var tm := SphereMesh.new()
	tm.radius = 0.11
	tm.height = 0.24
	torso.mesh = tm
	torso.scale = Vector3(0.85, 0.85, 1.75)
	torso.position = Vector3(0.0, 0.14, 0.0)
	torso.material_override = feather
	body_pivot.add_child(torso)

	var tail := MeshInstance3D.new()
	var tail_m := BoxMesh.new()
	tail_m.size = Vector3(0.14, 0.02, 0.22)
	tail.mesh = tail_m
	tail.position = Vector3(0.0, 0.11, 0.22)
	tail.rotation.x = 0.22
	tail.material_override = feather
	body_pivot.add_child(tail)

	head_pivot = Node3D.new()
	head_pivot.position = Vector3(0.0, 0.21, -0.15)
	body_pivot.add_child(head_pivot)

	var head := MeshInstance3D.new()
	var hm := SphereMesh.new()
	hm.radius = 0.072
	hm.height = 0.14
	head.mesh = hm
	head.material_override = feather
	head_pivot.add_child(head)

	var beak := MeshInstance3D.new()
	var bm := CylinderMesh.new()
	bm.top_radius = 0.005
	bm.bottom_radius = 0.024
	bm.height = 0.11
	beak.mesh = bm
	beak.position = Vector3(0.0, -0.01, -0.095)
	beak.rotation.x = -PI * 0.5
	beak.material_override = beak_mat
	head_pivot.add_child(beak)

	var wing_mesh := BoxMesh.new()
	wing_mesh.size = Vector3(0.36, 0.018, 0.17)
	left_wing = Node3D.new()
	left_wing.position = Vector3(-0.07, 0.17, -0.02)
	body_pivot.add_child(left_wing)
	var lw := MeshInstance3D.new()
	lw.mesh = wing_mesh
	lw.position = Vector3(-0.18, 0.0, 0.03)
	lw.material_override = feather
	left_wing.add_child(lw)

	right_wing = Node3D.new()
	right_wing.position = Vector3(0.07, 0.17, -0.02)
	body_pivot.add_child(right_wing)
	var rw := MeshInstance3D.new()
	rw.mesh = wing_mesh
	rw.position = Vector3(0.18, 0.0, 0.03)
	rw.material_override = feather
	right_wing.add_child(rw)

func _play_caw() -> void:
	if caw_audio != null and not caw_audio.playing:
		caw_audio.pitch_scale = rng.randf_range(0.88, 1.18)
		caw_audio.play()

static func _make_caw_sample() -> AudioStreamWAV:
	const SR := 16000
	const DUR := 0.34
	var count := int(SR * DUR)
	var bytes := PackedByteArray()
	bytes.resize(count * 2)
	for i in range(count):
		var t := float(i) / float(SR)
		var env := sin(PI * clampf(t / DUR, 0.0, 1.0))
		var freq := lerpf(640.0, 420.0, t / DUR)
		var rasp := sin(TAU * freq * t) + 0.55 * sin(TAU * (freq * 1.48) * t) + 0.35 * sin(TAU * 92.0 * t)
		var sample := clampf(rasp * 0.38 * env, -1.0, 1.0)
		bytes.encode_s16(i * 2, int(sample * 24000.0))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = SR
	stream.data = bytes
	return stream

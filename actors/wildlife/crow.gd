class_name Crow
extends Node3D
## Photorealistic 3D forest birds (crows, eagles, owls): perched on utility poles/fences/roadblocks
## or soaring over the Blackpine ridge; startle on approach or gunshots and can be shot down.

enum State { PERCHED, TAKING_OFF, FLYING, LANDING, DEAD }

const MESH_OPT := preload("res://core/mesh_opt.gd")
const BIRD_RIG := preload("res://core/bird_rig.gd")
const BIRD_MODELS := {
	"crow": {"model": "res://art/animals/crow-real.glb", "scale": 0.92, "yaw": PI},
	"eagle": {"model": "res://art/animals/eagle-real.glb", "scale": 1.05, "yaw": PI},
	"owl": {"model": "res://art/animals/owl-real.glb", "scale": 0.92, "yaw": PI},
}

static var _bird_scene_cache: Dictionary = {}
static var _caw_clip: AudioStreamWAV

var kind := "crow"
var state: State = State.PERCHED
var has_perch := false
var perch_pos := Vector3.ZERO
var orbit_center := Vector3.ZERO
var orbit_radius := 14.0
var orbit_altitude := 15.0
var orbit_angle := 0.0
var orbit_dir := 1.0
var fly_speed := 7.6
var state_timer := 0.0
var wing_phase := 0.0
var rng := RandomNumberGenerator.new()

var body_pivot: Node3D
var visual: Node3D
var _anim: AnimationPlayer
var _active_clip := &""
var hit_area: Area3D
var caw_audio: AudioStreamPlayer3D
var velocity := Vector3.ZERO
var dead := false

func _ready() -> void:
	rng.randomize()
	wing_phase = rng.randf() * TAU
	orbit_dir = 1.0 if rng.randf() > 0.5 else -1.0
	fly_speed = rng.randf_range(6.8, 9.4)
	_build_bird_visual()

	hit_area = Area3D.new()
	hit_area.name = "BirdProtectArea"
	hit_area.collision_layer = Layers.ANIMAL
	hit_area.collision_mask = 0
	hit_area.monitoring = false
	hit_area.monitorable = false
	var shape := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = 0.34 if kind == "eagle" else 0.28
	shape.shape = sphere
	shape.position.y = 0.18
	hit_area.add_child(shape)
	add_child(hit_area)

	if DisplayServer.get_name() != "headless":
		if _caw_clip == null:
			_caw_clip = _make_caw_sample()
		caw_audio = AudioStreamPlayer3D.new()
		caw_audio.stream = _caw_clip
		caw_audio.max_distance = 55.0
		caw_audio.unit_size = 7.0
		caw_audio.volume_db = -10.5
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
	if visual != null:
		BIRD_RIG.set_wings_open(visual, true)
	if _anim != null and _anim.has_animation(&"Fly"):
		_play_clip(&"Fly", 1.05)
		_anim.seek(rng.randf() * _anim.get_animation(&"Fly").length, true)

func startle(from_pos: Vector3, radius := 36.0) -> void:
	if dead or state == State.FLYING or state == State.TAKING_OFF:
		return
	if global_position.distance_to(from_pos) <= radius:
		state = State.TAKING_OFF
		state_timer = rng.randf_range(2.2, 4.0)
		orbit_angle = atan2(global_position.z - orbit_center.z, global_position.x - orbit_center.x)
		_play_caw()

func shoot_down(_shot_dir: Vector3) -> void:
	## Birds are protected and cannot be shot down; loud noises only startle them into flight.
	startle(global_position, 20.0)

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
		wing_phase += delta * 2.0
		BIRD_RIG.set_wings_open(visual, false)
		_play_clip(&"Idle", 0.95)
		body_pivot.rotation.x = maxf(0.0, sin(wing_phase * 1.6)) * 0.06
		body_pivot.rotation.y = sin(wing_phase * 0.65) * 0.25
		body_pivot.rotation.z = lerpf(body_pivot.rotation.z, 0.0, minf(1.0, delta * 8.0))
		if visual != null:
			visual.position.y = 0.0
		return

	wing_phase += delta * (14.5 if state == State.TAKING_OFF else 9.5)
	BIRD_RIG.set_wings_open(visual, true)
	if visual != null:
		visual.position.y = sin(wing_phase) * 0.025
	body_pivot.rotation.y = 0.0

	if state == State.TAKING_OFF:
		_play_clip(&"TakeOff", 1.15)
		state_timer -= delta
		var target := orbit_center + Vector3(cos(orbit_angle) * orbit_radius, orbit_altitude, sin(orbit_angle) * orbit_radius)
		var to_target := target - global_position
		if to_target.length() < 2.5 or state_timer <= 0.0:
			state = State.FLYING
			state_timer = rng.randf_range(12.0, 22.0)
		else:
			var dir := to_target.normalized()
			global_position += dir * (fly_speed * 1.15) * delta
			rotation.y = lerp_angle(rotation.y, atan2(-dir.x, -dir.z), minf(1.0, delta * 6.0))
			body_pivot.rotation.x = clampf(dir.y * 0.55 - 0.35, -0.55, 0.35)
			body_pivot.rotation.z = orbit_dir * 0.18
	elif state == State.FLYING:
		_play_clip(&"Fly", 1.05)
		orbit_angle += orbit_dir * (fly_speed / maxf(orbit_radius, 4.0)) * delta
		var next_pos := orbit_center + Vector3(cos(orbit_angle) * orbit_radius, orbit_altitude + sin(orbit_angle * 2.0) * 1.6, sin(orbit_angle) * orbit_radius)
		var delta_vec := next_pos - global_position
		global_position = next_pos
		if delta_vec.length_squared() > 0.0001:
			var dir := delta_vec.normalized()
			rotation.y = lerp_angle(rotation.y, atan2(-dir.x, -dir.z), minf(1.0, delta * 5.0))
			body_pivot.rotation.x = lerpf(body_pivot.rotation.x, -0.32, minf(1.0, delta * 4.0))
			body_pivot.rotation.z = lerpf(body_pivot.rotation.z, orbit_dir * 0.28, minf(1.0, delta * 4.0))
		if rng.randf() < delta * 0.08:
			_play_caw()
		if has_perch:
			state_timer -= delta
			if state_timer <= 0.0 and perch_pos.distance_to(player_pos) > 18.0:
				state = State.LANDING
	elif state == State.LANDING:
		_play_clip(&"Land", 1.0)
		var to_perch := perch_pos - global_position
		var dist := to_perch.length()
		if dist < 0.35:
			global_position = perch_pos
			state = State.PERCHED
			return
		var dir := to_perch.normalized()
		global_position += dir * fly_speed * delta
		rotation.y = lerp_angle(rotation.y, atan2(-dir.x, -dir.z), minf(1.0, delta * 6.0))
		body_pivot.rotation.x = clampf(dir.y * 0.45, -0.45, 0.25)
		body_pivot.rotation.z = lerpf(body_pivot.rotation.z, 0.0, minf(1.0, delta * 6.0))

func _build_bird_visual() -> void:
	body_pivot = Node3D.new()
	add_child(body_pivot)
	var cfg: Dictionary = BIRD_MODELS.get(kind, BIRD_MODELS["crow"])
	var model_path: String = str(cfg.model)
	if not _bird_scene_cache.has(model_path):
		_bird_scene_cache[model_path] = load(model_path) as PackedScene
	var ps: PackedScene = _bird_scene_cache[model_path]
	if ps != null:
		visual = ps.instantiate() as Node3D
		visual.scale = Vector3.ONE * float(cfg.scale)
		visual.rotation.y = float(cfg.yaw)
		body_pivot.add_child(visual)
		for m in visual.find_children("*", "MeshInstance3D", true, false):
			var mi := m as MeshInstance3D
			mi.mesh = MESH_OPT.simplify_mesh(mi.mesh, 15000)
			mi.visibility_range_end = 70.0
			mi.visibility_range_end_margin = 10.0
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_anim = BIRD_RIG.build_bird_rig(visual, kind)
		BIRD_RIG.set_wings_open(visual, state != State.PERCHED and state != State.DEAD)
		if _anim != null:
			var initial_clip := &"Fly" if state == State.FLYING else &"Idle"
			_play_clip(initial_clip, 1.0)
			if _anim.has_animation(initial_clip):
				_anim.seek(rng.randf() * _anim.get_animation(initial_clip).length, true)

func _play_clip(clip: StringName, rate := 1.0) -> void:
	if _anim == null or clip == &"" or not _anim.has_animation(clip):
		return
	if _active_clip != clip:
		_anim.play(clip, 0.18)
		_active_clip = clip
	_anim.speed_scale = rate

func _play_caw() -> void:
	if caw_audio != null and not caw_audio.playing:
		caw_audio.pitch_scale = rng.randf_range(0.86, 1.18) * (0.78 if kind == "eagle" else 1.0)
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

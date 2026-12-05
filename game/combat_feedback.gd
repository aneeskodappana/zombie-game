extends Node3D

var timer := 0.0
var shot: AudioStreamPlayer
var reload: AudioStreamPlayer
var dry: AudioStreamPlayer
var threat: AudioStreamPlayer
var growl: AudioStreamWAV
var soil_step: AudioStreamPlayer
var concrete_step: AudioStreamPlayer
var trace: MeshInstance3D
var beam_length := 0.0
var ping: AudioStreamPlayer
var impact_bits: Array[MeshInstance3D] = []
var velocities: Array[Vector3] = []
var impact_time := 0.0
var impact_floor := -INF
var spark_finish: StandardMaterial3D
var dirt_finish: StandardMaterial3D
var blood_finish: StandardMaterial3D
var stain_finish: StandardMaterial3D
var impact_drop: AudioStreamPlayer3D
var flesh_hit: AudioStreamPlayer3D
var headshot_hit: AudioStreamPlayer3D
var puff_mesh: MeshInstance3D
var puff_material: StandardMaterial3D
var puff_time := 0.0

func _ready() -> void:
	shot = _voice(0, 0.27, -9.0)
	ping = _voice(7, 0.36, -15.0)
	reload = _voice(1, 0.27, -22.0)
	dry = _voice(2, 0.073, -21.0)
	threat = _voice(3, 0.39, -22.0)
	growl = _make_stream(4, 0.83)
	soil_step = _voice(5, 0.195, -23.0)
	concrete_step = _voice(6, 0.135, -25.0)
	trace = MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.radial_segments = 5
	mesh.height = 1.0
	mesh.bottom_radius = 0.012
	mesh.top_radius = 0.006
	trace.mesh = mesh
	var glow := StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.albedo_color = Color("#ffd498")
	trace.material_override = glow
	add_child(trace)
	trace.hide()
	var dot := SphereMesh.new()
	dot.radius = 0.040
	dot.height = 0.080
	dot.radial_segments = 6
	dot.rings = 3
	spark_finish = StandardMaterial3D.new()
	spark_finish.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	spark_finish.albedo_color = Color("#ffe0a3")
	dirt_finish = StandardMaterial3D.new()
	dirt_finish.albedo_color = Color("#bd9d7c")
	blood_finish = StandardMaterial3D.new()
	blood_finish.albedo_color = Color("#9e171c")
	blood_finish.emission_enabled = true
	blood_finish.emission = Color("#3d0608")
	blood_finish.emission_energy_multiplier = 0.35
	blood_finish.roughness = 0.38
	stain_finish = _make_stain()
	impact_drop = AudioStreamPlayer3D.new()
	impact_drop.stream = _make_stream(6, 0.18)
	impact_drop.volume_db = -13.0
	impact_drop.pitch_scale = 0.64
	add_child(impact_drop)
	flesh_hit = AudioStreamPlayer3D.new()
	flesh_hit.stream = _make_stream(8, 0.14)
	flesh_hit.volume_db = -10.0
	flesh_hit.max_distance = 58.0
	add_child(flesh_hit)
	headshot_hit = AudioStreamPlayer3D.new()
	headshot_hit.stream = _make_stream(9, 0.19)
	headshot_hit.volume_db = -7.0
	headshot_hit.max_distance = 62.0
	add_child(headshot_hit)
	puff_mesh = MeshInstance3D.new()
	var puff_sphere := SphereMesh.new()
	puff_sphere.radius = 0.21
	puff_sphere.height = 0.42
	puff_sphere.radial_segments = 8
	puff_sphere.rings = 4
	puff_mesh.mesh = puff_sphere
	puff_material = StandardMaterial3D.new()
	puff_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	puff_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	puff_material.albedo_color = Color(0.58, 0.06, 0.08, 0.78)
	puff_mesh.material_override = puff_material
	puff_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(puff_mesh)
	puff_mesh.hide()
	for i in range(14):
		var bit := MeshInstance3D.new()
		bit.mesh = dot
		bit.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(bit)
		bit.hide()
		impact_bits.append(bit)
		velocities.append(Vector3.ZERO)

func fired(from: Vector3, to: Vector3, revolver := false, sniper := false) -> void:
	if DisplayServer.get_name() != "headless":
		shot.pitch_scale = randf_range(0.96, 1.05) * (0.58 if sniper else (0.81 if revolver else 1.0))
		shot.play()
	beam_length = from.distance_to(to)
	if beam_length > 0.035:
		var axis := (to - from) / beam_length
		trace.global_position = from.lerp(to, 0.5)
		var width := 1.45 if sniper else 1.0
		trace.basis = Basis(Quaternion(Vector3.UP, axis)).scaled_local(Vector3(width, beam_length, width))
		trace.show()
		timer = 0.13 if sniper else 0.087

func impact(at: Vector3, normal: Vector3, steel: bool, body := false, force := 1.0) -> void:
	var surface_normal := normal if normal.length_squared() > 0.1 else Vector3.UP
	impact_time = 0.28 if body else (0.21 if steel else 0.17)
	impact_floor = at.y - 1.25
	if body:
		var floor_ray := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 0.25, at - Vector3.UP * 3.0, 1)
		var floor_hit := get_world_3d().direct_space_state.intersect_ray(floor_ray)
		if not floor_hit.is_empty():
			impact_floor = floor_hit.position.y + 0.03
	if steel and DisplayServer.get_name() != "headless":
		ping.pitch_scale = randf_range(0.92, 1.09)
		ping.play()
	for i in range(impact_bits.size()):
		var bit := impact_bits[i]
		bit.material_override = blood_finish if body else (spark_finish if steel else dirt_finish)
		bit.global_position = at + surface_normal * 0.035
		bit.scale = Vector3.ONE * randf_range(0.65, 1.18 if body else 1.12) * force
		var scatter := Vector3(randf_range(-1.0, 1.0), randf_range(-0.2, 0.85), randf_range(-1.0, 1.0))
		velocities[i] = (surface_normal * randf_range(1.1, 2.2) + scatter) * (2.3 if steel else (1.25 if body else 0.76) * force)
		bit.visible = true

func blood(at: Vector3, direction: Vector3, vehicle: bool, headshot := false) -> void:
	impact(at, direction, false, true, 1.9 if headshot else (1.55 if vehicle else 1.3))
	blood_stain(at, 1.05 if headshot else (0.85 if vehicle else 0.68))
	puff_mesh.global_position = at
	puff_mesh.scale = Vector3.ONE * (1.55 if headshot else 1.0)
	puff_material.albedo_color.a = 0.80 if headshot else 0.62
	puff_mesh.visible = true
	puff_time = 0.24 if headshot else 0.18
	if DisplayServer.get_name() != "headless":
		if vehicle:
			impact_drop.global_position = at
			impact_drop.play()
		elif headshot:
			headshot_hit.global_position = at
			headshot_hit.pitch_scale = randf_range(0.94, 1.08)
			headshot_hit.play()
		else:
			flesh_hit.global_position = at
			flesh_hit.pitch_scale = randf_range(0.88, 1.12)
			flesh_hit.play()

func blood_stain(at: Vector3, size: float) -> void:
	var ray := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 0.20, at - Vector3.UP * 3.0, 1)
	var excluded: Array[RID] = []
	for vehicle in get_tree().get_nodes_in_group("vehicles"):
		excluded.append(vehicle.get_rid())
	ray.exclude = excluded
	var ground := get_world_3d().direct_space_state.intersect_ray(ray)
	if ground.is_empty() or ground.normal.y < 0.6:
		return
	var stain := MeshInstance3D.new()
	var mesh := PlaneMesh.new()
	mesh.size = Vector2(size, size * randf_range(0.73, 1.18))
	stain.mesh = mesh
	stain.material_override = stain_finish
	stain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	stain.add_to_group("blood_stains")
	add_child(stain)
	var level := Basis(Quaternion(Vector3.UP, ground.normal))
	stain.global_transform = Transform3D(level.rotated(ground.normal, randf_range(0.0, TAU)), ground.position + ground.normal * 0.016)
	get_tree().create_timer(65.0).timeout.connect(stain.queue_free)

func _make_stain() -> StandardMaterial3D:
	var stain := Image.create_empty(64, 64, false, Image.FORMAT_RGBA8)
	var noise := FastNoiseLite.new()
	noise.frequency = 0.16
	for y in range(stain.get_height()):
		for x in range(stain.get_width()):
			var radius := Vector2(x - 31.5, (y - 31.5) * 1.12).length() / 31.5
			var grain := noise.get_noise_2d(x, y)
			var alpha := 1.0 - smoothstep(0.16, 0.96, radius + grain * 0.51)
			var flecks := smoothstep(0.21, 0.44, grain) * (1.0 - smoothstep(0.66, 1.0, radius))
			stain.set_pixel(x, y, Color(0.31 + grain * 0.08, 0.033, 0.041, maxf(alpha * 0.94, flecks * 0.62)))
	var finish := StandardMaterial3D.new()
	finish.albedo_texture = ImageTexture.create_from_image(stain)
	finish.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	finish.roughness = 0.53
	return finish

func footstep(on_soil: bool, running: bool, sneaking: bool) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var sample := soil_step if on_soil else concrete_step
	sample.pitch_scale = randf_range(0.85, 1.16) * (1.08 if running else 1.0)
	sample.volume_db = -20.0 if running else (-24.0 if on_soil else -27.0)
	if sneaking:
		sample.volume_db -= 12.0
	sample.play()

func _process(delta: float) -> void:
	if timer > 0:
		timer -= delta
		if timer <= 0:
			trace.hide()
	if puff_time > 0.0:
		puff_time = maxf(0.0, puff_time - delta)
		puff_mesh.scale += Vector3.ONE * delta * 3.8
		puff_material.albedo_color.a = clampf(puff_time / 0.22, 0.0, 1.0) * 0.72
		if puff_time <= 0.0:
			puff_mesh.hide()
	if impact_time > 0.0:
		impact_time -= delta
		for i in range(impact_bits.size()):
			var bit := impact_bits[i]
			if impact_time > 0.0 and bit.visible:
				bit.global_position += velocities[i] * delta
				velocities[i].y -= delta * 14.5
				bit.scale *= maxf(0.25, 1.0 - delta * 4.8)
				if bit.global_position.y <= impact_floor or bit.scale.x <= 0.18:
					bit.hide()
			else:
				bit.hide()

func _make_stream(kind: int, duration: float) -> AudioStreamWAV:
	var sound := AudioStreamWAV.new()
	sound.mix_rate = 22050
	sound.format = AudioStreamWAV.FORMAT_16_BITS
	var count := int(duration * sound.mix_rate)
	var bytes := PackedByteArray()
	bytes.resize(count * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 114 + kind
	var smooth := 0.0
	for i in range(count):
		var t := float(i) / sound.mix_rate
		var noise := rng.randf_range(-1.0, 1.0)
		smooth = lerpf(smooth, noise, 0.24)
		var signal_value := 0.0
		match kind:
			0:
				signal_value = noise * exp(-t * 37.0) * 0.46 + smooth * exp(-t * 17.0) * 0.36
				signal_value += sin(TAU * (112.0 - t * 110.0) * t) * exp(-t * 29.0) * 0.32
			1:
				for offset in [0.012, 0.096, 0.205]:
					if t >= offset:
						var dt: float = t - offset
						signal_value += (noise * 0.52 + sin(TAU * 650.0 * dt) * 0.18) * exp(-dt * 100.0)
			2:
				signal_value = (smooth * 0.75 + sin(TAU * 810 * t) * 0.13) * exp(-t * 86.0)
			3:
				for start in [0.018, 0.139]:
					if t >= start:
						var dt: float = t - start
						signal_value += (sin(TAU * 59.0 * dt) * 0.73 + smooth * 0.3) * exp(-23.0 * dt)
			4:
				var tone := TAU * (108.0 * t - 28.0 * t * t + sin(t * 23.0) * 0.024)
				var rasp := sin(tone) * 0.19 + sin(tone * 2.02) * 0.13 + sin(tone * 3.07) * 0.08
				signal_value = (rasp + smooth * 0.42) * sin(PI * t / duration) * (0.61 + 0.39 * sin(t * 33.0))
			5:
				var grains := (0.36 + 0.64 * absf(sin(t * 157.0 + smooth * 2.0))) * (noise - smooth) * 0.32
				signal_value = grains * exp(-t * 23.0) + sin(TAU * 71.0 * t) * exp(-t * 48.0) * 0.42
			6:
				signal_value = sin(TAU * 105.0 * t) * exp(-t * 63.0) * 0.45 + smooth * exp(-t * 34.0) * 0.41
			7:
				signal_value = sin(TAU * 987.0 * t) * exp(-t * 11.0) * 0.37
				signal_value += sin(TAU * 1762.0 * t) * exp(-t * 19.0) * 0.25 + noise * exp(-t * 73.0) * 0.12
			8:
				signal_value = sin(TAU * 118.0 * t) * exp(-t * 42.0) * 0.62 + smooth * exp(-t * 28.0) * 0.52
			9:
				signal_value = (noise * 0.78 + sin(TAU * 310.0 * t) * 0.45) * exp(-t * 34.0) + sin(TAU * 92.0 * t) * exp(-t * 19.0) * 0.48
		var envelope := minf(1.0, t * 350.0) * minf(1.0, (duration - t) * 42.0)
		bytes.encode_s16(i * 2, int(clampf(signal_value * envelope, -1, 1) * 31000))
	sound.data = bytes
	return sound

func _voice(kind: int, duration: float, volume: float) -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	player.stream = _make_stream(kind, duration)
	player.volume_db = volume
	add_child(player)
	return player

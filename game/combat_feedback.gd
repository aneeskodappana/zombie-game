extends Node3D

const FIRE_FX := preload("res://core/fire_fx.gd")

var timer := 0.0
var shot: AudioStreamPlayer
var reload: AudioStreamPlayer
var dry: AudioStreamPlayer
var threat: AudioStreamPlayer
var growl: AudioStreamWAV
var zombie_voices := {}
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
var _splashes: Array[Dictionary] = []
var _splash_mesh: ArrayMesh
var _smoke_mesh: SphereMesh
var _spark_mesh: BoxMesh
var flame_whoosh: AudioStreamPlayer
var cine_boom: AudioStreamPlayer
var _flame_puffs: Array[Dictionary] = []
var _flame_light: OmniLight3D
var _flame_light_t := 0.0
var _blood_drops: Array[Dictionary] = []
var _blood_mists: Array[Dictionary] = []
var _blood_drop_cursor := 0
var _blood_mist_cursor := 0
var _stain_finishes: Array[StandardMaterial3D] = []
var _active_stains: Array[MeshInstance3D] = []

func _ready() -> void:
	shot = _voice(0, 0.27, -9.0)
	ping = _voice(7, 0.36, -15.0)
	reload = _voice(1, 0.27, -22.0)
	dry = _voice(2, 0.073, -21.0)
	threat = _voice(3, 0.39, -22.0)
	_init_zombie_voices()
	growl = zombie_voices["groan"][0]
	soil_step = _voice(5, 0.195, -23.0)
	concrete_step = _voice(6, 0.135, -25.0)
	flame_whoosh = _voice(10, 0.24, -12.0)
	cine_boom = _voice(11, 0.56, -8.0)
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
	blood_finish.albedo_color = Color("#7a0b10")
	blood_finish.emission_enabled = true
	blood_finish.emission = Color("#240203")
	blood_finish.emission_energy_multiplier = 0.22
	blood_finish.roughness = 0.16
	blood_finish.metallic = 0.08
	_stain_finishes = [_make_stain(11), _make_stain(47), _make_stain(89)]
	stain_finish = _stain_finishes[0]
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
	_init_muzzle_splashes()
	_init_flame_stream()
	_init_blood_fx()

func fired(from: Vector3, to: Vector3, revolver := false, sniper := false, silent := false, heavy_mg := false) -> void:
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
		if not silent:
			var power := 2.35 if heavy_mg else (1.75 if sniper else (1.35 if revolver else 1.0))
			_spawn_muzzle_splash(from, axis, power)

func flame_burst(from: Vector3, dir: Vector3, reach: float) -> void:
	if DisplayServer.get_name() != "headless":
		if not flame_whoosh.playing or flame_whoosh.get_playback_position() >= 0.12:
			flame_whoosh.pitch_scale = randf_range(0.92, 1.08)
			flame_whoosh.play()
	var forward := dir.normalized()
	var up_ref := Vector3.UP if absf(forward.y) < 0.94 else Vector3.RIGHT
	var right := forward.cross(up_ref).normalized()
	var up := right.cross(forward).normalized()
	var dist_cap := maxf(reach, 0.35)
	if _flame_light != null:
		_flame_light.global_position = from + forward * minf(dist_cap * 0.45, 2.8)
		_flame_light.light_energy = randf_range(3.1, 4.2)
		_flame_light.visible = true
		_flame_light_t = 0.14
	for _i in range(3):
		var slot: Dictionary = _pick_flame_puff()
		if slot.is_empty():
			break
		var spread := (forward + right * randf_range(-0.11, 0.11) + up * randf_range(-0.09, 0.09)).normalized()
		var speed := clampf(dist_cap * randf_range(1.9, 2.5), 14.0, 26.0)
		var life := clampf(dist_cap / speed, 0.16, 0.56)
		var mesh_inst: MeshInstance3D = slot.mesh
		mesh_inst.global_position = from + spread * randf_range(0.03, 0.16)
		mesh_inst.scale = Vector3.ONE * randf_range(0.22, 0.32)
		mesh_inst.visible = true
		var mat: StandardMaterial3D = slot.mat
		mat.albedo_color = Color(1.0, 0.92, 0.58, 0.95)
		slot.vel = spread * speed
		slot.t = life
		slot.max_t = life
		slot.origin = from
		slot.max_dist = dist_cap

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

func play_cine_impact(is_headshot: bool) -> void:
	if DisplayServer.get_name() != "headless" and cine_boom != null:
		cine_boom.pitch_scale = randf_range(0.94, 1.06) if is_headshot else randf_range(0.82, 0.94)
		cine_boom.play()

func blood(at: Vector3, direction: Vector3, vehicle: bool, headshot := false) -> void:
	var spray_dir := direction.normalized() if direction.length_squared() > 0.01 else Vector3.UP
	var floor_y := at.y - 1.45
	var space := get_world_3d().direct_space_state if is_inside_tree() else null
	if space != null:
		var floor_ray := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 0.25, at - Vector3.UP * 3.5, Layers.WORLD | Layers.DOOR)
		var floor_hit := space.intersect_ray(floor_ray)
		if not floor_hit.is_empty():
			floor_y = floor_hit.position.y + 0.02

	# Directional arterial mist spray (replaces flat single-sphere puff).
	var mist_count := 7 if headshot else (5 if vehicle else 4)
	for m in range(mist_count):
		var slot: Dictionary = _blood_mists[_blood_mist_cursor]
		_blood_mist_cursor = (_blood_mist_cursor + 1) % _blood_mists.size()
		var scatter := Vector3(randf_range(-0.55, 0.55), randf_range(-0.18, 0.55), randf_range(-0.55, 0.55))
		var exit_bias := 1.1 if m < mist_count - 1 else -0.45
		var dir_vec := (spray_dir * exit_bias + scatter).normalized()
		var speed := randf_range(1.6, 4.4) * (1.35 if headshot else 1.0)
		var life := randf_range(0.24, 0.44) * (1.25 if headshot else 1.0)
		var mi: MeshInstance3D = slot.mesh
		mi.global_position = at + dir_vec * randf_range(0.02, 0.14)
		mi.scale = Vector3.ONE * randf_range(0.18, 0.34)
		mi.visible = true
		var mat: StandardMaterial3D = slot.mat
		mat.albedo_color = Color(0.56, 0.035, 0.045, 0.78 if headshot else 0.64)
		slot.vel = dir_vec * speed
		slot.t = life
		slot.max_t = life
		slot.start_s = mi.scale.x
		slot.end_s = randf_range(0.75, 1.35) * (1.45 if headshot else 1.0)

	# High-velocity stretched blood droplets: exit jet + back-spatter.
	var drop_count := 24 if headshot else (18 if vehicle else 14)
	for d in range(drop_count):
		var drop: Dictionary = _blood_drops[_blood_drop_cursor]
		_blood_drop_cursor = (_blood_drop_cursor + 1) % _blood_drops.size()
		var is_exit := float(d) < float(drop_count) * 0.62
		var spread := Vector3(randf_range(-0.48, 0.48), randf_range(-0.15, 0.58), randf_range(-0.48, 0.48))
		var d_dir := (spray_dir * (1.35 if is_exit else -0.55) + spread).normalized()
		var spd := (randf_range(4.2, 8.8) if is_exit else randf_range(1.8, 4.5)) * (1.30 if headshot else 1.0)
		var vel := d_dir * spd + Vector3.UP * randf_range(0.4, 2.2)
		var mi: MeshInstance3D = drop.mesh
		mi.global_position = at + d_dir * randf_range(0.02, 0.10)
		var width_s := randf_range(0.65, 1.35) * (1.25 if headshot else 1.0)
		mi.scale = Vector3(width_s, width_s * clampf(spd * 0.28, 0.8, 2.2), width_s)
		mi.basis = Basis(Quaternion(Vector3.UP, vel.normalized()))
		mi.visible = true
		drop.vel = vel
		drop.floor_y = floor_y
		drop.t = randf_range(0.32, 0.65)
		drop.leave_fleck = (d % 4 == 0)

	blood_stain(at, 1.25 if headshot else (0.85 if vehicle else 0.68), spray_dir)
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

func blood_stain(at: Vector3, size: float, spray_dir := Vector3.ZERO) -> void:
	var ray := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 0.20, at - Vector3.UP * 3.0, 1)
	var excluded: Array[RID] = []
	for vehicle in get_tree().get_nodes_in_group("vehicles"):
		excluded.append(vehicle.get_rid())
	ray.exclude = excluded
	var ground := get_world_3d().direct_space_state.intersect_ray(ray)
	if ground.is_empty() or ground.normal.y < 0.6:
		return
	while _active_stains.size() >= 50:
		var old_stain: MeshInstance3D = _active_stains.pop_front()
		if is_instance_valid(old_stain):
			old_stain.queue_free()
	var stain := MeshInstance3D.new()
	var mesh := PlaneMesh.new()
	var stretch := randf_range(1.15, 1.55) if spray_dir.length_squared() > 0.05 else randf_range(0.78, 1.18)
	mesh.size = Vector2(size, size * stretch)
	stain.mesh = mesh
	stain.material_override = _stain_finishes[randi_range(0, _stain_finishes.size() - 1)] if not _stain_finishes.is_empty() else stain_finish
	stain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	stain.add_to_group("blood_stains")
	add_child(stain)
	_active_stains.append(stain)
	var level := Basis(Quaternion(Vector3.UP, ground.normal))
	var yaw := atan2(spray_dir.x, spray_dir.z) + randf_range(-0.35, 0.35) if Vector2(spray_dir.x, spray_dir.z).length_squared() > 0.02 else randf_range(0.0, TAU)
	var offset_along := Vector3(spray_dir.x, 0.0, spray_dir.z).normalized() * (size * 0.32) if Vector2(spray_dir.x, spray_dir.z).length_squared() > 0.02 else Vector3.ZERO
	stain.global_transform = Transform3D(level.rotated(ground.normal, yaw), ground.position + offset_along + ground.normal * 0.016)
	get_tree().create_timer(65.0).timeout.connect(func() -> void:
		_active_stains.erase(stain)
		if is_instance_valid(stain):
			stain.queue_free()
	)

func _make_stain(seed_val := 11) -> StandardMaterial3D:
	var stain := Image.create_empty(64, 64, false, Image.FORMAT_RGBA8)
	var noise := FastNoiseLite.new()
	noise.seed = seed_val
	noise.frequency = 0.14
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val * 31
	for y in range(stain.get_height()):
		for x in range(stain.get_width()):
			var dx := (float(x) - 31.5) / 31.5
			var dy := (float(y) - 31.5) / 31.5
			var radius := Vector2(dx, dy * 0.92).length()
			var grain := noise.get_noise_2d(x, y)
			var lobes := sin(atan2(dy, dx) * 5.0 + float(seed_val)) * 0.10
			var alpha := 1.0 - smoothstep(0.14, 0.88, radius + grain * 0.56 + lobes)
			var flecks := smoothstep(0.24, 0.46, grain) * (1.0 - smoothstep(0.62, 0.98, radius))
			var edge_dark := lerpf(0.24, 0.38, clampf(1.0 - radius, 0.0, 1.0))
			stain.set_pixel(x, y, Color(edge_dark + grain * 0.05, 0.022, 0.028, maxf(alpha * 0.96, flecks * 0.72)))
	var finish := StandardMaterial3D.new()
	finish.albedo_texture = ImageTexture.create_from_image(stain)
	finish.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	finish.roughness = 0.18
	finish.metallic = 0.06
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
	_update_muzzle_splashes(delta)
	_update_flame_stream(delta)
	_update_blood_fx(delta)

func _make_blood_mist_texture() -> ImageTexture:
	var sz := 64
	var img := Image.create_empty(sz, sz, false, Image.FORMAT_RGBA8)
	var noise := FastNoiseLite.new()
	noise.seed = 207
	noise.frequency = 0.13
	for y in range(sz):
		for x in range(sz):
			var d := Vector2(x - 31.5, y - 31.5).length() / 31.5
			var n := noise.get_noise_2d(x, y)
			var cloud := clampf(1.0 - smoothstep(0.12, 0.94, d + n * 0.45), 0.0, 1.0)
			var specks := smoothstep(0.20, 0.45, n) * (1.0 - smoothstep(0.45, 0.98, d))
			var a := maxf(cloud * cloud * 0.72, specks * 0.85)
			img.set_pixel(x, y, Color(1.0, 1.0, 1.0, a))
	return ImageTexture.create_from_image(img)

func _init_blood_fx() -> void:
	var drop_mesh := CapsuleMesh.new()
	drop_mesh.radius = 0.015
	drop_mesh.height = 0.092
	drop_mesh.radial_segments = 6
	drop_mesh.rings = 2
	for _i in range(64):
		var d := MeshInstance3D.new()
		d.mesh = drop_mesh
		d.material_override = blood_finish
		d.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		d.visible = false
		add_child(d)
		_blood_drops.append({
			"mesh": d,
			"vel": Vector3.ZERO,
			"floor_y": -INF,
			"t": 0.0,
			"leave_fleck": false,
		})

	var mist_quad := QuadMesh.new()
	mist_quad.size = Vector2(1.0, 1.0)
	var mist_tex := _make_blood_mist_texture()
	for _i in range(24):
		var m := MeshInstance3D.new()
		m.mesh = mist_quad
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var mat := StandardMaterial3D.new()
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		mat.albedo_texture = mist_tex
		mat.albedo_color = Color(0.56, 0.035, 0.045, 0.0)
		mat.roughness = 0.35
		m.material_override = mat
		m.visible = false
		add_child(m)
		_blood_mists.append({
			"mesh": m,
			"mat": mat,
			"vel": Vector3.ZERO,
			"t": 0.0,
			"max_t": 0.3,
			"start_s": 0.25,
			"end_s": 1.0,
		})

func _update_blood_fx(delta: float) -> void:
	for drop in _blood_drops:
		var t: float = float(drop.t)
		if t <= 0.0:
			continue
		t = maxf(0.0, t - delta)
		drop.t = t
		var mi: MeshInstance3D = drop.mesh
		if t <= 0.0:
			mi.visible = false
			continue
		var vel: Vector3 = drop.vel
		vel *= maxf(0.2, 1.0 - delta * 1.4)
		vel.y -= delta * 14.5
		drop.vel = vel
		mi.global_position += vel * delta
		if vel.length_squared() > 0.04:
			mi.basis = Basis(Quaternion(Vector3.UP, vel.normalized()))
			var stretch := clampf(vel.length() * 0.28, 0.6, 2.2)
			mi.scale.y = mi.scale.x * stretch
		if mi.global_position.y <= float(drop.floor_y):
			if bool(drop.leave_fleck) and is_inside_tree():
				blood_stain(mi.global_position + Vector3.UP * 0.08, randf_range(0.18, 0.34), vel)
			drop.t = 0.0
			mi.visible = false

	for slot in _blood_mists:
		var t: float = float(slot.t)
		if t <= 0.0:
			continue
		t = maxf(0.0, t - delta)
		slot.t = t
		var mi: MeshInstance3D = slot.mesh
		if t <= 0.0:
			mi.visible = false
			continue
		var vel: Vector3 = slot.vel
		vel *= maxf(0.1, 1.0 - delta * 4.8)
		vel.y -= delta * 1.6
		slot.vel = vel
		mi.global_position += vel * delta
		var frac := 1.0 - t / maxf(0.001, float(slot.max_t))
		var s := lerpf(float(slot.start_s), float(slot.end_s), smoothstep(0.0, 0.85, frac))
		mi.scale = Vector3.ONE * s
		var mat: StandardMaterial3D = slot.mat
		mat.albedo_color = Color(0.56, 0.035, 0.045, 0.72).lerp(Color(0.24, 0.015, 0.02, 0.0), smoothstep(0.18, 1.0, frac))

func _init_muzzle_splashes() -> void:
	_splash_mesh = _make_muzzle_splash_mesh()
	_smoke_mesh = SphereMesh.new()
	_smoke_mesh.radius = 0.075
	_smoke_mesh.height = 0.15
	_smoke_mesh.radial_segments = 8
	_smoke_mesh.rings = 4
	_spark_mesh = BoxMesh.new()
	_spark_mesh.size = Vector3(0.011, 0.011, 0.068)
	var spark_mat := StandardMaterial3D.new()
	spark_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	spark_mat.albedo_color = Color("#ffcf78")
	for _i in range(6):
		var holder := Node3D.new()
		holder.visible = false
		add_child(holder)

		var splash := MeshInstance3D.new()
		splash.mesh = _splash_mesh
		splash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var smat := StandardMaterial3D.new()
		smat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		smat.vertex_color_use_as_albedo = true
		smat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		smat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		smat.cull_mode = BaseMaterial3D.CULL_DISABLED
		smat.no_depth_test = false
		splash.material_override = smat
		holder.add_child(splash)

		var smoke := MeshInstance3D.new()
		smoke.mesh = _smoke_mesh
		smoke.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var smoke_mat := StandardMaterial3D.new()
		smoke_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		smoke_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		smoke_mat.albedo_color = Color(0.68, 0.66, 0.64, 0.28)
		smoke.material_override = smoke_mat
		add_child(smoke)
		smoke.visible = false

		var light := OmniLight3D.new()
		light.light_color = Color("#ffb65c")
		light.light_energy = 3.2
		light.omni_range = 6.5
		light.visible = false
		holder.add_child(light)

		var sparks: Array[MeshInstance3D] = []
		var spark_dirs: Array[Vector3] = []
		for _s in range(4):
			var sp := MeshInstance3D.new()
			sp.mesh = _spark_mesh
			sp.material_override = spark_mat
			sp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			sp.visible = false
			add_child(sp)
			sparks.append(sp)
			spark_dirs.append(Vector3.FORWARD)

		_splashes.append({
			"holder": holder,
			"splash": splash,
			"smat": smat,
			"smoke": smoke,
			"smoke_mat": smoke_mat,
			"light": light,
			"sparks": sparks,
			"spark_dirs": spark_dirs,
			"flash_t": 0.0,
			"flash_max": 0.06,
			"smoke_t": 0.0,
			"smoke_max": 0.24,
			"power": 1.0,
		})

func _make_muzzle_splash_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var core := Color(1.0, 0.97, 0.84, 1.0)
	var mid := Color(1.0, 0.64, 0.18, 0.92)
	var tip := Color(0.92, 0.24, 0.05, 0.0)
	# 6 longitudinal flame/gas petals along -Z forward from muzzle
	for i in range(6):
		var ang := float(i) * PI / 6.0
		var ax := Vector3(cos(ang), sin(ang), 0.0)
		var w := 0.055 if (i % 2 == 0) else 0.040
		var len_z := 0.25 if (i % 2 == 0) else 0.19
		var p_base := Vector3.ZERO
		var p_mid_l := -ax * w + Vector3(0.0, 0.0, -len_z * 0.34)
		var p_mid_r := ax * w + Vector3(0.0, 0.0, -len_z * 0.34)
		var p_tip := Vector3(0.0, 0.0, -len_z)
		st.set_color(core); st.add_vertex(p_base)
		st.set_color(mid); st.add_vertex(p_mid_l)
		st.set_color(tip); st.add_vertex(p_tip)
		st.set_color(core); st.add_vertex(p_base)
		st.set_color(tip); st.add_vertex(p_tip)
		st.set_color(mid); st.add_vertex(p_mid_r)
	# 4 radial side-baffle splash wings (horizontal & diagonal) right at the muzzle brake
	for j in range(4):
		var ang := float(j) * PI * 0.25
		var rad_dir := Vector3(cos(ang), sin(ang), 0.0)
		var fwd_tilt := Vector3(0.0, 0.0, -0.025)
		var perp := Vector3(0.0, 0.0, 0.024)
		var r_len := 0.095 if (j % 2 == 0) else 0.072
		var b0 := Vector3.ZERO
		var m_a := rad_dir * (r_len * 0.45) + perp + fwd_tilt * 0.5
		var m_b := rad_dir * (r_len * 0.45) - perp + fwd_tilt * 0.5
		var rt := rad_dir * r_len + fwd_tilt
		st.set_color(core); st.add_vertex(b0)
		st.set_color(mid); st.add_vertex(m_a)
		st.set_color(tip); st.add_vertex(rt)
		st.set_color(core); st.add_vertex(b0)
		st.set_color(tip); st.add_vertex(rt)
		st.set_color(mid); st.add_vertex(m_b)
	return st.commit()

func _spawn_muzzle_splash(at: Vector3, dir: Vector3, power: float) -> void:
	if _splashes.is_empty():
		return
	var slot: Dictionary = _splashes[0]
	for entry in _splashes:
		if float(entry.flash_t) <= 0.0 and float(entry.smoke_t) <= 0.0:
			slot = entry
			break
		if float(entry.smoke_t) < float(slot.smoke_t):
			slot = entry
	var forward := dir.normalized()
	var up_ref := Vector3.UP if absf(forward.y) < 0.94 else Vector3.RIGHT
	var basis := Basis.looking_at(forward, up_ref)
	basis = basis.rotated(forward, randf_range(0.0, TAU))
	var holder: Node3D = slot.holder
	holder.global_transform = Transform3D(basis, at)
	var splash: MeshInstance3D = slot.splash
	var scale_var := power * randf_range(0.88, 1.16)
	splash.scale = Vector3(scale_var, scale_var, scale_var * randf_range(0.95, 1.25))
	holder.visible = true
	var smat: StandardMaterial3D = slot.smat
	smat.albedo_color = Color(1.0, 1.0, 1.0, 1.0)
	var light: OmniLight3D = slot.light
	light.light_energy = 2.6 * power
	light.omni_range = 4.5 + power * 2.2
	light.visible = true

	var smoke: MeshInstance3D = slot.smoke
	smoke.global_position = at + forward * (0.09 * power)
	smoke.scale = Vector3.ONE * (0.65 * power)
	smoke.visible = true
	var smoke_mat: StandardMaterial3D = slot.smoke_mat
	smoke_mat.albedo_color = Color(0.68, 0.66, 0.64, 0.24)

	var sparks: Array = slot.sparks
	var spark_dirs: Array = slot.spark_dirs
	var right := basis.x
	var up := basis.y
	for i in range(sparks.size()):
		var sp: MeshInstance3D = sparks[i]
		var spread := (forward + right * randf_range(-0.48, 0.48) + up * randf_range(-0.42, 0.42)).normalized()
		spark_dirs[i] = spread * (randf_range(4.5, 9.5) * sqrt(power))
		sp.global_transform = Transform3D(Basis.looking_at(spread, up_ref), at + forward * 0.04)
		sp.scale = Vector3.ONE * lerpf(0.85, 1.35, clampf((power - 1.0) * 0.6, 0.0, 1.0))
		sp.visible = true

	slot.flash_max = 0.055 if power < 1.5 else 0.068
	slot.flash_t = slot.flash_max
	slot.smoke_max = 0.22 if power < 1.5 else 0.30
	slot.smoke_t = slot.smoke_max
	slot.power = power

func _update_muzzle_splashes(delta: float) -> void:
	for slot in _splashes:
		var ft: float = float(slot.flash_t)
		var st_t: float = float(slot.smoke_t)
		if ft <= 0.0 and st_t <= 0.0:
			continue
		if ft > 0.0:
			ft = maxf(0.0, ft - delta)
			slot.flash_t = ft
			var frac := ft / maxf(0.001, float(slot.flash_max))
			var smat: StandardMaterial3D = slot.smat
			smat.albedo_color.a = frac
			var light: OmniLight3D = slot.light
			light.light_energy = 2.6 * float(slot.power) * frac
			if ft <= 0.0:
				(slot.holder as Node3D).visible = false
				light.visible = false
		if st_t > 0.0:
			st_t = maxf(0.0, st_t - delta)
			slot.smoke_t = st_t
			var sfrac := st_t / maxf(0.001, float(slot.smoke_max))
			var smoke: MeshInstance3D = slot.smoke
			smoke.global_position += Vector3.UP * (delta * 0.42)
			smoke.scale += Vector3.ONE * (delta * 2.2 * float(slot.power))
			var smoke_mat: StandardMaterial3D = slot.smoke_mat
			smoke_mat.albedo_color.a = sfrac * 0.24
			var sparks: Array = slot.sparks
			var spark_dirs: Array = slot.spark_dirs
			for i in range(sparks.size()):
				var sp: MeshInstance3D = sparks[i]
				if sfrac > 0.35:
					sp.global_position += (spark_dirs[i] as Vector3) * delta
					sp.scale = Vector3.ONE * clampf((sfrac - 0.35) / 0.65, 0.0, 1.0)
				else:
					sp.visible = false
			if st_t <= 0.0:
				smoke.visible = false
				for sp in sparks:
					(sp as MeshInstance3D).visible = false

func _init_flame_stream() -> void:
	var quad := QuadMesh.new()
	quad.size = Vector2(1.0, 1.0)
	var dot_tex := FIRE_FX._soft_dot()
	for _i in range(36):
		var puff := MeshInstance3D.new()
		puff.mesh = quad
		puff.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var mat := StandardMaterial3D.new()
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		mat.albedo_texture = dot_tex
		mat.albedo_color = Color(1.0, 0.68, 0.22, 0.9)
		puff.material_override = mat
		puff.visible = false
		add_child(puff)
		_flame_puffs.append({
			"mesh": puff,
			"mat": mat,
			"vel": Vector3.ZERO,
			"origin": Vector3.ZERO,
			"max_dist": 10.0,
			"t": 0.0,
			"max_t": 0.4,
		})
	_flame_light = OmniLight3D.new()
	_flame_light.light_color = Color("#ff8c38")
	_flame_light.light_energy = 3.5
	_flame_light.omni_range = 8.5
	_flame_light.visible = false
	add_child(_flame_light)

func _pick_flame_puff() -> Dictionary:
	if _flame_puffs.is_empty():
		return {}
	var oldest: Dictionary = _flame_puffs[0]
	for p in _flame_puffs:
		if float(p.t) <= 0.0:
			return p
		if float(p.t) < float(oldest.t):
			oldest = p
	return oldest

func _update_flame_stream(delta: float) -> void:
	if _flame_light_t > 0.0:
		_flame_light_t = maxf(0.0, _flame_light_t - delta)
		if _flame_light != null:
			_flame_light.light_energy = 3.5 * (_flame_light_t / 0.14)
			if _flame_light_t <= 0.0:
				_flame_light.visible = false
	for p in _flame_puffs:
		var t: float = float(p.t)
		if t <= 0.0:
			continue
		t = maxf(0.0, t - delta)
		p.t = t
		var mesh_inst: MeshInstance3D = p.mesh
		if t <= 0.0:
			mesh_inst.visible = false
			continue
		var vel: Vector3 = p.vel
		vel.y += delta * 2.8
		p.vel = vel
		mesh_inst.global_position += vel * delta
		if mesh_inst.global_position.distance_to(p.origin) > float(p.max_dist):
			p.t = 0.0
			mesh_inst.visible = false
			continue
		var life_frac := clampf(1.0 - t / maxf(0.001, float(p.max_t)), 0.0, 1.0)
		mesh_inst.scale = Vector3.ONE * lerpf(0.26, 1.15, life_frac)
		var mat: StandardMaterial3D = p.mat
		if life_frac < 0.35:
			mat.albedo_color = Color(1.0, 0.92, 0.58, 0.95).lerp(Color(1.0, 0.52, 0.12, 0.88), life_frac / 0.35)
		else:
			mat.albedo_color = Color(1.0, 0.52, 0.12, 0.88).lerp(Color(0.88, 0.16, 0.04, 0.0), (life_frac - 0.35) / 0.65)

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
			10:
				var roar := smooth * 0.65 + (noise - smooth) * 0.28 + sin(TAU * 78.0 * t + smooth * 1.8) * 0.16
				signal_value = roar * (0.72 + 0.28 * sin(TAU * 19.0 * t))
			11:
				var sub := sin(TAU * (58.0 - 24.0 * t) * t) * exp(-t * 4.5) * 0.72
				var snap := (noise * 0.70 + sin(TAU * 360.0 * t) * 0.35) * exp(-t * 28.0) * 0.55
				var air := smooth * exp(-t * 5.2) * 0.35
				signal_value = sub + snap + air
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

func _init_zombie_voices() -> void:
	zombie_voices = {
		"breath": [
			_make_zombie_voice("breath", 0, 1.25),
			_make_zombie_voice("breath", 1, 1.45),
		],
		"groan": [
			_make_zombie_voice("groan", 0, 1.20),
			_make_zombie_voice("groan", 1, 1.45),
			_make_zombie_voice("groan", 2, 1.65),
		],
		"snarl": [
			_make_zombie_voice("snarl", 0, 0.78),
			_make_zombie_voice("snarl", 1, 0.92),
		],
		"scream": [
			_make_zombie_voice("scream", 0, 1.15),
		],
	}

## Synthesizes organic zombie vocalizations via jittered glottal pulses,
## subharmonics, wet throat rattle, and 3-band Chamberlin formant filters.
func _make_zombie_voice(profile: String, variant: int, duration: float) -> AudioStreamWAV:
	var sound := AudioStreamWAV.new()
	sound.mix_rate = 22050
	sound.format = AudioStreamWAV.FORMAT_16_BITS
	var sr := float(sound.mix_rate)
	var svf_sr := sr * 2.0
	var count := int(duration * sr)
	var bytes := PackedByteArray()
	bytes.resize(count * 2)

	var rng := RandomNumberGenerator.new()
	rng.seed = hash(profile) + variant * 97 + 413

	var phase := 0.0
	var sub_phase := 0.0
	var rattle_phase := rng.randf_range(0.0, TAU)
	var smooth_noise := 0.0
	var slow_jitter := 0.0
	var crackle_env := 0.0

	# Three parallel state-variable bandpass formants (throat F1, vowel F2, rasp F3).
	var lp1 := 0.0; var bp1 := 0.0
	var lp2 := 0.0; var bp2 := 0.0
	var lp3 := 0.0; var bp3 := 0.0

	var f0_start := 98.0
	var f0_end := 66.0
	var f1_a := 420.0; var f1_b := 360.0
	var f2_a := 980.0; var f2_b := 820.0
	var f3_c := 2350.0
	var vocal_mix := 0.72
	var breath_mix := 0.35
	var rattle_hz := 26.0
	var rattle_depth := 0.42
	var attack_s := 0.08
	var release_s := 0.24

	match profile:
		"breath":
			f0_start = 74.0 + float(variant) * 8.0
			f0_end = 56.0
			f1_a = 380.0; f1_b = 470.0
			f2_a = 1080.0; f2_b = 940.0
			f3_c = 2400.0
			vocal_mix = 0.26
			breath_mix = 0.88
			rattle_hz = 22.0 + float(variant) * 5.0
			rattle_depth = 0.48
			attack_s = 0.14
			release_s = 0.30
		"groan":
			var pitch_shifts := [1.0, 0.88, 1.12]
			var ps: float = pitch_shifts[variant % 3]
			f0_start = 108.0 * ps
			f0_end = 64.0 * ps
			if variant == 0:
				f1_a = 340.0; f1_b = 430.0; f2_a = 790.0; f2_b = 940.0
			elif variant == 1:
				f1_a = 610.0; f1_b = 400.0; f2_a = 1140.0; f2_b = 850.0
			else:
				f1_a = 470.0; f1_b = 530.0; f2_a = 1420.0; f2_b = 1010.0
			f3_c = 2280.0
			vocal_mix = 0.78
			breath_mix = 0.34
			rattle_hz = 27.0 + float(variant) * 3.5
			rattle_depth = 0.44
			attack_s = 0.09
			release_s = 0.26
		"snarl":
			f0_start = 132.0 + float(variant) * 14.0
			f0_end = 86.0
			f1_a = 580.0; f1_b = 490.0
			f2_a = 1520.0; f2_b = 1180.0
			f3_c = 2520.0
			vocal_mix = 0.82
			breath_mix = 0.56
			rattle_hz = 33.0
			rattle_depth = 0.52
			attack_s = 0.025
			release_s = 0.18
		"scream":
			f0_start = 215.0
			f0_end = 185.0
			f1_a = 720.0; f1_b = 580.0
			f2_a = 1780.0; f2_b = 1380.0
			f3_c = 2720.0
			vocal_mix = 0.85
			breath_mix = 0.52
			rattle_hz = 36.0
			rattle_depth = 0.40
			attack_s = 0.035
			release_s = 0.22

	var max_peak := 0.001
	var raw_buf := PackedFloat32Array()
	raw_buf.resize(count)

	for i in range(count):
		var t := float(i) / sr
		var u := t / maxf(duration, 0.001)
		var white := rng.randf_range(-1.0, 1.0)
		smooth_noise = lerpf(smooth_noise, white, 0.22)
		slow_jitter = lerpf(slow_jitter, white, 0.015)

		# Wet mucus micro-pops in the throat.
		if rng.randf() < (0.0042 if profile == "breath" else 0.0028):
			crackle_env = maxf(crackle_env, rng.randf_range(0.35, 0.85))
		crackle_env *= 0.965

		var f0 := lerpf(f0_start, f0_end, smoothstep(0.05, 0.92, u))
		if profile == "snarl":
			f0 += sin(PI * clampf(u * 2.2, 0.0, 1.0)) * 38.0
		elif profile == "scream":
			f0 += sin(PI * clampf(u * 1.4, 0.0, 1.0)) * 125.0
		# Creaky vocal-cord jitter & vibrato instability.
		f0 *= (1.0 + slow_jitter * 0.16 + sin(t * 21.0) * 0.035)
		f0 = clampf(f0, 38.0, 460.0)

		phase = fposmod(phase + f0 / sr, 1.0)
		sub_phase = fposmod(sub_phase + (f0 * 0.5) / sr, 1.0)
		rattle_phase += TAU * (rattle_hz + slow_jitter * 9.0) / sr

		# Asymmetric glottal pulse + subharmonic fry.
		var pulse_main := pow(maxf(0.0, sin(TAU * phase)), 3.0) - 0.28 * sin(TAU * phase)
		var pulse_sub := pow(maxf(0.0, sin(TAU * sub_phase)), 4.0) - 0.20 * sin(TAU * sub_phase)
		var glottal := pulse_main * 0.65 + pulse_sub * 0.45

		var rattle_mod := 1.0 - rattle_depth * (0.5 + 0.5 * sin(rattle_phase))
		var wet_pop := crackle_env * (white - smooth_noise) * 0.65
		var aspirated := (smooth_noise * 0.65 + white * 0.35) * (0.72 + 0.28 * sin(rattle_phase * 0.7))
		var excit := glottal * vocal_mix * rattle_mod + aspirated * breath_mix + wet_pop

		var f1 := lerpf(f1_a, f1_b, u)
		var f2 := lerpf(f2_a, f2_b, u)
		var c1 := 2.0 * sin(PI * clampf(f1, 120.0, 3200.0) / svf_sr)
		var c2 := 2.0 * sin(PI * clampf(f2, 300.0, 4200.0) / svf_sr)
		var c3 := 2.0 * sin(PI * clampf(f3_c, 800.0, 5200.0) / svf_sr)

		for _sub in range(2):
			lp1 += c1 * bp1
			bp1 += c1 * (excit - lp1 - 0.19 * bp1)
			lp2 += c2 * bp2
			bp2 += c2 * (excit - lp2 - 0.24 * bp2)
			lp3 += c3 * bp3
			bp3 += c3 * (aspirated - lp3 - 0.32 * bp3)

		var voice := bp1 * 0.62 + bp2 * 0.42 + bp3 * 0.26 + glottal * vocal_mix * 0.14
		var env := minf(1.0, t / maxf(attack_s, 0.005)) * minf(1.0, (duration - t) / maxf(release_s, 0.01))
		if profile == "breath":
			# Two-phase inhale/exhale contour.
			env *= 0.48 + 0.52 * absf(sin(PI * u * 1.65))
		elif profile == "groan":
			env *= 0.82 + 0.18 * sin(PI * u * 2.4)
		var sample := tanh(voice * 1.45) * env
		raw_buf[i] = sample
		max_peak = maxf(max_peak, absf(sample))

	var norm := 0.88 / max_peak
	for i in range(count):
		bytes.encode_s16(i * 2, int(clampf(raw_buf[i] * norm, -1.0, 1.0) * 31000.0))
	sound.data = bytes
	return sound

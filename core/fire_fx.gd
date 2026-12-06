extends RefCounted
## Shared fire particle factory and fire-source proximity checks for burning actors and vehicles.

static var _dot_tex: ImageTexture
static var _flame_mat_cache: StandardMaterial3D
static var _smoke_mat_cache: StandardMaterial3D

static func _soft_dot() -> ImageTexture:
	if _dot_tex != null:
		return _dot_tex
	var img := Image.create_empty(32, 32, false, Image.FORMAT_RGBA8)
	for y in range(32):
		for x in range(32):
			var d := Vector2(x - 15.5, y - 15.5).length() / 15.5
			var a := clampf(1.0 - smoothstep(0.15, 1.0, d), 0.0, 1.0)
			img.set_pixel(x, y, Color(1.0, 1.0, 1.0, a * a))
	_dot_tex = ImageTexture.create_from_image(img)
	return _dot_tex

static func _flame_material() -> StandardMaterial3D:
	if _flame_mat_cache == null:
		_flame_mat_cache = StandardMaterial3D.new()
		_flame_mat_cache.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_flame_mat_cache.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_flame_mat_cache.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		_flame_mat_cache.albedo_texture = _soft_dot()
		_flame_mat_cache.albedo_color = Color(1.0, 0.56, 0.16, 0.92)
		_flame_mat_cache.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	return _flame_mat_cache

static func _smoke_material() -> StandardMaterial3D:
	if _smoke_mat_cache == null:
		_smoke_mat_cache = StandardMaterial3D.new()
		_smoke_mat_cache.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_smoke_mat_cache.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_smoke_mat_cache.albedo_texture = _soft_dot()
		_smoke_mat_cache.albedo_color = Color(0.24, 0.23, 0.22, 0.42)
		_smoke_mat_cache.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	return _smoke_mat_cache

static func make_flame_particles(sphere_radius := 0.35, amount := 18, quad_size := Vector2(0.45, 0.62), vel_y := 1.6) -> GPUParticles3D:
	var proc := ParticleProcessMaterial.new()
	proc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	proc.emission_sphere_radius = sphere_radius
	proc.direction = Vector3(0.0, 1.0, 0.0)
	proc.spread = 22.0
	proc.initial_velocity_min = vel_y * 0.7
	proc.initial_velocity_max = vel_y * 1.4
	proc.gravity = Vector3(0.0, 0.9, 0.0)
	var quad := QuadMesh.new()
	quad.size = quad_size
	quad.material = _flame_material()
	var particles := GPUParticles3D.new()
	particles.amount = amount
	particles.lifetime = 0.75
	particles.local_coords = false
	particles.visibility_aabb = AABB(Vector3(-4, -2, -4), Vector3(8, 8, 8))
	particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	particles.process_material = proc
	particles.draw_pass_1 = quad
	return particles

static func make_smoke_particles(sphere_radius := 0.45, amount := 14, quad_size := Vector2(0.95, 0.95)) -> GPUParticles3D:
	var proc := ParticleProcessMaterial.new()
	proc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	proc.emission_sphere_radius = sphere_radius
	proc.direction = Vector3(0.06, 1.0, 0.04)
	proc.spread = 18.0
	proc.initial_velocity_min = 0.8
	proc.initial_velocity_max = 1.6
	proc.gravity = Vector3(0.05, 0.25, 0.0)
	var quad := QuadMesh.new()
	quad.size = quad_size
	quad.material = _smoke_material()
	var particles := GPUParticles3D.new()
	particles.amount = amount
	particles.lifetime = 2.2
	particles.local_coords = false
	particles.visibility_aabb = AABB(Vector3(-6, -2, -6), Vector3(12, 12, 12))
	particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	particles.process_material = proc
	particles.draw_pass_1 = quad
	return particles

static func in_fire_source(who: Node3D, extra_radius := 0.0, exclude_owner: Node = null) -> bool:
	if not who.is_inside_tree():
		return false
	var p := who.global_position
	for src in who.get_tree().get_nodes_in_group("fire_sources"):
		if not (src is Node3D) or not is_instance_valid(src):
			continue
		if exclude_owner != null and (src == exclude_owner or exclude_owner.is_ancestor_of(src)):
			continue
		var s3 := src as Node3D
		if s3.has_meta("fire_active") and not bool(s3.get_meta("fire_active")):
			continue
		var radius := float(s3.get_meta("fire_radius", 1.5)) + extra_radius
		var sp := s3.global_position
		if absf(p.y - sp.y) > 2.4:
			continue
		if Vector2(p.x - sp.x, p.z - sp.z).length_squared() <= radius * radius:
			return true
	return false

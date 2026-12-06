class_name BlackpineWorld
extends World
## Blackpine Ridge: the bunker, its surface yard, the perimeter fence and the forest.
## Most geometry is generated in build(). Stations, spawn sites and start points are
## nodes in blackpine.tscn, so they can be moved in the editor.

var material := {}
var moon: DirectionalLight3D
var sky: Environment
var sky_shader: ShaderMaterial
var ground_material: ShaderMaterial
var foliage: Array[StandardMaterial3D] = []
var trees := Node3D.new()
var weather_rig: Node3D
var rain_particles: GPUParticles3D
var storm_rain_particles: GPUParticles3D
var snow_particles: GPUParticles3D
var rain_audio: AudioStreamPlayer
var thunder_audio: AudioStreamPlayer
var lightning_timer := 10.0
var lightning_flash := 0.0
var thunder_delay := -1.0
var storm_cooldown := 85.0
var storm_remaining := 0.0
var storm_intensity := 0.0
var distant_fire_light: OmniLight3D
var _weather_clock := 0.0
var _base_moon_energy := 0.46
var _base_moon_color := Color("#a7bded")
var _base_ambient_energy := 0.22
var _base_fog_color := Color("#182530")
var _base_fog_density := 0.0085
var _rain_shader_mat: ShaderMaterial
var _storm_rain_mat: ShaderMaterial
var _bolt_rig: Node3D
var _bolt_mesh: MeshInstance3D
var _bolt_mat: StandardMaterial3D
var _storm_rng := RandomNumberGenerator.new()
var _lightning_pulses := 0
var _lightning_pulse_timer := 0.0
const STORM_INTERVAL_MIN := 65.0
const STORM_INTERVAL_MAX := 125.0
const STORM_DURATION_MIN := 18.0
const STORM_DURATION_MAX := 32.0
const DISTANT_FIRE := Vector2(17.5, -76.0)
const WATCHTOWER := Vector2(13.8, -25.5)
const WATCHTOWER_SIZE := 3.2
const WATCHTOWER_HEIGHT := 3.55
const SOIL_TERRAIN := preload("res://worlds/blackpine/soil_terrain.gd")
const WILD_ANIMAL := preload("res://actors/wildlife/wild_animal.gd")
const RESCUE_ANIMAL := preload("res://actors/wildlife/rescue_animal.gd")
const CROW := preload("res://actors/wildlife/crow.gd")
const TREE_VARIETIES := [
	{"scene": "res://art/forest/trees/BirchTree_1.glb", "base_h": 3.57, "radius": 0.20, "tint": Color(0.50, 0.55, 0.46)},
	{"scene": "res://art/forest/trees/BirchTree_3.glb", "base_h": 3.50, "radius": 0.20, "tint": Color(0.48, 0.54, 0.44)},
	{"scene": "res://art/forest/trees/BirchTree_Dead_1.glb", "base_h": 3.35, "radius": 0.19, "tint": Color(0.44, 0.41, 0.37)},
	{"scene": "res://art/forest/trees/CommonTree_1.glb", "base_h": 2.68, "radius": 0.24, "tint": Color(0.46, 0.56, 0.44)},
	{"scene": "res://art/forest/trees/CommonTree_Autumn_2.glb", "base_h": 2.74, "radius": 0.24, "tint": Color(0.54, 0.42, 0.34)},
	{"scene": "res://art/forest/trees/CommonTree_Dead_1.glb", "base_h": 2.60, "radius": 0.22, "tint": Color(0.44, 0.41, 0.37)},
	{"scene": "res://art/forest/trees/Willow_1.glb", "base_h": 2.95, "radius": 0.24, "tint": Color(0.44, 0.54, 0.43)},
	{"scene": "res://art/forest/trees/Willow_Dead_2.glb", "base_h": 2.95, "radius": 0.22, "tint": Color(0.44, 0.42, 0.38)},
]
const REAL_PINE_GLTF := "res://art/forest/real_trees/pine_sapling_small/pine_sapling_small_1k.gltf"
const REAL_FIR_GLTF := "res://art/forest/real_trees/fir_sapling/fir_sapling_1k.gltf"
const REAL_SHRUB_GLTF := "res://art/forest/real_trees/shrub_02/shrub_02_1k.gltf"
const REAL_FERN_GLTF := "res://art/forest/real_trees/fern_02/fern_02_1k.gltf"
const REAL_BERRY_BUSH_GLB := "res://art/forest/trees/berry-bush.glb"
const REAL_DEAD_TRUNK_A := "res://art/forest/real_trees/dead_tree_trunk/dead_tree_trunk_1k.gltf"
const REAL_DEAD_TRUNK_B := "res://art/forest/real_trees/dead_tree_trunk_02/dead_tree_trunk_02_1k.gltf"
const VINTAGE_LIGHT := preload("res://art/fixtures/vintage-ceiling-light.glb")
const WALL_LANTERN := preload("res://art/fixtures/gold-wall-lantern.glb")
const AMBER_PENDANT := preload("res://art/fixtures/amber-pendant.glb")
const COOP_CHICKEN := preload("res://art/fixtures/coop-chicken.glb")
const OVERGROWN_WRECK := preload("res://art/vehicles/overgrown-wreck.glb")
const RUST_WRECK := preload("res://art/vehicles/rust-garden-wreck.glb")
const DAWN := 360.0
const NIGHTFALL := 1090.0
const FENCE_LINE := -28.1
const FENCE_HALF_WIDTH := 16.65
const GATE_WIDTH := 5.5
const GATE_HEIGHT := 2.34
var gate: AnimatableBody3D
var gate_bars: StaticBody3D
var gate_open := false
var gate_center := Vector3.ZERO
var gate_shape: BoxShape3D

const BUNKER_WALL_H := 4.35
const UTILITY_WALL_H := 4.30
const HATCH_TOP := Vector3(0, 1.1, -5.95)
const HATCH_EXIT := Vector3(0, 3.6, -12.85)
const UPPER_STAIRS := Vector3(0, 1, 5.06)
const LOWER_STAIRS := Vector3(0, -0.59, 8.9)

var locker_ammo_display: Node3D
var ammo_display: Node3D
var ammo_collected := false
var tower_ammo_display: Node3D
var tower_ammo_collected := false
var tower_ammo_north_display: Node3D
var tower_ammo_north_collected := false
var tower_ammo_mid_display: Node3D
var tower_ammo_mid_collected := false
var tower_level1_y := 6.05
var tower_deck_y := 8.45
var _roadblocks: Array[Vector2] = []
var _pole_records: Array[Dictionary] = []
var _spark_lights: Array[Dictionary] = []
var _hazard_lights: Array[OmniLight3D] = []
var _cache_displays: Dictionary = {}
var _cache_collected: Dictionary = {}
var _wildlife: Array[Node3D] = []
var _crows: Array[Node3D] = []
var _rescue_animals: Array[Node3D] = []
var _clue_nodes: Dictionary = {}
var _uv_decals: Array[MeshInstance3D] = []
var _shrub_positions := PackedVector2Array()
var _perch_points: Array[Vector3] = []
var _tree_positions := PackedVector2Array()
var _real_tree_count := 0
const MESH_OPT := preload("res://core/mesh_opt.gd")
var _variety_tree_count := 0
const SMALL_TREE_MAX_HEIGHT := 5.8
const SMALL_TREE_CELL := 8.0
var _small_tree_grid := {}
var _falling_trees: Array[Dictionary] = []
var _box_mesh_cache := {}
var _cylinder_mesh_cache := {}
var _sphere_mesh_shared: SphereMesh
var _grid_mesh_cache := {}

func build() -> void:
	_create_materials()
	_environment()
	_bunker()
	_surface()
	_build_pickups()
	_build_sanctuary_pen()
	_build_rescue_animals()
	_build_clues()
	_vehicle_blockers()
	_build_weather()
	_build_distant_fire()

func make_material(color: Color, texture: Texture2D = null, repeat := 1.0, normal: Texture2D = null) -> StandardMaterial3D:
	var result := StandardMaterial3D.new()
	result.albedo_color = color
	result.roughness = 0.91
	if texture:
		result.albedo_texture = texture
		result.uv1_triplanar = true
		result.uv1_world_triplanar = true
		result.uv1_scale = Vector3.ONE * repeat
	if normal:
		result.normal_enabled = true
		result.normal_texture = normal
		result.normal_scale = 0.43
	return result

func _create_materials() -> void:
	material.concrete = make_material(Color("#958e82"), preload("res://art/realistic/concrete.png"), 0.52, preload("res://art/realistic/concrete-normal.png"))
	material.floor = make_material(Color("#918c7f"), preload("res://art/realistic/concrete.png"), 0.73, preload("res://art/realistic/concrete-normal.png"))
	material.wood = make_material(Color("#aa855f"), preload("res://art/realistic/wood.png"), 0.64, preload("res://art/realistic/wood-normal.png"))
	material.steel = make_material(Color("#8b8880"), preload("res://art/realistic/metal.png"), 0.69, preload("res://art/realistic/metal-normal.png"))
	material.slate = make_material(Color("#343c39"))
	material.sand = make_material(Color("#69594e"), preload("res://art/realistic/soil.png"), 0.52, preload("res://art/realistic/forest-floor-normal.png"))
	material.soil = make_material(Color("#666c5c"), preload("res://art/realistic/forest-floor.png"), 0.49, preload("res://art/realistic/forest-floor-normal.png"))
	material.leaves = make_material(Color("#475c4c"))
	material.needles = make_material(Color("#263f39"))
	material.trunk = make_material(Color("#aa9d83"), preload("res://art/forest/pine-bark.jpg"), 1.04)
	material.rust = make_material(Color("#805443"), preload("res://art/realistic/metal.png"), 0.72, preload("res://art/realistic/metal-normal.png"))
	material.blue = make_material(Color("#36556a"), preload("res://art/realistic/metal.png"), 0.72, preload("res://art/realistic/metal-normal.png"))
	material.green = make_material(Color("#657944"))
	material.bright_leaf = make_material(Color("#89964c"))
	material.blanket = make_material(Color("#67514b"))
	material.tan = make_material(Color("#b09876"))
	material.amber = make_material(Color("#ffcb83"))
	material.amber.emission_enabled = true
	material.amber.emission = Color("#ffb967")
	material.amber.emission_energy_multiplier = 1.65
	material.purple = make_material(Color("#a475c0"))
	material.purple.emission_enabled = true
	material.purple.emission = Color("#ce88ee")
	material.purple.emission_energy_multiplier = 1.25
	material.screen = make_material(Color("#81b19b"))
	material.screen.emission_enabled = true
	material.screen.emission = Color("#618f75")
	material.screen.emission_energy_multiplier = 1.3
	material.panel = make_material(Color("#263f61"))
	material.panel.roughness = 0.27
	material.panel.metallic = 0.38

func _environment() -> void:
	sky = Environment.new()
	sky.background_mode = Environment.BG_SKY
	sky_shader = ShaderMaterial.new()
	sky_shader.shader = preload("res://worlds/blackpine/forest_sky.gdshader")
	sky_shader.set_shader_parameter("night_map", preload("res://art/forest/sky-night.jpg"))
	sky_shader.set_shader_parameter("day_map", preload("res://art/forest/sky-day.jpg"))
	var night := Sky.new()
	night.radiance_size = Sky.RADIANCE_SIZE_64
	night.process_mode = Sky.PROCESS_MODE_INCREMENTAL
	night.sky_material = sky_shader
	sky.sky = night
	sky.background_color = Color("#121c28")
	sky.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	sky.ambient_light_color = Color("#b1b6c2")
	sky.ambient_light_energy = 0.22
	sky.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	sky.fog_enabled = true
	sky.fog_light_color = Color("#182530")
	sky.fog_density = _base_fog_density
	sky.fog_sky_affect = 0.42
	sky.fog_height = 2.8
	sky.fog_height_density = 0.10
	var world := WorldEnvironment.new()
	world.environment = sky
	add_child(world)
	moon = DirectionalLight3D.new()
	moon.name = "Moonlight"
	moon.rotation_degrees = Vector3(-36, -28, 0)
	moon.light_color = Color("#a7bded")
	moon.light_energy = 0.46
	moon.shadow_enabled = true
	moon.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	moon.directional_shadow_max_distance = 40
	add_child(moon)
	set_time_of_day(1300.0)

func set_time_of_day(minutes: float) -> void:
	var dawn_fade := smoothstep(325.0, 432.0, minutes)
	var dusk_fade := 1.0 - smoothstep(1010.0, 1130.0, minutes)
	var day_amount := dawn_fade * dusk_fade
	var night_progress := clampf(fposmod(minutes - NIGHTFALL, 1440.0) / (1440.0 - NIGHTFALL + DAWN), 0, 1)
	var heading := lerpf(-0.78, 1.54, night_progress)
	var altitude := sin(PI * night_progress) * 0.61
	var direction := Vector3(sin(heading) * cos(altitude), sin(altitude), -cos(heading) * cos(altitude))
	var moon_visibility := (1.0 - day_amount) * smoothstep(0.005, 0.19, direction.y)
	sky_shader.set_shader_parameter("daylight", day_amount)
	sky_shader.set_shader_parameter("moon_direction", direction)
	sky_shader.set_shader_parameter("moon_strength", moon_visibility)
	var sun_progress := clampf((minutes - DAWN) / (NIGHTFALL - DAWN), 0, 1)
	var light_from := direction.lerp(Vector3(-0.45 + sun_progress * 0.9, 0.76, -0.48).normalized(), day_amount).normalized()
	moon.look_at(-light_from, Vector3.UP)
	_base_moon_color = Color("#a9bee6").lerp(Color("#dbd4bf"), day_amount)
	_base_moon_energy = lerpf(0.40, 0.91, day_amount) * (1.0 - storm_intensity * 0.25)
	_base_ambient_energy = lerpf(0.22, 0.36, day_amount) * (1.0 - storm_intensity * 0.18)
	_base_fog_color = Color("#182630").lerp(Color("#65736d"), day_amount).lerp(Color("#0f1720"), storm_intensity * 0.45)
	_apply_weather_lighting()

func box(at: Vector3, size: Vector3, surface: Material, parent: Node3D = null, solid := false) -> MeshInstance3D:
	var model := MeshInstance3D.new()
	var key := Vector3i(roundi(size.x * 1000.0), roundi(size.y * 1000.0), roundi(size.z * 1000.0))
	var shape: BoxMesh = _box_mesh_cache.get(key)
	if shape == null:
		shape = BoxMesh.new()
		shape.size = size
		_box_mesh_cache[key] = shape
	model.mesh = shape
	model.material_override = surface
	model.position = at
	(self if parent == null else parent).add_child(model)
	if solid:
		var body := StaticBody3D.new()
		var body_shape := CollisionShape3D.new()
		var bounds := BoxShape3D.new()
		bounds.size = size
		body_shape.shape = bounds
		model.add_child(body)
		body.add_child(body_shape)
	return model

func round_piece(at: Vector3, size: Vector3, surface: Material, parent: Node3D = null) -> MeshInstance3D:
	var orb := MeshInstance3D.new()
	if _sphere_mesh_shared == null:
		_sphere_mesh_shared = SphereMesh.new()
		_sphere_mesh_shared.radius = 0.5
		_sphere_mesh_shared.height = 1
		_sphere_mesh_shared.radial_segments = 10
		_sphere_mesh_shared.rings = 5
	orb.mesh = _sphere_mesh_shared
	orb.scale = size
	orb.material_override = surface
	orb.position = at
	(self if parent == null else parent).add_child(orb)
	return orb

func cylinder(at: Vector3, radius: float, height: float, surface: Material, parent: Node3D = null, top := -1.0) -> MeshInstance3D:
	var model := MeshInstance3D.new()
	var eff_top := radius if top < 0 else top
	var key := Vector3i(roundi(radius * 1000.0), roundi(eff_top * 1000.0), roundi(height * 1000.0))
	var mesh: CylinderMesh = _cylinder_mesh_cache.get(key)
	if mesh == null:
		mesh = CylinderMesh.new()
		mesh.radial_segments = 12
		mesh.bottom_radius = radius
		mesh.top_radius = eff_top
		mesh.height = height
		_cylinder_mesh_cache[key] = mesh
	model.mesh = mesh
	model.material_override = surface
	model.position = at
	(self if parent == null else parent).add_child(model)
	return model

func light(at: Vector3, color: Color, energy: float, radius: float, shadows := false) -> void:
	var lamp := OmniLight3D.new()
	lamp.position = at
	lamp.light_color = color
	lamp.light_energy = energy
	lamp.omni_range = radius
	lamp.omni_attenuation = 1.3
	lamp.shadow_enabled = shadows
	add_child(lamp)

func _sign(_text: String, _at: Vector3, _angle := 0.0, _size := 42, _parent: Node3D = null) -> void:
	pass

func wall_x(a: float, b: float, z: float, floor_y := 0.0, height := BUNKER_WALL_H) -> void:
	box(Vector3((a + b) * 0.5, floor_y + height * 0.5, z), Vector3(b - a, height, 0.21), material.concrete, self, true)
	box(Vector3((a + b) * 0.5, floor_y + 0.15, z), Vector3(b - a, 0.13, 0.25), material.steel)

func wall_z(a: float, b: float, x: float, floor_y := 0.0, height := BUNKER_WALL_H) -> void:
	box(Vector3(x, floor_y + height * 0.5, (a + b) * 0.5), Vector3(0.21, height, b - a), material.concrete, self, true)

func _door(x: float, z: float, title: String) -> void:
	for dx in [-0.84, 0.84]:
		box(Vector3(x + dx, 1.40, z), Vector3(0.14, 2.80, 0.29), material.wood)
	box(Vector3(x, 2.79, z), Vector3(1.82, 0.15, 0.29), material.wood)
	_sign(title, Vector3(x, 3.04, z + 0.17), 0, 34)

func _spawn_lantern_mesh(at: Vector3, angle: float, scale_factor := 0.38, vis_end := 75.0, parent: Node3D = null) -> Node3D:
	var fixture := WALL_LANTERN.instantiate() as Node3D
	fixture.position = at
	fixture.rotation.y = angle
	fixture.scale = Vector3.ONE * scale_factor
	MESH_OPT.simplify_scene_meshes(fixture, 4000)
	for m in fixture.find_children("*", "MeshInstance3D", true, false):
		var mi := m as MeshInstance3D
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visibility_range_end = vis_end
	(self if parent == null else parent).add_child(fixture)
	return fixture

func _lamp(at: Vector3, color: Color, range_m: float, angle := -PI * 0.5, parent: Node3D = null) -> void:
	_spawn_lantern_mesh(at, angle, 0.38, 75.0, parent)
	var lamp := OmniLight3D.new()
	lamp.position = at + Vector3(0, -0.14, 0)
	lamp.light_color = color
	lamp.light_energy = 1.75
	lamp.omni_range = range_m
	lamp.omni_attenuation = 1.3
	(self if parent == null else parent).add_child(lamp)

func _ceiling_light(at: Vector3, color: Color, range_m: float) -> void:
	var fixture := VINTAGE_LIGHT.instantiate() as Node3D
	fixture.position = at - Vector3(0, 0.23, 0)
	fixture.scale = Vector3.ONE * 0.31
	MESH_OPT.simplify_scene_meshes(fixture, 3000)
	for m in fixture.find_children("*", "MeshInstance3D", true, false):
		var mi := m as MeshInstance3D
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visibility_range_end = 38.0
	add_child(fixture)
	light(at - Vector3(0, 0.40, 0), color, 1.75, range_m)

func _wall_lantern(at: Vector3, angle: float) -> void:
	var outward := Vector3.RIGHT.rotated(Vector3.UP, angle)
	_spawn_lantern_mesh(at + outward * 0.22, angle, 0.38, 38.0)
	light(at + outward * 0.42 + Vector3.DOWN * 0.07, Color("#ffb264"), 1.10, 4.8)

func _amber_pendant(at: Vector3) -> void:
	var fixture := AMBER_PENDANT.instantiate() as Node3D
	fixture.position = at - Vector3(0, 0.30, 0)
	fixture.scale = Vector3.ONE * 0.60
	for m in fixture.find_children("*", "MeshInstance3D", true, false):
		var mi := m as MeshInstance3D
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visibility_range_end = 38.0
	add_child(fixture)
	light(at - Vector3(0, 0.62, 0), Color("#ffa95d"), 1.80, 6.0)

func _bunker() -> void:
	box(Vector3(0, -0.16, -0.8), Vector3(28.2, 0.32, 11.8), material.floor, self, true)
	box(Vector3(0, 4.44, -0.92), Vector3(28.2, 0.34, 11.55), material.concrete, self, true)
	wall_z(-6.7, 5.12, -14.1)
	wall_z(-6.7, 5.12, 14.1)
	wall_x(-14.1, -1.30, -6.65)
	wall_x(1.30, 14.1, -6.65)
	wall_x(-14.1, -1.3, 5.02)
	wall_x(1.3, 14.1, 5.02)
	for x in [-8.0, -3.0, 3.0, 8.0]:
		wall_z(-6.65, 0.92, x)
	var doors := [[-11.1, "GROW ROOM"], [-5.55, "CHICKEN COOP"], [0.0, "HATCH"], [5.7, "QUARTERS"], [11.3, "RADIO ROOM"]]
	var left := -14.1
	for entry in doors:
		var x: float = entry[0]
		wall_x(left, x - 0.8, 0.92)
		box(Vector3(x, 3.60, 0.92), Vector3(1.61, 1.50, 0.21), material.concrete, self, true)
		_door(x, 0.92, entry[1])
		left = x + 0.8
	wall_x(left, 14.1, 0.92)
	for x in [-11.6, -7.7, -3.8, 0.0, 3.9, 7.8, 11.7]:
		box(Vector3(x, 4.18, 2.98), Vector3(0.17, 0.16, 4.02), material.wood)
		_ceiling_light(Vector3(x, 4.10, 2.7), Color("#ffbd76"), 7.2)
	_wall_lantern(Vector3(-3.62, 2.28, 1.027), -PI * 0.5)
	_wall_lantern(Vector3(3.84, 2.28, 1.027), -PI * 0.5)
	for z in [1.42, 4.53]:
		for index in range(2):
			var pipe := cylinder(Vector3(0, 4.12 + index * 0.105, z), 0.044, 27.9, material.rust)
			pipe.rotation.z = PI * 0.5
	_sign("UTILITY LEVEL", Vector3(0, 3.92, 4.89), PI, 38)
	_sign("BLACKPINE RIDGE", Vector3(0, 3.92, -6.52), 0, 36)
	_grow_room()
	_coop()
	_quarters()
	_radio()
	_utility()
	_stairs(Vector3(0, 0, -6.68), Vector3(0, 2.50, -12.80), 2.6, 15, 3.72)
	box(Vector3(0, 4.08, -6.65), Vector3(2.81, 0.56, 0.22), material.concrete, self, true)
	_stairs(Vector3(0, 0, 5.02), Vector3(0, -1.65, 8.9), 2.6, 12, 4.16)

func _stairs(from: Vector3, to: Vector3, width: float, steps: int, headroom := 3.95) -> void:
	var delta := to - from
	var low_z := minf(from.z, to.z)
	var high_z := maxf(from.z, to.z)
	var lowest := minf(from.y, to.y)
	for side in [-1, 1]:
		wall_z(low_z, high_z, side * (width * 0.5 + 0.085), lowest - 0.15, absf(delta.y) + headroom + 0.28)
	for index in range(steps):
		var point := from.lerp(to, (index + 0.5) / steps)
		box(point - Vector3(0, 0.12, 0), Vector3(width, 0.22, absf(delta.z) / steps + 0.025), material.wood)
		box(point - Vector3(0, 0.014, signf(delta.z) * absf(delta.z) / steps * 0.38), Vector3(width, 0.028, 0.052), material.steel)
	var middle := (from + to) * 0.5
	var heading := signf(delta.z)
	var landmarks := [
		from - Vector3(0, 0, heading * 0.85),
		from + Vector3(0, 0.16, -heading * 0.18),
		to + Vector3(0, 0.16, heading * 0.18),
		to + Vector3(0, 0, heading * 0.85)
	]
	var faces := PackedVector3Array()
	var half := Vector3(width * 0.5, 0, 0)
	for i in range(landmarks.size() - 1):
		var a: Vector3 = landmarks[i]
		var b: Vector3 = landmarks[i+1]
		faces.append_array(PackedVector3Array([a - half, b - half, b + half, a - half, b + half, a + half]))
	var body := StaticBody3D.new()
	var collider := CollisionShape3D.new()
	var shape := ConcavePolygonShape3D.new()
	shape.backface_collision = true
	shape.set_faces(faces)
	collider.shape = shape
	add_child(body)
	body.add_child(collider)
	var roof := box(middle + Vector3(0, headroom, 0), Vector3(width + 0.34, 0.24, delta.length() + 0.24), material.concrete, self, true)
	roof.rotation.x = atan(-delta.y / delta.z)
	_lamp(from.lerp(to, 0.45) + Vector3(0, headroom - 0.46, 0), Color("#ffb368"), 5.8)

func _table(at: Vector3, width: float, depth: float, height := 0.82) -> void:
	box(at + Vector3(0, height, 0), Vector3(width, 0.11, depth), material.wood, self, true)
	for dx in [-1, 1]:
		for dz in [-1, 1]:
			box(at + Vector3(dx * (width * 0.5 - 0.11), height * 0.49, dz * (depth * 0.5 - 0.1)), Vector3(0.12, height, 0.12), material.wood)

func _shelf(at: Vector3, width: float, height: float) -> void:
	for side in [-1, 1]:
		box(at + Vector3(side * width * 0.49, height * 0.5, 0), Vector3(0.085, height, 0.42), material.wood)
	for row in range(4):
		var y := 0.12 + row * (height - 0.23) / 3
		box(at + Vector3(0, y, 0), Vector3(width, 0.07, 0.42), material.wood)
		if row == 3:
			continue
		for i in range(5):
			var x := -width * 0.39 + i * width * 0.185
			box(at + Vector3(x, y + 0.14, 0), Vector3(width * (0.1 + (i % 2) * 0.035), 0.2 + (i % 3) * 0.045, 0.26), material.tan if (i + row) % 2 == 0 else material.rust)

func _grow_room() -> void:
	_ceiling_light(Vector3(-11.1, 4.24, -1.75), Color("#ffdabb"), 7.2)
	for x in [-13.17, -9.17]:
		box(Vector3(x, 0.37, -3.6), Vector3(1.35, 0.72, 3.75), material.wood, self, true)
		box(Vector3(x, 0.747, -3.6), Vector3(1.24, 0.06, 3.59), material.sand)
		box(Vector3(x, 2.45, -3.6), Vector3(0.23, 0.10, 3.58), material.purple)
		light(Vector3(x, 2.36, -4.0), Color("#e7aaff"), 0.88, 3.6)
		for row in range(2):
			for i in range(8):
				var at := Vector3(x - 0.28 + row * 0.54, 0.82, -5.12 + i * 0.44)
				round_piece(at, Vector3(0.38, 0.21, 0.28), material.green)
				var leaf := round_piece(at + Vector3(0.08, 0.08, 0.04), Vector3(0.25, 0.12, 0.20), material.bright_leaf)
				leaf.rotation.z = (i % 5 - 2) * 0.27
	_shelf(Vector3(-11.2, 0, -6.31), 1.8, 1.7)

func _coop() -> void:
	_ceiling_light(Vector3(-5.7, 4.24, -2.8), Color("#ffbf74"), 7.2)
	box(Vector3(-5.5, 0.045, -4.8), Vector3(4.4, 0.09, 2.65), material.sand)
	for x in [-7.5, -6.1, -4.9, -3.5]:
		box(Vector3(x, 0.71, -4.2), Vector3(0.11, 1.41, 0.11), material.wood)
	for row in range(6):
		box(Vector3(-5.5, 0.19 + row * 0.19, -4.2), Vector3(4.04, 0.023, 0.035), material.steel)
	for col in range(21):
		box(Vector3(-7.48 + col * 0.195, 0.66, -4.2), Vector3(0.02, 1.14, 0.02), material.steel)
	for index in range(3):
		var chicken := COOP_CHICKEN.instantiate() as Node3D
		chicken.position = Vector3(-6.65 + index * 1.15, 0.09, -4.96 - (index % 2) * 0.51)
		chicken.rotation.y = [-0.95, 1.05, 0.55][index]
		chicken.scale = Vector3.ONE * [0.98, 0.88, 1.06][index]
		add_child(chicken)
		var animator := chicken.find_child("AnimationPlayer", true, false) as AnimationPlayer
		var peck := animator.get_animation(&"peck")
		peck.loop_mode = Animation.LOOP_LINEAR
		animator.play(&"peck", -1, 0.89 + index * 0.09)
		animator.seek(1.35 * index, true)
	_shelf(Vector3(-5.4, 0, -6.28), 2.8, 1.45)

func _quarters() -> void:
	_amber_pendant(Vector3(5.85, 4.24, -2.52))
	for x in [6.07, 7.20]:
		box(Vector3(x, 0.24, -4.68), Vector3(0.11, 0.46, 2.5), material.wood)
	box(Vector3(6.63, 0.47, -4.67), Vector3(1.28, 0.20, 2.5), material.wood, self, true)
	box(Vector3(6.63, 0.65, -4.67), Vector3(1.23, 0.18, 2.43), material.tan)
	box(Vector3(6.63, 0.75, -4.34), Vector3(1.25, 0.09, 1.77), material.blanket)
	box(Vector3(6.64, 0.77, -5.57), Vector3(0.84, 0.12, 0.45), material.tan)
	_table(Vector3(4.1, 0, -5.85), 0.88, 0.63, 0.64)
	box(Vector3(4.85, 0.54, -5.34), Vector3(0.88, 0.81, 0.77), material.slate, self, true)
	box(Vector3(4.85, 0.54, -4.945), Vector3(0.54, 0.40, 0.03), material.rust)
	box(Vector3(4.85, 0.57, -4.923), Vector3(0.35, 0.24, 0.018), material.amber)
	cylinder(Vector3(4.88, 2.56, -5.44), 0.12, 3.55, material.rust)
	light(Vector3(4.85, 0.67, -4.65), Color("#ffa048"), 0.95, 3.25)
	box(Vector3(5.57, 0.024, -2.7), Vector3(3.08, 0.04, 1.74), material.blanket)
	for index in range(5):
		box(Vector3(4.24 + index * 0.65, 0.047, -2.7), Vector3(0.035, 0.012, 1.64), material.tan)

func _radio() -> void:
	_amber_pendant(Vector3(10.9, 4.24, -2.47))
	_table(Vector3(10.9, 0, -5.32), 3.83, 1.02)
	for i in range(2):
		var at := Vector3(10.1 + i * 1.4, 1.22, -5.54)
		box(at, Vector3(0.94, 0.57, 0.19), material.slate)
		box(at + Vector3(0, 0, 0.101), Vector3(0.79, 0.42, 0.015), material.screen)
		for row in range(3):
			box(at + Vector3(-0.09 + (row % 2) * 0.1, -0.09 + row * 0.08, 0.115), Vector3(0.34, 0.015, 0.01), material.green)
	box(Vector3(10.75, 0.98, -4.96), Vector3(0.62, 0.23, 0.26), material.steel)
	for dx in [-0.2, -0.04, 0.2]:
		var dial := cylinder(Vector3(10.75 + dx, 0.98, -4.815), 0.036, 0.035, material.slate)
		dial.rotation.x = PI * 0.5
	_shelf(Vector3(13.36, 0, -5.83), 0.83, 1.96)

func _utility() -> void:
	var y := -1.65
	box(Vector3(0, y - 0.17, 12.5), Vector3(28.2, 0.34, 7.2), material.floor, self, true)
	box(Vector3(0, y + UTILITY_WALL_H, 12.5), Vector3(28.2, 0.26, 7.2), material.concrete, self, true)
	wall_x(-14.1, -1.3, 8.94, y, UTILITY_WALL_H)
	wall_x(1.3, 14.1, 8.94, y, UTILITY_WALL_H)
	wall_x(-14.1, 14.1, 16.07, y, UTILITY_WALL_H)
	wall_z(8.94, 16.07, -14.1, y, UTILITY_WALL_H)
	wall_z(8.94, 16.07, 14.1, y, UTILITY_WALL_H)
	light(Vector3(4.2, y + 3.45, 12.7), Color("#ffcf9f"), 0.95, 6.4, false)
	for x in [-11.7, -7.5, -3.4, 1.0, 5.3, 9.4, 12.6]:
		_ceiling_light(Vector3(x, y + 4.12, 11.5), Color("#ffc279"), 7.4)
	_wall_lantern(Vector3(4.4, y + 2.50, 15.963), PI * 0.5)
	_sign("WATER CISTERN", Vector3(-8.7, y + 3.45, 15.90), PI, 40)
	_sign("WORKSHOP  /  BATTERY BANK", Vector3(6.3, y + 3.45, 15.90), PI, 40)
	for x in [-11.3, -8.7]:
		cylinder(Vector3(x, y + 1.18, 14.30), 0.98, 2.30, material.blue)
		round_piece(Vector3(x, y + 2.28, 14.3), Vector3(1.93, 0.34, 1.93), material.blue)
		for lift in [0.32, 0.95, 1.62]:
			cylinder(Vector3(x, y + lift, 14.3), 1.003, 0.066, material.steel)
		cylinder(Vector3(x + 0.39, y + 1.45, 13.25), 0.075, 1.73, material.rust)
		box(Vector3(x, y + 1.15, 14.3), Vector3(1.8, 2.3, 1.62), material.blue, self, true).hide()
	var main_pipe := cylinder(Vector3(-7.3, y + 3.72, 15.64), 0.084, 12.7, material.steel)
	main_pipe.rotation.z = PI * 0.5
	_table(Vector3(-8.6, y, 11.0), 1.15, 0.52, 0.72)
	_table(Vector3(-3.25, y, 12.96), 1.12, 0.72, 0.76)
	box(Vector3(-3.25, y + 0.86, 12.96), Vector3(0.81, 0.14, 0.51), material.blue)
	_table(Vector3(4.8, y, 14.42), 3.72, 0.99)
	box(Vector3(4.8, y + 1.58, 14.9), Vector3(3.72, 1.24, 0.15), material.wood)
	for index in range(13):
		var object := box(Vector3(3.19 + index * 0.27, y + 1.5 + (index % 3) * 0.12, 14.79), Vector3(0.062, 0.23 + (index % 4) * 0.07, 0.11), material.steel)
		object.rotation.z = (index % 4 - 2) * 0.13
	box(Vector3(4.5, y + 0.51, 11.50), Vector3(1.26, 1.02, 0.57), material.rust, self, true)
	for offset in [-0.27, 0.02, 0.30]:
		box(Vector3(4.5, y + 0.53 + offset, 11.204), Vector3(0.78, 0.045, 0.04), material.steel)
	_table(Vector3(8.85, y, 12.40), 1.36, 0.63, 0.76)
	box(Vector3(8.85, y + 0.90, 12.4), Vector3(0.45, 0.22, 0.45), material.steel)
	box(Vector3(8.85, y + 1.02, 12.4), Vector3(0.13, 0.02, 0.18), material.screen)
	for i in range(6):
		var at := Vector3(7.72 + (i % 3) * 0.63, y + 0.42 + (i / 3) * 0.55, 15.15)
		box(at, Vector3(0.51, 0.43, 0.59), material.slate)
		for dx in [-0.16, 0.16]:
			cylinder(at + Vector3(dx, 0.24, 0.11), 0.061, 0.047, material.rust)
	for i in range(5):
		var at := Vector3(3.34 + i * 0.63, y + 0.91, 14.44 + (i % 2) * 0.19)
		box(at, Vector3(0.39, 0.18, 0.23), material.rust if i % 2 == 0 else material.tan)
		box(at + Vector3(0, 0.10, 0), Vector3(0.42, 0.027, 0.25), material.steel)
	for x in [2.94, 6.66, 9.64]:
		var duct := cylinder(Vector3(x, y + 3.80, 14.71), 0.048, 2.5, material.rust)
		duct.rotation.x = PI * 0.5
	box(Vector3(4.50, y + 1.035, 11.49), Vector3(1.09, 0.045, 0.47), material.wood)
	_sign("SUPPLIES", Vector3(4.5, y + 0.80, 11.194), PI, 26)
	_shelf(Vector3(12.43, y, 15.63), 2.14, 1.91)
	for x in [12.25, 12.80]:
		var weight := cylinder(Vector3(x, y + 0.16, 12.10), 0.14, 0.43, material.steel)
		weight.rotation.z = PI * 0.5
	_practice_target(y)

func _practice_target(floor_y: float) -> void:
	var at := Vector3(5.35, floor_y + 1.30, 13.56)
	box(at + Vector3(0, -0.72, 0.045), Vector3(0.13, 1.12, 0.13), material.wood)
	box(at + Vector3(0, -1.23, 0.06), Vector3(0.73, 0.10, 0.48), material.wood)
	var plate := box(at, Vector3(0.59, 0.65, 0.08), material.steel, self, true)
	plate.get_child(0).add_to_group("practice_target")
	var panel_y := at.y + 0.03
	for ring in [[0.405, material.tan], [0.30, material.slate], [0.185, material.tan], [0.082, material.rust]]:
		var disk := cylinder(Vector3(at.x, panel_y, at.z - 0.048 - ring[0] * -0.022), ring[0] * 0.5, 0.007, ring[1])
		disk.rotation.x = PI * 0.5
	_sign("PRACTICE TARGET", at + Vector3(0, 0.50, -0.06), PI, 26)

func _surface() -> void:
	ground_material = ShaderMaterial.new()
	ground_material.shader = preload("res://worlds/blackpine/forest_soil.gdshader")
	ground_material.set_shader_parameter("needles_map", preload("res://art/realistic/forest-floor.png"))
	ground_material.set_shader_parameter("earth_map", preload("res://art/realistic/soil.png"))
	ground_material.set_shader_parameter("ground_normal", preload("res://art/realistic/forest-floor-normal.png"))
	ground_material.set_shader_parameter("road_map", preload("res://art/realistic/concrete.png"))
	ground_material.set_shader_parameter("road_normal", preload("res://art/realistic/concrete-normal.png"))
	ground_material.set_shader_parameter("edge_fog_color", _base_fog_color)
	for zone in [
		Rect2(-59.5, -83.3, 119.0, 70.7),
		Rect2(-59.5, -12.6, 45.5, 22.4), Rect2(14.0, -12.6, 45.5, 22.4),
		Rect2(-14.0, -12.6, 12.6, 6.3), Rect2(1.4, -12.6, 12.6, 6.3)
	]:
		var ground := SOIL_TERRAIN.new()
		ground.name = "ForestSoil"
		add_child(ground)
		ground.generate(zone, ground_material)
	for mid_zone in [
		Rect2(-180.0, -240.0, 360.0, 156.7),
		Rect2(-180.0, -83.3, 120.5, 93.1),
		Rect2(59.5, -83.3, 120.5, 93.1),
		Rect2(-180.0, 9.8, 166.0, 6.3),
		Rect2(14.0, 9.8, 166.0, 6.3),
		Rect2(-180.0, 16.1, 360.0, 23.9),
	]:
		var mid_ground := SOIL_TERRAIN.new()
		mid_ground.name = "ForestSoil"
		add_child(mid_ground)
		mid_ground.generate(mid_zone, ground_material, true, 1.6)
	for wide_zone in [
		Rect2(-400.0, -580.0, 800.0, 340.0),
		Rect2(-400.0, -240.0, 220.0, 280.0),
		Rect2(180.0, -240.0, 220.0, 280.0),
		Rect2(-400.0, 40.0, 800.0, 50.0),
	]:
		var wide_ground := SOIL_TERRAIN.new()
		wide_ground.name = "ForestSoil"
		add_child(wide_ground)
		wide_ground.generate(wide_zone, ground_material, true, 4.0)
	# Non-colliding outer terrain skirt blends the 10x expanded map into distant forest and fog.
	for skirt in [
		Rect2(-520.0, -700.0, 1040.0, 120.0),
		Rect2(-520.0, 90.0, 1040.0, 120.0),
		Rect2(-520.0, -580.0, 120.0, 670.0),
		Rect2(400.0, -580.0, 120.0, 670.0),
	]:
		var outer := SOIL_TERRAIN.new()
		outer.name = "OuterForestSoil"
		add_child(outer)
		outer.generate(skirt, ground_material, false, 8.0)
	box(Vector3(0, 4.62, 0.22), Vector3(27.7, 0.24, 10.2), material.sand, self, true)
	box(Vector3(0, 2.86, 12.55), Vector3(27.7, 0.22, 6.9), material.sand, self, true)
	box(Vector3(0, 6.08, -12.47), Vector3(2.84, 0.22, 0.67), material.wood, self, true)
	_lamp(Vector3(0, 5.74, -12.86), Color("#ffac67"), 6.2, PI * 0.5)
	_sign("SHELTER 07", Vector3(0, 6.07, -12.84), PI, 37)
	_build_forest()
	_place_wreck(OVERGROWN_WRECK, Vector2(-11.9, -16.6), -0.68, Vector3(2.35, 1.40, 4.43))
	_place_wreck(RUST_WRECK, Vector2(14.1, -14.75), 1.05, Vector3(1.62, 1.29, 4.24))
	for x in [-13.25, -7.95]:
		box(Vector3(x, 4.40, -23.0), Vector3(0.18, 3.90, 4.4), material.wood, self, true)
	box(Vector3(-10.6, 4.40, -25.20), Vector3(5.4, 3.90, 0.2), material.wood, self, true)
	for x in [-12.37, -8.83]:
		box(Vector3(x, 4.40, -20.87), Vector3(1.86, 3.90, 0.22), material.wood, self, true)
	box(Vector3(-10.6, 5.90, -20.87), Vector3(1.70, 0.90, 0.22), material.wood, self, true)
	for side in [-1, 1]:
		var roof := box(Vector3(-10.6 + side * 1.47, 6.88, -22.98), Vector3(3.29, 0.16, 4.94), material.rust, self, true)
		roof.rotation.z = -side * 0.36
	for gz in [-25.20, -20.87]:
		var gable := MeshInstance3D.new()
		var gable_prism := PrismMesh.new()
		gable_prism.size = Vector3(5.30, 1.05, 0.20)
		gable.mesh = gable_prism
		gable.material_override = material.wood
		gable.position = Vector3(-10.6, 6.875, gz)
		add_child(gable)
	_lamp(Vector3(-10.6, 5.65, -20.66), Color("#ffc383"), 6.2, -PI * 0.5)
	_sign("PUMP SHED", Vector3(-10.60, 5.82, -20.59), 0, 30)
	for x in [6.35, 9.75, 13.15]:
		_solar_panel(Vector3(x, 3.15, -22.0))
	light(Vector3(10.2, 3.8, -21.3), Color("#9bbcff"), 0.68, 5)
	_sign("SOLAR ARRAY", Vector3(9.72, 4.20, -21.22), 0, 32)
	_build_watchtower()
	_build_perimeter()
	_build_roadblocks()
	_build_electric_network()
	_build_random_objects()
	_build_wildlife()

func beyond_perimeter(at: Vector3) -> bool:
	return at.z < FENCE_LINE - 0.32 or absf(at.x) > FENCE_HALF_WIDTH + 0.36

func near_gate(at: Vector3) -> bool:
	var seg_x := clampf(at.x, -GATE_WIDTH * 0.55, GATE_WIDTH * 1.45 if gate_open else GATE_WIDTH * 0.55)
	return Vector2(at.x - seg_x, at.z - gate_center.z).length() < 8.8

func toggle_gate() -> bool:
	if gate_open and _gate_obstructed():
		return false
	gate_open = not gate_open
	return true

func step_gate(delta: float) -> void:
	var goal := gate_center.x + (GATE_WIDTH + 0.22 if gate_open else 0.0)
	if is_equal_approx(gate.position.x, goal):
		return
	if not gate_open and _gate_obstructed():
		gate_open = true
		return
	gate.position.x = move_toward(gate.position.x, goal, delta * 5.3)
	if is_instance_valid(gate_bars):
		gate_bars.position = gate.position

func _gate_obstructed() -> bool:
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = gate_shape
	query.transform = Transform3D(Basis.IDENTITY, gate_center)
	query.collision_mask = Layers.PLAYER | Layers.ENEMY | Layers.VEHICLE
	return not get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty()

func _build_perimeter() -> void:
	var half := GATE_WIDTH * 0.5
	for side in [-1, 1]:
		var corner := Vector2(FENCE_HALF_WIDTH * side, FENCE_LINE)
		var flank := Vector2(corner.x, -7.84)
		_fence_run(Vector2(half * side, FENCE_LINE), corner)
		_fence_run(corner, flank)
		_fence_run(flank, Vector2(14.03 * side, -6.67))
	var base := minf(surface_height(-half, FENCE_LINE), surface_height(half, FENCE_LINE))
	# The track keeps the open gate just in front of the adjacent fence.
	gate_center = Vector3(0, base + GATE_HEIGHT * 0.5 - 0.12, FENCE_LINE - 0.23)
	gate = AnimatableBody3D.new()
	gate.name = "PerimeterGate"
	gate.sync_to_physics = false
	gate.collision_layer = Layers.GATE
	gate.position = gate_center
	add_child(gate)
	gate_shape = BoxShape3D.new()
	gate_shape.size = Vector3(GATE_WIDTH + 0.08, GATE_HEIGHT, 0.25)
	var collider := CollisionShape3D.new()
	collider.shape = gate_shape
	gate.add_child(collider)
	# Open steel grid gate so the player can see and shoot through hollow gaps while bars stop shots.
	gate_bars = StaticBody3D.new()
	gate_bars.name = "GateBarsBulletCollider"
	gate_bars.position = gate.position
	gate_bars.collision_layer = Layers.BARS
	gate_bars.collision_mask = 0
	gate_bars.add_to_group("steel_surface")
	add_child(gate_bars)
	for y in [-GATE_HEIGHT * 0.5 + 0.06, GATE_HEIGHT * 0.5 - 0.06]:
		box(Vector3(0, y, 0), Vector3(GATE_WIDTH + 0.08, 0.11, 0.12), material.rust, gate)
		_add_bar_box(gate_bars, Vector3(0, y, 0), Vector3(GATE_WIDTH + 0.08, 0.11, 0.12))
	for x in [-half - 0.02, half + 0.02]:
		box(Vector3(x, 0, 0), Vector3(0.11, GATE_HEIGHT, 0.12), material.rust, gate)
		_add_bar_box(gate_bars, Vector3(x, 0, 0), Vector3(0.11, GATE_HEIGHT, 0.12))
	var gate_grid := MeshInstance3D.new()
	gate_grid.mesh = _grid_mesh(GATE_WIDTH - 0.10, GATE_HEIGHT - 0.14, 0.24, 0.022)
	gate_grid.material_override = material.steel
	gate_grid.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	gate.add_child(gate_grid)
	var gate_trimesh := gate_grid.mesh.create_trimesh_shape()
	gate_trimesh.backface_collision = true
	var gate_grid_col := CollisionShape3D.new()
	gate_grid_col.shape = gate_trimesh
	gate_bars.add_child(gate_grid_col)
	for x in [-half - 0.12, half + 0.12]:
		var y := surface_height(x, FENCE_LINE)
		light(Vector3(x, y + 2.02, FENCE_LINE + 0.35), Color("#ffb860"), 1.15, 5.1)
		_spawn_lantern_mesh(Vector3(x, y + 2.16, FENCE_LINE + 0.12), -PI * 0.5, 0.38, 75.0)

func _fence_run(start: Vector2, finish: Vector2) -> void:
	var count := int(ceil(start.distance_to(finish) / 2.65))
	for index in range(count):
		var a := start.lerp(finish, float(index) / count)
		var b := start.lerp(finish, float(index + 1) / count)
		var from := Vector3(a.x, surface_height(a.x, a.y), a.y)
		var to := Vector3(b.x, surface_height(b.x, b.y), b.y)
		var mid := (from + to) * 0.5
		var direction := to - from
		var length := direction.length()
		var frame_x := direction.normalized()
		var frame_z := frame_x.cross(Vector3.UP).normalized()
		var frame := Basis(frame_x, frame_z.cross(frame_x), frame_z)
		# Invisible Fence-layer blocker keeps actors/cars out while letting bullets and sight pass through.
		var blocker := StaticBody3D.new()
		blocker.collision_layer = Layers.FENCE
		blocker.collision_mask = 0
		blocker.position = mid + Vector3.UP * 1.12
		blocker.basis = frame
		var blocker_shape := CollisionShape3D.new()
		var bounds := BoxShape3D.new()
		bounds.size = Vector3(length + 0.04, 2.26, 0.14)
		blocker_shape.shape = bounds
		blocker.add_child(blocker_shape)
		add_child(blocker)
		# Open steel-grid mesh panel with top, mid, and bottom rails.
		var grid := MeshInstance3D.new()
		grid.mesh = _grid_mesh(length - 0.08, 2.12, 0.24, 0.020)
		grid.material_override = material.steel
		grid.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		grid.position = mid + Vector3.UP * 1.12
		grid.basis = frame
		add_child(grid)
		var fence_bars := StaticBody3D.new()
		fence_bars.collision_layer = Layers.BARS
		fence_bars.collision_mask = 0
		fence_bars.position = grid.position
		fence_bars.basis = frame
		fence_bars.add_to_group("steel_surface")
		add_child(fence_bars)
		var fence_trimesh := grid.mesh.create_trimesh_shape()
		fence_trimesh.backface_collision = true
		var fence_grid_col := CollisionShape3D.new()
		fence_grid_col.shape = fence_trimesh
		fence_bars.add_child(fence_grid_col)
		for y in [0.10, 1.12, 2.16]:
			var rail := box(mid + frame.y * y, Vector3(length + 0.02, 0.075, 0.08), material.rust)
			rail.basis = frame
			_add_bar_box(fence_bars, Vector3(0.0, y - 1.12, 0.0), Vector3(length + 0.02, 0.075, 0.08))
		box(from + Vector3.UP * 1.14, Vector3(0.16, 2.38, 0.16), material.rust)
		_add_bar_box(fence_bars, Vector3(-length * 0.5, 0.02, 0.0), Vector3(0.16, 2.38, 0.16))
		if index + 1 == count:
			box(to + Vector3.UP * 1.14, Vector3(0.16, 2.38, 0.16), material.rust)
			_add_bar_box(fence_bars, Vector3(length * 0.5, 0.02, 0.0), Vector3(0.16, 2.38, 0.16))

func _add_bar_box(parent_body: CollisionObject3D, at: Vector3, sz: Vector3) -> void:
	var col := CollisionShape3D.new()
	var b := BoxShape3D.new()
	b.size = sz
	col.shape = b
	col.position = at
	parent_body.add_child(col)

func _grid_mesh(width: float, height: float, cell := 0.24, bar := 0.020) -> ArrayMesh:
	var key := "%d_%d_%d_%d" % [roundi(width * 10.0), roundi(height * 100.0), roundi(cell * 100.0), roundi(bar * 1000.0)]
	if _grid_mesh_cache.has(key):
		return _grid_mesh_cache[key]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cols := maxi(2, int(round(width / cell)))
	var rows := maxi(2, int(round(height / cell)))
	for c in range(cols + 1):
		var x := -width * 0.5 + width * float(c) / float(cols)
		_add_grid_bar(st, Vector3(x, 0.0, 0.0), Vector3(bar, height, bar))
	for r in range(rows + 1):
		var y := -height * 0.5 + height * float(r) / float(rows)
		_add_grid_bar(st, Vector3(0.0, y, 0.0), Vector3(width, bar, bar))
	st.generate_normals()
	var m := st.commit()
	_grid_mesh_cache[key] = m
	return m

func _add_grid_bar(st: SurfaceTool, center: Vector3, size: Vector3) -> void:
	var h := size * 0.5
	var p := [
		center + Vector3(-h.x, -h.y, h.z),
		center + Vector3(h.x, -h.y, h.z),
		center + Vector3(h.x, h.y, h.z),
		center + Vector3(-h.x, h.y, h.z),
		center + Vector3(-h.x, -h.y, -h.z),
		center + Vector3(h.x, -h.y, -h.z),
		center + Vector3(h.x, h.y, -h.z),
		center + Vector3(-h.x, h.y, -h.z),
	]
	for quad in [
		[p[0], p[1], p[2], p[3]],
		[p[5], p[4], p[7], p[6]],
		[p[4], p[0], p[3], p[7]],
		[p[1], p[5], p[6], p[2]],
		[p[3], p[2], p[6], p[7]],
		[p[4], p[5], p[1], p[0]],
	]:
		st.add_vertex(quad[0])
		st.add_vertex(quad[1])
		st.add_vertex(quad[2])
		st.add_vertex(quad[0])
		st.add_vertex(quad[2])
		st.add_vertex(quad[3])

func _place_wreck(asset: PackedScene, at: Vector2, angle: float, bounds: Vector3) -> void:
	var wreck := StaticBody3D.new()
	wreck.position = Vector3(at.x, surface_height(at.x, at.y) - 0.035, at.y)
	wreck.rotation.y = angle
	var wreck_vis := asset.instantiate() as Node3D
	MESH_OPT.simplify_scene_meshes(wreck_vis, 14000)
	for m in wreck_vis.find_children("*", "MeshInstance3D", true, false):
		(m as MeshInstance3D).visibility_range_end = 135.0
	wreck.add_child(wreck_vis)
	var collider := CollisionShape3D.new()
	var hull := BoxShape3D.new()
	hull.size = bounds
	collider.shape = hull
	collider.position.y = bounds.y * 0.5
	wreck.add_child(collider)
	add_child(wreck)

func _build_forest() -> void:
	trees.name = "BlackpineForest"
	add_child(trees)
	var random := RandomNumberGenerator.new()
	random.randomize()
	var spacing := FastNoiseLite.new()
	spacing.seed = random.randi()
	spacing.frequency = 0.042

	# Spatial hash O(1) spacing across the 10x expanded forest (-480..480 x -660..170).
	const GRID_CELL := 8.5
	var grid := {}
	var accepted := PackedVector3Array()
	var yard_trees := [
		Vector2(-4.5, -22.0), Vector2(14.2, -13.4), Vector2(-15.5, -15.2),
		Vector2(15.5, -20.1), Vector2(-7.6, -26.5), Vector2(5.2, -26.2)
	]
	for at: Vector2 in yard_trees:
		var ck := Vector2i(floori(at.x / GRID_CELL), floori(at.y / GRID_CELL))
		if not grid.has(ck):
			grid[ck] = []
		grid[ck].append(Vector3(at.x, at.y, 4.4))
		accepted.append(Vector3(at.x, at.y, 4.4))

	for sample in range(16000):
		var at := Vector2(random.randf_range(-475.0, 475.0), random.randf_range(-655.0, 165.0))
		if absf(at.x) < 16.5 and at.y > -8.0 and at.y < 14.0:
			continue
		if absf(at.x) < 3.8 and at.y < -26.0 and at.y > -40.5:
			continue
		if absf(at.x) < FENCE_HALF_WIDTH + 1.1 and at.y > FENCE_LINE - 1.2 and at.y < 10.0:
			continue
		if SOIL_TERRAIN.road_distance(at) < 6.1:
			continue
		if at.distance_to(DISTANT_FIRE) < 5.2:
			continue
		if at.distance_to(DISTANT_FIRE + Vector2(-2.5, 6.5)) < 4.2:
			continue
		var in_core := absf(at.x) < 135.0 and at.y > -200.0 and at.y < 30.0
		var gap := lerpf(4.8 if in_core else 7.2, 7.2 if in_core else 11.2, smoothstep(-0.55, 0.55, spacing.get_noise_2dv(at)))
		var ck := Vector2i(floori(at.x / GRID_CELL), floori(at.y / GRID_CELL))
		var fits := true
		for dx in [-2, -1, 0, 1, 2]:
			if not fits:
				break
			for dz in [-2, -1, 0, 1, 2]:
				var list = grid.get(ck + Vector2i(dx, dz))
				if list == null:
					continue
				for tree: Vector3 in list:
					var clearance := (gap + tree.z) * 0.5
					if at.distance_squared_to(Vector2(tree.x, tree.y)) < clearance * clearance:
						fits = false
						break
				if not fits:
					break
		if fits:
			var entry := Vector3(at.x, at.y, gap)
			if not grid.has(ck):
				grid[ck] = []
			grid[ck].append(entry)
			accepted.append(entry)

	# Build real 3D mesh prototypes (Poly Haven conifers + broadleaf accents + distant 3D conifer LOD).
	var conifer_protos := _collect_real_tree_protos([REAL_PINE_GLTF, REAL_FIR_GLTF], 0)
	var variety_protos := _collect_variety_tree_protos()
	var distant_pine := _make_distant_3d_conifer_proto()
	var trunk_body := StaticBody3D.new()
	trunk_body.name = "ForestTrunks"
	trunk_body.add_to_group("forest_trunk")
	trees.add_child(trunk_body)
	var small_trunk_body := StaticBody3D.new()
	small_trunk_body.name = "SmallForestTrunks"
	small_trunk_body.collision_layer = Layers.SMALL_TREE
	small_trunk_body.collision_mask = 0
	small_trunk_body.add_to_group("forest_trunk")
	trees.add_child(small_trunk_body)

	const CHUNK_SIZE := 56.0
	const FAR_CHUNK_SIZE := 128.0
	var conifer_batches := {}
	var conifer_records := {}
	var proxy_batches := {}
	var proxy_records := {}
	var variety_batches := {}
	var variety_records := {}

	for point in accepted:
		var solid := absf(point.x) <= 398.0 and point.y >= -578.0 and point.y <= 88.0
		var outside_yard := point.y < FENCE_LINE - 1.5 or absf(point.x) > FENCE_HALF_WIDTH + 1.5
		var yaw := random.randf() * TAU
		var lean := Basis(Vector3.RIGHT, random.randf_range(-0.055, 0.055)) * Basis(Vector3.FORWARD, random.randf_range(-0.055, 0.055))
		var gy := surface_height(point.x, point.y) - 0.02
		var ckey := Vector2i(floori(point.x / CHUNK_SIZE), floori(point.y / CHUNK_SIZE))
		var fkey := Vector2i(floori(point.x / FAR_CHUNK_SIZE), floori(point.y / FAR_CHUNK_SIZE))
		var use_variety := outside_yard and not variety_protos.is_empty() and random.randf() < 0.26
		if use_variety:
			var vi := random.randi_range(0, variety_protos.size() - 1)
			var proto: Dictionary = variety_protos[vi]
			var h := random.randf_range(4.2, 8.2)
			var sf := h / maxf(float(proto.height), 1.0)
			var s_xz := sf * random.randf_range(0.82, 1.22)
			var s_y := sf * random.randf_range(0.88, 1.15)
			var xform := Transform3D((Basis(Vector3.UP, yaw) * lean).scaled(Vector3(s_xz, s_y, s_xz)), Vector3(point.x, gy, point.y)) * (proto.offset as Transform3D)
			if not variety_batches.has(fkey):
				variety_batches[fkey] = []
				variety_records[fkey] = []
			while variety_batches[fkey].size() < variety_protos.size():
				variety_batches[fkey].append([])
				variety_records[fkey].append([])
			variety_batches[fkey][vi].append(xform)
			var small_rec = null
			_variety_tree_count += 1
			if solid:
				var tr := float(proto.radius)
				if h <= SMALL_TREE_MAX_HEIGHT:
					var col := _add_trunk_collider(small_trunk_body, Vector3(point.x, gy, point.y), tr, h * 0.72)
					small_rec = _register_small_tree(Vector3(point.x, gy, point.y), tr, col, xform, proto.mesh, proto.mat)
				else:
					_add_trunk_collider(trunk_body, Vector3(point.x, gy, point.y), tr, h * 0.72)
				_tree_positions.append(Vector2(point.x, point.y))
			variety_records[fkey][vi].append(small_rec)
		elif not conifer_protos.is_empty():
			var pi := random.randi_range(0, conifer_protos.size() - 1)
			var proto: Dictionary = conifer_protos[pi]
			var h := random.randf_range(3.6, 9.6)
			var sf := h / maxf(float(proto.height), 0.5)
			var s_xz := sf * random.randf_range(0.80, 1.24)
			var s_y := sf * random.randf_range(0.88, 1.16)
			var xform := Transform3D((Basis(Vector3.UP, yaw) * lean).scaled(Vector3(s_xz, s_y, s_xz)), Vector3(point.x, gy, point.y)) * (proto.offset as Transform3D)
			if not conifer_batches.has(ckey):
				conifer_batches[ckey] = []
				conifer_records[ckey] = []
			while conifer_batches[ckey].size() < conifer_protos.size():
				conifer_batches[ckey].append([])
				conifer_records[ckey].append([])
			conifer_batches[ckey][pi].append(xform)
			# Distant 3D conifer silhouette beyond 115m keeps horizon ridges forested with exact chunk match.
			if not proxy_batches.has(ckey):
				proxy_batches[ckey] = []
				proxy_records[ckey] = []
			while proxy_batches[ckey].size() < conifer_protos.size():
				proxy_batches[ckey].append([])
				proxy_records[ckey].append([])
			var proxy_sf := h / 7.5
			var proxy_xf := Transform3D((Basis(Vector3.UP, yaw) * lean).scaled(Vector3(proxy_sf, proxy_sf, proxy_sf)), Vector3(point.x, gy, point.y))
			proxy_batches[ckey][pi].append(proxy_xf)
			var small_rec = null
			_real_tree_count += 1
			if solid:
				var tr := clampf(h * 0.036, 0.14, 0.34)
				if h <= SMALL_TREE_MAX_HEIGHT:
					var col := _add_trunk_collider(small_trunk_body, Vector3(point.x, gy, point.y), tr, h * 0.78)
					small_rec = _register_small_tree(Vector3(point.x, gy, point.y), tr, col, xform, proto.mesh, null)
				else:
					_add_trunk_collider(trunk_body, Vector3(point.x, gy, point.y), tr, h * 0.78)
				_tree_positions.append(Vector2(point.x, point.y))
			conifer_records[ckey][pi].append(small_rec)
			proxy_records[ckey][pi].append(small_rec)

	for ckey: Vector2i in conifer_batches:
		var lists: Array = conifer_batches[ckey]
		var rlists: Array = conifer_records[ckey]
		for pi in range(lists.size()):
			var xfs: Array = lists[pi]
			if xfs.is_empty():
				continue
			_emit_multimesh_chunk(trees, "RealConifer_%d_%d_%d" % [ckey.x, ckey.y, pi], conifer_protos[pi].mesh, xfs, 0.0, 115.0, true, null, rlists[pi], false)
	for ckey: Vector2i in proxy_batches:
		var lists: Array = proxy_batches[ckey]
		var rlists: Array = proxy_records[ckey]
		for pi in range(lists.size()):
			var xfs: Array = lists[pi]
			if xfs.is_empty():
				continue
			_emit_multimesh_chunk(trees, "DistantConifer3D_%d_%d_%d" % [ckey.x, ckey.y, pi], distant_pine, xfs, 115.0, 460.0, false, null, rlists[pi], true)
	for ckey: Vector2i in variety_batches:
		var lists: Array = variety_batches[ckey]
		var rlists: Array = variety_records[ckey]
		for vi in range(lists.size()):
			var xfs: Array = lists[vi]
			if xfs.is_empty():
				continue
			_emit_multimesh_chunk(trees, "VarietyTree3D_%d_%d_%d" % [ckey.x, ckey.y, vi], variety_protos[vi].mesh, xfs, 0.0, 190.0, false, variety_protos[vi].mat, rlists[vi], false)

	# Ground boulders & real 3D shrubs / ferns scattered across the 10x territory.
	for index in range(420):
		var at := Vector3(random.randf_range(-380, 380), 2.51, random.randf_range(-560, 75))
		if absf(at.x) < 15.5 and at.z > -13.0 and at.z < 11.0:
			continue
		if at.z > -24 and absf(at.x) < 3.2:
			continue
		if at.x > 6.5 and at.x < 16.2 and at.z > -27.8 and at.z < -22.5:
			continue
		if SOIL_TERRAIN.road_distance(Vector2(at.x, at.z)) < 4.5:
			continue
		at.y = surface_height(at.x, at.z) + 0.018
		var rock := round_piece(at, Vector3(random.randf_range(0.18, 0.95), random.randf_range(0.12, 0.42), random.randf_range(0.24, 1.05)), material.slate)
		rock.rotation.y = random.randf() * TAU
		rock.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		rock.visibility_range_end = 65.0

	var bush_protos := _collect_real_tree_protos([REAL_SHRUB_GLTF, REAL_FERN_GLTF, REAL_BERRY_BUSH_GLB], 4000)
	var bush_batches := {}
	for _b in range(950):
		var at := Vector2(random.randf_range(-380, 380), random.randf_range(-560, 72))
		if absf(at.x) < 16.5 and at.y > -28.0 and at.y < 12.0:
			continue
		if at.x > 6.5 and at.x < 16.2 and at.y > -27.8 and at.y < -22.5:
			continue
		if SOIL_TERRAIN.road_distance(at) < 4.4:
			continue
		if not bush_protos.is_empty():
			_shrub_positions.append(at)
			var bi := random.randi_range(0, bush_protos.size() - 1)
			var bp: Dictionary = bush_protos[bi]
			var target_h := random.randf_range(0.55, 1.35)
			var sf := target_h / maxf(float(bp.height), 0.3)
			var ckey := Vector2i(floori(at.x / CHUNK_SIZE), floori(at.y / CHUNK_SIZE))
			var gy := surface_height(at.x, at.y) - 0.02
			var xf := Transform3D(Basis(Vector3.UP, random.randf() * TAU).scaled(Vector3.ONE * sf), Vector3(at.x, gy, at.y)) * (bp.offset as Transform3D)
			if not bush_batches.has(ckey):
				bush_batches[ckey] = []
			while bush_batches[ckey].size() < bush_protos.size():
				bush_batches[ckey].append([])
			bush_batches[ckey][bi].append(xf)
	for ckey: Vector2i in bush_batches:
		var lists: Array = bush_batches[ckey]
		for bi in range(lists.size()):
			var xfs: Array = lists[bi]
			if not xfs.is_empty():
				_emit_multimesh_chunk(trees, "RealShrub3D_%d_%d_%d" % [ckey.x, ckey.y, bi], bush_protos[bi].mesh, xfs, 0.0, 45.0, false, null)

	# Real Poly Haven cracked mossy deadfall trunks with colliders.
	var dead_a := load(REAL_DEAD_TRUNK_A) as PackedScene
	var dead_b := load(REAL_DEAD_TRUNK_B) as PackedScene
	var dead_spots := [
		Vector3(-17.0, 0.0, -25.6), Vector3(10.5, 0.0, -37.8), Vector3(-22.6, 0.0, -48.3),
		Vector3(-42.0, 0.0, -98.0), Vector3(38.0, 0.0, -112.0), Vector3(-118.0, 0.0, -188.0),
		Vector3(145.0, 0.0, -210.0), Vector3(-185.0, 0.0, -368.0), Vector3(110.0, 0.0, -420.0),
	]
	for idx in range(dead_spots.size()):
		var pt: Vector3 = dead_spots[idx]
		pt.y = surface_height(pt.x, pt.z) + 0.14
		var src := dead_a if idx % 2 == 0 else dead_b
		if src != null:
			var log_vis := src.instantiate() as Node3D
			MESH_OPT.simplify_scene_meshes(log_vis, 12000)
			for m in log_vis.find_children("*", "MeshInstance3D", true, false):
				(m as MeshInstance3D).visibility_range_end = 90.0
			log_vis.position = pt
			log_vis.rotation.y = random.randf() * TAU
			log_vis.scale = Vector3.ONE * (1.25 if idx % 2 == 0 else 1.05)
			trees.add_child(log_vis)
			var log_body := StaticBody3D.new()
			var log_shape := CollisionShape3D.new()
			var log_bounds := BoxShape3D.new()
			log_bounds.size = Vector3(3.4, 0.45, 0.55)
			log_shape.shape = log_bounds
			log_vis.add_child(log_body)
			log_body.add_child(log_shape)

	# 10x territory outer invisible boundaries (-400..400 x -580..90).
	for barrier in [Vector3(-397.5, 4.5, -245.0), Vector3(397.5, 4.5, -245.0)]:
		box(barrier, Vector3(1.2, 10.0, 676.0), material.soil, self, true).hide()
	box(Vector3(0, 4.5, -577.5), Vector3(802.0, 10.0, 1.2), material.soil, self, true).hide()
	box(Vector3(0, 4.5, 87.5), Vector3(802.0, 10.0, 1.2), material.soil, self, true).hide()

func surface_height(x: float, z: float) -> float:
	return SOIL_TERRAIN.elevation(x, z)

func _collect_real_tree_protos(paths: Array, target_tris := 0) -> Array[Dictionary]:
	var protos: Array[Dictionary] = []
	for p in paths:
		var ps := load(p) as PackedScene
		if ps == null:
			continue
		var root_node := ps.instantiate() as Node3D
		for node in root_node.find_children("*", "MeshInstance3D", true, false):
			var mi := node as MeshInstance3D
			if mi.mesh == null:
				continue
			var aabb := mi.get_aabb()
			var cx := aabb.position.x + aabb.size.x * 0.5
			var cz := aabb.position.z + aabb.size.z * 0.5
			var min_y := aabb.position.y
			var opt_mesh: Mesh = MESH_OPT.simplify_mesh(mi.mesh, target_tris) if target_tris > 0 else mi.mesh
			protos.append({
				"mesh": opt_mesh,
				"offset": Transform3D(Basis.IDENTITY, Vector3(-cx, -min_y, -cz)),
				"height": maxf(0.25, aabb.size.y),
			})
		root_node.queue_free()
	return protos

func _collect_variety_tree_protos() -> Array[Dictionary]:
	var protos: Array[Dictionary] = []
	for entry in TREE_VARIETIES:
		var ps := load(entry.scene) as PackedScene
		if ps == null:
			continue
		var root_node := ps.instantiate() as Node3D
		var mis := root_node.find_children("*", "MeshInstance3D", true, false)
		if not mis.is_empty():
			var mi := mis[0] as MeshInstance3D
			if mi.mesh != null:
				var aabb := mi.get_aabb()
				var cx := aabb.position.x + aabb.size.x * 0.5
				var cz := aabb.position.z + aabb.size.z * 0.5
				var tint: Color = entry.tint
				var tinted_mesh := mi.mesh.duplicate() as Mesh
				for s in range(tinted_mesh.get_surface_count()):
					var src_mat := tinted_mesh.surface_get_material(s) as StandardMaterial3D
					if src_mat == null:
						continue
					var dup := src_mat.duplicate() as StandardMaterial3D
					dup.albedo_color = dup.albedo_color * tint
					dup.roughness = maxf(0.92, dup.roughness)
					tinted_mesh.surface_set_material(s, dup)
				protos.append({
					"mesh": tinted_mesh,
					"offset": Transform3D(Basis.IDENTITY, Vector3(-cx, -aabb.position.y, -cz)),
					"height": float(entry.base_h),
					"radius": float(entry.radius),
					"mat": null,
				})
		root_node.queue_free()
	return protos

func _make_distant_3d_conifer_proto() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Bark trunk cylinder (7 segments)
	var trunk_segs := 7
	var th := 4.8
	var r0 := 0.22
	var r1 := 0.08
	for i in range(trunk_segs):
		var a0 := TAU * float(i) / float(trunk_segs)
		var a1 := TAU * float(i + 1) / float(trunk_segs)
		var p0 := Vector3(cos(a0) * r0, 0.0, sin(a0) * r0)
		var p1 := Vector3(cos(a1) * r0, 0.0, sin(a1) * r0)
		var p2 := Vector3(cos(a1) * r1, th, sin(a1) * r1)
		var p3 := Vector3(cos(a0) * r1, th, sin(a0) * r1)
		st.set_color(Color("#3a2f27"))
		st.add_vertex(p0)
		st.add_vertex(p1)
		st.add_vertex(p2)
		st.add_vertex(p0)
		st.add_vertex(p2)
		st.add_vertex(p3)
	# 6 irregular star-branched evergreen tiers so distant conifers look jagged & organic, never plain cones.
	var tier_segs := 14
	for tier in range(6):
		var base_y := 1.15 + float(tier) * 0.92
		var apex_y := base_y + lerpf(2.15, 1.55, float(tier) / 5.0)
		var rad := lerpf(2.05, 0.72, float(tier) / 5.0)
		var apex := Vector3(0.0, apex_y, 0.0)
		for i in range(tier_segs):
			var a0 := TAU * float(i) / float(tier_segs) + float(tier) * 0.37
			var a1 := TAU * float(i + 1) / float(tier_segs) + float(tier) * 0.37
			var j0 := 0.56 if i % 2 == 0 else (1.05 + 0.16 * sin(float(i) * 3.1 + float(tier)))
			var j1 := 0.56 if (i + 1) % 2 == 0 else (1.05 + 0.16 * sin(float(i + 1) * 3.1 + float(tier)))
			var drop0 := -0.22 if i % 2 == 1 else 0.14
			var drop1 := -0.22 if (i + 1) % 2 == 1 else 0.14
			var v0 := Vector3(cos(a0) * rad * j0, base_y + drop0, sin(a0) * rad * j0)
			var v1 := Vector3(cos(a1) * rad * j1, base_y + drop1, sin(a1) * rad * j1)
			st.set_color(Color("#2a3b2b") if i % 2 == 0 else Color("#1e2c21"))
			st.add_vertex(v0)
			st.add_vertex(v1)
			st.add_vertex(apex)
	st.generate_normals()
	var mesh := st.commit()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.94
	mesh.surface_set_material(0, mat)
	return mesh

func _add_trunk_collider(parent_body: StaticBody3D, pos: Vector3, radius: float, height: float) -> CollisionShape3D:
	var shape := CylinderShape3D.new()
	shape.radius = radius
	shape.height = height
	var col := CollisionShape3D.new()
	col.position = Vector3(pos.x, pos.y + height * 0.5, pos.z)
	col.shape = shape
	parent_body.add_child(col)
	return col

func _register_small_tree(pos: Vector3, radius: float, col: CollisionShape3D, orig_xform: Transform3D, mesh: Mesh, override_mat: Material) -> Dictionary:
	var rec := {
		"pos": pos,
		"radius": radius,
		"col": col,
		"orig_xform": orig_xform,
		"mesh": mesh,
		"override_mat": override_mat,
		"mmi": null,
		"idx": -1,
		"proxy_mmi": null,
		"proxy_idx": -1,
		"fallen": false,
	}
	var ck := Vector2i(floori(pos.x / SMALL_TREE_CELL), floori(pos.z / SMALL_TREE_CELL))
	if not _small_tree_grid.has(ck):
		_small_tree_grid[ck] = []
	_small_tree_grid[ck].append(rec)
	return rec

func _emit_multimesh_chunk(parent: Node3D, node_name: String, mesh: Mesh, xforms: Array, vis_begin: float, vis_end: float, shadows: bool, override_mat: Material, records: Array = [], is_proxy := false) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = xforms.size()
	for i in range(xforms.size()):
		mm.set_instance_transform(i, xforms[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.name = node_name
	mmi.multimesh = mm
	mmi.visibility_range_begin = vis_begin
	mmi.visibility_range_end = vis_end
	mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED if vis_begin > 0.0 or vis_end == 115.0 else GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if override_mat != null:
		mmi.material_override = override_mat
	parent.add_child(mmi)
	for i in range(records.size()):
		var rec = records[i]
		if rec != null:
			if is_proxy:
				rec["proxy_mmi"] = mmi
				rec["proxy_idx"] = i
			else:
				rec["mmi"] = mmi
				rec["idx"] = i

func _solar_panel(at: Vector3) -> void:
	for dx in [-1.15, 1.15]:
		box(at + Vector3(dx, -0.20, 0), Vector3(0.13, 0.91, 0.13), material.steel)
	var tilt := Node3D.new()
	tilt.position = at
	tilt.rotation.x = -0.33
	add_child(tilt)
	box(Vector3.ZERO, Vector3(2.85, 0.13, 1.72), material.steel, tilt, true)
	box(Vector3(0, 0.081, 0), Vector3(2.72, 0.035, 1.60), material.panel, tilt)
	for col in range(1, 6):
		box(Vector3(-1.36 + col * 0.453, 0.106, 0), Vector3(0.017, 0.009, 1.6), material.steel, tilt)
	for row in range(1, 4):
		box(Vector3(0, 0.109, -0.80 + row * 0.4), Vector3(2.72, 0.009, 0.015), material.steel, tilt)

# --- World overrides ---------------------------------------------------------

func is_outdoors(at: Vector3) -> bool:
	return at.y > 1.35 and (at.z < -12.55 or absf(at.x) > 14.2 or at.z > 16.15)

func is_exposed(at: Vector3) -> bool:
	return is_outdoors(at) and beyond_perimeter(at)

func can_spawn_enemy_at(at: Vector3, ground: Object) -> bool:
	return beyond_perimeter(at) and ground is Node and (ground as Node).is_in_group("soft_ground")

## Returns a distant visible forest spawn location far from the fence and player.
func distant_spawn_candidate(player_pos: Vector3) -> Vector3:
	var x := randf_range(-28.0, 28.0)
	var z := randf_range(-74.0, -54.0)
	if player_pos.z < -42.0 or absf(player_pos.x) > 22.0:
		var angle := randf() * TAU
		var dist := randf_range(34.0, 62.0)
		x = clampf(player_pos.x + cos(angle) * dist, -380.0, 380.0)
		z = clampf(player_pos.z + sin(angle) * dist, -560.0, 72.0)
		if absf(x) < FENCE_HALF_WIDTH + 2.0 and z > FENCE_LINE - 2.0:
			z = FENCE_LINE - randf_range(16.0, 32.0)
	return Vector3(x, surface_height(x, z), z)

## Target point just outside the grid fence where distant zombies slowly converge.
func fence_approach_point(player_pos: Vector3, bias: float) -> Vector3:
	var target_x := clampf(player_pos.x + (bias - 0.5) * 18.0, -15.0, 15.0)
	var target_z := FENCE_LINE - lerpf(1.2, 2.8, fmod(bias * 3.17, 1.0))
	return Vector3(target_x, surface_height(target_x, target_z), target_z)

func is_gate_open() -> bool:
	return gate_open

func step(delta: float) -> void:
	step_gate(delta)
	_update_falling_trees(delta)
	_update_weather(delta)
	_update_distant_fire(delta)
	_update_electric_fx(delta)
	_update_wildlife(delta)
	_update_clues_and_rescues(delta)

func knock_down_small_trees(vehicle_xform: Transform3D, half_extents: Vector2, move_dir: Vector3) -> int:
	if _small_tree_grid.is_empty():
		return 0
	var pos := vehicle_xform.origin
	var inv := vehicle_xform.affine_inverse()
	var cx := floori(pos.x / SMALL_TREE_CELL)
	var cz := floori(pos.z / SMALL_TREE_CELL)
	var flat_dir := Vector3(move_dir.x, 0.0, move_dir.z)
	if flat_dir.length_squared() < 0.001:
		flat_dir = -vehicle_xform.basis.z
		flat_dir.y = 0.0
	flat_dir = flat_dir.normalized()
	var fall_axis := Vector3.UP.cross(flat_dir)
	if fall_axis.length_squared() < 0.001:
		fall_axis = Vector3.RIGHT
	fall_axis = fall_axis.normalized()

	var hits := 0
	for dx in [-1, 0, 1]:
		for dz in [-1, 0, 1]:
			var list = _small_tree_grid.get(Vector2i(cx + dx, cz + dz))
			if list == null:
				continue
			for rec: Dictionary in list:
				if rec.fallen:
					continue
				var tpos: Vector3 = rec.pos
				if absf(tpos.y - pos.y) > 2.4:
					continue
				var local: Vector3 = inv * tpos
				var pad: float = float(rec.radius) + 0.12
				if absf(local.x) <= half_extents.x + pad and absf(local.z) <= half_extents.y + pad:
					rec.fallen = true
					hits += 1
					var col: CollisionShape3D = rec.col
					if is_instance_valid(col):
						col.set_deferred("disabled", true)
					var mmi: MultiMeshInstance3D = rec.mmi
					var idx: int = int(rec.idx)
					if is_instance_valid(mmi) and idx >= 0:
						mmi.multimesh.set_instance_transform(idx, Transform3D(Basis.IDENTITY.scaled(Vector3.ZERO), tpos))
					var pmmi: MultiMeshInstance3D = rec.proxy_mmi
					var pidx: int = int(rec.proxy_idx)
					if is_instance_valid(pmmi) and pidx >= 0:
						pmmi.multimesh.set_instance_transform(pidx, Transform3D(Basis.IDENTITY.scaled(Vector3.ZERO), tpos))
					_spawn_falling_tree(rec, fall_axis)
	return hits

func _spawn_falling_tree(rec: Dictionary, fall_axis: Vector3) -> void:
	var mesh: Mesh = rec.mesh
	if mesh == null:
		return
	var base_pos: Vector3 = rec.pos
	var orig_xform: Transform3D = rec.orig_xform
	var pivot := Node3D.new()
	pivot.position = base_pos
	trees.add_child(pivot)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.transform = Transform3D(orig_xform.basis, orig_xform.origin - base_pos)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = 90.0
	if rec.override_mat != null:
		mi.material_override = rec.override_mat
	pivot.add_child(mi)
	_falling_trees.append({
		"pivot": pivot,
		"axis": fall_axis,
		"angle": 0.0,
		"ang_vel": 2.4,
		"target": 1.48,
	})

func _update_falling_trees(delta: float) -> void:
	for i in range(_falling_trees.size() - 1, -1, -1):
		var entry: Dictionary = _falling_trees[i]
		var pivot: Node3D = entry.pivot
		if not is_instance_valid(pivot):
			_falling_trees.remove_at(i)
			continue
		entry.ang_vel += 9.5 * delta
		entry.angle = minf(float(entry.target), float(entry.angle) + float(entry.ang_vel) * delta)
		pivot.basis = Basis(entry.axis as Vector3, float(entry.angle))
		if float(entry.angle) >= float(entry.target):
			_falling_trees.remove_at(i)

func alert_wildlife(source: Vector3, radius := 36.0) -> void:
	for a in _wildlife:
		if is_instance_valid(a):
			a.call("startle_from", source, radius)
	for c in _crows:
		if is_instance_valid(c):
			c.call("startle", source, radius + 8.0)

func get_weather_label() -> String:
	return "STORM" if storm_intensity > 0.45 else "RAIN"

func get_minimap_data() -> Dictionary:
	var live_animals: Array[Vector2] = []
	for a in _wildlife:
		if is_instance_valid(a) and not a.get("dead"):
			live_animals.append(Vector2(a.global_position.x, a.global_position.z))
	var rescue_pts: Array[Dictionary] = []
	for r in _rescue_animals:
		if is_instance_valid(r):
			rescue_pts.append({"pos": Vector2(r.global_position.x, r.global_position.z), "rescued": r.rescued, "name": r.display_name})
	var clue_pts: Array[Dictionary] = []
	for cid in _clue_nodes:
		var cn: Node3D = _clue_nodes[cid]
		if is_instance_valid(cn):
			clue_pts.append({"id": cid, "pos": Vector2(cn.global_position.x, cn.global_position.z)})
	return {
		"paved_roads": SOIL_TERRAIN.PAVED_ROADS,
		"soil_roads": SOIL_TERRAIN.SOIL_ROADS,
		"fence_half_w": FENCE_HALF_WIDTH,
		"fence_line": FENCE_LINE,
		"gate_width": GATE_WIDTH,
		"gate_open": gate_open,
		"watchtower": WATCHTOWER,
		"fire": DISTANT_FIRE,
		"blockades": _roadblocks,
		"poles": _pole_records,
		"caches": _cache_displays,
		"collected": _cache_collected,
		"wildlife": live_animals,
		"rescues": rescue_pts,
		"clues": clue_pts,
	}

func handle_action(_session, player_position: Vector3) -> String:
	if not near_gate(player_position):
		return ""
	if toggle_gate():
		return "Gate opening." if gate_open else "Gate closing."
	return "The gate passage is blocked."

func action_prompt(player_position: Vector3) -> String:
	if near_gate(player_position):
		return "G  Close perimeter gate" if gate_open else "G  Open perimeter gate"
	return ""

func on_watchtower(at: Vector3) -> bool:
	var half := WATCHTOWER_SIZE * 0.5 + 0.25
	return absf(at.x - WATCHTOWER.x) <= half and absf(at.z - WATCHTOWER.y) <= half and at.y >= tower_level1_y - 0.35

func _watchtower_stair_run(tower: Node3D, stair_start: Vector3, stair_top: Vector3, stair_bridge: Vector3, stair_w: float, steps: int, with_posts: bool) -> void:
	var stair_delta := stair_top - stair_start
	var step_w := absf(stair_delta.x) / float(steps) + 0.04
	for i in range(steps):
		var p := stair_start.lerp(stair_top, (i + 0.5) / float(steps))
		box(p - Vector3(0, 0.09, 0), Vector3(step_w, 0.18, stair_w), material.wood, tower)
		box(p - Vector3(0, 0.008, 0), Vector3(0.05, 0.024, stair_w), material.steel, tower)
	var dir_x := signf(stair_delta.x)
	box(Vector3(stair_top.x + dir_x * 0.11, stair_top.y - 0.10, stair_top.z), Vector3(0.35, 0.18, stair_w), material.wood, tower)
	var half_z := Vector3(0, 0, stair_w * 0.5)
	var faces := PackedVector3Array([
		stair_start - half_z, stair_top - half_z, stair_top + half_z,
		stair_start - half_z, stair_top + half_z, stair_start + half_z,
		stair_top - half_z, stair_bridge - half_z, stair_bridge + half_z,
		stair_top - half_z, stair_bridge + half_z, stair_top + half_z,
	])
	var ramp_body := StaticBody3D.new()
	ramp_body.name = "WatchtowerStairs"
	var ramp_col := CollisionShape3D.new()
	var ramp_shape := ConcavePolygonShape3D.new()
	ramp_shape.backface_collision = true
	ramp_shape.set_faces(faces)
	ramp_col.shape = ramp_shape
	ramp_body.add_child(ramp_col)
	tower.add_child(ramp_body)
	if with_posts:
		for frac: float in [0.33, 0.67]:
			var sp := stair_start.lerp(stair_top, frac)
			var sg := surface_height(sp.x, sp.z)
			for sz: int in [-1, 1]:
				var ph := (sp.y + 0.72) - (sg - 0.1)
				box(Vector3(sp.x, sg - 0.1 + ph * 0.5, sp.z + sz * (stair_w * 0.5 + 0.05)), Vector3(0.11, ph, 0.11), material.wood, tower, true)
	var rail_mid := (stair_start + stair_top) * 0.5 + Vector3(0, 0.68, 0)
	var rail_len := stair_delta.length()
	var rail_angle := atan2(stair_delta.y, stair_delta.x)
	for sz: int in [-1, 1]:
		var rail := box(rail_mid + Vector3(0, 0, sz * (stair_w * 0.5 + 0.05)), Vector3(rail_len, 0.07, 0.07), material.rust, tower)
		rail.rotation.z = rail_angle

func _watchtower_deck_parapets(tower: Node3D, deck_y: float, half: float, open_west_full := false) -> void:
	# Elevated wooden platform deck.
	box(Vector3(WATCHTOWER.x, deck_y - 0.10, WATCHTOWER.y), Vector3(WATCHTOWER_SIZE, 0.20, WATCHTOWER_SIZE), material.wood, tower, true)
	# Defensive parapet cover on North, East, South.
	box(Vector3(WATCHTOWER.x, deck_y + 0.37, WATCHTOWER.y - half + 0.09), Vector3(WATCHTOWER_SIZE, 0.74, 0.14), material.wood, tower, true)
	box(Vector3(WATCHTOWER.x + half - 0.09, deck_y + 0.37, WATCHTOWER.y), Vector3(0.14, 0.74, WATCHTOWER_SIZE), material.wood, tower, true)
	box(Vector3(WATCHTOWER.x, deck_y + 0.37, WATCHTOWER.y + half - 0.09), Vector3(WATCHTOWER_SIZE, 0.74, 0.14), material.wood, tower, true)
	if not open_west_full:
		box(Vector3(WATCHTOWER.x - half + 0.09, deck_y + 0.37, WATCHTOWER.y + half * 0.60), Vector3(0.14, 0.74, WATCHTOWER_SIZE * 0.38), material.wood, tower, true)
	# Top steel trim rails along parapets.
	box(Vector3(WATCHTOWER.x, deck_y + 0.78, WATCHTOWER.y - half + 0.09), Vector3(WATCHTOWER_SIZE + 0.04, 0.06, 0.18), material.rust, tower)
	box(Vector3(WATCHTOWER.x + half - 0.09, deck_y + 0.78, WATCHTOWER.y), Vector3(0.18, 0.06, WATCHTOWER_SIZE + 0.04), material.rust, tower)
	box(Vector3(WATCHTOWER.x, deck_y + 0.78, WATCHTOWER.y + half - 0.09), Vector3(WATCHTOWER_SIZE + 0.04, 0.06, 0.18), material.rust, tower)

func _build_watchtower() -> void:
	var base_y := surface_height(WATCHTOWER.x, WATCHTOWER.y)
	var half := WATCHTOWER_SIZE * 0.5
	const UPPER_RISE := 2.40
	tower_level1_y = base_y + WATCHTOWER_HEIGHT
	tower_deck_y = tower_level1_y + UPPER_RISE
	var mid_y := tower_level1_y + UPPER_RISE * 0.5
	var tower := Node3D.new()
	tower.name = "Watchtower"
	add_child(tower)
	# Four corner support legs extending from ground up to Level 2 parapets.
	for sx: int in [-1, 1]:
		for sz: int in [-1, 1]:
			var px: float = WATCHTOWER.x + sx * (half - 0.14)
			var pz: float = WATCHTOWER.y + sz * (half - 0.14)
			var ground_y := surface_height(px, pz)
			var post_bottom := ground_y - 0.25
			var post_top := tower_deck_y + (2.05 if sx == 1 and sz == 1 else 0.92)
			var post_h := post_top - post_bottom
			box(Vector3(px, post_bottom + post_h * 0.5, pz), Vector3(0.22, post_h, 0.22), material.wood, tower, true)
			box(Vector3(px, ground_y + 0.04, pz), Vector3(0.32, 0.08, 0.32), material.rust, tower)
	# Cross-bracing beams between tower legs on both lower and upper bays.
	for brace_y in [base_y + WATCHTOWER_HEIGHT * 0.45, tower_level1_y + UPPER_RISE * 0.55]:
		for face_z in [WATCHTOWER.y - half + 0.14, WATCHTOWER.y + half - 0.14]:
			box(Vector3(WATCHTOWER.x, brace_y, face_z), Vector3(WATCHTOWER_SIZE - 0.28, 0.14, 0.12), material.wood, tower)
		for face_x in [WATCHTOWER.x - half + 0.14, WATCHTOWER.x + half - 0.14]:
			box(Vector3(face_x, brace_y, WATCHTOWER.y), Vector3(0.12, 0.14, WATCHTOWER_SIZE - 0.28), material.wood, tower)

	# Level 1 deck (open West side for Flight 1 arrival and Flight 2A departure) & Level 2 top deck.
	_watchtower_deck_parapets(tower, tower_level1_y, half, true)
	_watchtower_deck_parapets(tower, tower_deck_y, half, false)

	var lamp_pos := Vector3(WATCHTOWER.x + half - 0.24, tower_deck_y + 1.92, WATCHTOWER.y + half - 0.24)
	_lamp(lamp_pos, Color("#ffb868"), 5.6, PI)

	# Flight 1: ground (West) -> Level 1 deck (north-west opening, 16 steps).
	var stair_z := WATCHTOWER.y - 0.65
	var stair_start := Vector3(WATCHTOWER.x - half - 4.8, surface_height(WATCHTOWER.x - half - 4.8, stair_z), stair_z)
	var stair_top := Vector3(WATCHTOWER.x - half - 0.16, tower_level1_y + 0.01, stair_z)
	var stair_bridge := Vector3(WATCHTOWER.x - half + 0.30, tower_level1_y + 0.01, stair_z)
	_watchtower_stair_run(tower, stair_start, stair_top, stair_bridge, 1.35, 16, true)

	# Flight 2A (5 steps): Level 1 south-west opening -> supported mid-landing (East -> West).
	var f2a_z := WATCHTOWER.y + 0.72
	var f2a_start := Vector3(WATCHTOWER.x - half + 0.22, tower_level1_y + 0.01, f2a_z)
	var f2a_top := Vector3(WATCHTOWER.x - half - 1.60, mid_y + 0.01, f2a_z)
	var f2a_bridge := Vector3(WATCHTOWER.x - half - 2.05, mid_y + 0.01, f2a_z)
	_watchtower_stair_run(tower, f2a_start, f2a_top, f2a_bridge, 1.15, 5, false)

	# Mid-landing platform & ground support posts (clear of Flight 1 below).
	var mid_x := WATCHTOWER.x - half - 2.20
	box(Vector3(mid_x, mid_y - 0.09, WATCHTOWER.y), Vector3(1.25, 0.18, 2.94), material.wood, tower, true)
	box(Vector3(mid_x - 0.55, mid_y + 0.37, WATCHTOWER.y), Vector3(0.14, 0.74, 2.94), material.wood, tower, true)
	box(Vector3(mid_x, mid_y + 0.37, WATCHTOWER.y - 1.40), Vector3(1.25, 0.74, 0.14), material.wood, tower, true)
	box(Vector3(mid_x, mid_y + 0.37, WATCHTOWER.y + 1.40), Vector3(1.25, 0.74, 0.14), material.wood, tower, true)
	for mz in [WATCHTOWER.y - 1.40, WATCHTOWER.y + 1.40]:
		var mg := surface_height(mid_x - 0.50, mz)
		var mh := (mid_y + 0.78) - (mg - 0.15)
		box(Vector3(mid_x - 0.50, mg - 0.15 + mh * 0.5, mz), Vector3(0.16, mh, 0.16), material.wood, tower, true)

	# Flight 2B (5 steps): mid-landing -> Level 2 top deck (West -> East, +10 steps total above Level 1).
	var f2b_start := Vector3(WATCHTOWER.x - half - 1.60, mid_y + 0.01, stair_z)
	var f2b_top := Vector3(WATCHTOWER.x - half - 0.16, tower_deck_y + 0.01, stair_z)
	var f2b_bridge := Vector3(WATCHTOWER.x - half + 0.30, tower_deck_y + 0.01, stair_z)
	_watchtower_stair_run(tower, f2b_start, f2b_top, f2b_bridge, 1.15, 5, false)

	# Watchtower ammo stockpiles: stacked crates & cartons on Top Deck and Level 1 deck.
	var crate_at := Vector3(WATCHTOWER.x + half - 0.56, tower_deck_y + 0.08, WATCHTOWER.y + half - 0.56)
	tower_ammo_display = _ammo_stockpile(crate_at, 4)
	var north_crate_at := Vector3(WATCHTOWER.x + half - 0.56, tower_deck_y + 0.08, WATCHTOWER.y - half + 0.56)
	tower_ammo_north_display = _ammo_stockpile(north_crate_at, 3)
	var mid_crate_at := Vector3(WATCHTOWER.x + half - 0.58, tower_level1_y + 0.08, WATCHTOWER.y + half - 0.58)
	tower_ammo_mid_display = _ammo_stockpile(mid_crate_at, 3)

func _ammo_stockpile(at: Vector3, count := 3) -> Node3D:
	var holder := Node3D.new()
	holder.position = at
	add_child(holder)
	var carton_mat: Material = make_material(Color("#73825c"), preload("res://art/realistic/wood.png"), 4.0)
	var crate_mat: Material = make_material(Color("#5a4a37"), preload("res://art/realistic/wood.png"), 3.0)
	box(Vector3(0.0, 0.14, 0.0), Vector3(0.62, 0.28, 0.44), crate_mat, holder)
	var offsets := [
		Vector3(-0.14, 0.36, -0.06),
		Vector3(0.18, 0.36, 0.08),
		Vector3(0.0, 0.52, 0.0),
		Vector3(-0.36, 0.08, 0.24),
	]
	for i in range(mini(count, offsets.size())):
		var off: Vector3 = offsets[i]
		var c := box(off, Vector3(0.36, 0.16, 0.24), carton_mat, holder)
		c.rotation.y = 0.22 * float(i - 1)
		box(off + Vector3(0, 0.081, 0), Vector3(0.28, 0.009, 0.16), material.tan, holder)
		box(off + Vector3(0, 0.091, 0), Vector3(0.20, 0.009, 0.03), material.slate, holder)
	return holder

func dynamic_points(session) -> Dictionary:
	var result := {}
	var bench := marker(^"Pickups/BenchAmmo")
	if not ammo_collected and bench != null:
		result[&"bench_ammo"] = bench.global_position
	if not tower_ammo_collected and tower_ammo_display != null:
		result[&"tower_ammo"] = tower_ammo_display.global_position
	if not tower_ammo_north_collected and tower_ammo_north_display != null:
		result[&"tower_ammo_north"] = tower_ammo_north_display.global_position
	if not tower_ammo_mid_collected and tower_ammo_mid_display != null:
		result[&"tower_ammo_mid"] = tower_ammo_mid_display.global_position
	for cache_id: StringName in _cache_displays:
		if not _cache_collected.get(cache_id, false):
			var node: Node3D = _cache_displays[cache_id]
			if is_instance_valid(node):
				result[cache_id] = node.global_position
	if session != null and session.investigation != null:
		for cid: String in _clue_nodes:
			if not bool(session.investigation.clues.get(cid, {}).get("found", false)):
				var cnode: Node3D = _clue_nodes[cid]
				if is_instance_valid(cnode):
					result[StringName("clue_" + cid)] = cnode.global_position
	for r in _rescue_animals:
		if is_instance_valid(r):
			result[StringName("rescue_" + r.animal_id)] = r.global_position + Vector3.UP * 0.45
	if session != null and is_instance_valid(session.dog) and not session.dog.dead:
		result[&"companion_care"] = session.dog.global_position + Vector3.UP * 0.55
	result[&"travel_observatory"] = Vector3(0.0, surface_height(0.0, -542.0) + 1.0, -542.0)
	return result

func try_interact(id: StringName, session) -> bool:
	if id == &"workbench":
		session.open_workbench()
		return true
	if id == &"sanctuary_bowl":
		session.interact_sanctuary_bowl()
		return true
	if id == &"radio":
		session.interact_radio()
		return true
	if id == &"companion_care":
		session.interact_dog()
		return true
	var sid := String(id)
	if sid.begins_with("clue_"):
		var cid := sid.substr(5)
		session.interact_clue(cid)
		return true
	if sid.begins_with("rescue_"):
		var aid := sid.substr(7)
		for r in _rescue_animals:
			if is_instance_valid(r) and r.animal_id == aid:
				session.interact_rescue_animal(r)
				return true
		return true
	if id == &"bench_ammo":
		session.rules.reserve += 30
		ammo_collected = true
		ammo_display.hide()
		session.rules.say("Thirty spare rounds taken from the workbench.")
		return true
	if id == &"tower_ammo":
		session.add_weapon_reserve(0, 30)
		session.add_weapon_reserve(1, 24)
		session.add_weapon_reserve(2, 20)
		session.add_weapon_reserve(3, 15)
		tower_ammo_collected = true
		tower_ammo_display.hide()
		session.rules.say("Watchtower top crate: +30 Sidearm, +24 Revolver, +20 Sniper, +15 Bolts!")
		return true
	if id == &"tower_ammo_north":
		session.add_weapon_reserve(1, 20)
		session.add_weapon_reserve(2, 24)
		session.decoys += 2
		tower_ammo_north_collected = true
		tower_ammo_north_display.hide()
		session.rules.say("Watchtower sniper cases: +24 Sniper, +20 Revolver, +2 Decoys!")
		return true
	if id == &"tower_ammo_mid":
		session.add_weapon_reserve(0, 36)
		session.add_weapon_reserve(1, 24)
		session.add_weapon_reserve(3, 16)
		tower_ammo_mid_collected = true
		tower_ammo_mid_display.hide()
		session.rules.say("Watchtower lower deck crate: +36 Sidearm, +24 Revolver, +16 Bolts!")
		return true
	if id == &"checkpoint_cache":
		session.rules.reserve += 24
		session.rules.meals += 1
		session.rules.feed += 1
		session.decoys += 1
		session.investigation.salvage += 10
		_cache_collected[id] = true
		_cache_displays[id].hide()
		session.rules.say("Checkpoint crate: +24 rounds, +1 ration, +1 decoy, +10 Salvage.")
		return true
	if id == &"logging_cache":
		session.rules.reserve += 20
		session.rules.feed += 1
		session.investigation.salvage += 8
		_cache_collected[id] = true
		_cache_displays[id].hide()
		session.rules.say("Logging crate: +20 rounds, +1 feed, +8 Salvage.")
		return true
	if id in [&"north_relay_cache", &"west_outpost_cache", &"east_tower_cache"]:
		session.rules.reserve += 28
		session.rules.meals += 1
		session.decoys += 1
		session.investigation.salvage += 12
		_cache_collected[id] = true
		_cache_displays[id].hide()
		session.rules.say("Outpost supply crate: +28 rounds, +1 ration, +1 decoy, +12 Salvage.")
		return true
	if id == &"arms":
		session.rules.interact("arms")
		locker_ammo_display.visible = session.rules.locker_spare > 0
		return true
	if id == &"travel_observatory":
		session.switch_world("res://worlds/observatory/observatory.tscn", "Ascended north pass to Mountain Observatory.")
		return true
	return false

func prompt_for(id: StringName, session) -> String:
	if id == &"workbench":
		return "E  Use Workshop Workbench (Craft & Upgrades)"
	if id == &"sanctuary_bowl":
		return "E  Feed & care for Sanctuary animals"
	if id == &"companion_care":
		return "E  Comfort & feed Scout     H  Follow / Wait"
	var sid := String(id)
	if sid.begins_with("clue_") and session != null and session.investigation != null:
		var cid := sid.substr(5)
		var c: Dictionary = session.investigation.clues.get(cid, {})
		if not c.is_empty():
			if bool(c.requires_uv) and not (session.eli.torch and session.eli.uv_mode):
				return "E  Inspect %s  (Press U for UV Light)" % c.title
			return "E  Inspect clue: %s" % c.title
	if sid.begins_with("rescue_"):
		var aid := sid.substr(7)
		for r in _rescue_animals:
			if is_instance_valid(r) and r.animal_id == aid:
				return r.rescue_action_prompt()
	if id == &"bench_ammo":
		return "E  Pick up thirty spare rounds"
	if id == &"tower_ammo":
		return "E  Take watchtower top ammo stockpile (all weapons)"
	if id == &"tower_ammo_north":
		return "E  Take sniper ammo cases & decoys"
	if id == &"tower_ammo_mid":
		return "E  Take lower watchtower ammo crate"
	if id == &"checkpoint_cache":
		return "E  Search checkpoint crate"
	if id == &"logging_cache":
		return "E  Search logging crate"
	if id in [&"north_relay_cache", &"west_outpost_cache", &"east_tower_cache"]:
		return "E  Search outpost supply crate"
	if id == &"travel_observatory":
		return "E  Travel north to Mountain Observatory"
	return ""

## Leads the player through the opening objectives: sidearm, filter, water, radio.
func objective_target(session) -> Vector3:
	var rules = session.rules
	var at: Vector3 = session.eli.position
	var outdoors := is_outdoors(at)
	if not session.eli.equipped:
		return UPPER_STAIRS if at.y > -0.9 else point(&"arms")
	if not rules.filter_found and not rules.intake():
		return point(&"shed") if outdoors else HATCH_TOP
	if rules.filter_found and not rules.intake():
		if outdoors:
			return HATCH_EXIT
		return UPPER_STAIRS if at.y > -0.9 else point(&"water")
	if not rules.heard:
		return LOWER_STAIRS if at.y < -0.9 else point(&"radio")
	return Vector3.INF

func objective_name(session) -> String:
	var target := objective_target(session)
	if target == Vector3.INF:
		return "Shelter online"
	if target == UPPER_STAIRS or target == LOWER_STAIRS:
		return "Utility stairs"
	if target == HATCH_TOP or target == HATCH_EXIT:
		return "Hatch"
	for id in interactables:
		if target == point(id):
			return point_name(id)
	return ""

func _build_pickups() -> void:
	var locker := marker(^"Pickups/LockerAmmo")
	var bench := marker(^"Pickups/BenchAmmo")
	if locker != null:
		locker_ammo_display = _ammo_carton(locker.position)
	if bench != null:
		ammo_display = _ammo_carton(bench.position)

func _ammo_carton(at: Vector3) -> Node3D:
	var display := Node3D.new()
	display.position = at
	add_child(display)
	var carton: Material = make_material(Color("#84906c"), preload("res://art/realistic/wood.png"), 4.0)
	box(Vector3.ZERO, Vector3(0.38, 0.16, 0.25), carton, display)
	box(Vector3(0, 0.081, 0), Vector3(0.29, 0.009, 0.16), material.tan, display)
	box(Vector3(0, 0.091, 0), Vector3(0.21, 0.009, 0.031), material.slate, display)
	return display

## Invisible walls only the car collides with, so it can't drive into the hatch stairwell or off the bunker roof.
func _vehicle_blockers() -> void:
	var blocker := StaticBody3D.new()
	blocker.name = "HatchVehicleBlocker"
	blocker.collision_layer = Layers.VEHICLE_BLOCKER
	blocker.collision_mask = 0
	var hatch_shape := CollisionShape3D.new()
	var hatch_bounds := BoxShape3D.new()
	hatch_bounds.size = Vector3(4.2, 3.0, 7.6)
	hatch_shape.shape = hatch_bounds
	hatch_shape.position = Vector3(0, 3.6, -9.6)
	blocker.add_child(hatch_shape)
	var roof_shape := CollisionShape3D.new()
	var roof_bounds := BoxShape3D.new()
	roof_bounds.size = Vector3(29.2, 5.4, 15.8)
	roof_shape.shape = roof_bounds
	roof_shape.position = Vector3(0, 4.9, 1.1)
	blocker.add_child(roof_shape)
	add_child(blocker)

# --- Weather, distant fire & ambience ---------------------------------------

func _build_weather() -> void:
	_storm_rng.randomize()
	storm_cooldown = _storm_rng.randf_range(STORM_INTERVAL_MIN, STORM_INTERVAL_MAX)

	weather_rig = Node3D.new()
	weather_rig.name = "WeatherRig"
	add_child(weather_rig)

	var rain_shader := Shader.new()
	rain_shader.code = """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix;

uniform sampler2D drop_tex : source_color, filter_linear_mipmap;
uniform vec4 tint_color : source_color = vec4(0.78, 0.86, 0.97, 0.46);
uniform float wind_tilt = 0.08;

varying vec3 world_pos;

void vertex() {
	vec3 center = MODEL_MATRIX[3].xyz;
	float sx = length(MODEL_MATRIX[0].xyz);
	float sy = length(MODEL_MATRIX[1].xyz);
	vec3 right_w;
	vec3 up_w;
	if (abs(wind_tilt) > 0.001) {
		up_w = normalize(vec3(wind_tilt, 1.0, wind_tilt * 0.6));
		vec3 to_cam = INV_VIEW_MATRIX[3].xyz - center;
		to_cam.y = 0.0;
		if (length(to_cam) < 0.001) {
			to_cam = vec3(0.0, 0.0, 1.0);
		}
		right_w = normalize(cross(up_w, normalize(to_cam)));
	} else {
		right_w = INV_VIEW_MATRIX[0].xyz;
		up_w = INV_VIEW_MATRIX[1].xyz;
	}
	vec3 fwd_w = normalize(cross(right_w, up_w));
	mat4 world_mat = mat4(
		vec4(right_w * sx, 0.0),
		vec4(up_w * sy, 0.0),
		vec4(fwd_w, 0.0),
		vec4(center, 1.0)
	);
	world_pos = center + right_w * (VERTEX.x * sx) + up_w * (VERTEX.y * sy);
	MODELVIEW_MATRIX = VIEW_MATRIX * world_mat;
}

void fragment() {
	bool in_main_bunker = abs(world_pos.x) <= 14.35 && world_pos.z >= -6.90 && world_pos.z <= 5.25 && world_pos.y <= 4.60;
	bool in_utility = abs(world_pos.x) <= 14.35 && world_pos.z >= 8.85 && world_pos.z <= 16.20 && world_pos.y <= 2.85;
	bool in_north_stairs = abs(world_pos.x) <= 1.55 && world_pos.z >= -13.00 && world_pos.z <= -6.60 && world_pos.y <= 6.20;
	bool in_south_stairs = abs(world_pos.x) <= 1.55 && world_pos.z >= 4.95 && world_pos.z <= 9.35 && world_pos.y <= 4.35;
	if (in_main_bunker || in_utility || in_north_stairs || in_south_stairs || world_pos.y <= 1.35) {
		discard;
	}
	vec4 tex = texture(drop_tex, UV);
	ALBEDO = tint_color.rgb;
	ALPHA = tex.a * tint_color.a;
}
"""

	var rain_proc := ParticleProcessMaterial.new()
	rain_proc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	rain_proc.emission_box_extents = Vector3(11.0, 4.5, 11.0)
	rain_proc.direction = Vector3(0.08, -1.0, 0.05)
	rain_proc.spread = 5.0
	rain_proc.initial_velocity_min = 9.5
	rain_proc.initial_velocity_max = 12.2
	rain_proc.gravity = Vector3(0.0, -3.5, 0.0)
	rain_proc.scale_min = 0.72
	rain_proc.scale_max = 1.25
	var rain_mat := ShaderMaterial.new()
	rain_mat.shader = rain_shader
	rain_mat.set_shader_parameter("drop_tex", _rain_drop_texture())
	rain_mat.set_shader_parameter("tint_color", Color(0.78, 0.86, 0.97, 0.46))
	rain_mat.set_shader_parameter("wind_tilt", 0.08)
	_rain_shader_mat = rain_mat
	var rain_quad := QuadMesh.new()
	rain_quad.size = Vector2(0.036, 0.14)
	rain_quad.material = rain_mat
	rain_particles = GPUParticles3D.new()
	rain_particles.name = "LightRain"
	rain_particles.amount = 950
	rain_particles.lifetime = 0.78
	rain_particles.preprocess = 0.65
	rain_particles.local_coords = false
	rain_particles.visibility_aabb = AABB(Vector3(-14, -12, -14), Vector3(28, 18, 28))
	rain_particles.process_material = rain_proc
	rain_particles.draw_pass_1 = rain_quad
	rain_particles.emitting = false
	weather_rig.add_child(rain_particles)

	var storm_proc := ParticleProcessMaterial.new()
	storm_proc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	storm_proc.emission_box_extents = Vector3(13.5, 5.2, 13.5)
	storm_proc.direction = Vector3(0.26, -1.0, 0.14)
	storm_proc.spread = 8.0
	storm_proc.initial_velocity_min = 14.5
	storm_proc.initial_velocity_max = 18.8
	storm_proc.gravity = Vector3(0.0, -5.5, 0.0)
	storm_proc.scale_min = 0.88
	storm_proc.scale_max = 1.55
	_storm_rain_mat = ShaderMaterial.new()
	_storm_rain_mat.shader = rain_shader
	_storm_rain_mat.set_shader_parameter("drop_tex", _rain_drop_texture())
	_storm_rain_mat.set_shader_parameter("tint_color", Color(0.82, 0.90, 1.0, 0.68))
	_storm_rain_mat.set_shader_parameter("wind_tilt", 0.25)
	var storm_quad := QuadMesh.new()
	storm_quad.size = Vector2(0.044, 0.20)
	storm_quad.material = _storm_rain_mat
	storm_rain_particles = GPUParticles3D.new()
	storm_rain_particles.name = "IntenseStormRain"
	storm_rain_particles.amount = 2400
	storm_rain_particles.lifetime = 0.62
	storm_rain_particles.preprocess = 0.45
	storm_rain_particles.local_coords = false
	storm_rain_particles.visibility_aabb = AABB(Vector3(-16, -14, -16), Vector3(32, 22, 32))
	storm_rain_particles.process_material = storm_proc
	storm_rain_particles.draw_pass_1 = storm_quad
	storm_rain_particles.emitting = false
	weather_rig.add_child(storm_rain_particles)

	_bolt_rig = Node3D.new()
	_bolt_rig.name = "LightningBoltRig"
	add_child(_bolt_rig)
	_bolt_mat = StandardMaterial3D.new()
	_bolt_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_bolt_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_bolt_mat.albedo_color = Color("#e8f3ff")
	_bolt_mat.emission_enabled = true
	_bolt_mat.emission = Color("#a8cfff")
	_bolt_mat.emission_energy_multiplier = 5.5
	_bolt_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_bolt_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_bolt_mat.no_depth_test = false
	_bolt_mesh = MeshInstance3D.new()
	_bolt_mesh.name = "LightningBoltMesh"
	_bolt_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_bolt_mesh.material_override = _bolt_mat
	_bolt_mesh.visible = false
	_bolt_rig.add_child(_bolt_mesh)

	var snow_proc := ParticleProcessMaterial.new()
	snow_proc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	snow_proc.emission_box_extents = Vector3(10.5, 3.8, 10.5)
	snow_proc.direction = Vector3(0.25, -1.0, 0.15)
	snow_proc.spread = 22.0
	snow_proc.initial_velocity_min = 0.9
	snow_proc.initial_velocity_max = 1.5
	snow_proc.gravity = Vector3(0.0, -0.25, 0.0)
	snow_proc.turbulence_enabled = true
	snow_proc.turbulence_noise_strength = 0.45
	snow_proc.turbulence_noise_scale = 2.4
	var snow_mat := ShaderMaterial.new()
	snow_mat.shader = rain_shader
	snow_mat.set_shader_parameter("drop_tex", _soft_dot_texture())
	snow_mat.set_shader_parameter("tint_color", Color(0.92, 0.96, 1.0, 0.46))
	snow_mat.set_shader_parameter("wind_tilt", 0.0)
	var snow_quad := QuadMesh.new()
	snow_quad.size = Vector2(0.044, 0.044)
	snow_quad.material = snow_mat
	snow_particles = GPUParticles3D.new()
	snow_particles.name = "LightSnow"
	snow_particles.amount = 150
	snow_particles.lifetime = 4.4
	snow_particles.preprocess = 1.2
	snow_particles.local_coords = false
	snow_particles.visibility_aabb = AABB(Vector3(-14, -12, -14), Vector3(28, 18, 28))
	snow_particles.process_material = snow_proc
	snow_particles.draw_pass_1 = snow_quad
	snow_particles.emitting = false
	weather_rig.add_child(snow_particles)

	if DisplayServer.get_name() != "headless":
		rain_audio = AudioStreamPlayer.new()
		rain_audio.stream = _rain_sample()
		rain_audio.volume_db = -28.0
		add_child(rain_audio)
		rain_audio.play()
		thunder_audio = AudioStreamPlayer.new()
		thunder_audio.stream = _thunder_sample()
		thunder_audio.volume_db = -14.0
		add_child(thunder_audio)

func _is_inside_bunker(at: Vector3) -> bool:
	if at.y <= 1.35:
		return true
	if absf(at.x) <= 14.35 and at.z >= -6.90 and at.z <= 5.25 and at.y <= 4.60:
		return true
	if absf(at.x) <= 14.35 and at.z >= 8.85 and at.z <= 16.20 and at.y <= 2.85:
		return true
	if absf(at.x) <= 1.55 and at.z >= -13.00 and at.z <= -6.60 and at.y <= 6.20:
		return true
	if absf(at.x) <= 1.55 and at.z >= 4.95 and at.z <= 9.35 and at.y <= 4.35:
		return true
	return false

func _start_intense_storm() -> void:
	storm_remaining = _storm_rng.randf_range(STORM_DURATION_MIN, STORM_DURATION_MAX)
	storm_cooldown = _storm_rng.randf_range(STORM_INTERVAL_MIN, STORM_INTERVAL_MAX)
	storm_intensity = maxf(storm_intensity, 0.40)
	lightning_timer = 0.05

func _rebuild_lightning_bolt(origin: Vector3, fixed_azimuth := INF) -> void:
	if _bolt_mesh == null:
		return
	var azimuth := _storm_rng.randf() * TAU if fixed_azimuth == INF else fixed_azimuth
	var dist := _storm_rng.randf_range(46.0, 86.0) if fixed_azimuth == INF else 66.0
	var top := Vector3(origin.x + cos(azimuth) * dist, _storm_rng.randf_range(46.0, 58.0), origin.z + sin(azimuth) * dist)
	var bottom := Vector3(top.x + _storm_rng.randf_range(-5.5, 5.5), _storm_rng.randf_range(5.0, 12.0), top.z + _storm_rng.randf_range(-5.5, 5.5))
	var right := Vector3(-sin(azimuth), 0.0, cos(azimuth))
	var fwd := Vector3(cos(azimuth), 0.0, sin(azimuth))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs := 20
	var pts: Array[Vector3] = [top]
	var drift := 0.0
	for i in range(1, segs):
		var t := float(i) / float(segs)
		drift = clampf(drift + _storm_rng.randf_range(-2.3, 2.3), -5.2, 5.2)
		var base := top.lerp(bottom, t)
		var jitter := right * (drift * sin(t * PI) + _storm_rng.randf_range(-1.1, 1.1)) + fwd * _storm_rng.randf_range(-0.9, 0.9)
		pts.append(base + jitter)
	pts.append(bottom)
	for i in range(pts.size() - 1):
		var a := pts[i]
		var b := pts[i + 1]
		var w := lerpf(0.18, 0.055, float(i) / float(segs))
		_add_bolt_quad(st, a, b, right * w)
		if i > 2 and i < segs - 4 and _storm_rng.randf() < 0.28:
			var side_sign := -1.0 if _storm_rng.randf() < 0.5 else 1.0
			var b1 := b + right * (side_sign * _storm_rng.randf_range(1.6, 3.2)) + Vector3.DOWN * _storm_rng.randf_range(2.2, 4.0)
			var b2 := b1 + right * (side_sign * _storm_rng.randf_range(1.2, 2.8)) + Vector3.DOWN * _storm_rng.randf_range(2.4, 4.4)
			var b3 := b2 + right * (side_sign * _storm_rng.randf_range(0.6, 2.2)) + Vector3.DOWN * _storm_rng.randf_range(2.0, 3.8)
			_add_bolt_quad(st, b, b1, right * (w * 0.62))
			_add_bolt_quad(st, b1, b2, right * (w * 0.44))
			_add_bolt_quad(st, b2, b3, right * (w * 0.25))
	_bolt_mesh.mesh = st.commit()

func _add_bolt_quad(st: SurfaceTool, a: Vector3, b: Vector3, half_side: Vector3) -> void:
	st.add_vertex(a - half_side)
	st.add_vertex(a + half_side)
	st.add_vertex(b + half_side)
	st.add_vertex(a - half_side)
	st.add_vertex(b + half_side)
	st.add_vertex(b - half_side)

func _apply_weather_lighting() -> void:
	var flash_glow := clampf(lightning_flash, 0.0, 2.2)
	if sky_shader != null:
		sky_shader.set_shader_parameter("lightning", flash_glow)
	if moon != null and sky != null:
		moon.light_color = _base_moon_color.lerp(Color("#d8e8ff"), clampf(flash_glow * 0.68, 0.0, 1.0))
		moon.light_energy = _base_moon_energy + flash_glow * 1.45
		sky.ambient_light_energy = _base_ambient_energy + flash_glow * 0.28
		sky.fog_light_color = _base_fog_color.lerp(Color("#4f6992"), clampf(flash_glow * 0.44, 0.0, 1.0))
		sky.fog_density = _base_fog_density + storm_intensity * 0.015
	if ground_material != null:
		ground_material.set_shader_parameter("edge_fog_color", _base_fog_color)
	if _bolt_mesh != null and _bolt_mat != null:
		var bolt_alpha := clampf((lightning_flash - 0.18) * 1.25, 0.0, 1.0)
		_bolt_mesh.visible = bolt_alpha > 0.04 and storm_intensity > 0.15
		_bolt_mat.albedo_color.a = bolt_alpha

func _update_weather(delta: float) -> void:
	_weather_clock += delta
	if storm_remaining > 0.0:
		storm_remaining = maxf(0.0, storm_remaining - delta)
	else:
		storm_cooldown -= delta
		if storm_cooldown <= 0.0:
			_start_intense_storm()
	var target_storm := 1.0 if storm_remaining > 0.0 else 0.0
	var ramp_rate := 0.55 if target_storm > storm_intensity else 0.28
	storm_intensity = move_toward(storm_intensity, target_storm, delta * ramp_rate)

	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	var session := get_parent()
	var eli: Node3D = session.get("eli") as Node3D if session != null else null
	var player_in_bunker := eli != null and _is_inside_bunker(eli.global_position)
	var cam_in_bunker := cam == null or _is_inside_bunker(cam.global_position)
	var outside_weather := cam != null and not player_in_bunker and not cam_in_bunker
	if cam != null and weather_rig != null:
		weather_rig.global_position = cam.global_position + Vector3(0.0, 3.6, 0.0)
	if rain_particles != null:
		rain_particles.emitting = outside_weather
		rain_particles.speed_scale = lerpf(1.0, 1.45, storm_intensity)
		rain_particles.amount_ratio = lerpf(0.75, 1.0, storm_intensity)
	if _rain_shader_mat != null:
		_rain_shader_mat.set_shader_parameter("wind_tilt", lerpf(0.08, 0.24, storm_intensity))
		_rain_shader_mat.set_shader_parameter("tint_color", Color(0.78, 0.86, 0.97, lerpf(0.42, 0.68, storm_intensity)))
	if storm_rain_particles != null:
		storm_rain_particles.emitting = outside_weather and storm_intensity > 0.04
		storm_rain_particles.amount_ratio = clampf(storm_intensity, 0.0, 1.0)
	if snow_particles != null:
		snow_particles.emitting = outside_weather and storm_intensity < 0.55
	if rain_audio != null:
		var target_rain_db := lerpf(-26.5, -12.0, storm_intensity) if outside_weather else lerpf(-58.0, -40.0, storm_intensity)
		rain_audio.volume_db = lerpf(rain_audio.volume_db, target_rain_db, minf(1.0, delta * 3.8))

	lightning_timer -= delta
	if lightning_timer <= 0.0:
		var is_storm := storm_remaining > 0.0 or storm_intensity > 0.25
		lightning_timer = _storm_rng.randf_range(1.9, 4.6) if is_storm else _storm_rng.randf_range(15.0, 34.0)
		lightning_flash = _storm_rng.randf_range(1.50, 2.10) if is_storm else 0.85
		_lightning_pulses = _storm_rng.randi_range(1, 3) if is_storm else 0
		_lightning_pulse_timer = _storm_rng.randf_range(0.09, 0.18)
		thunder_delay = _storm_rng.randf_range(0.06, 0.48) if is_storm else _storm_rng.randf_range(0.75, 2.1)
		if is_storm:
			var bolt_anchor := eli.global_position if eli != null else Vector3.ZERO
			_rebuild_lightning_bolt(bolt_anchor)
	elif _lightning_pulses > 0:
		_lightning_pulse_timer -= delta
		if _lightning_pulse_timer <= 0.0:
			_lightning_pulses -= 1
			_lightning_pulse_timer = _storm_rng.randf_range(0.08, 0.17)
			lightning_flash = maxf(lightning_flash, _storm_rng.randf_range(1.25, 2.05))
	elif lightning_flash > 0.0:
		var decay := 3.2 if (storm_remaining > 0.0 or storm_intensity > 0.25) else 4.2
		lightning_flash = maxf(0.0, lightning_flash - delta * decay)
	if thunder_delay > 0.0:
		thunder_delay -= delta
		if thunder_delay <= 0.0 and thunder_audio != null:
			var base_vol := lerpf(-14.0, -1.5, storm_intensity)
			thunder_audio.volume_db = base_vol if outside_weather else base_vol - 12.0
			thunder_audio.pitch_scale = _storm_rng.randf_range(0.72, 0.94) if storm_intensity > 0.35 else _storm_rng.randf_range(0.84, 1.06)
			thunder_audio.play()
			if storm_intensity > 0.65 and eli != null:
				alert_wildlife(eli.global_position, 26.0)
	_apply_weather_lighting()

func _build_distant_fire() -> void:
	var at := Vector3(DISTANT_FIRE.x, surface_height(DISTANT_FIRE.x, DISTANT_FIRE.y), DISTANT_FIRE.y)
	var site := Node3D.new()
	site.name = "DistantCampfire"
	site.position = at
	site.add_to_group("fire_sources")
	site.set_meta("fire_radius", 1.65)
	site.set_meta("fire_active", true)
	add_child(site)
	for i in range(8):
		var ang := TAU * float(i) / 8.0
		var stone := round_piece(Vector3(cos(ang) * 0.68, 0.06, sin(ang) * 0.68), Vector3(0.30, 0.16, 0.28), material.slate, site)
		stone.rotation.y = ang
	for rot in [-0.45, 0.52, 1.55, 2.35]:
		var log_piece := cylinder(Vector3(0.0, 0.14, 0.0), 0.09, 1.05, material.trunk, site)
		log_piece.rotation = Vector3(0.28, rot, PI * 0.42)
	var embers := StandardMaterial3D.new()
	embers.albedo_color = Color("#ff8a2a")
	embers.emission_enabled = true
	embers.emission = Color("#ff5e12")
	embers.emission_energy_multiplier = 4.6
	round_piece(Vector3(0.0, 0.12, 0.0), Vector3(0.72, 0.24, 0.72), embers, site)
	var flame_core_mat := StandardMaterial3D.new()
	flame_core_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	flame_core_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	flame_core_mat.albedo_color = Color(1.0, 0.62, 0.18, 0.88)
	var flame_core := cylinder(Vector3(0.0, 0.52, 0.0), 0.28, 0.88, flame_core_mat, site, 0.04)
	flame_core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	distant_fire_light = OmniLight3D.new()
	distant_fire_light.position = Vector3(0.0, 1.35, 0.0)
	distant_fire_light.light_color = Color("#ff832c")
	distant_fire_light.light_energy = 5.4
	distant_fire_light.omni_range = 30.0
	distant_fire_light.omni_attenuation = 1.15
	site.add_child(distant_fire_light)

	var flame_proc := ParticleProcessMaterial.new()
	flame_proc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	flame_proc.emission_sphere_radius = 0.34
	flame_proc.direction = Vector3(0.0, 1.0, 0.0)
	flame_proc.spread = 18.0
	flame_proc.initial_velocity_min = 1.1
	flame_proc.initial_velocity_max = 2.4
	flame_proc.gravity = Vector3(0.14, 0.75, 0.08)
	var flame_mat := StandardMaterial3D.new()
	flame_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	flame_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	flame_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	flame_mat.albedo_texture = _soft_dot_texture()
	flame_mat.albedo_color = Color(1.0, 0.60, 0.18, 0.92)
	flame_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	var flame_quad := QuadMesh.new()
	flame_quad.size = Vector2(0.62, 0.74)
	flame_quad.material = flame_mat
	var flame_particles := GPUParticles3D.new()
	flame_particles.amount = 34
	flame_particles.lifetime = 1.3
	flame_particles.preprocess = 0.6
	flame_particles.visibility_aabb = AABB(Vector3(-5, -1, -5), Vector3(10, 10, 10))
	flame_particles.process_material = flame_proc
	flame_particles.draw_pass_1 = flame_quad
	site.add_child(flame_particles)

	var smoke_proc := ParticleProcessMaterial.new()
	smoke_proc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	smoke_proc.emission_sphere_radius = 0.35
	smoke_proc.direction = Vector3(0.08, 1.0, 0.05)
	smoke_proc.spread = 14.0
	smoke_proc.initial_velocity_min = 0.9
	smoke_proc.initial_velocity_max = 1.6
	smoke_proc.gravity = Vector3(0.05, 0.18, 0.0)
	var smoke_mat := StandardMaterial3D.new()
	smoke_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	smoke_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	smoke_mat.albedo_texture = _soft_dot_texture()
	smoke_mat.albedo_color = Color(0.62, 0.64, 0.68, 0.22)
	smoke_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	var smoke_quad := QuadMesh.new()
	smoke_quad.size = Vector2(1.25, 1.25)
	smoke_quad.material = smoke_mat
	var smoke_particles := GPUParticles3D.new()
	smoke_particles.amount = 18
	smoke_particles.lifetime = 4.2
	smoke_particles.preprocess = 1.5
	smoke_particles.position = Vector3(0.0, 0.75, 0.0)
	smoke_particles.visibility_aabb = AABB(Vector3(-7, -1, -7), Vector3(14, 14, 14))
	smoke_particles.process_material = smoke_proc
	smoke_particles.draw_pass_1 = smoke_quad
	site.add_child(smoke_particles)

func _update_distant_fire(_delta: float) -> void:
	if distant_fire_light == null:
		return
	var flicker := 0.80 + 0.22 * sin(_weather_clock * 7.3) + 0.12 * sin(_weather_clock * 13.7 + 1.1)
	distant_fire_light.light_energy = 5.4 * flicker

func _soft_dot_texture() -> ImageTexture:
	var img := Image.create_empty(32, 32, false, Image.FORMAT_RGBA8)
	for y in range(32):
		for x in range(32):
			var d := Vector2(x - 15.5, y - 15.5).length() / 15.5
			var a := clampf(1.0 - smoothstep(0.15, 1.0, d), 0.0, 1.0)
			img.set_pixel(x, y, Color(1.0, 1.0, 1.0, a * a))
	return ImageTexture.create_from_image(img)

func _rain_drop_texture() -> ImageTexture:
	var w := 24
	var h := 48
	var img := Image.create_empty(w, h, false, Image.FORMAT_RGBA8)
	for y in range(h):
		var v := float(y) / float(h - 1) # 0 = top tail, 1 = bottom droplet tip
		# Teardrop envelope: soft rounded bead near v=0.78, tapering gently toward top tail v=0.05
		var tip := 1.0 - smoothstep(0.76, 0.98, v)
		var tail := smoothstep(0.02, 0.78, v)
		var profile := lerpf(0.22, 0.95, smoothstep(0.08, 0.78, v)) * tip
		var half_w := maxf(0.08, profile)
		for x in range(w):
			var u := (float(x) - (w - 1) * 0.5) / ((w - 1) * 0.5)
			var rx := absf(u) / half_w
			var radial := 1.0 - smoothstep(0.10, 1.0, rx)
			var alpha := clampf(radial * tail * tip, 0.0, 1.0)
			img.set_pixel(x, y, Color(1.0, 1.0, 1.0, pow(alpha, 1.15)))
	return ImageTexture.create_from_image(img)

func _rain_sample() -> AudioStreamWAV:
	const SAMPLE_RATE := 16000
	var count := SAMPLE_RATE * 2
	var bytes := PackedByteArray()
	bytes.resize(count * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	var smooth := 0.0
	for i in range(count):
		var n := rng.randf_range(-1.0, 1.0)
		smooth = lerpf(smooth, n, 0.18)
		var drizzle := smooth * 0.55 + (n - smooth) * 0.15
		bytes.encode_s16(i * 2, int(clampf(drizzle, -1.0, 1.0) * 18000.0))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = SAMPLE_RATE
	stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	stream.loop_end = count
	stream.data = bytes
	return stream

func _thunder_sample() -> AudioStreamWAV:
	const SAMPLE_RATE := 16000
	const DURATION := 3.6
	var count := int(SAMPLE_RATE * DURATION)
	var bytes := PackedByteArray()
	bytes.resize(count * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 919
	var low := 0.0
	var rumble := 0.0
	for i in range(count):
		var t := float(i) / SAMPLE_RATE
		var n := rng.randf_range(-1.0, 1.0)
		low = lerpf(low, n, 0.042)
		rumble = lerpf(rumble, n, 0.015)
		var sharp_crack := (n * 0.55 + low * 1.4) * exp(-t * 9.5) * 0.92
		var roll := (low * 1.6 + rumble * 2.1 + sin(TAU * 36.0 * t) * 0.22) * exp(-maxf(0.0, t - 0.18) * 1.15)
		var env := minf(1.0, t * 28.0) * exp(-t * 0.52)
		var wave := (sharp_crack + roll * 0.85) * env
		bytes.encode_s16(i * 2, int(clampf(wave, -1.0, 1.0) * 31000.0))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = SAMPLE_RATE
	stream.data = bytes
	return stream

# --- Roadblocks, electric utility network & roadside props -------------------

func _build_roadblocks() -> void:
	var root := Node3D.new()
	root.name = "Roadblocks"
	add_child(root)
	var hazard_mat := make_material(Color("#d96b27"))
	var stripe_mat := make_material(Color("#f4892a"))
	stripe_mat.emission_enabled = true
	stripe_mat.emission = Color("#ff5b1c")
	stripe_mat.emission_energy_multiplier = 2.1

	var specs := [
		{"pos": Vector2(-3.0, -142.0), "yaw": 0.0, "kind": "highway", "title": "ROAD CLOSED"},
		{"pos": Vector2(-92.0, -66.5), "yaw": 1.52, "kind": "logs", "title": "TIMBER SLIDE"},
		{"pos": Vector2(94.0, -67.5), "yaw": 1.58, "kind": "highway", "title": "BRIDGE OUT"},
		{"pos": Vector2(-68.0, -12.0), "yaw": -0.18, "kind": "logs", "title": "BLOCKED TRAIL"},
		{"pos": Vector2(66.0, -142.0), "yaw": 0.52, "kind": "rocks", "title": "ROCKSLIDE"},
		{"pos": Vector2(-235.0, -75.0), "yaw": 1.48, "kind": "highway", "title": "WEST CHECKPOINT"},
		{"pos": Vector2(248.0, -81.0), "yaw": 1.62, "kind": "logs", "title": "WASHED BRIDGE"},
		{"pos": Vector2(-14.0, -342.0), "yaw": 0.05, "kind": "highway", "title": "QUARANTINE LINE"},
		{"pos": Vector2(182.0, -330.0), "yaw": 1.54, "kind": "rocks", "title": "NORTH ROCKSLIDE"},
	]
	for spec in specs:
		var pt: Vector2 = spec.pos
		_roadblocks.append(pt)
		var base_y := surface_height(pt.x, pt.y)
		var site := Node3D.new()
		site.position = Vector3(pt.x, base_y, pt.y)
		site.rotation.y = spec.yaw
		root.add_child(site)
		for dx in [-2.1, 0.0, 2.1]:
			box(Vector3(dx, 0.44, 0.0), Vector3(1.85, 0.88, 0.54), material.concrete, site, true)
		box(Vector3(-1.1, 0.56, 0.72), Vector3(1.6, 0.14, 0.09), hazard_mat, site, true)
		box(Vector3(1.2, 0.65, 0.68), Vector3(0.09, 1.30, 0.09), material.wood, site)
		box(Vector3(1.2, 1.38, 0.68), Vector3(0.22, 0.20, 0.22), stripe_mat, site)
		var beacon := OmniLight3D.new()
		beacon.position = Vector3(1.2, 1.52, 0.68)
		beacon.light_color = Color("#ff6a26")
		beacon.light_energy = 2.6
		beacon.omni_range = 10.0
		site.add_child(beacon)
		_hazard_lights.append(beacon)
		_sign(spec.title, Vector3(-1.1, 0.56, 0.78), 0.0, 24, site)
		if spec.kind == "highway":
			for bx in [-2.9, 2.8, 3.3]:
				cylinder(Vector3(bx, 0.46, 0.45), 0.29, 0.92, material.rust, site)
				var drum_body := StaticBody3D.new()
				var drum_col := CollisionShape3D.new()
				var cyl := CylinderShape3D.new()
				cyl.radius = 0.29
				cyl.height = 0.92
				drum_col.shape = cyl
				drum_col.position = Vector3(bx, 0.46, 0.45)
				drum_body.add_child(drum_col)
				site.add_child(drum_body)
			_place_wreck(OVERGROWN_WRECK if pt.x > 0.0 else RUST_WRECK, pt + Vector2(0.4, -1.6), spec.yaw + 0.52, Vector3(2.1, 1.35, 4.35))
		elif spec.kind == "logs":
			for ly in [0.24, 0.64]:
				var fallen := cylinder(Vector3(0.0, ly, -0.9), 0.25, 6.2, material.trunk, site, 0.21)
				fallen.rotation = Vector3(0.05, 0.14 * (1.0 if ly > 0.4 else -1.0), PI * 0.5)
				box(Vector3(0.0, ly, -0.9), Vector3(6.2, 0.48, 0.50), material.trunk, site, true).hide()
		else:
			for rx in [-2.2, -0.6, 0.9, 2.3]:
				round_piece(Vector3(rx, 0.42, -0.8), Vector3(1.5, 0.95, 1.4), material.slate, site)
				box(Vector3(rx, 0.42, -0.8), Vector3(1.3, 0.85, 1.2), material.slate, site, true).hide()

func _build_electric_network() -> void:
	var net := Node3D.new()
	net.name = "ElectricNetwork"
	add_child(net)
	var wire_mat := make_material(Color("#15171a"))
	wire_mat.roughness = 0.72
	wire_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var spark_mat := make_material(Color("#9be0ff"))
	spark_mat.emission_enabled = true
	spark_mat.emission = Color("#74c9ff")
	spark_mat.emission_energy_multiplier = 4.5

	var chains := [
		[
			{"pos": Vector2(4.8, -26.8), "broken": false, "yaw": PI * 0.5, "spark": false},
			{"pos": Vector2(6.2, -46.0), "broken": false, "yaw": PI * 0.5, "spark": false},
			{"pos": Vector2(6.2, -62.2), "broken": false, "yaw": PI * 0.5, "spark": false},
			{"pos": Vector2(5.8, -86.0), "broken": true, "yaw": PI * 0.46, "tilt": Vector2(0.36, 0.18), "spark": true},
			{"pos": Vector2(4.6, -110.0), "broken": false, "yaw": PI * 0.5, "spark": false},
			{"pos": Vector2(4.0, -134.0), "broken": true, "yaw": PI * 0.5, "snapped": true, "spark": false},
			{"pos": Vector2(1.8, -195.0), "broken": false, "yaw": PI * 0.5, "spark": false},
			{"pos": Vector2(-2.0, -255.0), "broken": false, "yaw": PI * 0.5, "spark": false},
			{"pos": Vector2(-6.0, -320.0), "broken": true, "yaw": PI * 0.48, "tilt": Vector2(0.28, -0.22), "spark": true},
			{"pos": Vector2(-2.2, -395.0), "broken": false, "yaw": PI * 0.5, "spark": false},
			{"pos": Vector2(5.2, -475.0), "broken": true, "yaw": PI * 0.5, "snapped": true, "spark": false},
		],
		[
			{"pos": Vector2(6.2, -62.2), "broken": false, "yaw": 0.0, "skip_post": true},
			{"pos": Vector2(-18.0, -61.5), "broken": false, "yaw": 0.0, "spark": false},
			{"pos": Vector2(-42.0, -61.5), "broken": false, "yaw": 0.0, "spark": false},
			{"pos": Vector2(-70.0, -60.5), "broken": true, "yaw": 0.0, "tilt": Vector2(-0.18, 0.44), "spark": true},
			{"pos": Vector2(-88.0, -60.0), "broken": true, "yaw": 0.0, "snapped": true, "spark": false},
			{"pos": Vector2(-155.0, -61.5), "broken": false, "yaw": 0.0, "spark": false},
			{"pos": Vector2(-220.0, -68.8), "broken": false, "yaw": 0.0, "spark": false},
			{"pos": Vector2(-290.0, -64.8), "broken": true, "yaw": 0.0, "tilt": Vector2(0.22, 0.30), "spark": true},
			{"pos": Vector2(-345.0, -61.0), "broken": false, "yaw": 0.0, "spark": false},
		],
		[
			{"pos": Vector2(6.2, -62.2), "broken": false, "yaw": 0.0, "skip_post": true},
			{"pos": Vector2(26.0, -62.2), "broken": false, "yaw": 0.0, "spark": false},
			{"pos": Vector2(50.0, -62.2), "broken": false, "yaw": 0.0, "spark": false},
			{"pos": Vector2(74.0, -62.2), "broken": true, "yaw": 0.0, "tilt": Vector2(0.32, -0.22), "spark": false},
			{"pos": Vector2(92.0, -61.0), "broken": false, "yaw": 0.0, "spark": false},
			{"pos": Vector2(165.0, -64.5), "broken": false, "yaw": 0.0, "spark": false},
			{"pos": Vector2(235.0, -75.0), "broken": true, "yaw": 0.0, "tilt": Vector2(-0.28, 0.25), "spark": true},
			{"pos": Vector2(315.0, -67.4), "broken": false, "yaw": 0.0, "spark": false},
		],
		[
			{"pos": Vector2(-6.0, -320.0), "broken": false, "yaw": 0.0, "skip_post": true},
			{"pos": Vector2(-95.0, -332.0), "broken": false, "yaw": 0.0, "spark": false},
			{"pos": Vector2(-175.0, -338.0), "broken": false, "yaw": 0.0, "spark": false},
			{"pos": Vector2(-265.0, -328.0), "broken": true, "yaw": 0.0, "tilt": Vector2(0.26, 0.34), "spark": false},
		],
	]

	for chain in chains:
		var prev_insulators: Array[Vector3] = []
		var prev_broken := false
		for spec in chain:
			var pt: Vector2 = spec.pos
			var broken: bool = spec.get("broken", false)
			var anchors: Array[Vector3] = []
			if spec.get("skip_post", false):
				var y0 := surface_height(pt.x, pt.y)
				anchors = _pole_insulator_points(Vector3(pt.x, y0, pt.y), spec.yaw, 7.2)
			else:
				_pole_records.append({"pos": pt, "broken": broken})
				anchors = _spawn_utility_pole(spec, net, spark_mat)
			if not prev_insulators.is_empty():
				if broken or prev_broken:
					if spec.get("snapped", false):
						for i in range(prev_insulators.size()):
							var ground_drop := Vector3(pt.x + (i - 1) * 0.7, surface_height(pt.x, pt.y) + 0.15, pt.y)
							_wire_span(prev_insulators[i], ground_drop, 0.9, wire_mat, net)
					else:
						for i in range(mini(prev_insulators.size(), anchors.size())):
							_wire_span(prev_insulators[i], anchors[i], 1.65, wire_mat, net)
				else:
					for i in range(mini(prev_insulators.size(), anchors.size())):
						_wire_span(prev_insulators[i], anchors[i], 0.85, wire_mat, net)
			prev_insulators = anchors
			prev_broken = broken

func _pole_insulator_points(base: Vector3, yaw: float, height: float) -> Array[Vector3]:
	var arm_basis := Basis(Vector3.UP, yaw)
	var top := base + Vector3.UP * (height - 0.35)
	var pts: Array[Vector3] = []
	for offset in [-0.95, 0.0, 0.95]:
		pts.append(top + arm_basis * Vector3(offset, 0.16, 0.0))
	return pts

func _spawn_utility_pole(spec: Dictionary, parent: Node3D, spark_mat: Material) -> Array[Vector3]:
	var pt: Vector2 = spec.pos
	var yaw: float = spec.get("yaw", 0.0)
	var broken: bool = spec.get("broken", false)
	var snapped: bool = spec.get("snapped", false)
	var base := Vector3(pt.x, surface_height(pt.x, pt.y), pt.y)
	var pole := Node3D.new()
	pole.position = base
	pole.rotation.y = yaw
	parent.add_child(pole)

	var body := StaticBody3D.new()
	var col := CollisionShape3D.new()
	var shape := CylinderShape3D.new()
	shape.radius = 0.19
	shape.height = 3.2 if snapped else 7.2
	col.shape = shape
	col.position.y = shape.height * 0.5
	body.add_child(col)
	pole.add_child(body)

	var tilt_vec: Vector2 = spec.get("tilt", Vector2.ZERO)
	if snapped:
		cylinder(Vector3(0, 1.55, 0), 0.19, 3.1, material.trunk, pole, 0.16)
		var fallen := Node3D.new()
		fallen.position = Vector3(1.6, 0.22, 0.9)
		fallen.rotation = Vector3(0.06, 0.42, PI * 0.48)
		pole.add_child(fallen)
		cylinder(Vector3(0, 1.8, 0), 0.15, 3.6, material.trunk, fallen, 0.12)
		box(Vector3(0, 3.4, 0), Vector3(2.2, 0.12, 0.14), material.wood, fallen)
		return _pole_insulator_points(base + Vector3(1.6, 0.22, 0.9), yaw + 0.42, 0.35)

	var pivot := Node3D.new()
	pivot.rotation = Vector3(tilt_vec.x, 0.0, tilt_vec.y)
	pole.add_child(pivot)
	var height := 7.2
	cylinder(Vector3(0, height * 0.5, 0), 0.19, height, material.trunk, pivot, 0.13)
	box(Vector3(0, height - 0.35, 0), Vector3(2.25, 0.13, 0.14), material.wood, pivot)
	for side in [-1.0, 1.0]:
		var brace := box(Vector3(side * 0.36, height - 0.58, 0), Vector3(0.75, 0.04, 0.04), material.steel, pivot)
		brace.rotation.z = side * 0.65
	for offset in [-0.95, 0.0, 0.95]:
		cylinder(Vector3(offset, height - 0.21, 0), 0.045, 0.14, material.slate, pivot)

	var arm_dir := 1.0 if pt.x < 0.0 else -1.0
	box(Vector3(arm_dir * 0.55, height - 0.95, 0), Vector3(1.15, 0.06, 0.06), material.steel, pivot)
	_spawn_lantern_mesh(Vector3(arm_dir * 1.02, height - 1.08, 0), 0.0 if arm_dir > 0.0 else PI, 0.42, 85.0, pivot)
	if not broken:
		var lamp := OmniLight3D.new()
		lamp.position = Vector3(arm_dir * 1.12, height - 1.18, 0)
		lamp.light_color = Color("#ffbf70")
		lamp.light_energy = 2.8
		lamp.omni_range = 15.0
		lamp.omni_attenuation = 1.25
		pivot.add_child(lamp)
		if spec.get("transformer", false) or int(absf(pt.x)) % 4 == 0:
			cylinder(Vector3(-arm_dir * 0.32, height - 1.8, 0), 0.24, 0.72, material.steel, pivot)
	elif spec.get("spark", false):
		var spark := OmniLight3D.new()
		spark.position = Vector3(0.6, 1.4, 0.4)
		spark.light_color = Color("#8ed6ff")
		spark.light_energy = 0.0
		spark.omni_range = 9.0
		pivot.add_child(spark)
		var orb := round_piece(Vector3(0.6, 1.4, 0.4), Vector3(0.14, 0.14, 0.14), spark_mat, pivot)
		_spark_lights.append({"light": spark, "orb": orb, "phase": randf() * 10.0, "next": randf_range(0.5, 2.5), "flash": 0.0})

	var world_anchors: Array[Vector3] = []
	var xform := Transform3D(Basis(Vector3.UP, yaw) * Basis.from_euler(pivot.rotation), base)
	for offset in [-0.95, 0.0, 0.95]:
		world_anchors.append(xform * Vector3(offset, height - 0.18, 0.0))
	return world_anchors

func _wire_span(from: Vector3, to: Vector3, sag: float, mat: Material, parent: Node3D) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var steps := 8
	var span_dir := (to - from)
	span_dir.y = 0.0
	var side := span_dir.normalized().cross(Vector3.UP) * 0.018
	if side.length_squared() < 0.00001:
		side = Vector3(0.018, 0.0, 0.0)
	var prev_a := from - side
	var prev_b := from + side
	for i in range(1, steps + 1):
		var t := float(i) / float(steps)
		var pt := from.lerp(to, t) - Vector3.UP * (sag * 4.0 * t * (1.0 - t))
		var cur_a := pt - side
		var cur_b := pt + side
		st.add_vertex(prev_a)
		st.add_vertex(prev_b)
		st.add_vertex(cur_b)
		st.add_vertex(prev_a)
		st.add_vertex(cur_b)
		st.add_vertex(cur_a)
		prev_a = cur_a
		prev_b = cur_b
	st.generate_normals()
	var wire := MeshInstance3D.new()
	wire.mesh = st.commit()
	wire.material_override = mat
	wire.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(wire)

func _update_electric_fx(delta: float) -> void:
	for i in range(_hazard_lights.size()):
		var h: OmniLight3D = _hazard_lights[i]
		if is_instance_valid(h):
			var pulse := 0.5 + 0.5 * sin(_weather_clock * 4.8 + float(i) * 1.7)
			h.light_energy = 0.8 + pulse * 2.8
	for entry in _spark_lights:
		var sp: OmniLight3D = entry.light
		var orb: Node3D = entry.orb
		entry.next -= delta
		if entry.next <= 0.0:
			entry.next = randf_range(0.6, 3.2)
			entry.flash = 0.22
		entry.flash = maxf(0.0, entry.flash - delta)
		var flash_val: float = float(entry.flash)
		var burst: float = flash_val / 0.22
		var phase_val: float = float(entry.phase)
		var flicker: float = burst * (0.5 + 0.5 * sin(_weather_clock * 55.0 + phase_val))
		if is_instance_valid(sp):
			sp.light_energy = flicker * 4.8
		if is_instance_valid(orb):
			orb.visible = flicker > 0.15

func _build_random_objects() -> void:
	var props := Node3D.new()
	props.name = "RoadsideProps"
	add_child(props)

	for wreck_spec in [
		{"asset": OVERGROWN_WRECK, "pos": Vector2(-28.0, -72.8), "yaw": 0.42},
		{"asset": RUST_WRECK, "pos": Vector2(40.0, -64.2), "yaw": -2.45},
		{"asset": OVERGROWN_WRECK, "pos": Vector2(-6.5, -104.0), "yaw": 1.15},
		{"asset": RUST_WRECK, "pos": Vector2(-77.0, -24.0), "yaw": -0.62},
		{"asset": OVERGROWN_WRECK, "pos": Vector2(-165.0, -71.0), "yaw": 1.38},
		{"asset": RUST_WRECK, "pos": Vector2(180.0, -74.0), "yaw": -1.25},
		{"asset": OVERGROWN_WRECK, "pos": Vector2(-12.0, -280.0), "yaw": 0.72},
		{"asset": RUST_WRECK, "pos": Vector2(-190.0, -342.0), "yaw": -2.10},
		{"asset": OVERGROWN_WRECK, "pos": Vector2(215.0, -255.0), "yaw": 0.94},
	]:
		_place_wreck(wreck_spec.asset, wreck_spec.pos, wreck_spec.yaw, Vector3(2.2, 1.35, 4.4))

	var cp_base := Vector3(-9.5, surface_height(-9.5, -59.5), -59.5)
	var cp := Node3D.new()
	cp.position = cp_base
	cp.rotation.y = 0.25
	props.add_child(cp)
	box(Vector3(0, 1.45, -1.1), Vector3(3.2, 2.9, 0.18), material.wood, cp, true)
	for sx in [-1.5, 1.5]:
		box(Vector3(sx, 1.45, 0.0), Vector3(0.18, 2.9, 2.2), material.wood, cp, true)
	var cp_roof := box(Vector3(0, 2.98, 0.05), Vector3(3.6, 0.14, 2.6), material.rust, cp, true)
	cp_roof.rotation.x = 0.12
	box(Vector3(-0.6, 0.45, -0.35), Vector3(1.1, 0.85, 0.7), material.wood, cp, true)
	cylinder(Vector3(2.1, 0.46, 0.4), 0.29, 0.92, material.rust, cp)
	_sign("CHECKPOINT 07", Vector3(0.0, 2.52, 1.18), 0.0, 20, cp)
	_cache_displays[&"checkpoint_cache"] = _ammo_carton(cp_base + Vector3(0.55, 0.12, 0.35))
	_cache_collected[&"checkpoint_cache"] = false

	var log_base := Vector3(-77.5, surface_height(-77.5, -34.0), -34.0)
	for lx in [-0.45, 0.0, 0.45]:
		var timber := cylinder(log_base + Vector3(lx, 0.24, 0.0), 0.22, 4.2, material.trunk, props, 0.20)
		timber.rotation = Vector3(PI * 0.5, 0.35, 0.0)
	box(log_base + Vector3(1.6, 0.45, 0.6), Vector3(0.95, 0.9, 0.95), material.wood, props, true)
	_sign("TIMBER DEPOT", log_base + Vector3(1.6, 1.25, 0.6), 0.7, 24, props)
	_cache_displays[&"logging_cache"] = _ammo_carton(log_base + Vector3(1.6, 0.98, 0.6))
	_cache_collected[&"logging_cache"] = false

	# Three distant 10x territory supply outposts (North Relay, West Outpost, East Lookout).
	for camp in [
		{"id": &"north_relay_cache", "pos": Vector2(-18.0, -326.0), "title": "NORTH RELAY", "yaw": 0.15},
		{"id": &"west_outpost_cache", "pos": Vector2(-228.0, -68.0), "title": "WEST OUTPOST", "yaw": 1.45},
		{"id": &"east_tower_cache", "pos": Vector2(232.0, -88.0), "title": "EAST LOOKOUT", "yaw": -1.35},
	]:
		var cpos := Vector3(camp.pos.x, surface_height(camp.pos.x, camp.pos.y), camp.pos.y)
		var out_node := Node3D.new()
		out_node.position = cpos
		out_node.rotation.y = camp.yaw
		props.add_child(out_node)
		box(Vector3(0.0, 0.45, 0.0), Vector3(1.05, 0.90, 0.95), material.wood, out_node, true)
		cylinder(Vector3(1.4, 0.46, 0.2), 0.29, 0.92, material.rust, out_node)
		box(Vector3(1.4, 0.46, 0.2), Vector3(0.55, 0.92, 0.55), material.rust, out_node, true).hide()
		_lamp(Vector3(-1.1, 1.85, 0.0), Color("#ffb868"), 9.0, 0.0, out_node)
		box(Vector3(-1.1, 0.95, 0.0), Vector3(0.14, 1.9, 0.14), material.wood, out_node, true)
		_sign(camp.title, Vector3(0.0, 1.32, 0.45), 0.0, 22, out_node)
		_cache_displays[camp.id] = _ammo_carton(cpos + Vector3(0.0, 0.98, 0.0))
		_cache_collected[camp.id] = false

	for sp in [
		{"pos": Vector2(-5.2, -62.5), "yaw": 0.45, "text": "HWY 7  <->  NORTH RIDGE"},
		{"pos": Vector2(5.4, -33.0), "yaw": -0.35, "text": "SHELTER 07  ->"},
		{"pos": Vector2(-53.5, -63.0), "yaw": 0.25, "text": "LOGGING TRAIL"},
		{"pos": Vector2(-8.0, -334.0), "yaw": 0.20, "text": "BELTWAY 14  <->  QUARANTINE"},
		{"pos": Vector2(-218.0, -69.5), "yaw": 1.40, "text": "WEST VALLEY PASS"},
		{"pos": Vector2(226.0, -74.5), "yaw": -1.35, "text": "EAST TIMBER BRIDGE"},
		{"pos": Vector2(-4.5, -540.0), "yaw": 0.15, "text": "NORTH PASS -> OBSERVATORY"},
	]:
		var sy := surface_height(sp.pos.x, sp.pos.y)
		var post := Vector3(sp.pos.x, sy, sp.pos.y)
		box(post + Vector3(0, 1.05, 0), Vector3(0.11, 2.1, 0.11), material.wood, props, true)
		var board := box(post + Vector3(0, 1.88, 0), Vector3(1.9, 0.34, 0.06), material.steel, props)
		board.rotation.y = sp.yaw
		_sign(sp.text, post + Vector3(0, 1.88, 0) + Basis(Vector3.UP, sp.yaw) * Vector3(0, 0, 0.04), sp.yaw, 20, props)

	var rng := RandomNumberGenerator.new()
	rng.seed = 808
	for _i in range(160):
		var at := Vector2(rng.randf_range(-375.0, 375.0), rng.randf_range(-555.0, 72.0))
		if absf(at.x) < 17.5 and at.y > -29.0 and at.y < 11.0:
			continue
		if SOIL_TERRAIN.road_distance(at) < 3.6:
			continue
		var y := surface_height(at.x, at.y)
		var kind := rng.randi_range(0, 3)
		if kind == 0:
			var barrel := cylinder(Vector3(at.x, y + (0.46 if rng.randf() > 0.3 else 0.29), at.y), 0.29, 0.92, material.rust if rng.randf() > 0.3 else material.blue, props)
			barrel.visibility_range_end = 110.0
			if barrel.position.y < y + 0.35:
				barrel.rotation = Vector3(PI * 0.5, rng.randf() * TAU, 0.0)
			box(Vector3(at.x, y + 0.38, at.y), Vector3(0.55, 0.76, 0.55), material.rust, props, true).hide()
		elif kind == 1:
			var crate := box(Vector3(at.x, y + 0.36, at.y), Vector3(rng.randf_range(0.65, 1.15), 0.72, rng.randf_range(0.65, 1.15)), material.wood, props, true)
			crate.rotation.y = rng.randf() * TAU
			crate.visibility_range_end = 110.0
		elif kind == 2:
			var block := box(Vector3(at.x, y + 0.32, at.y), Vector3(1.45, 0.64, 0.52), material.concrete, props, true)
			block.rotation.y = rng.randf() * TAU
			block.visibility_range_end = 110.0
		else:
			var stump := cylinder(Vector3(at.x, y + 0.32, at.y), 0.28, 0.64, material.trunk, props, 0.24)
			stump.visibility_range_end = 110.0
			box(Vector3(at.x, y + 0.32, at.y), Vector3(0.52, 0.64, 0.52), material.trunk, props, true).hide()

func _build_wildlife() -> void:
	var holder := Node3D.new()
	holder.name = "BlackpineWildlife"
	add_child(holder)

	var rng := RandomNumberGenerator.new()
	rng.seed = 909
	var animal_spawns := [
		{"species": "deer", "pos": Vector2(-18.0, -48.0)},
		{"species": "deer", "pos": Vector2(-21.5, -51.0)},
		{"species": "stag", "pos": Vector2(28.0, -52.0)},
		{"species": "fox", "pos": Vector2(-34.0, -38.0)},
		{"species": "lynx", "pos": Vector2(44.0, -88.0)},
		{"species": "wolf", "pos": Vector2(-46.0, -96.0)},
		{"species": "wolf", "pos": Vector2(-50.0, -92.0)},
		{"species": "deer", "pos": Vector2(68.0, -108.0)},
		{"species": "stag", "pos": Vector2(-78.0, -118.0)},
		{"species": "stray", "pos": Vector2(-14.0, -78.0)},
		{"species": "raccoon", "pos": Vector2(18.0, -124.0)},
		{"species": "deer", "pos": Vector2(82.0, -34.0)},
		{"species": "wolf", "pos": Vector2(56.0, -148.0)},
		{"species": "stray", "pos": Vector2(-84.0, -28.0)},
		{"species": "stag", "pos": Vector2(-26.0, -152.0)},
		{"species": "lynx", "pos": Vector2(22.0, -42.0)},
		# Expanded 10x territory wildlife
		{"species": "stag", "pos": Vector2(-160.0, -180.0)},
		{"species": "deer", "pos": Vector2(-175.0, -186.0)},
		{"species": "wolf", "pos": Vector2(-240.0, -95.0)},
		{"species": "wolf", "pos": Vector2(-248.0, -101.0)},
		{"species": "lynx", "pos": Vector2(-290.0, -240.0)},
		{"species": "raccoon", "pos": Vector2(-140.0, -35.0)},
		{"species": "deer", "pos": Vector2(-315.0, -410.0)},
		{"species": "stag", "pos": Vector2(-180.0, -445.0)},
		{"species": "fox", "pos": Vector2(-60.0, -390.0)},
		{"species": "deer", "pos": Vector2(45.0, -365.0)},
		{"species": "wolf", "pos": Vector2(145.0, -260.0)},
		{"species": "lynx", "pos": Vector2(220.0, -195.0)},
		{"species": "stag", "pos": Vector2(275.0, -310.0)},
		{"species": "deer", "pos": Vector2(190.0, -460.0)},
		{"species": "stray", "pos": Vector2(310.0, -110.0)},
		{"species": "raccoon", "pos": Vector2(125.0, -22.0)},
		{"species": "deer", "pos": Vector2(-95.0, -515.0)},
		{"species": "wolf", "pos": Vector2(85.0, -505.0)},
		{"species": "fox", "pos": Vector2(-255.0, 22.0)},
		{"species": "deer", "pos": Vector2(245.0, 18.0)},
		{"species": "tiger", "pos": Vector2(-58.0, -78.0)},
		{"species": "tiger", "pos": Vector2(72.0, -138.0)},
		{"species": "tiger", "pos": Vector2(-210.0, -320.0)},
		{"species": "tiger", "pos": Vector2(240.0, -245.0)},
		{"species": "moose", "pos": Vector2(-92.0, -142.0)},
		{"species": "moose", "pos": Vector2(-260.0, -295.0)},
		{"species": "moose", "pos": Vector2(165.0, -395.0)},
	]
	for spec in animal_spawns:
		var pt: Vector2 = spec.pos
		var animal := WILD_ANIMAL.new()
		animal.species = spec.species
		animal.position = Vector3(pt.x, surface_height(pt.x, pt.y) + 0.04, pt.y)
		animal.rotation.y = rng.randf() * TAU
		holder.add_child(animal)
		_wildlife.append(animal)

	_perch_points.append(Vector3(WATCHTOWER.x - WATCHTOWER_SIZE * 0.5 + 0.1, tower_deck_y + 0.84, WATCHTOWER.y - WATCHTOWER_SIZE * 0.5 + 0.1))
	_perch_points.append(Vector3(-FENCE_HALF_WIDTH, surface_height(-FENCE_HALF_WIDTH, FENCE_LINE) + 2.38, FENCE_LINE))
	_perch_points.append(Vector3(FENCE_HALF_WIDTH, surface_height(FENCE_HALF_WIDTH, FENCE_LINE) + 2.38, FENCE_LINE))
	for pole in _pole_records:
		if not pole.broken:
			var pp: Vector2 = pole.pos
			_perch_points.append(Vector3(pp.x, surface_height(pp.x, pp.y) + 7.12, pp.y))
	for blk in _roadblocks:
		_perch_points.append(Vector3(blk.x - 1.2, surface_height(blk.x - 1.2, blk.y) + 0.92, blk.y))

	for i in range(mini(16, _perch_points.size())):
		var at: Vector3 = _perch_points[i]
		var crow := CROW.new()
		crow.kind = "owl" if (i >= 10 and i % 4 == 0) else "crow"
		holder.add_child(crow)
		crow.setup_perched(at, at)
		_crows.append(crow)

	var soar_specs := [
		{"center": Vector3(0.0, 2.5, -45.0), "kind": "crow"},
		{"center": Vector3(-4.0, 2.5, -72.0), "kind": "crow"},
		{"center": Vector3(17.5, 2.5, -76.0), "kind": "crow"},
		{"center": Vector3(-3.0, 2.5, -142.0), "kind": "crow"},
		{"center": Vector3(-68.0, 2.5, -34.0), "kind": "crow"},
		{"center": Vector3(62.0, 2.5, -68.0), "kind": "crow"},
		{"center": Vector3(13.8, 2.5, -25.5), "kind": "crow"},
		{"center": Vector3(-42.0, 2.5, -108.0), "kind": "eagle"},
		{"center": Vector3(-175.0, 3.0, -240.0), "kind": "eagle"},
		{"center": Vector3(-250.0, 3.0, -85.0), "kind": "crow"},
		{"center": Vector3(235.0, 3.0, -90.0), "kind": "crow"},
		{"center": Vector3(-12.0, 3.0, -340.0), "kind": "eagle"},
		{"center": Vector3(165.0, 3.0, -330.0), "kind": "crow"},
		{"center": Vector3(-280.0, 3.0, -450.0), "kind": "eagle"},
		{"center": Vector3(260.0, 3.0, -440.0), "kind": "crow"},
	]
	for s_spec in soar_specs:
		var crow := CROW.new()
		crow.kind = s_spec.kind
		holder.add_child(crow)
		var r := rng.randf_range(12.0, 24.0)
		var alt := rng.randf_range(12.0, 22.0)
		crow.setup_soaring(s_spec.center, r, alt)
		_crows.append(crow)

func _update_wildlife(delta: float) -> void:
	var session := get_parent()
	if session == null:
		return
	var eli: Node3D = session.get("eli") as Node3D
	var cruiser: Node3D = session.get("cruiser") as Node3D
	var player_pos := eli.global_position if is_instance_valid(eli) else Vector3.ZERO
	var car_pos := cruiser.global_position if is_instance_valid(cruiser) else Vector3.INF
	var sneaking := Input.is_action_pressed("sneak")
	var zombies_arr: Array = session.get("zombies") if session.get("zombies") is Array else []
	for i in range(_wildlife.size() - 1, -1, -1):
		var a: Node3D = _wildlife[i]
		if not is_instance_valid(a):
			_wildlife.remove_at(i)
			continue
		a.call("step", delta, player_pos, car_pos, self, sneaking, zombies_arr)
	for i in range(_crows.size() - 1, -1, -1):
		var c: Node3D = _crows[i]
		if not is_instance_valid(c):
			_crows.remove_at(i)
			continue
		c.call("step", delta, player_pos, car_pos, self)

func _build_sanctuary_pen() -> void:
	var pen := Node3D.new()
	pen.name = "SanctuaryPen"
	add_child(pen)
	var center := Vector2(-6.0, -16.0)
	var gy := surface_height(center.x, center.y)
	# Cozy low timber fence enclosure (leaves open entry facing east toward the hatch)
	for z_off: float in [-2.2, 2.2]:
		for x_off: float in [-2.0, 0.0]:
			var px: float = center.x + x_off
			var pz: float = center.y + z_off
			var py: float = surface_height(px, pz)
			box(Vector3(px, py + 0.42, pz), Vector3(0.10, 0.84, 0.10), material.wood, pen)
		var rail_y: float = surface_height(center.x - 1.0, center.y + z_off)
		box(Vector3(center.x - 1.0, rail_y + 0.58, center.y + z_off), Vector3(2.2, 0.08, 0.08), material.wood, pen)
		box(Vector3(center.x - 1.0, rail_y + 0.28, center.y + z_off), Vector3(2.2, 0.08, 0.08), material.wood, pen)
	var west_y := surface_height(center.x - 2.2, center.y)
	box(Vector3(center.x - 2.2, west_y + 0.58, center.y), Vector3(0.08, 0.08, 4.4), material.wood, pen)
	box(Vector3(center.x - 2.2, west_y + 0.28, center.y), Vector3(0.08, 0.08, 4.4), material.wood, pen)
	# Bedding straw patch & water/care bowl
	box(Vector3(center.x - 0.9, gy + 0.03, center.y - 0.5), Vector3(2.4, 0.06, 2.6), material.tan, pen)
	cylinder(Vector3(center.x + 0.2, gy + 0.12, center.y + 0.5), 0.34, 0.20, material.blue, pen)
	_lamp(Vector3(center.x - 2.0, gy + 1.45, center.y + 2.0), Color("#ffd28e"), 6.2, 0.0, pen)

func _build_rescue_animals() -> void:
	var holder := Node3D.new()
	holder.name = "RescueAnimals"
	add_child(holder)
	var specs := [
		{"id": "fox", "name": "Pip", "pos": Vector2(-32.0, -76.0), "sanctuary": Vector2(-7.2, -16.8)},
		{"id": "deer", "name": "Willow", "pos": Vector2(-68.0, -44.0), "sanctuary": Vector2(-5.2, -16.9)},
		{"id": "owl", "name": "Barnaby", "pos": Vector2(28.0, -48.0), "sanctuary": Vector2(-6.5, -14.8)},
		{"id": "shepherd", "name": "Max", "pos": Vector2(48.0, -68.0), "sanctuary": Vector2(-4.5, -15.1)},
		{"id": "tiger", "name": "Raja", "pos": Vector2(-38.0, -128.0), "sanctuary": Vector2(-6.1, -16.1)},
	]
	for spec in specs:
		var r := RESCUE_ANIMAL.new()
		r.animal_id = spec.id
		r.display_name = spec.name
		var pt: Vector2 = spec.pos
		r.rescue_pos = Vector3(pt.x, surface_height(pt.x, pt.y) + 0.04, pt.y)
		var sp: Vector2 = spec.sanctuary
		r.sanctuary_pos = Vector3(sp.x, surface_height(sp.x, sp.y) + 0.04, sp.y)
		r.position = r.rescue_pos
		holder.add_child(r)
		_rescue_animals.append(r)
	# Place two jammed wrecked vehicles flanking Max (shepherd) so he is visibly stuck between them!
	_place_wreck(OVERGROWN_WRECK, Vector2(46.25, -68.2), 0.14, Vector3(2.15, 1.35, 4.35))
	_place_wreck(RUST_WRECK, Vector2(49.75, -67.8), -0.18, Vector3(1.85, 1.28, 4.24))

func _build_clues() -> void:
	var holder := Node3D.new()
	holder.name = "DetectiveClues"
	add_child(holder)
	var specs := [
		{"id": "radio_tape", "pos": Vector3(11.3, 0.96, -4.85), "uv": false, "color": Color("#e8b86b")},
		{"id": "uv_manifest", "pos": Vector3(-10.6, surface_height(-10.6, -23.5) + 0.25, -23.5), "uv": true, "color": Color("#8b6cff")},
		{"id": "checkpoint_log", "pos": Vector3(-10.1, surface_height(-10.1, -59.8) + 0.92, -59.8), "uv": false, "color": Color("#e8b86b")},
		{"id": "relay_sample", "pos": Vector3(-18.0, surface_height(-18.0, -326.0) + 1.05, -326.0), "uv": false, "color": Color("#6ee0cc")},
		{"id": "campfire_notes", "pos": Vector3(16.1, surface_height(16.1, -74.6) + 0.24, -74.6), "uv": true, "color": Color("#8b6cff")},
		{"id": "west_recording", "pos": Vector3(-228.0, surface_height(-228.0, -68.0) + 1.05, -68.0), "uv": false, "color": Color("#e8b86b")},
	]
	for spec in specs:
		var node := Node3D.new()
		node.name = "Clue_" + spec.id
		node.position = spec.pos
		holder.add_child(node)
		var paper_mat := make_material(Color("#e8dec6") if not spec.uv else Color("#cfc5e8"))
		paper_mat.emission_enabled = true
		paper_mat.emission = spec.color
		paper_mat.emission_energy_multiplier = 0.65 if not spec.uv else 0.35
		box(Vector3.ZERO, Vector3(0.28, 0.04, 0.22), paper_mat, node)
		var badge := round_piece(Vector3(0.0, 0.14, 0.0), Vector3(0.11, 0.11, 0.11), paper_mat, node)
		badge.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if spec.uv:
			var uv_mat := StandardMaterial3D.new()
			uv_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			uv_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			uv_mat.albedo_color = Color(0.55, 0.36, 1.0, 0.20)
			var ring := MeshInstance3D.new()
			var torus := TorusMesh.new()
			torus.inner_radius = 0.35
			torus.outer_radius = 0.44
			ring.mesh = torus
			ring.material_override = uv_mat
			ring.position.y = 0.05
			ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			node.add_child(ring)
			_uv_decals.append(ring)
		_clue_nodes[spec.id] = node

func _update_clues_and_rescues(delta: float) -> void:
	var session := get_parent()
	if session == null:
		return
	var eli = session.get("eli")
	var player_pos: Vector3 = eli.global_position if is_instance_valid(eli) else Vector3.ZERO
	for r in _rescue_animals:
		if is_instance_valid(r):
			r.step(delta, player_pos)
	var uv_active: bool = eli != null and bool(eli.get("torch")) and bool(eli.get("uv_mode"))
	for d in _uv_decals:
		if is_instance_valid(d) and d.material_override is StandardMaterial3D:
			var mat := d.material_override as StandardMaterial3D
			var near := player_pos.distance_to(d.global_position) < 16.0
			mat.albedo_color.a = 0.88 if (uv_active and near) else 0.16

func mark_clue_collected(cid: String) -> void:
	var node: Node3D = _clue_nodes.get(cid)
	if is_instance_valid(node):
		node.visible = false

func nearest_discovery_target(from: Vector3, session) -> Dictionary:
	var best_pos := Vector3.INF
	var best_label := ""
	var best_dist := INF
	if session != null and session.investigation != null:
		for cid: String in _clue_nodes:
			if not bool(session.investigation.clues.get(cid, {}).get("found", false)):
				var cn: Node3D = _clue_nodes[cid]
				if is_instance_valid(cn):
					var d := from.distance_to(cn.global_position)
					if d < best_dist:
						best_dist = d
						best_pos = cn.global_position
						best_label = str(session.investigation.clues[cid].title)
	for r in _rescue_animals:
		if is_instance_valid(r) and not r.rescued:
			var d := from.distance_to(r.global_position)
			if d < best_dist:
				best_dist = d
				best_pos = r.global_position
				best_label = "%s (needs rescue)" % r.display_name
	if best_pos == Vector3.INF:
		return {}
	return {"pos": best_pos, "label": best_label, "dist": best_dist}

func is_in_cover(at: Vector3) -> bool:
	if not is_outdoors(at):
		return false
	var p2 := Vector2(at.x, at.z)
	for s in _shrub_positions:
		if p2.distance_squared_to(s) < 6.25:
			return true
	return false

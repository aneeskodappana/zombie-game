extends World
## Frozen Mountain Observatory (Level 2): snowy alpine ridge north of Blackpine,
## featuring the Observatory Dome, research beacon, alpine wildlife, and storm snow.

const WILD_ANIMAL := preload("res://actors/wildlife/wild_animal.gd")
const CROW := preload("res://actors/wildlife/crow.gd")
const SKY_TEX := preload("res://art/realistic/blackpine-sky.png")

const DOME_POS := Vector2(0.0, -112.0)
const CABIN_POS := Vector2(-22.0, -28.0)
const RETURN_PASS := Vector2(0.0, 26.0)
const BEACON_POS := Vector2(0.0, -112.0)

var _wildlife: Array[Node3D] = []
var _birds: Array[Node3D] = []
var _snow: GPUParticles3D
var _sky_env: Environment
var _moon: DirectionalLight3D
var _beacon_activated := false
var _beacon_light: OmniLight3D
var _snow_mat: StandardMaterial3D
var _rock_mat: StandardMaterial3D
var _wood_mat: StandardMaterial3D
var _steel_mat: StandardMaterial3D
var _dome_mat: StandardMaterial3D
var _road_mat: StandardMaterial3D
var _pine_mat: StandardMaterial3D

func build() -> void:
	_make_materials()
	_build_sky_and_light()
	_build_terrain()
	_build_observatory_dome()
	_build_ranger_cabin()
	_build_trees_and_rocks()
	_build_return_signpost()
	_build_snow_particles()
	_build_wildlife()
	_snap_scene_markers()

func _snap_scene_markers() -> void:
	for name_str in ["PlayerStart", "VehicleStart", "CompanionStart"]:
		var m := get_node_or_null(name_str) as Node3D
		if m != null:
			m.position.y = surface_height(m.position.x, m.position.z) + 0.15
	for holder_name in ["WaveSites", "Stations"]:
		var holder := get_node_or_null(holder_name)
		if holder != null:
			for c in holder.get_children():
				if c is Node3D:
					var n := c as Node3D
					n.position.y = surface_height(n.position.x, n.position.z) + (0.85 if holder_name == "Stations" else 0.15)

func surface_height(x: float, z: float) -> float:
	# Gentle ridge climbing north toward the observatory plateau.
	var climb := clampf(-z / 130.0, -0.15, 1.0) * 6.5
	var road_t := smoothstep(3.8, 12.0, absf(x))
	var ridge := (sin(x * 0.045) * 1.15 + cos(z * 0.04) * 0.95) * road_t
	var plateau_flatten := 1.0 - smoothstep(14.0, 26.0, Vector2(x - DOME_POS.x, z - DOME_POS.y).length())
	var cabin_flatten := 1.0 - smoothstep(8.0, 16.0, Vector2(x - CABIN_POS.x, z - CABIN_POS.y).length())
	var h := climb + ridge * (1.0 - maxf(plateau_flatten, cabin_flatten))
	return h

func is_outdoors(at: Vector3) -> bool:
	# Inside Ranger Cabin or Observatory Dome counts as sheltered.
	var in_cabin := absf(at.x - CABIN_POS.x) < 4.5 and absf(at.z - CABIN_POS.y) < 4.5
	var in_dome := Vector2(at.x - DOME_POS.x, at.z - DOME_POS.y).length() < 8.4
	return not (in_cabin or in_dome)

func is_exposed(at: Vector3) -> bool:
	return is_outdoors(at)

func get_weather_label() -> String:
	return "SNOWFALL"

func set_time_of_day(minutes: float) -> void:
	if _moon == null or _sky_env == null:
		return
	var day_t := clampf(sin(clampf((minutes - 360.0) / 840.0, 0.0, 1.0) * PI), 0.0, 1.0)
	_moon.light_energy = lerpf(0.62, 1.35, day_t)
	_moon.light_color = Color("#9eb9e4").lerp(Color("#f4f6fc"), day_t)
	_sky_env.ambient_light_energy = lerpf(0.32, 0.65, day_t)
	_sky_env.fog_light_color = Color("#162130").lerp(Color("#7b8fa8"), day_t)

func step(delta: float) -> void:
	super.step(delta)
	var session := get_parent()
	if session == null:
		return
	var eli: Node3D = session.get("eli") as Node3D
	var cruiser: Node3D = session.get("cruiser") as Node3D
	var player_pos := eli.global_position if is_instance_valid(eli) else Vector3.ZERO
	var car_pos := cruiser.global_position if is_instance_valid(cruiser) else Vector3.INF
	var sneaking := Input.is_action_pressed("sneak")
	var zombies_arr: Array = session.get("zombies") if session.get("zombies") is Array else []
	if _snow != null and is_instance_valid(eli):
		_snow.global_position = eli.global_position + Vector3(0.0, 7.5, 0.0)
		_snow.emitting = is_outdoors(eli.global_position)
	if _beacon_light != null and _beacon_activated:
		_beacon_light.light_energy = 3.2 + sin(Time.get_ticks_msec() * 0.005) * 1.1
	for i in range(_wildlife.size() - 1, -1, -1):
		var a: Node3D = _wildlife[i]
		if not is_instance_valid(a):
			_wildlife.remove_at(i)
			continue
		a.call("step", delta, player_pos, car_pos, self, sneaking, zombies_arr)
	for i in range(_birds.size() - 1, -1, -1):
		var b: Node3D = _birds[i]
		if not is_instance_valid(b):
			_birds.remove_at(i)
			continue
		b.call("step", delta, player_pos, car_pos, self)

func alert_wildlife(source: Vector3, radius := 36.0) -> void:
	for a in _wildlife:
		if is_instance_valid(a):
			a.call("startle_from", source, radius)
	for b in _birds:
		if is_instance_valid(b):
			b.call("startle", source, radius + 8.0)

func dynamic_points(session) -> Dictionary:
	var pts := {}
	pts[&"travel_blackpine"] = Vector3(RETURN_PASS.x, surface_height(RETURN_PASS.x, RETURN_PASS.y) + 1.0, RETURN_PASS.y)
	pts[&"observatory_beacon"] = Vector3(BEACON_POS.x, surface_height(BEACON_POS.x, BEACON_POS.y) + 1.1, BEACON_POS.y)
	if session != null and is_instance_valid(session.dog) and not session.dog.dead:
		pts[&"companion_care"] = session.dog.global_position + Vector3.UP * 0.55
	return pts

func prompt_for(id: StringName, _session) -> String:
	if id == &"travel_blackpine":
		return "E  Drive south back to Blackpine Ridge"
	if id == &"observatory_beacon":
		return "Observatory Telemetry Online (Transmitting)" if _beacon_activated else "E  Activate Observatory Research Beacon"
	if id == &"companion_care":
		return "E  Comfort & feed Scout     H  Follow / Wait"
	return ""

func try_interact(id: StringName, session) -> bool:
	if id == &"travel_blackpine":
		session.switch_world("res://worlds/blackpine/blackpine.tscn", "Returned to Blackpine Ridge.")
		return true
	if id == &"companion_care":
		session.interact_dog()
		return true
	if id == &"observatory_beacon":
		if _beacon_activated:
			session.rules.say("Observatory beacon is broadcasting Safe Haven coordinates.")
		else:
			_beacon_activated = true
			session.investigation.salvage += 35
			session.rules.say("Beacon active! Safe Haven relay transmitted (+35 Salvage).")
		return true
	return false

func objective_target(_session) -> Vector3:
	if not _beacon_activated:
		return Vector3(BEACON_POS.x, surface_height(BEACON_POS.x, BEACON_POS.y) + 1.5, BEACON_POS.y)
	return Vector3(RETURN_PASS.x, surface_height(RETURN_PASS.x, RETURN_PASS.y) + 1.2, RETURN_PASS.y)

func objective_name(_session) -> String:
	return "Observatory Research Beacon" if not _beacon_activated else "South Pass to Blackpine Ridge"

func get_minimap_data() -> Dictionary:
	var live_animals: Array[Vector2] = []
	for a in _wildlife:
		if is_instance_valid(a) and not a.get("dead"):
			live_animals.append(Vector2(a.global_position.x, a.global_position.z))
	return {
		"paved_roads": [[Vector2(0.0, 40.0), Vector2(0.0, -104.0)]],
		"soil_roads": [[Vector2(0.0, -28.0), CABIN_POS]],
		"fence_half_w": 0.0,
		"fence_line": 0.0,
		"gate_width": 0.0,
		"gate_open": true,
		"watchtower": DOME_POS,
		"fire": CABIN_POS,
		"wildlife": live_animals,
	}

func _make_materials() -> void:
	_snow_mat = StandardMaterial3D.new()
	_snow_mat.albedo_color = Color("#cad5e2")
	_snow_mat.roughness = 0.92

	_rock_mat = StandardMaterial3D.new()
	_rock_mat.albedo_color = Color("#4a515c")
	_rock_mat.roughness = 0.94

	_wood_mat = StandardMaterial3D.new()
	_wood_mat.albedo_color = Color("#5a412d")
	_wood_mat.roughness = 0.88

	_steel_mat = StandardMaterial3D.new()
	_steel_mat.albedo_color = Color("#4e5964")
	_steel_mat.metallic = 0.58
	_steel_mat.roughness = 0.48

	_dome_mat = StandardMaterial3D.new()
	_dome_mat.albedo_color = Color("#cfd6df")
	_dome_mat.metallic = 0.35
	_dome_mat.roughness = 0.42

	_road_mat = StandardMaterial3D.new()
	_road_mat.albedo_color = Color("#58616c")
	_road_mat.roughness = 0.90

	_pine_mat = StandardMaterial3D.new()
	_pine_mat.albedo_color = Color("#253c2e")
	_pine_mat.roughness = 0.92

func _build_sky_and_light() -> void:
	var sky_mat := PanoramaSkyMaterial.new()
	sky_mat.panorama = SKY_TEX
	var sky_res := Sky.new()
	sky_res.sky_material = sky_mat
	_sky_env = Environment.new()
	_sky_env.background_mode = Environment.BG_SKY
	_sky_env.sky = sky_res
	_sky_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_sky_env.ambient_light_color = Color("#5c7089")
	_sky_env.ambient_light_energy = 0.42
	_sky_env.fog_enabled = true
	_sky_env.fog_light_color = Color("#243347")
	_sky_env.fog_density = 0.011
	var we := WorldEnvironment.new()
	we.environment = _sky_env
	add_child(we)

	_moon = DirectionalLight3D.new()
	_moon.rotation_degrees = Vector3(-42.0, 28.0, 0.0)
	_moon.light_color = Color("#b8cdec")
	_moon.light_energy = 0.92
	_moon.shadow_enabled = true
	add_child(_moon)

func _build_terrain() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	const STEP := 6.0
	const HALF := 162.0
	var count := int((HALF * 2.0) / STEP)
	for gz in range(count):
		for gx in range(count):
			var x0 := -HALF + float(gx) * STEP
			var z0 := -HALF - 40.0 + float(gz) * STEP
			var x1 := x0 + STEP
			var z1 := z0 + STEP
			var p00 := Vector3(x0, surface_height(x0, z0), z0)
			var p10 := Vector3(x1, surface_height(x1, z0), z0)
			var p01 := Vector3(x0, surface_height(x0, z1), z1)
			var p11 := Vector3(x1, surface_height(x1, z1), z1)
			for tri: Array in [[p00, p10, p11], [p00, p11, p01]]:
				for v: Vector3 in tri:
					st.set_color(Color("#7a8492") if absf(v.x) < 3.6 else Color("#cfd9e6"))
					st.add_vertex(v)
	st.generate_normals()
	var terrain_mesh := st.commit()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.94
	var body := StaticBody3D.new()
	body.name = "AlpineTerrain"
	body.collision_layer = Layers.WORLD | Layers.SOLID
	body.add_to_group("soft_ground")
	var mi := MeshInstance3D.new()
	mi.mesh = terrain_mesh
	mi.material_override = mat
	body.add_child(mi)
	var col := CollisionShape3D.new()
	col.shape = terrain_mesh.create_trimesh_shape()
	body.add_child(col)
	add_child(body)

func _build_observatory_dome() -> void:
	var gy := surface_height(DOME_POS.x, DOME_POS.y)
	var holder := Node3D.new()
	holder.name = "ObservatoryDome"
	holder.position = Vector3(DOME_POS.x, gy, DOME_POS.y)
	add_child(holder)

	# Concrete foundation pad
	_box(Vector3(0, 0.20, 0), Vector3(19.0, 0.40, 19.0), _rock_mat, holder, true)
	# Ring wall segments leaving south doorway open (z > 6)
	for i in range(12):
		var a := TAU * float(i) / 12.0
		if sin(a) > 0.78:
			continue
		var wx := cos(a) * 8.2
		var wz := sin(a) * 8.2
		var wall := _box(Vector3(wx, 2.4, wz), Vector3(1.1, 4.4, 4.4), _dome_mat, holder, true)
		wall.rotation.y = -a
	# Upper dome cap
	var dome := MeshInstance3D.new()
	var sph := SphereMesh.new()
	sph.radius = 8.4
	sph.height = 9.0
	dome.mesh = sph
	dome.material_override = _dome_mat
	dome.position = Vector3(0, 4.6, 0)
	holder.add_child(dome)

	# Research console & glowing beacon
	_box(Vector3(0, 0.85, 0), Vector3(1.6, 1.1, 1.0), _steel_mat, holder, true)
	_beacon_light = OmniLight3D.new()
	_beacon_light.position = Vector3(0, 2.2, 0)
	_beacon_light.light_color = Color("#6de6d8")
	_beacon_light.light_energy = 2.0
	_beacon_light.omni_range = 14.0
	holder.add_child(_beacon_light)

func _build_ranger_cabin() -> void:
	var gy := surface_height(CABIN_POS.x, CABIN_POS.y)
	var cabin := Node3D.new()
	cabin.name = "RangerCabin"
	cabin.position = Vector3(CABIN_POS.x, gy, CABIN_POS.y)
	add_child(cabin)
	_box(Vector3(0, 0.15, 0), Vector3(9.4, 0.30, 9.4), _wood_mat, cabin, true)
	_box(Vector3(0, 2.0, -4.4), Vector3(9.0, 3.6, 0.30), _wood_mat, cabin, true)
	_box(Vector3(-4.4, 2.0, 0), Vector3(0.30, 3.6, 9.0), _wood_mat, cabin, true)
	_box(Vector3(4.4, 2.0, 0), Vector3(0.30, 3.6, 9.0), _wood_mat, cabin, true)
	_box(Vector3(-2.6, 2.0, 4.4), Vector3(3.6, 3.6, 0.30), _wood_mat, cabin, true)
	_box(Vector3(2.6, 2.0, 4.4), Vector3(3.6, 3.6, 0.30), _wood_mat, cabin, true)
	_box(Vector3(0, 3.225, 4.4), Vector3(1.60, 1.15, 0.30), _wood_mat, cabin, true)
	_box(Vector3(0, 4.0, 0), Vector3(9.8, 0.35, 9.8), _steel_mat, cabin, true)
	var cabin_door: Node3D = HINGED_DOOR.new()
	cabin_door.name = "door_ranger_cabin"
	cabin_door.position = Vector3(0.0, 0.30, 4.4)
	cabin.add_child(cabin_door)
	cabin_door.setup(self, {
		"id": &"door_ranger_cabin",
		"label": "Ranger Cabin door",
		"width": 1.54,
		"height": 2.35,
		"style": "shed",
		"swing_into_neg_z": true,
	}, {"wood": _wood_mat, "hardwood": _wood_mat, "steel": _steel_mat, "brushed_steel": _steel_mat, "rust": _steel_mat})
	register_door(cabin_door)
	var warm := OmniLight3D.new()
	warm.position = Vector3(0, 3.2, 0)
	warm.light_color = Color("#ffbe76")
	warm.light_energy = 2.8
	warm.omni_range = 11.0
	cabin.add_child(warm)

func _build_trees_and_rocks() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 404
	var holder := Node3D.new()
	holder.name = "AlpineForest"
	add_child(holder)
	for _i in range(180):
		var tx := rng.randf_range(-145.0, 145.0)
		var tz := rng.randf_range(-190.0, 35.0)
		if absf(tx) < 7.5:
			continue
		if Vector2(tx - DOME_POS.x, tz - DOME_POS.y).length() < 16.0:
			continue
		if Vector2(tx - CABIN_POS.x, tz - CABIN_POS.y).length() < 10.0:
			continue
		var ty := surface_height(tx, tz)
		if rng.randf() < 0.72:
			var h := rng.randf_range(5.5, 10.5)
			var trunk := MeshInstance3D.new()
			var tc := CylinderMesh.new()
			tc.top_radius = 0.12
			tc.bottom_radius = 0.24
			tc.height = h * 0.45
			trunk.mesh = tc
			trunk.material_override = _wood_mat
			trunk.position = Vector3(tx, ty + tc.height * 0.5, tz)
			holder.add_child(trunk)
			var crown := MeshInstance3D.new()
			var cc := CylinderMesh.new()
			cc.top_radius = 0.05
			cc.bottom_radius = rng.randf_range(1.6, 2.6)
			cc.height = h * 0.75
			crown.mesh = cc
			crown.material_override = _pine_mat
			crown.position = Vector3(tx, ty + h * 0.58, tz)
			holder.add_child(crown)
		else:
			var r := rng.randf_range(0.8, 2.2)
			var rock := _box(Vector3(tx, ty + r * 0.35, tz), Vector3(r * 1.4, r * 0.85, r * 1.2), _rock_mat, holder, true)
			rock.rotation = Vector3(rng.randf_range(-0.2, 0.2), rng.randf() * TAU, rng.randf_range(-0.2, 0.2))

func _build_return_signpost() -> void:
	var gy := surface_height(RETURN_PASS.x, RETURN_PASS.y)
	_box(Vector3(RETURN_PASS.x - 3.6, gy + 1.2, RETURN_PASS.y), Vector3(0.18, 2.4, 0.18), _wood_mat, self, true)
	_box(Vector3(RETURN_PASS.x - 3.6, gy + 2.0, RETURN_PASS.y), Vector3(2.2, 0.55, 0.10), _steel_mat, self)

func _build_snow_particles() -> void:
	_snow = GPUParticles3D.new()
	_snow.amount = 650
	_snow.lifetime = 2.6
	_snow.visibility_aabb = AABB(Vector3(-24, -14, -24), Vector3(48, 24, 48))
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(22.0, 2.0, 22.0)
	pm.direction = Vector3(0.25, -1.0, 0.12)
	pm.initial_velocity_min = 3.2
	pm.initial_velocity_max = 5.4
	pm.gravity = Vector3(0.0, -1.2, 0.0)
	_snow.process_material = pm
	var flake := QuadMesh.new()
	flake.size = Vector2(0.07, 0.07)
	var fmat := StandardMaterial3D.new()
	fmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fmat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	fmat.albedo_color = Color(0.92, 0.96, 1.0, 0.72)
	fmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	flake.material = fmat
	_snow.draw_pass_1 = flake
	add_child(_snow)

func _build_wildlife() -> void:
	var holder := Node3D.new()
	holder.name = "ObservatoryWildlife"
	add_child(holder)
	var spawns := [
		{"species": "tiger", "pos": Vector2(-18.0, -68.0)},
		{"species": "tiger", "pos": Vector2(26.0, -88.0)},
		{"species": "moose", "pos": Vector2(34.0, -45.0)},
		{"species": "wolf", "pos": Vector2(-38.0, -96.0)},
		{"species": "wolf", "pos": Vector2(-42.0, -101.0)},
		{"species": "deer", "pos": Vector2(28.0, -135.0)},
		{"species": "lynx", "pos": Vector2(-28.0, -140.0)},
		{"species": "fox", "pos": Vector2(18.0, -24.0)},
	]
	for spec in spawns:
		var pt: Vector2 = spec.pos
		var a := WILD_ANIMAL.new()
		a.species = spec.species
		a.position = Vector3(pt.x, surface_height(pt.x, pt.y) + 0.05, pt.y)
		holder.add_child(a)
		_wildlife.append(a)
	for center in [Vector3(-24.0, 2.0, -82.0), Vector3(24.0, 2.0, -118.0)]:
		var eagle := CROW.new()
		eagle.kind = "eagle"
		holder.add_child(eagle)
		eagle.setup_soaring(center, 18.0, 16.0)
		_birds.append(eagle)

func _box(pos: Vector3, sz: Vector3, mat: Material, parent: Node3D, solid := false) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = sz
	mi.mesh = b
	mi.material_override = mat
	mi.position = pos
	parent.add_child(mi)
	if solid:
		var sb := StaticBody3D.new()
		sb.collision_layer = Layers.WORLD | Layers.SOLID
		sb.position = pos
		var col := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = sz
		col.shape = bs
		sb.add_child(col)
		parent.add_child(sb)
	return mi

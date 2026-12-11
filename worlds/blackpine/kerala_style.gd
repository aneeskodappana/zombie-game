class_name KeralaStyle
extends RefCounted
## Traditional Kerala (Tharavadu / Nalukettu) architecture, materials, and tropical flora builders.

static func register_materials(world: World) -> void:
	var m: Dictionary = world.get("material")
	var tile_tex := _make_mangalore_tile_textures()
	var lat_tex := _make_laterite_textures()
	var plaster_norm: Texture2D = preload("res://art/realistic/concrete-normal.png")
	var wood_tex: Texture2D = preload("res://art/realistic/wood.png")
	var wood_norm: Texture2D = preload("res://art/realistic/wood-normal.png")
	var concrete_tex: Texture2D = preload("res://art/realistic/concrete.png")

	# Mangalore clay roof tiles
	var terracotta := StandardMaterial3D.new()
	terracotta.albedo_color = Color("#b55033")
	terracotta.albedo_texture = tile_tex.albedo
	terracotta.normal_enabled = true
	terracotta.normal_texture = tile_tex.normal
	terracotta.normal_scale = 0.95
	terracotta.uv1_triplanar = true
	terracotta.uv1_world_triplanar = true
	terracotta.uv1_scale = Vector3.ONE * 0.72
	terracotta.roughness = 0.84
	terracotta.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.terracotta = terracotta

	# Red Kerala laterite stone (Chengaallu)
	var laterite := StandardMaterial3D.new()
	laterite.albedo_color = Color("#9b472d")
	laterite.albedo_texture = lat_tex.albedo
	laterite.normal_enabled = true
	laterite.normal_texture = lat_tex.normal
	laterite.normal_scale = 0.85
	laterite.uv1_triplanar = true
	laterite.uv1_world_triplanar = true
	laterite.uv1_scale = Vector3.ONE * 0.65
	laterite.roughness = 0.92
	m.laterite = laterite

	# Warm whitewashed Kerala lime plaster (Kummayam)
	var lime_plaster: StandardMaterial3D = world.make_material(Color("#ede2ce"), concrete_tex, 0.82, plaster_norm)
	lime_plaster.roughness = 0.86
	m.lime_plaster = lime_plaster

	# Traditional smooth red-oxide / Kaavi floor
	var red_oxide: StandardMaterial3D = world.make_material(Color("#7a3022"), concrete_tex, 0.95, plaster_norm)
	red_oxide.roughness = 0.36
	red_oxide.specular_mode = BaseMaterial3D.SPECULAR_SCHLICK_GGX
	m.red_oxide = red_oxide

	# Warm ochre-terracotta Athangudi tile accent
	var athangudi: StandardMaterial3D = world.make_material(Color("#a86438"), concrete_tex, 1.45, plaster_norm)
	athangudi.roughness = 0.44
	m.athangudi = athangudi

	# Dark polished Kerala teakwood (Thekku)
	var teak: StandardMaterial3D = world.make_material(Color("#4c2a17"), wood_tex, 0.88, wood_norm)
	teak.roughness = 0.56
	m.teak = teak

	# Bell-metal brass (Pithala)
	var brass := StandardMaterial3D.new()
	brass.albedo_color = Color("#d8a33a")
	brass.metallic = 0.86
	brass.roughness = 0.27
	m.brass = brass

	# Dark Kerala charnockite granite rock
	var granite: StandardMaterial3D = world.make_material(Color("#464946"), concrete_tex, 0.70, plaster_norm)
	granite.roughness = 0.88
	m.granite = granite

	# Warm window glow glass
	var warm_glass := StandardMaterial3D.new()
	warm_glass.albedo_color = Color("#ffcf87")
	warm_glass.emission_enabled = true
	warm_glass.emission = Color("#ffa84c")
	warm_glass.emission_energy_multiplier = 0.82
	warm_glass.roughness = 0.25
	m.warm_glass = warm_glass

	# Water surface for well / uruli
	var well_water := StandardMaterial3D.new()
	well_water.albedo_color = Color("#1b413d")
	well_water.roughness = 0.08
	well_water.metallic = 0.12
	m.well_water = well_water

	# Harmonize base world materials to Kerala palette so existing rooms & props blend naturally.
	m.concrete = world.make_material(Color("#b7a790"), concrete_tex, 0.58, plaster_norm)
	m.floor = red_oxide
	m.plaster = lime_plaster
	m.sage_wall = world.make_material(Color("#d8cfb8"), concrete_tex, 0.80, plaster_norm)
	m.wood = world.make_material(Color("#7a4a28"), wood_tex, 0.75, wood_norm)
	m.hardwood = teak
	m.cedar = world.make_material(Color("#8c512a"), wood_tex, 0.95, wood_norm)
	m.cedar.roughness = 0.64
	m.barnwood = world.make_material(Color("#5a3721"), wood_tex, 0.72, wood_norm)
	m.sand = world.make_material(Color("#87462d"), preload("res://art/realistic/soil.png"), 0.56, preload("res://art/realistic/forest-floor-normal.png"))
	m.soil = world.make_material(Color("#4c592e"), preload("res://art/realistic/forest-floor.png"), 0.49, preload("res://art/realistic/forest-floor-normal.png"))
	m.slate = granite
	m.leaves = world.make_material(Color("#2d5e26"))
	m.needles = world.make_material(Color("#244c21"))
	m.trunk = world.make_material(Color("#6b5542"), wood_tex, 1.15, wood_norm)
	m.rust = terracotta
	m.green = world.make_material(Color("#4c7b2c"))
	m.bright_leaf = world.make_material(Color("#769f38"))
	m.tan = world.make_material(Color("#cdb48a"))
	m.rug_warm = world.make_material(Color("#8f3b28"), preload("res://art/realistic/canvas.png"), 1.40, preload("res://art/realistic/canvas-normal.png"))


static func _make_mangalore_tile_textures() -> Dictionary:
	const SIZE := 256
	var alb := Image.create_empty(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	var nrm := Image.create_empty(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	var cols := 8.0
	var rows := 6.0
	for y in range(SIZE):
		var v := float(y) / float(SIZE)
		var row_f := v * rows
		var row_i := floorf(row_f)
		var ry := row_f - row_i
		for x in range(SIZE):
			var u := float(x) / float(SIZE)
			var col_f := u * cols
			var col_i := floorf(col_f)
			var rx := col_f - col_i
			# Curved double-fluted Mangalore tile profile + horizontal course lap.
			var flute := sin(rx * TAU) * 0.45 + sin(rx * TAU * 2.0) * 0.22
			var lap := 1.0 - smoothstep(0.84, 1.0, ry)
			var h := flute * 0.55 + (1.0 - ry) * 0.35 + lap * 0.25
			var tile_hash := fposmod(sin((col_i + 1.0) * 37.2 + (row_i + 1.0) * 91.7) * 43758.54, 1.0)
			var moss := smoothstep(0.68, 0.98, fposmod(sin(u * 19.3 + v * 23.1) * 91.7, 1.0)) * (1.0 - lap * 0.65)
			var base_col := Color(
				clampf(0.80 + (tile_hash - 0.5) * 0.16 - (1.0 - lap) * 0.14 + flute * 0.06, 0.2, 1.0),
				clampf(0.42 + (tile_hash - 0.5) * 0.10 - (1.0 - lap) * 0.10 + moss * 0.16, 0.1, 1.0),
				clampf(0.30 + (tile_hash - 0.5) * 0.08 - (1.0 - lap) * 0.08, 0.08, 1.0),
				1.0
			)
			alb.set_pixel(x, y, base_col)
			# Approximate tangent-space normal from flute + lap slope
			var dh_dx := (cos(rx * TAU) * 0.45 + cos(rx * TAU * 2.0) * 0.44) * 0.85
			var dh_dy := -0.45 - (2.2 if ry > 0.84 else 0.0)
			var n := Vector3(-dh_dx, -dh_dy, 1.0).normalized()
			nrm.set_pixel(x, y, Color(n.x * 0.5 + 0.5, n.y * 0.5 + 0.5, n.z * 0.5 + 0.5, 1.0))
			var _keep_h := h
	alb.generate_mipmaps()
	nrm.generate_mipmaps()
	return {
		"albedo": ImageTexture.create_from_image(alb),
		"normal": ImageTexture.create_from_image(nrm),
	}


static func _make_laterite_textures() -> Dictionary:
	const SIZE := 256
	var alb := Image.create_empty(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	var nrm := Image.create_empty(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	var rows := 6.0
	var cols := 3.0
	for y in range(SIZE):
		var v := float(y) / float(SIZE)
		var row_f := v * rows
		var row_i := floorf(row_f)
		var ry := row_f - row_i
		var stagger := 0.5 if int(row_i) % 2 == 1 else 0.0
		for x in range(SIZE):
			var u := float(x) / float(SIZE)
			var col_f := u * cols + stagger
			var col_i := floorf(col_f)
			var rx := col_f - col_i
			var mortar := (ry < 0.065 or ry > 0.935 or rx < 0.04 or rx > 0.96)
			var bh := fposmod(sin((col_i + 3.0) * 51.7 + (row_i + 7.0) * 113.1) * 43758.54, 1.0)
			var pore := fposmod(sin(u * 97.3 + cos(v * 83.1) * 14.0) * 319.1, 1.0)
			var pit := smoothstep(0.76, 0.97, pore)
			var col: Color
			var nz := 1.0
			var nx := 0.0
			var ny := 0.0
			if mortar:
				col = Color(0.74, 0.67, 0.58, 1.0)
				nz = 0.7
			else:
				var tone := 0.85 + (bh - 0.5) * 0.22 - pit * 0.26
				col = Color(
					clampf(0.84 * tone, 0.2, 1.0),
					clampf(0.45 * tone, 0.1, 1.0),
					clampf(0.30 * tone, 0.08, 1.0),
					1.0
				)
				nx = sin(u * 130.0) * (0.25 + pit * 0.55)
				ny = cos(v * 130.0) * (0.25 + pit * 0.55)
			var n := Vector3(nx, ny, nz).normalized()
			alb.set_pixel(x, y, col)
			nrm.set_pixel(x, y, Color(n.x * 0.5 + 0.5, n.y * 0.5 + 0.5, n.z * 0.5 + 0.5, 1.0))
	alb.generate_mipmaps()
	nrm.generate_mipmaps()
	return {
		"albedo": ImageTexture.create_from_image(alb),
		"normal": ImageTexture.create_from_image(nrm),
	}


static func build_mangalore_gable_roof(
	world: World,
	parent: Node3D,
	eave_center: Vector3,
	width: float,
	depth: float,
	rise: float,
	overhang := 0.65,
	ridge_along_z := true,
	with_mukhappu := true,
	solid := false
) -> Node3D:
	var m: Dictionary = world.get("material")
	var holder := Node3D.new()
	holder.position = eave_center
	parent.add_child(holder)

	var span_w := width + overhang * 2.0
	var span_d := depth + overhang * 2.0

	if ridge_along_z:
		var half_run := span_w * 0.5
		var slope_len := sqrt(half_run * half_run + rise * rise)
		var angle := atan2(rise, half_run)
		for side in [-1.0, 1.0]:
			var slab: MeshInstance3D = world.call("box",
				Vector3(side * half_run * 0.5, rise * 0.5, 0.0),
				Vector3(slope_len + 0.08, 0.12, span_d),
				m.terracotta,
				holder,
				solid
			)
			slab.rotation.z = -side * angle
			# Dark teak eave fascia
			world.call("box", Vector3(side * half_run, 0.0, 0.0), Vector3(0.08, 0.16, span_d + 0.04), m.teak, holder)
		# Terracotta ridge cap + brass end finials
		world.call("cylinder", Vector3(0.0, rise + 0.07, 0.0), 0.13, span_d + 0.12, m.terracotta, holder)
		var ridge_pipe := holder.get_child(holder.get_child_count() - 1) as MeshInstance3D
		ridge_pipe.rotation.x = PI * 0.5
		for gz in [-span_d * 0.5, span_d * 0.5]:
			world.call("cylinder", Vector3(0.0, rise + 0.24, gz), 0.045, 0.34, m.brass, holder, 0.012)
		# Exposed teakwood rafters under eaves
		var rafter_count := maxi(3, int(round(span_d / 1.15)))
		for i in range(rafter_count + 1):
			var rz := -span_d * 0.48 + (span_d * 0.96) * float(i) / float(rafter_count)
			for side in [-1.0, 1.0]:
				var r: MeshInstance3D = world.call("box",
					Vector3(side * half_run * 0.5, rise * 0.5 - 0.09, rz),
					Vector3(slope_len, 0.08, 0.08),
					m.teak,
					holder
				)
				r.rotation.z = -side * angle
		if with_mukhappu:
			for gz in [-depth * 0.5, depth * 0.5]:
				_add_gable_triangle(holder, Vector3(0.0, 0.0, gz), width, rise, 0.16, true, m.lime_plaster)
				# Vertical teak louver slats on gable triangle face
				var slats := maxi(3, int(width / 0.42))
				for s in range(1, slats):
					var t := float(s) / float(slats)
					var sx := lerpf(-width * 0.42, width * 0.42, t)
					var sh := rise * (1.0 - absf(sx) / maxf(0.1, width * 0.5)) * 0.82
					if sh > 0.15:
						world.call("box", Vector3(sx, sh * 0.5, gz + (0.09 if gz > 0.0 else -0.09)), Vector3(0.06, sh, 0.04), m.teak, holder)
	else:
		var half_run := span_d * 0.5
		var slope_len := sqrt(half_run * half_run + rise * rise)
		var angle := atan2(rise, half_run)
		for side in [-1.0, 1.0]:
			var slab: MeshInstance3D = world.call("box",
				Vector3(0.0, rise * 0.5, side * half_run * 0.5),
				Vector3(span_w, 0.12, slope_len + 0.08),
				m.terracotta,
				holder,
				solid
			)
			slab.rotation.x = side * angle
			world.call("box", Vector3(0.0, 0.0, side * half_run), Vector3(span_w + 0.04, 0.16, 0.08), m.teak, holder)
		var ridge: MeshInstance3D = world.call("cylinder", Vector3(0.0, rise + 0.07, 0.0), 0.13, span_w + 0.12, m.terracotta, holder)
		ridge.rotation.z = PI * 0.5
		for gx in [-span_w * 0.5, span_w * 0.5]:
			world.call("cylinder", Vector3(gx, rise + 0.24, 0.0), 0.045, 0.34, m.brass, holder, 0.012)
		var rafter_count := maxi(3, int(round(span_w / 1.15)))
		for i in range(rafter_count + 1):
			var rx := -span_w * 0.48 + (span_w * 0.96) * float(i) / float(rafter_count)
			for side in [-1.0, 1.0]:
				var r: MeshInstance3D = world.call("box",
					Vector3(rx, rise * 0.5 - 0.09, side * half_run * 0.5),
					Vector3(0.08, 0.08, slope_len),
					m.teak,
					holder
				)
				r.rotation.x = side * angle
		if with_mukhappu:
			for gx in [-width * 0.5, width * 0.5]:
				_add_gable_triangle(holder, Vector3(gx, 0.0, 0.0), depth, rise, 0.16, false, m.lime_plaster)
	return holder


static func _add_gable_triangle(parent: Node3D, at: Vector3, span: float, height: float, thickness: float, face_z: bool, mat: Material) -> void:
	var prism := PrismMesh.new()
	prism.size = Vector3(span, height, thickness)
	var mi := MeshInstance3D.new()
	mi.mesh = prism
	mi.material_override = mat
	mi.position = at + Vector3(0.0, height * 0.5, 0.0)
	if not face_z:
		mi.rotation.y = PI * 0.5
	parent.add_child(mi)


static func build_mangalore_hip_roof(
	world: World,
	parent: Node3D,
	eave_center: Vector3,
	width: float,
	depth: float,
	rise: float,
	overhang := 1.15,
	with_dormer := true
) -> Node3D:
	var m: Dictionary = world.get("material")
	var holder := Node3D.new()
	holder.position = eave_center
	parent.add_child(holder)

	var hw := (width + overhang * 2.0) * 0.5
	var hd := (depth + overhang * 2.0) * 0.5
	# Ridge runs along X since main house width (28m) > depth (12m).
	var ridge_half := maxf(1.2, hw - hd * 0.85)

	var c_nw := Vector3(-hw, 0.0, -hd)
	var c_ne := Vector3(hw, 0.0, -hd)
	var c_se := Vector3(hw, 0.0, hd)
	var c_sw := Vector3(-hw, 0.0, hd)
	var r_w := Vector3(-ridge_half, rise, 0.0)
	var r_e := Vector3(ridge_half, rise, 0.0)

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# North slope, South slope, West hip, East hip, and dark underside soffit
	_add_quad_uv(st, c_nw, c_ne, r_e, r_w)
	_add_quad_uv(st, c_se, c_sw, r_w, r_e)
	_add_tri_uv(st, c_sw, c_nw, r_w)
	_add_tri_uv(st, c_ne, c_se, r_e)
	st.generate_normals()
	var roof_mesh := st.commit()
	var roof_mi := MeshInstance3D.new()
	roof_mi.mesh = roof_mesh
	roof_mi.material_override = m.terracotta
	holder.add_child(roof_mi)

	# Dark teak soffit / ceiling board underneath eaves
	world.call("box", Vector3(0.0, 0.04, 0.0), Vector3(hw * 2.0 - 0.16, 0.08, hd * 2.0 - 0.16), m.teak, holder)

	# Eave fascia beams around all 4 sides
	for sz in [-hd, hd]:
		world.call("box", Vector3(0.0, -0.04, sz), Vector3(hw * 2.0 + 0.08, 0.18, 0.09), m.teak, holder)
	for sx in [-hw, hw]:
		world.call("box", Vector3(sx, -0.04, 0.0), Vector3(0.09, 0.18, hd * 2.0 + 0.08), m.teak, holder)

	# Exposed teak eaves rafters sticking out on North & South eaves
	var n_rafters := int(round((hw * 2.0) / 1.35))
	for i in range(n_rafters + 1):
		var rx := lerpf(-hw * 0.94, hw * 0.94, float(i) / float(n_rafters))
		for sz in [-1.0, 1.0]:
			var rf: MeshInstance3D = world.call("box", Vector3(rx, 0.06, sz * (hd - 0.65)), Vector3(0.08, 0.08, 1.45), m.teak, holder)
			rf.rotation.x = sz * atan2(rise, hd)

	# Terracotta ridge cap & hip ridge tiles + brass finials (Thazhikakudam)
	var ridge_bar: MeshInstance3D = world.call("cylinder", Vector3(0.0, rise + 0.06, 0.0), 0.14, ridge_half * 2.0 + 0.22, m.terracotta, holder)
	ridge_bar.rotation.z = PI * 0.5
	for rx in [-ridge_half, ridge_half]:
		world.call("cylinder", Vector3(rx, rise + 0.30, 0.0), 0.055, 0.44, m.brass, holder, 0.012)
		world.call("round_piece", Vector3(rx, rise + 0.14, 0.0), Vector3(0.22, 0.22, 0.22), m.brass, holder)

	# Classic Kerala central Mukhappu gable dormer overlooking front yard (-Z)
	if with_dormer:
		var dormer := build_mangalore_gable_roof(
			world,
			holder,
			Vector3(0.0, rise * 0.32, -hd * 0.45),
			4.6,
			3.8,
			1.85,
			0.45,
			true,
			true,
			false
		)
		# Teak dormer frame
		world.call("box", Vector3(0.0, -0.55, -1.75), Vector3(4.5, 1.15, 0.18), m.lime_plaster, dormer)
		for lx in [-1.4, -0.5, 0.5, 1.4]:
			world.call("box", Vector3(lx, -0.55, -1.85), Vector3(0.12, 0.72, 0.08), m.teak, dormer)

	return holder


static func _add_quad_uv(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	_add_tri_uv(st, a, b, c)
	_add_tri_uv(st, a, c, d)


static func _add_tri_uv(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3) -> void:
	st.set_uv(Vector2(a.x * 0.35, a.z * 0.35))
	st.add_vertex(a)
	st.set_uv(Vector2(b.x * 0.35, b.z * 0.35))
	st.add_vertex(b)
	st.set_uv(Vector2(c.x * 0.35, c.z * 0.35))
	st.add_vertex(c)


static func build_kerala_pillar(world: World, parent: Node3D, base_pos: Vector3, height: float, radius := 0.13, solid := true) -> void:
	var m: Dictionary = world.get("material")
	# Stepped red laterite base block
	var base_h := minf(0.46, height * 0.22)
	world.call("box", base_pos + Vector3(0.0, base_h * 0.5, 0.0), Vector3(radius * 2.8, base_h, radius * 2.8), m.laterite, parent, solid)
	world.call("box", base_pos + Vector3(0.0, base_h + 0.05, 0.0), Vector3(radius * 2.4, 0.10, radius * 2.4), m.teak, parent)
	# Tapered teakwood shaft
	var shaft_h := maxf(0.4, height - base_h - 0.28)
	world.call("cylinder", base_pos + Vector3(0.0, base_h + 0.10 + shaft_h * 0.5, 0.0), radius * 0.92, shaft_h, m.teak, parent, radius * 0.78)
	# Carved corbel capital (Pothika)
	world.call("box", base_pos + Vector3(0.0, height - 0.10, 0.0), Vector3(radius * 3.1, 0.18, radius * 2.3), m.teak, parent)
	if solid:
		var col_box: MeshInstance3D = world.call("box", base_pos + Vector3(0.0, height * 0.5, 0.0), Vector3(radius * 2.2, height, radius * 2.2), m.teak, parent, true)
		col_box.hide()


static func build_kerala_window(world: World, parent: Node3D, pos: Vector3, yaw: float, width := 1.45, height := 1.25) -> Node3D:
	var m: Dictionary = world.get("material")
	var win := Node3D.new()
	win.position = pos
	win.rotation.y = yaw
	parent.add_child(win)
	# Teak outer frame + sill
	world.call("box", Vector3(0.0, -height * 0.5 - 0.04, 0.04), Vector3(width + 0.26, 0.10, 0.24), m.teak, win)
	world.call("box", Vector3(0.0, height * 0.5 + 0.05, 0.03), Vector3(width + 0.22, 0.10, 0.20), m.teak, win)
	for sx in [-width * 0.5 - 0.05, width * 0.5 + 0.05]:
		world.call("box", Vector3(sx, 0.0, 0.02), Vector3(0.10, height + 0.04, 0.18), m.teak, win)
	# Warm glowing inner window pane
	world.call("box", Vector3(0.0, 0.0, -0.02), Vector3(width - 0.06, height - 0.06, 0.04), m.warm_glass, win)
	# Traditional turned wooden window bars (Azhi)
	var bars := maxi(3, int(round(width / 0.22)))
	for i in range(1, bars):
		var bx := lerpf(-width * 0.48, width * 0.48, float(i) / float(bars))
		world.call("cylinder", Vector3(bx, 0.0, 0.03), 0.022, height - 0.04, m.brass if i % 2 == 0 else m.teak, win)
	# Open louvered wooden shutters flanking the frame
	var leaf_w := width * 0.46
	for side in [-1.0, 1.0]:
		var shutter: MeshInstance3D = world.call("box", Vector3(side * (width * 0.5 + leaf_w * 0.42), 0.0, 0.18), Vector3(leaf_w, height - 0.04, 0.05), m.teak, win)
		shutter.rotation.y = -side * 0.92
	return win


static func build_nilavilakku(world: World, parent: Node3D, base_pos: Vector3, scale_f := 1.0, with_light := true) -> Node3D:
	var m: Dictionary = world.get("material")
	var lamp := Node3D.new()
	lamp.position = base_pos
	lamp.scale = Vector3.ONE * scale_f
	parent.add_child(lamp)
	# Tiered brass pedestal + stem + oil bowl + kalasam finial
	world.call("cylinder", Vector3(0.0, 0.04, 0.0), 0.19, 0.08, m.brass, lamp, 0.13)
	world.call("cylinder", Vector3(0.0, 0.34, 0.0), 0.038, 0.54, m.brass, lamp, 0.026)
	world.call("cylinder", Vector3(0.0, 0.38, 0.0), 0.075, 0.05, m.brass, lamp)
	world.call("cylinder", Vector3(0.0, 0.62, 0.0), 0.15, 0.07, m.brass, lamp, 0.18)
	world.call("cylinder", Vector3(0.0, 0.78, 0.0), 0.026, 0.24, m.brass, lamp, 0.008)
	# Warm oil lamp flame dots
	for ang_i in range(4):
		var a := float(ang_i) * PI * 0.5
		world.call("round_piece", Vector3(cos(a) * 0.14, 0.68, sin(a) * 0.14), Vector3(0.045, 0.085, 0.045), m.amber, lamp)
	if with_light:
		var omni := OmniLight3D.new()
		omni.position = Vector3(0.0, 0.76, 0.0)
		omni.light_color = Color("#ffaa48")
		omni.light_energy = 1.25
		omni.omni_range = 5.4
		omni.omni_attenuation = 1.35
		lamp.add_child(omni)
	return lamp


static func build_uruli(world: World, parent: Node3D, base_pos: Vector3, radius := 0.42) -> void:
	var m: Dictionary = world.get("material")
	world.call("cylinder", base_pos + Vector3(0.0, 0.11, 0.0), radius * 0.74, 0.22, m.brass, parent, radius)
	world.call("cylinder", base_pos + Vector3(0.0, 0.21, 0.0), radius * 0.90, 0.02, m.well_water, parent)


static func build_laterite_well(world: World, parent: Node3D, base_pos: Vector3) -> Node3D:
	var m: Dictionary = world.get("material")
	var well := Node3D.new()
	well.position = base_pos
	parent.add_child(well)
	# Octagonal/circular red laterite well parapet (Kinar) + lime plaster top rim
	world.call("cylinder", Vector3(0.0, 0.46, 0.0), 1.12, 0.92, m.laterite, well)
	world.call("cylinder", Vector3(0.0, 0.94, 0.0), 1.18, 0.09, m.lime_plaster, well)
	world.call("cylinder", Vector3(0.0, 0.78, 0.0), 0.88, 0.06, m.well_water, well)
	var well_col: MeshInstance3D = world.call("box", Vector3(0.0, 0.48, 0.0), Vector3(2.1, 0.96, 2.1), m.laterite, well, true)
	well_col.hide()
	# Twin teak posts + crossbeam + pulley + miniature Mangalore tile canopy
	for sx in [-0.92, 0.92]:
		world.call("box", Vector3(sx, 1.55, 0.0), Vector3(0.14, 1.32, 0.14), m.teak, well, true)
	world.call("box", Vector3(0.0, 2.14, 0.0), Vector3(2.05, 0.12, 0.14), m.teak, well)
	var pulley: MeshInstance3D = world.call("cylinder", Vector3(0.0, 1.98, 0.0), 0.16, 0.08, m.brass, well)
	pulley.rotation.x = PI * 0.5
	world.call("cylinder", Vector3(0.0, 1.48, 0.0), 0.014, 1.0, m.tan, well)
	build_mangalore_gable_roof(world, well, Vector3(0.0, 2.20, 0.0), 2.15, 1.65, 0.72, 0.28, true, true, false)
	return well


# ---------------------------------------------------------------------------
# Procedural Tropical Kerala Flora Meshes (for fast MultiMeshInstance3D chunks)
# ---------------------------------------------------------------------------

static func _leaf_material(color: Color, roughness := 0.76) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.albedo_color = color
	mat.roughness = roughness
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	return mat


static func _bark_material(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.albedo_color = color
	mat.roughness = 0.93
	return mat


static func make_coconut_palm_mesh(variant_idx: int) -> Dictionary:
	# Multi-surface ArrayMesh: surface 0 = ringed curved trunk + coconuts, surface 1 = arched pinnate fronds.
	var rng := RandomNumberGenerator.new()
	rng.seed = 9001 + variant_idx * 137

	var trunk_st := SurfaceTool.new()
	trunk_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var frond_st := SurfaceTool.new()
	frond_st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var total_h: float = [9.6, 8.2, 6.8][variant_idx % 3]
	var curve_x: float = [1.45, -1.15, 0.85][variant_idx % 3]
	var curve_z: float = [0.65, 0.95, -0.75][variant_idx % 3]
	var segs := 11
	var sides := 7
	var r_base := 0.23
	var r_top := 0.11

	var spine: Array[Vector3] = []
	for s in range(segs + 1):
		var t := float(s) / float(segs)
		# Gentle S-curve characteristic of Kerala coconut palms leaning toward light
		var bend := sin(t * PI * 0.78) * 0.55 + t * t * 0.45
		spine.append(Vector3(curve_x * bend, total_h * t, curve_z * bend))

	for s in range(segs):
		var t0 := float(s) / float(segs)
		var t1 := float(s + 1) / float(segs)
		var p0 := spine[s]
		var p1 := spine[s + 1]
		var r0 := lerpf(r_base, r_top, t0) * (1.08 if s == 0 else 1.0)
		var r1 := lerpf(r_base, r_top, t1) * (1.03 if s % 2 == 0 else 0.97)
		var col0 := Color("#6b5644") if s % 2 == 0 else Color("#574435")
		var col1 := Color("#5b4838") if s % 2 == 0 else Color("#6e5947")
		for i in range(sides):
			var a0 := TAU * float(i) / float(sides)
			var a1 := TAU * float(i + 1) / float(sides)
			var v00 := p0 + Vector3(cos(a0) * r0, 0.0, sin(a0) * r0)
			var v01 := p0 + Vector3(cos(a1) * r0, 0.0, sin(a1) * r0)
			var v10 := p1 + Vector3(cos(a0) * r1, 0.0, sin(a0) * r1)
			var v11 := p1 + Vector3(cos(a1) * r1, 0.0, sin(a1) * r1)
			trunk_st.set_color(col0)
			trunk_st.add_vertex(v00)
			trunk_st.add_vertex(v01)
			trunk_st.set_color(col1)
			trunk_st.add_vertex(v11)
			trunk_st.set_color(col0)
			trunk_st.add_vertex(v00)
			trunk_st.set_color(col1)
			trunk_st.add_vertex(v11)
			trunk_st.add_vertex(v10)

	var crown := spine[segs]
	# Cluster of 6 green/golden coconuts tucked just beneath the fronds
	for ci in range(6):
		var ca := TAU * float(ci) / 6.0 + 0.3
		var c_pos := crown + Vector3(cos(ca) * 0.19, -0.22 - float(ci % 2) * 0.08, sin(ca) * 0.19)
		_add_octa_fruit(trunk_st, c_pos, 0.11, Color("#6b8c32") if ci % 2 == 0 else Color("#b6862c"))

	# 13 arched pinnate coconut fronds in two tiers
	var frond_count := 13
	for fi in range(frond_count):
		var tier := 0 if fi < 5 else 1
		var az := (TAU * float(fi) / float(frond_count)) + rng.randf_range(-0.18, 0.18)
		var f_len := rng.randf_range(2.25, 3.05) if tier == 1 else rng.randf_range(1.75, 2.35)
		var lift := 0.85 if tier == 0 else 0.42
		var droop := 1.05 if tier == 0 else 1.65
		var dir := Vector3(cos(az), 0.0, sin(az))
		var side := Vector3(-dir.z, 0.0, dir.x)
		var f_segs := 6
		for fs in range(f_segs):
			var u0 := float(fs) / float(f_segs)
			var u1 := float(fs + 1) / float(f_segs)
			var c0 := crown + dir * (f_len * u0) + Vector3.UP * (lift * sin(u0 * PI * 0.65) - droop * u0 * u0)
			var c1 := crown + dir * (f_len * u1) + Vector3.UP * (lift * sin(u1 * PI * 0.65) - droop * u1 * u1)
			var w0 := sin(clampf(u0, 0.08, 0.95) * PI) * 0.62
			var w1 := sin(clampf(u1, 0.08, 0.95) * PI) * 0.62
			var c_rib := Color("#4c7e26")
			var c_tip := Color("#6ea434") if tier == 0 else Color("#3c6b20")
			# V-shaped drooping leaflet wings on left and right of central rachis
			var drop_wing0 := -w0 * 0.42
			var drop_wing1 := -w1 * 0.42
			var l0 := c0 - side * w0 + Vector3.UP * drop_wing0
			var l1 := c1 - side * w1 + Vector3.UP * drop_wing1
			var r0 := c0 + side * w0 + Vector3.UP * drop_wing0
			var r1 := c1 + side * w1 + Vector3.UP * drop_wing1
			_add_tri_col(frond_st, c0, l0, l1, c_rib, c_tip, c_tip)
			_add_tri_col(frond_st, c0, l1, c1, c_rib, c_tip, c_rib)
			_add_tri_col(frond_st, c0, c1, r1, c_rib, c_rib, c_tip)
			_add_tri_col(frond_st, c0, r1, r0, c_rib, c_tip, c_tip)

	trunk_st.generate_normals()
	frond_st.generate_normals()
	var mesh := trunk_st.commit()
	mesh.surface_set_material(0, _bark_material(Color.WHITE))
	var f_arr := frond_st.commit_to_arrays()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, f_arr)
	mesh.surface_set_material(1, _leaf_material(Color.WHITE, 0.74))
	return {"mesh": mesh, "height": total_h, "radius": 0.20, "offset": Transform3D.IDENTITY}


static func make_areca_palm_mesh() -> Dictionary:
	var trunk_st := SurfaceTool.new()
	trunk_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var frond_st := SurfaceTool.new()
	frond_st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var total_h := 8.8
	var segs := 8
	var sides := 6
	for s in range(segs):
		var t0 := float(s) / float(segs)
		var t1 := float(s + 1) / float(segs)
		var p0 := Vector3(sin(t0 * 1.4) * 0.16, total_h * t0, 0.0)
		var p1 := Vector3(sin(t1 * 1.4) * 0.16, total_h * t1, 0.0)
		var r0 := lerpf(0.11, 0.07, t0)
		var r1 := lerpf(0.11, 0.07, t1)
		var col := Color("#5c6848") if s >= segs - 2 else (Color("#766a58") if s % 2 == 0 else Color("#625849"))
		for i in range(sides):
			var a0 := TAU * float(i) / float(sides)
			var a1 := TAU * float(i + 1) / float(sides)
			var v00 := p0 + Vector3(cos(a0) * r0, 0.0, sin(a0) * r0)
			var v01 := p0 + Vector3(cos(a1) * r0, 0.0, sin(a1) * r0)
			var v10 := p1 + Vector3(cos(a0) * r1, 0.0, sin(a0) * r1)
			var v11 := p1 + Vector3(cos(a1) * r1, 0.0, sin(a1) * r1)
			_add_tri_col(trunk_st, v00, v01, v11, col, col, col)
			_add_tri_col(trunk_st, v00, v11, v10, col, col, col)

	var crown := Vector3(sin(1.4) * 0.16, total_h, 0.0)
	for fi in range(9):
		var az := TAU * float(fi) / 9.0
		var dir := Vector3(cos(az), 0.0, sin(az))
		var side := Vector3(-dir.z, 0.0, dir.x)
		var f_len := 1.45
		for fs in range(4):
			var u0 := float(fs) / 4.0
			var u1 := float(fs + 1) / 4.0
			var c0 := crown + dir * (f_len * u0) + Vector3.UP * (0.65 * sin(u0 * PI * 0.7) - 0.72 * u0 * u0)
			var c1 := crown + dir * (f_len * u1) + Vector3.UP * (0.65 * sin(u1 * PI * 0.7) - 0.72 * u1 * u1)
			var w0 := sin(clampf(u0, 0.1, 0.95) * PI) * 0.34
			var w1 := sin(clampf(u1, 0.1, 0.95) * PI) * 0.34
			var c_rib := Color("#467a24")
			var c_tip := Color("#6da838")
			_add_tri_col(frond_st, c0, c0 - side * w0 - Vector3.UP * 0.12, c1 - side * w1 - Vector3.UP * 0.12, c_rib, c_tip, c_tip)
			_add_tri_col(frond_st, c0, c1 - side * w1 - Vector3.UP * 0.12, c1, c_rib, c_tip, c_rib)
			_add_tri_col(frond_st, c0, c1, c1 + side * w1 - Vector3.UP * 0.12, c_rib, c_rib, c_tip)
			_add_tri_col(frond_st, c0, c1 + side * w1 - Vector3.UP * 0.12, c0 + side * w0 - Vector3.UP * 0.12, c_rib, c_tip, c_tip)

	trunk_st.generate_normals()
	frond_st.generate_normals()
	var mesh := trunk_st.commit()
	mesh.surface_set_material(0, _bark_material(Color.WHITE))
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, frond_st.commit_to_arrays())
	mesh.surface_set_material(1, _leaf_material(Color.WHITE, 0.72))
	return {"mesh": mesh, "height": total_h, "radius": 0.12, "offset": Transform3D.IDENTITY}


static func make_banana_clump_mesh() -> Dictionary:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var stems := [
		{"off": Vector3.ZERO, "h": 1.65, "leaves": 6, "scale": 1.0},
		{"off": Vector3(0.45, 0.0, 0.28), "h": 1.25, "leaves": 5, "scale": 0.82},
		{"off": Vector3(-0.38, 0.0, 0.32), "h": 1.05, "leaves": 4, "scale": 0.70},
	]
	for st_i in range(stems.size()):
		var spec: Dictionary = stems[st_i]
		var base: Vector3 = spec.off
		var h: float = spec.h
		var sc: float = spec.scale
		# Pseudostem cylinder
		var sides := 6
		for i in range(sides):
			var a0 := TAU * float(i) / float(sides)
			var a1 := TAU * float(i + 1) / float(sides)
			var r0 := 0.10 * sc
			var r1 := 0.07 * sc
			var c_stem := Color("#54782e")
			_add_tri_col(st, base + Vector3(cos(a0) * r0, 0.0, sin(a0) * r0), base + Vector3(cos(a1) * r0, 0.0, sin(a1) * r0), base + Vector3(cos(a1) * r1, h, sin(a1) * r1), c_stem, c_stem, c_stem)
			_add_tri_col(st, base + Vector3(cos(a0) * r0, 0.0, sin(a0) * r0), base + Vector3(cos(a1) * r1, h, sin(a1) * r1), base + Vector3(cos(a0) * r1, h, sin(a0) * r1), c_stem, c_stem, c_stem)
		# Broad arching banana paddle leaves
		var top := base + Vector3(0.0, h, 0.0)
		var lc: int = spec.leaves
		for li in range(lc):
			var az := TAU * float(li) / float(lc) + float(st_i) * 0.7
			var dir := Vector3(cos(az), 0.0, sin(az))
			var side := Vector3(-dir.z, 0.0, dir.x)
			var l_len := (1.55 + float(li % 2) * 0.25) * sc
			var segs := 4
			for s in range(segs):
				var u0 := float(s) / float(segs)
				var u1 := float(s + 1) / float(segs)
				var p0 := top + dir * (l_len * u0) + Vector3.UP * (0.48 * sin(u0 * PI * 0.7) - 0.56 * u0 * u0) * sc
				var p1 := top + dir * (l_len * u1) + Vector3.UP * (0.48 * sin(u1 * PI * 0.7) - 0.56 * u1 * u1) * sc
				var w0 := sin(clampf(u0, 0.12, 0.94) * PI) * 0.34 * sc
				var w1 := sin(clampf(u1, 0.12, 0.94) * PI) * 0.34 * sc
				var col_in := Color("#659c2d")
				var col_out := Color("#83b83b") if li % 2 == 0 else Color("#578d28")
				_add_tri_col(st, p0 - side * w0, p0 + side * w0, p1 + side * w1, col_out, col_out, col_in)
				_add_tri_col(st, p0 - side * w0, p1 + side * w1, p1 - side * w1, col_out, col_in, col_out)
	st.generate_normals()
	var mesh := st.commit()
	mesh.surface_set_material(0, _leaf_material(Color.WHITE, 0.65))
	return {"mesh": mesh, "height": 2.4, "radius": 0.20, "offset": Transform3D.IDENTITY}


static func make_tropical_broadleaf_mesh(variant_idx: int) -> Dictionary:
	# Lush Kerala mango / jackfruit / banyan-style rounded broadleaf canopy
	var rng := RandomNumberGenerator.new()
	rng.seed = 4400 + variant_idx * 89
	var trunk_st := SurfaceTool.new()
	trunk_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var leaf_st := SurfaceTool.new()
	leaf_st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var trunk_h: float = [3.4, 4.0, 3.0][variant_idx % 3]
	var sides := 7
	for s in range(3):
		var t0 := float(s) / 3.0
		var t1 := float(s + 1) / 3.0
		var r0 := lerpf(0.36, 0.16, t0)
		var r1 := lerpf(0.36, 0.16, t1)
		var col := Color("#554032")
		for i in range(sides):
			var a0 := TAU * float(i) / float(sides)
			var a1 := TAU * float(i + 1) / float(sides)
			var v00 := Vector3(cos(a0) * r0, trunk_h * t0, sin(a0) * r0)
			var v01 := Vector3(cos(a1) * r0, trunk_h * t0, sin(a1) * r0)
			var v10 := Vector3(cos(a0) * r1, trunk_h * t1, sin(a0) * r1)
			var v11 := Vector3(cos(a1) * r1, trunk_h * t1, sin(a1) * r1)
			_add_tri_col(trunk_st, v00, v01, v11, col, col, col)
			_add_tri_col(trunk_st, v00, v11, v10, col, col, col)

	# Dense overlapping emerald crown domes
	var lobes := [
		{"pos": Vector3(0.0, trunk_h + 1.15, 0.0), "rad": Vector3(2.15, 1.55, 2.15), "col": Color("#2b5d23")},
		{"pos": Vector3(1.25, trunk_h + 0.55, 0.75), "rad": Vector3(1.45, 1.15, 1.45), "col": Color("#386f2a")},
		{"pos": Vector3(-1.30, trunk_h + 0.65, 0.55), "rad": Vector3(1.50, 1.18, 1.40), "col": Color("#24521f")},
		{"pos": Vector3(0.15, trunk_h + 0.70, -1.35), "rad": Vector3(1.55, 1.20, 1.45), "col": Color("#3f782d")},
		{"pos": Vector3(-0.35, trunk_h + 1.95, 0.15), "rad": Vector3(1.35, 1.10, 1.35), "col": Color("#4a8331")},
	]
	for lobe: Dictionary in lobes:
		_add_icosphere_lobe(leaf_st, lobe.pos, lobe.rad, lobe.col, rng)

	trunk_st.generate_normals()
	leaf_st.generate_normals()
	var mesh := trunk_st.commit()
	mesh.surface_set_material(0, _bark_material(Color.WHITE))
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, leaf_st.commit_to_arrays())
	mesh.surface_set_material(1, _leaf_material(Color.WHITE, 0.82))
	return {"mesh": mesh, "height": trunk_h + 2.8, "radius": 0.28, "offset": Transform3D.IDENTITY}


static func make_distant_tropical_mesh() -> ArrayMesh:
	# Lightweight 3D tropical canopy + palm silhouette for distant hills (115m..460m)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7711
	# Trunk
	for i in range(6):
		var a0 := TAU * float(i) / 6.0
		var a1 := TAU * float(i + 1) / 6.0
		var r0 := 0.28
		var r1 := 0.14
		var c := Color("#463529")
		_add_tri_col(st, Vector3(cos(a0) * r0, 0.0, sin(a0) * r0), Vector3(cos(a1) * r0, 0.0, sin(a1) * r0), Vector3(cos(a1) * r1, 4.4, sin(a1) * r1), c, c, c)
		_add_tri_col(st, Vector3(cos(a0) * r0, 0.0, sin(a0) * r0), Vector3(cos(a1) * r1, 4.4, sin(a1) * r1), Vector3(cos(a0) * r1, 4.4, sin(a0) * r1), c, c, c)
	_add_icosphere_lobe(st, Vector3(0.0, 5.2, 0.0), Vector3(2.4, 1.8, 2.4), Color("#264f21"), rng)
	_add_icosphere_lobe(st, Vector3(1.1, 4.7, 0.8), Vector3(1.6, 1.3, 1.6), Color("#326227"), rng)
	st.generate_normals()
	var mesh := st.commit()
	mesh.surface_set_material(0, _leaf_material(Color.WHITE, 0.90))
	return mesh


static func make_taro_cluster_mesh() -> Dictionary:
	# Heart-shaped Kerala Chembu / Taro leaves for moist roadsides and homestead edges
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for li in range(7):
		var az := TAU * float(li) / 7.0
		var h := 0.42 + float(li % 3) * 0.14
		var reach := 0.34 + float(li % 2) * 0.12
		var dir := Vector3(cos(az), 0.0, sin(az))
		var side := Vector3(-dir.z, 0.0, dir.x)
		var tip_center := dir * reach + Vector3(0.0, h, 0.0)
		var tip_end := tip_center + dir * 0.36 + Vector3(0.0, -0.14, 0.0)
		var l_wing := tip_center - side * 0.24 - dir * 0.08 + Vector3(0.0, 0.04, 0.0)
		var r_wing := tip_center + side * 0.24 - dir * 0.08 + Vector3(0.0, 0.04, 0.0)
		var c1 := Color("#3d7629")
		var c2 := Color("#5b9634")
		_add_tri_col(st, tip_center, l_wing, tip_end, c1, c2, c2)
		_add_tri_col(st, tip_center, tip_end, r_wing, c1, c2, c2)
		# Stalk
		var stalk_c := Color("#466e2c")
		_add_tri_col(st, Vector3.ZERO, side * 0.025, tip_center, stalk_c, stalk_c, c1)
	st.generate_normals()
	var mesh := st.commit()
	mesh.surface_set_material(0, _leaf_material(Color.WHITE, 0.68))
	return {"mesh": mesh, "height": 0.72, "radius": 0.15, "offset": Transform3D.IDENTITY}


static func _add_octa_fruit(st: SurfaceTool, center: Vector3, rad: float, col: Color) -> void:
	var px := Vector3(rad, 0.0, 0.0)
	var nx := Vector3(-rad, 0.0, 0.0)
	var py := Vector3(0.0, rad * 1.15, 0.0)
	var ny := Vector3(0.0, -rad * 1.15, 0.0)
	var pz := Vector3(0.0, 0.0, rad)
	var nz := Vector3(0.0, 0.0, -rad)
	for tri in [
		[py, pz, px], [py, px, nz], [py, nz, nx], [py, nx, pz],
		[ny, px, pz], [ny, nz, px], [ny, nx, nz], [ny, pz, nx],
	]:
		_add_tri_col(st, center + tri[0], center + tri[1], center + tri[2], col, col, col)


static func _add_icosphere_lobe(st: SurfaceTool, center: Vector3, radii: Vector3, base_col: Color, rng: RandomNumberGenerator) -> void:
	var rings := 4
	var sectors := 8
	for r in range(rings):
		var v0 := -PI * 0.5 + PI * float(r) / float(rings)
		var v1 := -PI * 0.5 + PI * float(r + 1) / float(rings)
		for s in range(sectors):
			var u0 := TAU * float(s) / float(sectors)
			var u1 := TAU * float(s + 1) / float(sectors)
			var p00 := _sphere_pt(u0, v0, radii, rng) + center
			var p01 := _sphere_pt(u1, v0, radii, rng) + center
			var p10 := _sphere_pt(u0, v1, radii, rng) + center
			var p11 := _sphere_pt(u1, v1, radii, rng) + center
			var shade := lerpf(0.84, 1.12, float(r + 1) / float(rings))
			var c := Color(base_col.r * shade, base_col.g * shade, base_col.b * shade)
			_add_tri_col(st, p00, p01, p11, c, c, c)
			_add_tri_col(st, p00, p11, p10, c, c, c)


static func _sphere_pt(u: float, v: float, radii: Vector3, rng: RandomNumberGenerator) -> Vector3:
	var jitter := 1.0 + sin(u * 3.0 + v * 5.0) * 0.14 + rng.randf_range(-0.04, 0.04)
	return Vector3(
		cos(v) * cos(u) * radii.x * jitter,
		sin(v) * radii.y * jitter,
		cos(v) * sin(u) * radii.z * jitter
	)


static func _add_tri_col(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, ca: Color, cb: Color, cc: Color) -> void:
	st.set_color(ca)
	st.add_vertex(a)
	st.set_color(cb)
	st.add_vertex(b)
	st.set_color(cc)
	st.add_vertex(c)

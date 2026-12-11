class_name SurvivorOutpost
extends RefCounted
## Builds a neighbor survivor compound ("clone of the hero living setup with differences"):
## perimeter fence + gate, watchtower, solar array, surface shed/carport, and a walk-in
## underground bunker with distinct rooms, furniture, and lighting.

const COOP_CHICKEN := preload("res://art/fixtures/coop-chicken.glb")
const KERALA := preload("res://worlds/blackpine/kerala_style.gd")

## Builds an outpost under `world` and returns metadata for patrol/driving/minimap.
static func build_outpost(world: BlackpineWorld, spec: Dictionary) -> Dictionary:
	var root := Node3D.new()
	root.name = str(spec.get("node_name", "SurvivorOutpost"))
	var center: Vector2 = spec.get("center", Vector2.ZERO)
	var base_y := world.surface_height(center.x, center.y)
	root.position = Vector3(center.x, base_y, center.y)
	world.add_child(root)

	var variant := str(spec.get("variant", "tactical"))
	var half_w := float(spec.get("half_w", 11.0))
	var half_d := float(spec.get("half_d", 11.0))
	var gate_side := str(spec.get("gate_side", "east"))  # "east" or "west"
	var gate_z_off := float(spec.get("gate_z_off", -4.0))
	var gate_w := 6.4

	var m: Dictionary = world.material
	var accent_mat: Material = m.teak if variant == "tactical" else m.terracotta
	var wood_mat: Material = m.teak if variant == "tactical" else m.cedar

	# Red laterite / courtyard yard pad inside compound.
	world.box(Vector3(0.0, 0.02, 0.0), Vector3(half_w * 1.92, 0.04, half_d * 1.92), m.sand, root)

	# --- Perimeter Fence & Gate ---
	var gate_dir := 1.0 if gate_side == "east" else -1.0
	var gx := half_w * gate_dir
	var gate_half := gate_w * 0.5
	# North & South fence runs
	_fence_segment(world, root, Vector2(-half_w, -half_d), Vector2(half_w, -half_d), accent_mat)
	_fence_segment(world, root, Vector2(-half_w, half_d), Vector2(half_w, half_d), accent_mat)
	# Back side (opposite gate)
	_fence_segment(world, root, Vector2(-gx, -half_d), Vector2(-gx, half_d), accent_mat)
	# Gate side split around opening
	_fence_segment(world, root, Vector2(gx, -half_d), Vector2(gx, gate_z_off - gate_half), accent_mat)
	_fence_segment(world, root, Vector2(gx, gate_z_off + gate_half), Vector2(gx, half_d), accent_mat)

	# Sliding gate body
	var gate_body := AnimatableBody3D.new()
	gate_body.name = "OutpostGate"
	gate_body.sync_to_physics = false
	gate_body.collision_layer = Layers.GATE
	var gate_closed_local := Vector3(gx, 1.12, gate_z_off)
	gate_body.position = gate_closed_local
	root.add_child(gate_body)
	var gate_col := CollisionShape3D.new()
	var gate_box := BoxShape3D.new()
	gate_box.size = Vector3(0.24, 2.24, gate_w + 0.08)
	gate_col.shape = gate_box
	gate_body.add_child(gate_col)
	var gate_grid := MeshInstance3D.new()
	gate_grid.mesh = world._grid_mesh(gate_w - 0.12, 2.04, 0.24, 0.020)
	gate_grid.material_override = m.steel
	gate_grid.rotation.y = PI * 0.5
	gate_body.add_child(gate_grid)
	for y_off in [-1.02, 1.02]:
		world.box(Vector3(0.0, y_off, 0.0), Vector3(0.12, 0.11, gate_w + 0.06), m.rust, gate_body)
	for gz in [gate_z_off - gate_half - 0.12, gate_z_off + gate_half + 0.12]:
		world._spawn_lantern_mesh(Vector3(gx + gate_dir * 0.14, 2.18, gz), 0.0 if gate_dir > 0.0 else PI, 0.36, 65.0, root)
		_local_light(root, Vector3(gx + gate_dir * 0.42, 2.05, gz), Color("#ffb860"), 1.1, 6.0)

	# --- Watchtower (corner differs per survivor) ---
	var tw_local := Vector2(-7.8, -7.8) if variant == "tactical" else Vector2(7.8, 7.8)
	_build_outpost_watchtower(world, root, tw_local, variant, accent_mat, wood_mat)

	# --- Solar Array ---
	var solar_local := Vector2(2.0, 8.2) if variant == "tactical" else Vector2(-2.2, 8.2)
	for dx in [-1.7, 1.7]:
		_build_solar_panel(world, root, Vector3(solar_local.x + dx, 0.65, solar_local.y))

	# --- Surface Outbuildings & Variant Differences ---
	if variant == "tactical":
		# Lara's Metal-Clad Supply Shed + Sandbag NW Bastion + Camp Brazier
		_build_shed(world, root, Vector3(-7.0, 0.0, 6.5), m.brushed_steel, m.rust, &"door_lara_shed", "Shelter 09 Shed door")
		for sb in range(4):
			world.box(Vector3(-9.6 + sb * 0.85, 0.32, -9.8), Vector3(0.78, 0.64, 0.46), m.olive_canvas, root, true)
			world.box(Vector3(-9.8, 0.32, -9.2 + sb * 0.85), Vector3(0.46, 0.64, 0.78), m.olive_canvas, root, true)
		_build_brazier(world, root, Vector3(0.8, 0.0, -7.8))
	else:
		# Maya's Timber Carport Pergola + Surface Greenhouse Lean-to + Chicken Hutch
		_build_carport(world, root, Vector3(-3.6, 0.0, gate_z_off), wood_mat, m.rust)
		_build_surface_coop_hutch(world, root, Vector3(6.2, 0.0, -7.2), wood_mat)
		_build_shed(world, root, Vector3(-6.8, 0.0, 6.6), wood_mat, m.blue, &"door_maya_shed", "Shelter 11 Shed door")
		_build_brazier(world, root, Vector3(-0.6, 0.0, -7.8))

	# --- Underground Bunker & Hatch Stairwell ---
	var hatch_local_x := -5.5 if variant == "tactical" else 5.5
	var hatch_top_z := -8.8 if variant == "tactical" else 8.8
	var hatch_bot_z := -4.0 if variant == "tactical" else 4.0
	_build_outpost_bunker(world, root, variant, hatch_local_x, hatch_top_z, hatch_bot_z, accent_mat, wood_mat)

	var car_local := Vector3(3.4, 0.08, gate_z_off) if variant == "tactical" else Vector3(-3.4, 0.08, gate_z_off)
	var car_yaw := -PI * 0.5 if gate_side == "east" else PI * 0.5
	var car_xform := Transform3D(Basis(Vector3.UP, car_yaw), root.position + car_local)

	var gate_world := root.position + gate_closed_local
	var outside_gate := gate_world + Vector3(gate_dir * 4.5, 0.0, 0.0)
	var patrol_pts: Array[Vector3] = [
		root.position + Vector3(-gate_dir * 2.0, 0.05, 1.5),
		root.position + Vector3(tw_local.x * 0.55, 0.05, tw_local.y * 0.55),
		root.position + Vector3(solar_local.x, 0.05, solar_local.y - 2.6),
		gate_world + Vector3(-gate_dir * 4.4, 0.05, 1.8),
	]

	return {
		"name": str(spec.get("title", "Outpost")),
		"owner": str(spec.get("owner", "Survivor")),
		"center": center,
		"half_w": half_w,
		"half_d": half_d,
		"gate_side": gate_side,
		"gate_z_off": gate_z_off,
		"gate_w": gate_w,
		"root": root,
		"gate_body": gate_body,
		"gate_closed_local": gate_closed_local,
		"gate_open_local": gate_closed_local + Vector3(0.0, 0.0, gate_w + 0.35),
		"gate_world": gate_world,
		"outside_gate": outside_gate,
		"car_spawn": car_xform,
		"car_pad_local": car_local,
		"patrol_points": patrol_pts,
	}

static func _fence_segment(world: BlackpineWorld, parent: Node3D, a: Vector2, b: Vector2, rail_mat: Material) -> void:
	var m: Dictionary = world.material
	var count := maxi(1, int(ceil(a.distance_to(b) / 2.6)))
	for i in range(count):
		var p0 := a.lerp(b, float(i) / count)
		var p1 := a.lerp(b, float(i + 1) / count)
		var from := Vector3(p0.x, 0.0, p0.y)
		var to := Vector3(p1.x, 0.0, p1.y)
		var mid := (from + to) * 0.5
		var dir := to - from
		var length := dir.length()
		var fx := dir.normalized()
		var fz := fx.cross(Vector3.UP).normalized()
		var frame := Basis(fx, fz.cross(fx), fz)

		var blocker := StaticBody3D.new()
		blocker.collision_layer = Layers.FENCE
		blocker.collision_mask = 0
		blocker.position = mid + Vector3.UP * 1.12
		blocker.basis = frame
		var col := CollisionShape3D.new()
		var bshape := BoxShape3D.new()
		bshape.size = Vector3(length + 0.04, 2.24, 0.14)
		col.shape = bshape
		blocker.add_child(col)
		parent.add_child(blocker)

		var grid := MeshInstance3D.new()
		grid.mesh = world._grid_mesh(maxf(0.5, length - 0.12), 1.24, 0.24, 0.020)
		grid.material_override = m.steel
		grid.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		grid.position = mid + Vector3.UP * 1.54
		grid.basis = frame
		parent.add_child(grid)

		var dwarf := world.box(mid + Vector3.UP * 0.43, Vector3(length + 0.04, 0.86, 0.20), m.laterite, parent)
		dwarf.basis = frame
		var coping := world.box(mid + Vector3.UP * 0.88, Vector3(length + 0.06, 0.08, 0.26), m.lime_plaster, parent)
		coping.basis = frame
		for y in [1.54, 2.16]:
			var rail := world.box(mid + Vector3.UP * y, Vector3(length + 0.02, 0.075, 0.08), rail_mat, parent)
			rail.basis = frame
		world.box(from + Vector3.UP * 0.56, Vector3(0.28, 1.12, 0.28), m.laterite, parent)
		world.box(from + Vector3.UP * 1.72, Vector3(0.24, 1.20, 0.24), m.lime_plaster, parent)
		world.box(from + Vector3.UP * 2.36, Vector3(0.32, 0.10, 0.32), m.terracotta, parent)
		if i + 1 == count:
			world.box(to + Vector3.UP * 0.56, Vector3(0.28, 1.12, 0.28), m.laterite, parent)
			world.box(to + Vector3.UP * 1.72, Vector3(0.24, 1.20, 0.24), m.lime_plaster, parent)
			world.box(to + Vector3.UP * 2.36, Vector3(0.32, 0.10, 0.32), m.terracotta, parent)

static func _build_outpost_watchtower(world: BlackpineWorld, parent: Node3D, at: Vector2, variant: String, accent_mat: Material, wood_mat: Material) -> void:
	var m: Dictionary = world.material
	var deck_y := 3.55
	var size := 2.8
	var half := size * 0.5
	for sx: int in [-1, 1]:
		for sz: int in [-1, 1]:
			var px: float = at.x + float(sx) * (half - 0.13)
			var pz: float = at.y + float(sz) * (half - 0.13)
			var h: float = deck_y + (2.15 if variant == "tactical" or (sx == 1 and sz == 1) else 0.92)
			world.box(Vector3(px, h * 0.5, pz), Vector3(0.20, h, 0.20), wood_mat, parent, true)
	# Deck + parapets
	world.box(Vector3(at.x, deck_y - 0.10, at.y), Vector3(size, 0.18, size), wood_mat, parent, true)
	world.box(Vector3(at.x, deck_y + 0.37, at.y - half + 0.08), Vector3(size, 0.74, 0.14), wood_mat, parent, true)
	world.box(Vector3(at.x + half - 0.08, deck_y + 0.37, at.y), Vector3(0.14, 0.74, size), wood_mat, parent, true)
	world.box(Vector3(at.x, deck_y + 0.37, at.y + half - 0.08), Vector3(size, 0.74, 0.14), wood_mat, parent, true)
	# Mangalore terracotta canopy roof over watchtower
	KERALA.build_mangalore_gable_roof(world, parent, Vector3(at.x, deck_y + 2.15, at.y), size + 0.15, size + 0.15, 0.92, 0.45, true, true, false)
	# Access ramp/stairs on inner side toward center
	var step_dir := 1.0 if at.x < 0.0 else -1.0
	var s_start := Vector3(at.x + step_dir * (half + 3.4), 0.02, at.y)
	var s_top := Vector3(at.x + step_dir * half, deck_y, at.y)
	for i in range(12):
		var sp := s_start.lerp(s_top, (i + 0.5) / 12.0)
		world.box(sp, Vector3(0.32, 0.14, 1.05), wood_mat, parent, true)
	_local_light(parent, Vector3(at.x, deck_y + 1.85, at.y), Color("#ffb868"), 1.3, 7.5)

static func _build_solar_panel(world: BlackpineWorld, parent: Node3D, at: Vector3) -> void:
	var m: Dictionary = world.material
	for dx in [-1.05, 1.05]:
		world.box(at + Vector3(dx, -0.22, 0), Vector3(0.12, 0.85, 0.12), m.steel, parent)
	var tilt := Node3D.new()
	tilt.position = at
	tilt.rotation.x = -0.35
	parent.add_child(tilt)
	world.box(Vector3.ZERO, Vector3(2.60, 0.12, 1.55), m.steel, tilt, true)
	world.box(Vector3(0, 0.075, 0), Vector3(2.46, 0.03, 1.42), m.panel, tilt)

static func _build_shed(world: BlackpineWorld, parent: Node3D, at: Vector3, _wall_mat: Material, _roof_mat: Material, door_id: StringName = &"", door_label := "Shed door") -> void:
	var m: Dictionary = world.material
	world.box(at + Vector3(-1.9, 0.55, 0.0), Vector3(0.18, 1.10, 3.2), m.laterite, parent, true)
	world.box(at + Vector3(-1.9, 1.80, 0.0), Vector3(0.16, 1.40, 3.2), m.lime_plaster, parent, true)
	world.box(at + Vector3(1.9, 0.55, 0.0), Vector3(0.18, 1.10, 3.2), m.laterite, parent, true)
	world.box(at + Vector3(1.9, 1.80, 0.0), Vector3(0.16, 1.40, 3.2), m.lime_plaster, parent, true)
	world.box(at + Vector3(0.0, 0.55, 1.55), Vector3(3.8, 1.10, 0.18), m.laterite, parent, true)
	world.box(at + Vector3(0.0, 1.80, 1.55), Vector3(3.8, 1.40, 0.16), m.lime_plaster, parent, true)
	for dx in [-1.25, 1.25]:
		world.box(at + Vector3(dx, 0.55, -1.55), Vector3(1.30, 1.10, 0.18), m.laterite, parent, true)
		world.box(at + Vector3(dx, 1.80, -1.55), Vector3(1.30, 1.40, 0.16), m.lime_plaster, parent, true)
	world.box(at + Vector3(0.0, 2.25, -1.55), Vector3(1.30, 0.50, 0.16), m.lime_plaster, parent, true)
	if not door_id.is_empty():
		for jx in [-0.62, 0.62]:
			world.box(at + Vector3(jx, 1.00, -1.55), Vector3(0.06, 2.00, 0.22), m.teak, parent)
		world.add_door({
			"id": door_id,
			"label": door_label,
			"position": at + Vector3(0.0, 0.0, -1.55),
			"width": 1.18,
			"height": 1.98,
			"style": "kerala_teak",
			"swing_into_neg_z": true,
		}, parent)
	KERALA.build_mangalore_gable_roof(world, parent, at + Vector3(0.0, 2.52, 0.0), 3.9, 3.3, 1.05, 0.45, true, true, true)
	# Jerrycans / drums inside
	world.cylinder(at + Vector3(-1.1, 0.45, 0.7), 0.26, 0.88, m.rust, parent)
	world.box(at + Vector3(1.0, 0.35, 0.6), Vector3(0.85, 0.70, 0.65), m.wood, parent, true)
	_local_light(parent, at + Vector3(0.0, 2.15, -1.35), Color("#ffc383"), 1.2, 5.5)

static func _build_carport(world: BlackpineWorld, parent: Node3D, at: Vector3, _post_mat: Material, _roof_mat: Material) -> void:
	for sx in [-2.3, 2.3]:
		for sz in [-1.8, 1.8]:
			KERALA.build_kerala_pillar(world, parent, at + Vector3(sx, 0.0, sz), 2.90, 0.11, true)
	KERALA.build_mangalore_gable_roof(world, parent, at + Vector3(0.0, 2.90, 0.0), 4.8, 3.9, 1.10, 0.45, false, true, true)
	_local_light(parent, at + Vector3(0.0, 2.75, 0.0), Color("#ffd28e"), 1.35, 7.5)

static func _build_surface_coop_hutch(world: BlackpineWorld, parent: Node3D, at: Vector3, wood_mat: Material) -> void:
	var m: Dictionary = world.material
	world.box(at + Vector3(0.0, 0.04, 0.0), Vector3(3.4, 0.08, 2.4), m.sand, parent)
	for sx in [-1.55, 1.55]:
		for sz in [-1.05, 1.05]:
			world.box(at + Vector3(sx, 0.55, sz), Vector3(0.10, 1.10, 0.10), wood_mat, parent, true)
	world.box(at + Vector3(0.0, 1.15, 0.0), Vector3(3.3, 0.10, 2.3), wood_mat, parent)
	for i in range(2):
		var chicken := COOP_CHICKEN.instantiate() as Node3D
		chicken.position = at + Vector3(-0.6 + i * 1.2, 0.08, 0.1)
		chicken.rotation.y = 0.8 if i == 0 else -1.1
		parent.add_child(chicken)
		var animator := chicken.find_child("AnimationPlayer", true, false) as AnimationPlayer
		if animator != null and animator.has_animation(&"peck"):
			var peck := animator.get_animation(&"peck")
			peck.loop_mode = Animation.LOOP_LINEAR
			animator.play(&"peck", -1, 0.9 + i * 0.15)

static func _build_brazier(world: BlackpineWorld, parent: Node3D, at: Vector3) -> void:
	var m: Dictionary = world.material
	world.cylinder(at + Vector3(0, 0.24, 0), 0.45, 0.48, m.slate, parent)
	world.round_piece(at + Vector3(0, 0.48, 0), Vector3(0.55, 0.22, 0.55), m.amber, parent)
	_local_light(parent, at + Vector3(0, 0.95, 0), Color("#ff9138"), 1.65, 7.5)

static func _build_outpost_bunker(world: BlackpineWorld, parent: Node3D, variant: String, hx: float, top_z: float, bot_z: float, accent_mat: Material, wood_mat: Material) -> void:
	var m: Dictionary = world.material
	# Bunker floor at local y = -4.1 (world y = -1.6), ceiling slab at local y = -0.15 (world y = 2.35, below yard).
	var by := -4.10
	var wall_h := 3.85
	# Surface Hatch Hood framing the stairwell opening
	var min_z := minf(top_z, bot_z)
	var max_z := maxf(top_z, bot_z)
	var hood_mid_z := (min_z + max_z) * 0.5
	var hood_len := absf(bot_z - top_z) + 0.6
	var hood_h := 2.36
	for side in [-1.0, 1.0]:
		world.box(Vector3(hx + side * 1.38, 0.55, hood_mid_z), Vector3(0.22, 1.10, hood_len), m.laterite, parent, true)
		world.box(Vector3(hx + side * 1.38, 1.72, hood_mid_z), Vector3(0.20, 1.28, hood_len), m.lime_plaster, parent, true)
	var back_z := bot_z + (0.35 if bot_z > top_z else -0.35)
	world.box(Vector3(hx, 0.55, back_z), Vector3(2.96, 1.10, 0.22), m.laterite, parent, true)
	world.box(Vector3(hx, 1.72, back_z), Vector3(2.96, 1.28, 0.20), m.lime_plaster, parent, true)
	KERALA.build_mangalore_gable_roof(world, parent, Vector3(hx, hood_h, lerpf(top_z, bot_z, 0.50)), 2.95, hood_len, 0.95, 0.42, true, true, true)
	# Carved Kerala entrance doorframe & teak double door
	world.box(Vector3(hx, 2.24, top_z), Vector3(2.58, 0.24, 0.22), m.lime_plaster, parent, true)
	for j_side in [-1.0, 1.0]:
		world.box(Vector3(hx + j_side * 1.20, 1.06, top_z), Vector3(0.16, 2.12, 0.26), m.teak, parent)
	var is_lara := variant == "tactical"
	world.add_door({
		"id": &"door_lara_front" if is_lara else &"door_maya_front",
		"label": "Shelter 09 Front Door" if is_lara else "Shelter 11 Front Door",
		"position": Vector3(hx, 0.0, top_z),
		"width": 2.24,
		"height": 2.12,
		"double_leaf": true,
		"style": "kerala_teak",
		"swing_into_neg_z": top_z < 0.0,
	}, parent)
	_local_light(parent, Vector3(hx, 1.95, top_z), Color("#ffad60"), 1.25, 6.2)

	# Stairwell ramp & visual steps descending from surface (0.0) to bunker floor (by).
	var steps := 14
	for i in range(steps):
		var sp := Vector3(hx, 0.0, top_z).lerp(Vector3(hx, by, bot_z), (i + 0.5) / float(steps))
		world.box(sp - Vector3(0, 0.10, 0), Vector3(2.40, 0.18, absf(bot_z - top_z) / float(steps) + 0.04), wood_mat, parent)
	_build_stair_ramp(parent, Vector3(hx, 0.02, top_z), Vector3(hx, by + 0.02, bot_z), 2.40)
	for side in [-1.0, 1.0]:
		world.box(Vector3(hx + side * 1.30, by * 0.5 + 0.4, hood_mid_z), Vector3(0.20, absf(by) + 2.2, hood_len), m.concrete, parent, true)

	# Underground Main Hall & Rooms (16m x 8.4m footprint)
	var bz_center := -0.2 if variant == "tactical" else 0.2
	world.box(Vector3(0.0, by - 0.15, bz_center), Vector3(16.4, 0.30, 8.6), m.floor, parent, true)
	# Ceiling has cutout around stairwell entry; build North & South ceiling slabs cleanly around hatch.
	if variant == "tactical":
		# Hatch enters from North (bot_z = -4.0) into room center
		world.box(Vector3(0.0, by + wall_h + 0.12, 1.2), Vector3(16.4, 0.24, 5.8), m.concrete, parent, true)
		world.box(Vector3(2.8, by + wall_h + 0.12, -3.1), Vector3(10.8, 0.24, 2.8), m.concrete, parent, true)
	else:
		# Hatch enters from South (bot_z = +4.0)
		world.box(Vector3(0.0, by + wall_h + 0.12, -1.2), Vector3(16.4, 0.24, 5.8), m.concrete, parent, true)
		world.box(Vector3(-2.8, by + wall_h + 0.12, 3.1), Vector3(10.8, 0.24, 2.8), m.concrete, parent, true)

	# Outer underground retaining walls (split around stairwell opening!)
	world.box(Vector3(-8.1, by + wall_h * 0.5, bz_center), Vector3(0.22, wall_h, 8.6), m.concrete, parent, true)
	world.box(Vector3(8.1, by + wall_h * 0.5, bz_center), Vector3(0.22, wall_h, 8.6), m.concrete, parent, true)
	var north_z := bz_center - 4.2
	var south_z := bz_center + 4.2
	if variant == "tactical":
		# Hatch enters through North wall at hx = -5.5 (gap -6.8..-4.2)
		world.box(Vector3(-7.5, by + wall_h * 0.5, north_z), Vector3(1.4, wall_h, 0.22), m.concrete, parent, true)
		world.box(Vector3(2.0, by + wall_h * 0.5, north_z), Vector3(12.4, wall_h, 0.22), m.concrete, parent, true)
		world.box(Vector3(0.0, by + wall_h * 0.5, south_z), Vector3(16.4, wall_h, 0.22), m.concrete, parent, true)
	else:
		# Hatch enters through South wall at hx = +5.5 (gap 4.2..6.8)
		world.box(Vector3(0.0, by + wall_h * 0.5, north_z), Vector3(16.4, wall_h, 0.22), m.concrete, parent, true)
		world.box(Vector3(-2.0, by + wall_h * 0.5, south_z), Vector3(12.4, wall_h, 0.22), m.concrete, parent, true)
		world.box(Vector3(7.5, by + wall_h * 0.5, south_z), Vector3(1.4, wall_h, 0.22), m.concrete, parent, true)

	# Interior partitions with framed doorways & closed doors (different layout per variant!)
	if variant == "tactical":
		# Lara's bunker: West Armory/Entry Bay (x=-8..-2.2), Center Tactical Quarters, East Radio & Hydro Room
		_build_bunker_partition_door(world, parent, -2.2, -4.35, 3.95, -1.8, by, wall_h, m.brushed_steel, {
			"id": &"door_lara_armory",
			"label": "Shelter 09 Armory door",
			"style": "steel",
			"yaw": PI * 0.5,
			"swing_into_neg_z": true,
		})
		_build_bunker_partition_door(world, parent, 2.6, -4.35, 3.95, 1.1, by, wall_h, m.hardwood, {
			"id": &"door_lara_comms",
			"label": "Shelter 09 Comms door",
			"style": "wood",
			"yaw": -PI * 0.5,
			"swing_into_neg_z": true,
		})
		# Floor finishes per room
		world.box(Vector3(0.2, by + 0.015, 0.0), Vector3(4.6, 0.03, 7.6), m.hardwood, parent)
		world.box(Vector3(0.2, by + 0.035, 1.6), Vector3(2.8, 0.02, 2.4), m.olive_canvas, parent)
		world.box(Vector3(5.3, by + 0.015, 0.0), Vector3(5.2, 0.03, 7.6), m.rubber_mat, parent)
		# Bunk, map desk, wood stove, gear shelves, radio bench
		world.box(Vector3(0.2, by + 0.35, 2.8), Vector3(2.1, 0.45, 1.15), m.hardwood, parent, true)
		world.box(Vector3(0.2, by + 0.62, 2.8), Vector3(2.0, 0.12, 1.05), m.olive_canvas, parent)
		world.box(Vector3(-0.7, by + 0.42, 0.6), Vector3(1.1, 0.10, 0.68), m.hardwood, parent, true)
		world.box(Vector3(5.6, by + 0.45, -3.2), Vector3(3.4, 0.90, 0.90), m.brushed_steel, parent, true)
		world.box(Vector3(5.6, by + 1.15, -3.4), Vector3(0.85, 0.50, 0.16), m.screen, parent)
		world.box(Vector3(-5.5, by + 0.52, 2.8), Vector3(2.4, 1.04, 0.65), m.rust, parent, true)
		world.box(Vector3(6.8, by + 0.40, 2.4), Vector3(1.2, 0.72, 2.6), m.cedar, parent, true)
		world.box(Vector3(6.8, by + 2.25, 2.4), Vector3(0.22, 0.08, 2.4), m.purple, parent)
		_local_light(parent, Vector3(-5.2, by + 3.1, 0.2), Color("#ffd29c"), 1.35, 7.0)
		_local_light(parent, Vector3(0.2, by + 3.1, 1.0), Color("#ffad64"), 1.45, 7.5)
		_local_light(parent, Vector3(5.3, by + 3.1, -0.5), Color("#cbe6f5"), 1.35, 7.5)
	else:
		# Maya's bunker: West Bio-Medical & Cistern Bay, Center Cozy Cabin Quarters, East Comms & Entry
		_build_bunker_partition_door(world, parent, -2.6, -3.95, 4.35, 2.2, by, wall_h, m.tile, {
			"id": &"door_maya_medbay",
			"label": "Shelter 11 Medbay door",
			"style": "conservatory",
			"yaw": PI * 0.5,
			"swing_into_neg_z": true,
		})
		_build_bunker_partition_door(world, parent, 2.6, -3.95, 4.35, 1.8, by, wall_h, m.cedar, {
			"id": &"door_maya_comms",
			"label": "Shelter 11 Entry door",
			"style": "wood",
			"yaw": -PI * 0.5,
			"swing_into_neg_z": true,
		})
		# Floor finishes per room
		world.box(Vector3(-5.3, by + 0.015, 0.2), Vector3(5.2, 0.03, 7.8), m.tile, parent)
		world.box(Vector3(0.0, by + 0.015, 0.2), Vector3(4.8, 0.03, 7.8), m.hardwood, parent)
		world.box(Vector3(0.0, by + 0.035, -0.2), Vector3(2.4, 0.02, 2.2), m.rug_warm, parent)
		# Cistern tank, medical counter, cozy daybed, round dining table, radio console
		world.cylinder(Vector3(-6.6, by + 1.15, -2.4), 0.90, 2.20, m.blue, parent)
		world.box(Vector3(-4.2, by + 0.45, 2.8), Vector3(2.4, 0.88, 0.72), m.brushed_steel, parent, true)
		world.box(Vector3(-4.2, by + 0.92, 2.8), Vector3(0.65, 0.08, 0.42), m.ceramic, parent)
		world.box(Vector3(0.0, by + 0.36, -3.1), Vector3(2.2, 0.46, 1.15), m.cedar, parent, true)
		world.box(Vector3(0.0, by + 0.62, -3.1), Vector3(2.1, 0.12, 1.05), m.rug_warm, parent)
		world.cylinder(Vector3(0.0, by + 0.76, 0.2), 0.62, 0.08, m.hardwood, parent)
		world.cylinder(Vector3(0.0, by + 0.38, 0.2), 0.09, 0.76, m.steel, parent)
		world.box(Vector3(6.2, by + 0.45, -2.6), Vector3(2.8, 0.90, 0.85), m.slate, parent, true)
		world.box(Vector3(6.2, by + 1.15, -2.85), Vector3(0.85, 0.48, 0.15), m.screen, parent)
		_local_light(parent, Vector3(-5.2, by + 3.1, 0.0), Color("#d4f0ff"), 1.40, 7.5)
		_local_light(parent, Vector3(0.0, by + 3.1, 0.0), Color("#ffb870"), 1.50, 7.5)
		_local_light(parent, Vector3(5.2, by + 3.1, -0.5), Color("#ffd298"), 1.35, 7.5)

static func _build_bunker_partition_door(world: BlackpineWorld, parent: Node3D, x_wall: float, z_start: float, z_end: float, door_z: float, by: float, wall_h: float, wall_mat: Material, door_spec: Dictionary) -> void:
	var m: Dictionary = world.material
	var door_w := 1.50
	var door_h := 2.52
	var gap_half := door_w * 0.5 + 0.08
	var n_len := (door_z - gap_half) - z_start
	if n_len > 0.05:
		world.box(Vector3(x_wall, by + wall_h * 0.5, z_start + n_len * 0.5), Vector3(0.18, wall_h, n_len), wall_mat, parent, true)
	var s_len := z_end - (door_z + gap_half)
	if s_len > 0.05:
		world.box(Vector3(x_wall, by + wall_h * 0.5, (door_z + gap_half) + s_len * 0.5), Vector3(0.18, wall_h, s_len), wall_mat, parent, true)
	var header_h := maxf(0.20, wall_h - door_h)
	world.box(Vector3(x_wall, by + door_h + header_h * 0.5, door_z), Vector3(0.18, header_h, gap_half * 2.0), wall_mat, parent, true)
	for jz in [door_z - gap_half + 0.04, door_z + gap_half - 0.04]:
		world.box(Vector3(x_wall, by + door_h * 0.5, jz), Vector3(0.24, door_h, 0.08), m.wood, parent)
	world.box(Vector3(x_wall, by + door_h + 0.04, door_z), Vector3(0.24, 0.08, gap_half * 2.0), m.wood, parent)
	var spec := door_spec.duplicate()
	spec["position"] = Vector3(x_wall, by, door_z)
	spec["width"] = door_w
	spec["height"] = door_h
	world.add_door(spec, parent)

static func _build_stair_ramp(parent: Node3D, from: Vector3, to: Vector3, width: float) -> void:
	var half := Vector3(width * 0.5, 0.0, 0.0)
	var faces := PackedVector3Array([
		from - half, to - half, to + half,
		from - half, to + half, from + half,
	])
	var body := StaticBody3D.new()
	var col := CollisionShape3D.new()
	var shape := ConcavePolygonShape3D.new()
	shape.backface_collision = true
	shape.set_faces(faces)
	col.shape = shape
	body.add_child(col)
	parent.add_child(body)

static func _local_light(parent: Node3D, at: Vector3, color: Color, energy: float, radius: float) -> void:
	var lamp := OmniLight3D.new()
	lamp.position = at
	lamp.light_color = color
	lamp.light_energy = energy
	lamp.omni_range = radius
	lamp.omni_attenuation = 1.3
	parent.add_child(lamp)

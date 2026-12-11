class_name HingedDoor
extends Node3D
## Interactive single- or double-leaf hinged door that starts closed, blocks actors
## and sightlines on Layers.DOOR, and toggles open/closed when interacted with.

var door_id: StringName = &""
var door_label := "Door"
var door_width := 1.54
var door_height := 2.70
var door_thickness := 0.06
var double_leaf := false
var swing_into_neg_z := true
var is_open := false
var open_progress := 0.0
var swing_speed := 4.4

var _leaves: Array[Dictionary] = []
var _handles: Array[Node3D] = []
var _close_shape: BoxShape3D

func setup(world: Node3D, spec: Dictionary, materials: Dictionary) -> void:
	door_id = StringName(spec.get("id", &"door"))
	door_label = str(spec.get("label", "Door"))
	door_width = float(spec.get("width", 1.54))
	door_height = float(spec.get("height", 2.70))
	door_thickness = float(spec.get("thickness", 0.06))
	double_leaf = bool(spec.get("double_leaf", false))
	swing_into_neg_z = bool(spec.get("swing_into_neg_z", true))
	var style := str(spec.get("style", "wood"))
	var start_open := bool(spec.get("open", false))
	is_open = start_open
	open_progress = 1.0 if start_open else 0.0

	_close_shape = BoxShape3D.new()
	_close_shape.size = Vector3(maxf(0.4, door_width - 0.14), maxf(0.6, door_height - 0.20), 0.10)

	var handle_mat: Material = materials.get("brushed_steel", materials.get("steel"))
	var panel_mat: Material = _resolve_panel_mat(style, materials, spec.get("material"))
	var trim_mat: Material = _resolve_trim_mat(style, materials)

	var leaf_configs: Array = []
	var max_angle := PI * 0.48
	if double_leaf:
		var lw := door_width * 0.5 - 0.004
		var dir_l := 1.0 if swing_into_neg_z else -1.0
		var dir_r := -1.0 if swing_into_neg_z else 1.0
		leaf_configs.append({"hinge_x": -door_width * 0.5, "dir_x": 1.0, "width": lw, "col_pad": 0.01, "open_angle": dir_l * max_angle})
		leaf_configs.append({"hinge_x": door_width * 0.5, "dir_x": -1.0, "width": lw, "col_pad": 0.01, "open_angle": dir_r * max_angle})
	else:
		var dir_s := 1.0 if swing_into_neg_z else -1.0
		leaf_configs.append({"hinge_x": -door_width * 0.5, "dir_x": 1.0, "width": door_width, "col_pad": 0.0, "open_angle": dir_s * max_angle})

	for idx in range(leaf_configs.size()):
		var cfg: Dictionary = leaf_configs[idx]
		var lw: float = cfg.width
		var dir_x: float = cfg.dir_x
		var pivot := Node3D.new()
		pivot.name = "LeafPivot_%d" % idx
		pivot.position = Vector3(float(cfg.hinge_x), 0.0, 0.0)
		add_child(pivot)

		var body := AnimatableBody3D.new()
		body.name = "DoorLeaf_%d" % idx
		body.sync_to_physics = false
		body.collision_layer = Layers.DOOR
		body.collision_mask = 0
		if style == "steel":
			body.add_to_group("steel_surface")
		pivot.add_child(body)

		var col := CollisionShape3D.new()
		var box_shape := BoxShape3D.new()
		var col_w := lw + float(cfg.get("col_pad", 0.0))
		box_shape.size = Vector3(col_w, door_height, door_thickness)
		col.shape = box_shape
		col.position = Vector3(dir_x * col_w * 0.5, door_height * 0.5, 0.0)
		body.add_child(col)

		_build_leaf_visuals(world, body, dir_x, lw, style, panel_mat, trim_mat, handle_mat, materials)

		var handle_anchor := Node3D.new()
		handle_anchor.position = Vector3(dir_x * lw * 0.62, minf(1.12, door_height * 0.48), 0.0)
		pivot.add_child(handle_anchor)
		_handles.append(handle_anchor)

		_leaves.append({
			"pivot": pivot,
			"body": body,
			"open_angle": float(cfg.open_angle),
		})
		pivot.rotation.y = float(cfg.open_angle) * open_progress

func _resolve_panel_mat(style: String, materials: Dictionary, explicit: Variant) -> Material:
	if explicit is Material:
		return explicit as Material
	match style:
		"kerala_teak":
			return materials.get("teak", materials.get("hardwood"))
		"conservatory":
			return materials.get("cedar", materials.get("wood"))
		"barn_dutch":
			return materials.get("barnwood", materials.get("wood"))
		"steel":
			return materials.get("slate", materials.get("brushed_steel"))
		"shed":
			return materials.get("wood", materials.get("barnwood"))
		_:
			return materials.get("hardwood", materials.get("wood"))

func _resolve_trim_mat(style: String, materials: Dictionary) -> Material:
	match style:
		"kerala_teak":
			return materials.get("brass", materials.get("wood"))
		"steel":
			return materials.get("brushed_steel", materials.get("steel"))
		"barn_dutch", "shed":
			return materials.get("rust", materials.get("steel"))
		_:
			return materials.get("wood", materials.get("cedar"))

func _build_leaf_visuals(world: Node3D, body: Node3D, dir_x: float, lw: float, style: String, panel_mat: Material, trim_mat: Material, handle_mat: Material, materials: Dictionary) -> void:
	var cx := dir_x * lw * 0.5
	var glass_mat: Material = materials.get("glass")
	var steel_mat: Material = materials.get("steel", trim_mat)

	if style == "conservatory" and glass_mat != null:
		# Solid lower cedar rail + tall glazed upper window + perimeter stiles
		var lower_h := clampf(door_height * 0.36, 0.72, 1.05)
		var st_w := 0.11
		_make_box(body, Vector3(cx, lower_h * 0.5, 0.0), Vector3(lw, lower_h, door_thickness), panel_mat)
		_make_box(body, Vector3(cx, door_height - 0.08, 0.0), Vector3(lw, 0.16, door_thickness), panel_mat)
		_make_box(body, Vector3(dir_x * st_w * 0.5, door_height * 0.5, 0.0), Vector3(st_w, door_height, door_thickness), panel_mat)
		_make_box(body, Vector3(dir_x * (lw - st_w * 0.5), door_height * 0.5, 0.0), Vector3(st_w, door_height, door_thickness), panel_mat)
		var win_h := maxf(0.4, door_height - lower_h - 0.16)
		_make_box(body, Vector3(cx, lower_h + win_h * 0.5, 0.0), Vector3(maxf(0.2, lw - st_w * 2.0), win_h, 0.025), glass_mat, false)
	elif style == "barn_dutch" and world != null and world.has_method("_grid_mesh"):
		# Barnwood Dutch lower door + wire-mesh upper screen window
		var lower_h := clampf(door_height * 0.44, 0.90, 1.18)
		var st_w := 0.11
		_make_box(body, Vector3(cx, lower_h * 0.5, 0.0), Vector3(lw, lower_h, door_thickness), panel_mat)
		_make_box(body, Vector3(cx, lower_h + 0.04, 0.0), Vector3(lw, 0.08, door_thickness + 0.015), trim_mat)
		_make_box(body, Vector3(cx, door_height - 0.07, 0.0), Vector3(lw, 0.14, door_thickness), panel_mat)
		_make_box(body, Vector3(dir_x * st_w * 0.5, door_height * 0.5, 0.0), Vector3(st_w, door_height, door_thickness), panel_mat)
		_make_box(body, Vector3(dir_x * (lw - st_w * 0.5), door_height * 0.5, 0.0), Vector3(st_w, door_height, door_thickness), panel_mat)
		var mesh_h := maxf(0.4, door_height - lower_h - 0.14)
		var wire := MeshInstance3D.new()
		wire.mesh = world._grid_mesh(maxf(0.2, lw - st_w * 2.0), mesh_h, 0.18, 0.016)
		wire.material_override = steel_mat
		wire.position = Vector3(cx, lower_h + mesh_h * 0.5, 0.0)
		wire.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		body.add_child(wire)
	else:
		# Main solid door slab
		_make_box(body, Vector3(cx, door_height * 0.5, 0.0), Vector3(lw, door_height, door_thickness), panel_mat)
		if style == "steel":
			for ry in [0.22, door_height * 0.50, door_height - 0.18]:
				_make_box(body, Vector3(cx, ry, 0.0), Vector3(lw - 0.04, 0.07, door_thickness + 0.016), trim_mat)
			if glass_mat != null and door_height >= 2.0:
				_make_box(body, Vector3(cx, door_height * 0.68, 0.0), Vector3(clampf(lw * 0.42, 0.22, 0.42), 0.36, door_thickness + 0.008), glass_mat, false)
		elif style == "kerala_teak":
			# Traditional Kerala carved teak door with brass straps & decorative studs
			for ry in [0.24, door_height * 0.50, door_height - 0.20]:
				_make_box(body, Vector3(cx, ry, 0.0), Vector3(lw - 0.06, 0.06, door_thickness + 0.018), trim_mat)
			var panel_col := 2
			for pr in [0.35, 0.65]:
				for pc in range(panel_col):
					var px := dir_x * lerpf(lw * 0.28, lw * 0.72, float(pc))
					_make_box(body, Vector3(px, door_height * pr, 0.0), Vector3(0.09, 0.09, door_thickness + 0.024), trim_mat)
		elif style == "shed":
			_make_box(body, Vector3(cx, 0.35, 0.0), Vector3(lw - 0.06, 0.08, door_thickness + 0.018), trim_mat)
			_make_box(body, Vector3(cx, door_height - 0.32, 0.0), Vector3(lw - 0.06, 0.08, door_thickness + 0.018), trim_mat)
		else:
			# Architectural raised-panel moldings on wooden interior door
			_make_box(body, Vector3(cx, door_height * 0.50, 0.0), Vector3(lw - 0.22, 0.09, door_thickness + 0.012), trim_mat)
			if glass_mat != null and door_height >= 2.1:
				_make_box(body, Vector3(cx, door_height * 0.72, 0.0), Vector3(maxf(0.24, lw - 0.34), 0.52, door_thickness + 0.006), glass_mat, false)

	# Door lever/latch handles on both faces near free edge
	var hy := minf(1.06, door_height * 0.45)
	var hx := dir_x * maxf(0.18, lw - 0.13)
	for side_z in [-1.0, 1.0]:
		_make_box(body, Vector3(hx, hy, side_z * (door_thickness * 0.5 + 0.032)), Vector3(0.11, 0.032, 0.048), handle_mat, false)
		_make_box(body, Vector3(hx - dir_x * 0.04, hy, side_z * (door_thickness * 0.5 + 0.048)), Vector3(0.13, 0.024, 0.022), handle_mat, false)

func _make_box(parent: Node3D, at: Vector3, dims: Vector3, mat: Material, shadows := true) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = dims
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = at
	if not shadows:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi

func step_door(delta: float) -> void:
	var goal := 1.0 if is_open else 0.0
	if is_equal_approx(open_progress, goal):
		return
	open_progress = move_toward(open_progress, goal, delta * swing_speed)
	var eased := smoothstep(0.0, 1.0, open_progress)
	for leaf in _leaves:
		var pivot: Node3D = leaf.pivot
		if is_instance_valid(pivot):
			pivot.rotation.y = float(leaf.open_angle) * eased

func toggle() -> bool:
	if is_open and _closing_obstructed():
		return false
	is_open = not is_open
	return true

func _closing_obstructed() -> bool:
	if _close_shape == null or not is_inside_tree():
		return false
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = _close_shape
	var center_local := Vector3(0.0, door_height * 0.5, 0.0)
	query.transform = Transform3D(global_transform.basis.orthonormalized(), to_global(center_local))
	query.collision_mask = Layers.PLAYER | Layers.ENEMY | Layers.VEHICLE
	return not get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty()

func get_interact_point(from: Vector3, forward := Vector3.ZERO) -> Vector3:
	if _handles.is_empty():
		return global_position + Vector3(0.0, 1.05, 0.0)
	var flat_fwd := Vector3(forward.x, 0.0, forward.z)
	if flat_fwd.length_squared() > 0.0001:
		flat_fwd = flat_fwd.normalized()
	else:
		flat_fwd = Vector3.ZERO
	var best: Vector3 = _handles[0].global_position
	var best_score := INF
	for h in _handles:
		var pt: Vector3 = h.global_position
		var off := pt - from
		var dist := off.length()
		var score := dist
		if flat_fwd != Vector3.ZERO:
			var flat_dir := Vector3(off.x, 0.0, off.z)
			if flat_dir.length_squared() > 0.0001:
				score -= flat_fwd.dot(flat_dir.normalized()) * 1.35
		if score < best_score:
			best_score = score
			best = pt
	return best

func interact_prompt() -> String:
	return ("E  Close %s" % door_label) if is_open else ("E  Open %s" % door_label)

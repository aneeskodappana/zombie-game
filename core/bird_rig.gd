class_name BirdRig
extends RefCounted
## Builds a runtime Skeleton3D, Skin, feathered wing meshes, and Idle/TakeOff/Fly/Land
## AnimationPlayer around a static perched bird MeshInstance3D so crows, owls, and
## eagles shift weight and look around while perched, tuck legs and flap articulated
## wings in flight, and extend legs when landing.

static var _rig_cache: Dictionary = {}

const BIRD_SPECS := {
	"crow": {
		"torso_y": 0.24,
		"torso_z": 0.0,
		"head": Vector3(0.01, 0.30, 0.05),
		"head_y": 0.29,
		"head_z": 0.03,
		"head_y_span": 0.07,
		"head_z_span": 0.08,
		"leg_x": 0.044,
		"leg_y": 0.13,
		"leg_z": 0.01,
		"tail_z": -0.06,
		"sh_x": 0.062,
		"sh_y": 0.27,
		"sh_z": 0.03,
		"span_inner": 0.22,
		"span_outer": 0.22,
		"chord": 0.17,
		"wing_color": Color(0.11, 0.12, 0.15),
		"tip_color": Color(0.07, 0.08, 0.10),
		"pre_rotate_y": 0.0,
	},
	"owl": {
		"torso_y": 0.32,
		"torso_z": 0.0,
		"head": Vector3(-0.04, 0.42, 0.04),
		"head_y": 0.40,
		"head_z": -0.04,
		"head_y_span": 0.09,
		"head_z_span": 0.10,
		"leg_x": 0.068,
		"leg_y": 0.17,
		"leg_z": 0.0,
		"tail_z": -0.07,
		"sh_x": 0.105,
		"sh_y": 0.37,
		"sh_z": 0.02,
		"span_inner": 0.30,
		"span_outer": 0.28,
		"chord": 0.24,
		"wing_color": Color(0.84, 0.82, 0.78),
		"tip_color": Color(0.46, 0.40, 0.35),
		"pre_rotate_y": 0.20,
	},
	"eagle": {
		"torso_y": 0.43,
		"torso_z": 0.0,
		"head": Vector3(0.0, 0.56, 0.09),
		"head_y": 0.54,
		"head_z": 0.04,
		"head_y_span": 0.12,
		"head_z_span": 0.14,
		"leg_x": 0.082,
		"leg_y": 0.23,
		"leg_z": 0.02,
		"tail_z": -0.10,
		"sh_x": 0.115,
		"sh_y": 0.49,
		"sh_z": 0.05,
		"span_inner": 0.42,
		"span_outer": 0.40,
		"chord": 0.30,
		"wing_color": Color(0.22, 0.15, 0.10),
		"tip_color": Color(0.14, 0.10, 0.07),
		"pre_rotate_y": 0.0,
	},
}

static func build_bird_rig(root: Node3D, kind: String) -> AnimationPlayer:
	var meshes := root.find_children("*", "MeshInstance3D", true, false)
	if meshes.is_empty():
		return null
	var src_mi := meshes[0] as MeshInstance3D
	if src_mi == null or src_mi.mesh == null:
		return null

	var specs: Dictionary = BIRD_SPECS.get(kind, BIRD_SPECS["crow"])
	var data: Dictionary
	if _rig_cache.has(kind):
		data = _rig_cache[kind]
	else:
		var skinned_mesh := _skin_mesh(src_mi.mesh, specs)
		var inner_wing := _make_wing_panel(float(specs.span_inner), float(specs.chord), Color(specs.wing_color), false)
		var outer_wing := _make_wing_panel(float(specs.span_outer), float(specs.chord) * 0.82, Color(specs.tip_color), true)
		var lib := _build_animation_library(specs)
		data = {
			"mesh": skinned_mesh,
			"inner_wing": inner_wing,
			"outer_wing": outer_wing,
			"library": lib,
			"specs": specs,
		}
		_rig_cache[kind] = data

	var skel := Skeleton3D.new()
	skel.name = "Skeleton3D"
	var torso_pos := Vector3(0.0, float(specs.torso_y), float(specs.torso_z))
	var head_pos: Vector3 = specs.head
	var leg_x := float(specs.leg_x)
	var leg_y := float(specs.leg_y)
	var leg_z := float(specs.leg_z)
	var sh_x := float(specs.sh_x)
	var sh_y := float(specs.sh_y)
	var sh_z := float(specs.sh_z)
	var span_in := float(specs.span_inner)

	_add_bone(skel, "Torso", -1, torso_pos)                                           # 0
	_add_bone(skel, "Head", 0, head_pos - torso_pos)                                  # 1
	_add_bone(skel, "LegL", 0, Vector3(leg_x, leg_y, leg_z) - torso_pos)              # 2
	_add_bone(skel, "LegR", 0, Vector3(-leg_x, leg_y, leg_z) - torso_pos)             # 3
	_add_bone(skel, "WingL_Inner", 0, Vector3(sh_x, sh_y, sh_z) - torso_pos)          # 4
	_add_bone(skel, "WingL_Outer", 4, Vector3(span_in, 0.0, -0.02))                   # 5
	_add_bone(skel, "WingR_Inner", 0, Vector3(-sh_x, sh_y, sh_z) - torso_pos)         # 6
	_add_bone(skel, "WingR_Outer", 6, Vector3(-span_in, 0.0, -0.02))                  # 7
	skel.reset_bone_poses()

	var skin := Skin.new()
	for bi in range(skel.get_bone_count()):
		skin.add_bind(bi, skel.get_bone_global_rest(bi).affine_inverse())

	src_mi.mesh = data.mesh
	src_mi.skin = skin
	src_mi.get_parent().remove_child(src_mi)
	skel.add_child(src_mi)
	src_mi.skeleton = NodePath("..")
	src_mi.transform = Transform3D.IDENTITY
	root.add_child(skel)

	for side in ["L", "R"]:
		var sgn := 1.0 if side == "L" else -1.0
		var att_in := BoneAttachment3D.new()
		att_in.name = "WingAttach_%s_Inner" % side
		att_in.bone_name = "Wing%s_Inner" % side
		att_in.visible = false
		skel.add_child(att_in)
		var mi_in := MeshInstance3D.new()
		mi_in.mesh = data.inner_wing
		mi_in.scale.x = sgn
		mi_in.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi_in.visibility_range_end = 70.0
		att_in.add_child(mi_in)

		var att_out := BoneAttachment3D.new()
		att_out.name = "WingAttach_%s_Outer" % side
		att_out.bone_name = "Wing%s_Outer" % side
		att_out.visible = false
		skel.add_child(att_out)
		var mi_out := MeshInstance3D.new()
		mi_out.mesh = data.outer_wing
		mi_out.scale.x = sgn
		mi_out.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi_out.visibility_range_end = 70.0
		att_out.add_child(mi_out)

	var anim := AnimationPlayer.new()
	anim.name = "BirdAnimPlayer"
	anim.add_animation_library("", data.library.duplicate(true))
	root.add_child(anim)
	anim.root_node = NodePath("..")
	for clip_name in anim.get_animation_list():
		anim.get_animation(clip_name).loop_mode = Animation.LOOP_LINEAR
	return anim

static func _add_bone(skel: Skeleton3D, bname: String, parent_idx: int, rest_pos: Vector3) -> void:
	var idx := skel.add_bone(bname)
	skel.set_bone_parent(idx, parent_idx)
	skel.set_bone_rest(idx, Transform3D(Basis.IDENTITY, rest_pos))

static func _skin_mesh(src: Mesh, specs: Dictionary) -> ArrayMesh:
	var out := ArrayMesh.new()
	var head_y := float(specs.head_y)
	var head_z := float(specs.head_z)
	var head_y_span := float(specs.head_y_span)
	var head_z_span := float(specs.head_z_span)
	var leg_y := float(specs.leg_y)
	var tail_z := float(specs.tail_z)
	var sh_x := float(specs.sh_x)
	var sh_y := float(specs.sh_y)
	var sh_z := float(specs.sh_z)
	var pre_rotate_y := float(specs.get("pre_rotate_y", 0.0))
	var rot_basis := Basis(Vector3.UP, pre_rotate_y)

	for surf in range(src.get_surface_count()):
		var arrays := src.surface_get_arrays(surf)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var vcount := verts.size()
		if absf(pre_rotate_y) > 0.0001:
			for vi in range(vcount):
				verts[vi] = rot_basis * verts[vi]
			arrays[Mesh.ARRAY_VERTEX] = verts
			var norms_v = arrays[Mesh.ARRAY_NORMAL]
			if norms_v is PackedVector3Array:
				var norms: PackedVector3Array = norms_v
				for ni in range(norms.size()):
					norms[ni] = (rot_basis * norms[ni]).normalized()
				arrays[Mesh.ARRAY_NORMAL] = norms
			var tang_v = arrays[Mesh.ARRAY_TANGENT]
			if tang_v is PackedFloat32Array:
				var tangs: PackedFloat32Array = tang_v
				for ti in range(0, tangs.size() - 3, 4):
					var tv := rot_basis * Vector3(tangs[ti], tangs[ti + 1], tangs[ti + 2])
					tangs[ti] = tv.x
					tangs[ti + 1] = tv.y
					tangs[ti + 2] = tv.z
				arrays[Mesh.ARRAY_TANGENT] = tangs

		var bones := PackedInt32Array()
		bones.resize(vcount * 4)
		var weights := PackedFloat32Array()
		weights.resize(vcount * 4)

		for i in range(vcount):
			var v := verts[i]
			var b0 := 0
			var b1 := 0
			var w0 := 1.0
			var w1 := 0.0

			if v.y > head_y and v.z > head_z:
				var hy := clampf((v.y - head_y) / head_y_span, 0.0, 1.0)
				var hz := clampf((v.z - head_z) / head_z_span, 0.0, 1.0)
				var wh := smoothstep(0.0, 1.0, minf(hy, hz))
				b0 = 0
				b1 = 1
				w0 = 1.0 - wh
				w1 = wh
			elif v.y < leg_y and v.z > tail_z:
				var wl := 1.0 - smoothstep(leg_y * 0.55, leg_y, v.y)
				b0 = 0
				b1 = 2 if v.x >= 0.0 else 3
				w0 = 1.0 - wl
				w1 = wl
			elif absf(v.x) > sh_x * 0.72 and v.y >= leg_y and v.y <= sh_y + head_y_span * 0.5 and v.z <= sh_z + 0.04:
				# Gentle shoulder-feather pulse on the torso flank (capped at 0.25 so folded flank never tears).
				var wx := smoothstep(sh_x * 0.72, sh_x * 1.35, absf(v.x))
				var wy := 1.0 - smoothstep(sh_y, sh_y + head_y_span * 0.5, v.y)
				var ws := wx * wy * 0.22
				b0 = 0
				b1 = 4 if v.x >= 0.0 else 6
				w0 = 1.0 - ws
				w1 = ws

			var base := i * 4
			bones[base] = b0
			bones[base + 1] = b1
			bones[base + 2] = 0
			bones[base + 3] = 0
			weights[base] = w0
			weights[base + 1] = w1
			weights[base + 2] = 0.0
			weights[base + 3] = 0.0

		arrays[Mesh.ARRAY_BONES] = bones
		arrays[Mesh.ARRAY_WEIGHTS] = weights
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		var mat := src.surface_get_material(surf)
		if mat != null:
			out.surface_set_material(surf, mat)
	return out

## Builds a cambered, feathered wing panel (+X span from 0..span, +Z leading edge, -Z trailing feathers).
static func _make_wing_panel(span: float, chord: float, base_col: Color, is_outer: bool) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var mat := StandardMaterial3D.new()
	mat.albedo_color = base_col
	mat.roughness = 0.88
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	var nx := 7
	var nz := 4
	var pts: Array = []
	for ix in range(nx + 1):
		var u := float(ix) / float(nx)
		var row: Array = []
		var x := u * span
		var sweep_z := -u * span * (0.28 if is_outer else 0.08)
		var local_chord := chord * (lerpf(0.84, 0.34, u * u) if is_outer else lerpf(1.0, 0.84, u))
		var camber := chord * 0.06 * (1.0 - u * 0.5)
		for iz in range(nz + 1):
			var v := float(iz) / float(nz)  # 0 = leading edge, 1 = trailing edge
			var z := sweep_z + lerpf(chord * 0.28, chord * 0.28 - local_chord, v)
			# Serrated primary feather tips at the trailing/outer edge
			if is_outer and iz == nz and ix > 0:
				z -= chord * (0.14 if ix % 2 == 1 else 0.04) * (0.5 + 0.5 * u)
			var y := sin(PI * v) * camber - (0.012 * u if is_outer else 0.0)
			var shade := base_col.lerp(base_col.darkened(0.28), v * 0.65 + u * 0.25)
			row.append({"p": Vector3(x, y, z), "c": shade})
		pts.append(row)

	for ix in range(nx):
		for iz in range(nz):
			var a: Dictionary = pts[ix][iz]
			var b: Dictionary = pts[ix + 1][iz]
			var c: Dictionary = pts[ix + 1][iz + 1]
			var d: Dictionary = pts[ix][iz + 1]
			st.set_color(a.c); st.add_vertex(a.p)
			st.set_color(b.c); st.add_vertex(b.p)
			st.set_color(c.c); st.add_vertex(c.p)
			st.set_color(a.c); st.add_vertex(a.p)
			st.set_color(c.c); st.add_vertex(c.p)
			st.set_color(d.c); st.add_vertex(d.p)

	st.generate_normals()
	var mesh := st.commit()
	mat.vertex_color_use_as_albedo = true
	mesh.surface_set_material(0, mat)
	return mesh

static func _build_animation_library(specs: Dictionary) -> AnimationLibrary:
	var lib := AnimationLibrary.new()
	var torso_pos := Vector3(0.0, float(specs.torso_y), float(specs.torso_z))
	lib.add_animation(&"Idle", _make_idle_anim(torso_pos))
	lib.add_animation(&"TakeOff", _make_flight_anim(torso_pos, 0.34, true))
	lib.add_animation(&"Fly", _make_flight_anim(torso_pos, 1.80, false))
	lib.add_animation(&"Land", _make_landing_anim(torso_pos))
	return lib

static func _make_idle_anim(torso_pos: Vector3) -> Animation:
	var anim := Animation.new()
	anim.length = 3.2
	anim.loop_mode = Animation.LOOP_LINEAR
	var t_pos := anim.add_track(Animation.TYPE_POSITION_3D)
	anim.track_set_path(t_pos, "Skeleton3D:Torso")
	var t_head := anim.add_track(Animation.TYPE_ROTATION_3D)
	anim.track_set_path(t_head, "Skeleton3D:Head")
	var t_leg_l := anim.add_track(Animation.TYPE_ROTATION_3D)
	anim.track_set_path(t_leg_l, "Skeleton3D:LegL")
	var t_leg_r := anim.add_track(Animation.TYPE_ROTATION_3D)
	anim.track_set_path(t_leg_r, "Skeleton3D:LegR")

	for step in range(17):
		var frac := float(step) / 16.0
		var t := frac * anim.length
		var ph := TAU * frac
		# Subtle breathing & leg weight-shift while perched
		var squat := maxf(0.0, sin(ph * 2.0)) * 0.012
		anim.position_track_insert_key(t_pos, t, torso_pos + Vector3(sin(ph) * 0.008, -squat, 0.0))
		var head_yaw := sin(ph) * 0.32 + sin(ph * 2.0 + 0.7) * 0.14
		var head_pitch := sin(ph * 2.0) * 0.10 - 0.04
		var head_roll := cos(ph) * 0.09
		anim.rotation_track_insert_key(t_head, t, Quaternion.from_euler(Vector3(head_pitch, head_yaw, head_roll)))
		anim.rotation_track_insert_key(t_leg_l, t, Quaternion.from_euler(Vector3(-squat * 4.5 + maxf(0.0, sin(ph)) * 0.08, 0.0, 0.0)))
		anim.rotation_track_insert_key(t_leg_r, t, Quaternion.from_euler(Vector3(-squat * 4.5 + maxf(0.0, -sin(ph)) * 0.08, 0.0, 0.0)))

	for bname in ["WingL_Inner", "WingL_Outer", "WingR_Inner", "WingR_Outer"]:
		var tr := anim.add_track(Animation.TYPE_ROTATION_3D)
		anim.track_set_path(tr, "Skeleton3D:" + bname)
		anim.rotation_track_insert_key(tr, 0.0, Quaternion.IDENTITY)
		anim.rotation_track_insert_key(tr, anim.length, Quaternion.IDENTITY)
	return anim

static func set_wings_open(root: Node3D, open: bool) -> void:
	if root == null:
		return
	var skel := root.get_node_or_null("Skeleton3D")
	if skel == null:
		return
	for att_name in ["WingAttach_L_Inner", "WingAttach_L_Outer", "WingAttach_R_Inner", "WingAttach_R_Outer"]:
		var att := skel.get_node_or_null(att_name) as Node3D
		if att != null:
			att.visible = open

static func _make_flight_anim(torso_pos: Vector3, length: float, rapid: bool) -> Animation:
	var anim := Animation.new()
	anim.length = length
	anim.loop_mode = Animation.LOOP_LINEAR
	var samples := 16 if rapid else 32

	var t_pos := anim.add_track(Animation.TYPE_POSITION_3D)
	anim.track_set_path(t_pos, "Skeleton3D:Torso")
	var t_head := anim.add_track(Animation.TYPE_ROTATION_3D)
	anim.track_set_path(t_head, "Skeleton3D:Head")
	var t_leg_l := anim.add_track(Animation.TYPE_ROTATION_3D)
	anim.track_set_path(t_leg_l, "Skeleton3D:LegL")
	var t_leg_r := anim.add_track(Animation.TYPE_ROTATION_3D)
	anim.track_set_path(t_leg_r, "Skeleton3D:LegR")
	var t_wl_in := anim.add_track(Animation.TYPE_ROTATION_3D)
	anim.track_set_path(t_wl_in, "Skeleton3D:WingL_Inner")
	var t_wl_out := anim.add_track(Animation.TYPE_ROTATION_3D)
	anim.track_set_path(t_wl_out, "Skeleton3D:WingL_Outer")
	var t_wr_in := anim.add_track(Animation.TYPE_ROTATION_3D)
	anim.track_set_path(t_wr_in, "Skeleton3D:WingR_Inner")
	var t_wr_out := anim.add_track(Animation.TYPE_ROTATION_3D)
	anim.track_set_path(t_wr_out, "Skeleton3D:WingR_Outer")

	for s in range(samples + 1):
		var frac := float(s) / float(samples)
		var t := frac * anim.length
		var beats := 1.0 if rapid else 3.0
		var ph := TAU * frac * beats
		# In Fly mode, spend the final ~28% of the loop in a brief gliding soar.
		var glide := 0.0 if rapid else smoothstep(0.68, 0.78, frac) * (1.0 - smoothstep(0.92, 1.0, frac))
		var amp := lerpf(0.76 if rapid else 0.68, 0.14, glide)
		var flap := sin(ph) * amp + (0.14 * glide)
		var tip_lag := sin(ph - 0.65) * (amp * 0.58)
		var twist := cos(ph) * (0.22 if rapid else 0.16) * (1.0 - glide)

		# Body rises slightly on the downstroke (when flap drops negative).
		var lift := -sin(ph) * (0.030 if rapid else 0.022) * (1.0 - glide)
		anim.position_track_insert_key(t_pos, t, torso_pos + Vector3(0.0, lift, 0.0))
		anim.rotation_track_insert_key(t_head, t, Quaternion.from_euler(Vector3(0.16, 0.0, 0.0)))

		# Tuck legs cleanly backward under the tail during flight (positive X pitches -Y down/back toward -Z).
		var leg_tuck := (1.05 if not rapid else 0.85) + sin(ph) * 0.10
		anim.rotation_track_insert_key(t_leg_l, t, Quaternion.from_euler(Vector3(leg_tuck, 0.0, 0.06)))
		anim.rotation_track_insert_key(t_leg_r, t, Quaternion.from_euler(Vector3(leg_tuck, 0.0, -0.06)))

		# WingL (+X): +Z rotation flaps UP, -Z rotation flaps DOWN.
		anim.rotation_track_insert_key(t_wl_in, t, Quaternion.from_euler(Vector3(twist, 0.0, flap)))
		anim.rotation_track_insert_key(t_wl_out, t, Quaternion.from_euler(Vector3(twist * 0.6, 0.0, tip_lag)))
		# WingR (-X): -Z rotation flaps UP, +Z rotation flaps DOWN.
		anim.rotation_track_insert_key(t_wr_in, t, Quaternion.from_euler(Vector3(twist, 0.0, -flap)))
		anim.rotation_track_insert_key(t_wr_out, t, Quaternion.from_euler(Vector3(twist * 0.6, 0.0, -tip_lag)))
	return anim

static func _make_landing_anim(torso_pos: Vector3) -> Animation:
	var anim := Animation.new()
	anim.length = 0.45
	anim.loop_mode = Animation.LOOP_LINEAR
	var samples := 12

	var t_pos := anim.add_track(Animation.TYPE_POSITION_3D)
	anim.track_set_path(t_pos, "Skeleton3D:Torso")
	var t_head := anim.add_track(Animation.TYPE_ROTATION_3D)
	anim.track_set_path(t_head, "Skeleton3D:Head")
	var t_leg_l := anim.add_track(Animation.TYPE_ROTATION_3D)
	anim.track_set_path(t_leg_l, "Skeleton3D:LegL")
	var t_leg_r := anim.add_track(Animation.TYPE_ROTATION_3D)
	anim.track_set_path(t_leg_r, "Skeleton3D:LegR")
	var t_wl_in := anim.add_track(Animation.TYPE_ROTATION_3D)
	anim.track_set_path(t_wl_in, "Skeleton3D:WingL_Inner")
	var t_wl_out := anim.add_track(Animation.TYPE_ROTATION_3D)
	anim.track_set_path(t_wl_out, "Skeleton3D:WingL_Outer")
	var t_wr_in := anim.add_track(Animation.TYPE_ROTATION_3D)
	anim.track_set_path(t_wr_in, "Skeleton3D:WingR_Inner")
	var t_wr_out := anim.add_track(Animation.TYPE_ROTATION_3D)
	anim.track_set_path(t_wr_out, "Skeleton3D:WingR_Outer")

	for s in range(samples + 1):
		var frac := float(s) / float(samples)
		var t := frac * anim.length
		var ph := TAU * frac
		var flap := 0.28 + sin(ph) * 0.42
		anim.position_track_insert_key(t_pos, t, torso_pos + Vector3(0.0, -sin(ph) * 0.018, 0.0))
		anim.rotation_track_insert_key(t_head, t, Quaternion.from_euler(Vector3(-0.08, 0.0, 0.0)))
		# Legs reach forward/downward to grip the perch
		anim.rotation_track_insert_key(t_leg_l, t, Quaternion.from_euler(Vector3(-0.42 + sin(ph) * 0.12, 0.0, 0.0)))
		anim.rotation_track_insert_key(t_leg_r, t, Quaternion.from_euler(Vector3(-0.42 + sin(ph) * 0.12, 0.0, 0.0)))
		anim.rotation_track_insert_key(t_wl_in, t, Quaternion.from_euler(Vector3(-0.35, 0.0, flap)))
		anim.rotation_track_insert_key(t_wl_out, t, Quaternion.from_euler(Vector3(-0.20, 0.0, sin(ph - 0.5) * 0.35)))
		anim.rotation_track_insert_key(t_wr_in, t, Quaternion.from_euler(Vector3(-0.35, 0.0, -flap)))
		anim.rotation_track_insert_key(t_wr_out, t, Quaternion.from_euler(Vector3(-0.20, 0.0, -sin(ph - 0.5) * 0.35)))
	return anim

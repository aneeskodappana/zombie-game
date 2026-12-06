class_name QuadrupedRig
extends RefCounted
## Builds a runtime 10-bone Skeleton3D, Skin, and Walk/Gallop/Idle AnimationPlayer
## around a simplified static standing quadruped MeshInstance3D so photorealistic
## 3D models walk and run with articulated leg flow.

const LEG_PILLAR_RADIUS := 0.21
const SHOULDER_Y := 0.72
const HIP_Y := 0.74
const KNEE_Y := 0.35

static var _rig_cache: Dictionary = {}

static func build_deertype_rig(root: Node3D, cache_key: String, leg_specs: Dictionary) -> AnimationPlayer:
	var meshes := root.find_children("*", "MeshInstance3D", true, false)
	if meshes.is_empty():
		return null
	var src_mi := meshes[0] as MeshInstance3D
	if src_mi == null or src_mi.mesh == null:
		return null

	var data: Dictionary
	if _rig_cache.has(cache_key):
		data = _rig_cache[cache_key]
	else:
		var skinned_mesh := _skin_mesh(src_mi.mesh, leg_specs)
		var lib := _build_animation_library(leg_specs)
		data = {"mesh": skinned_mesh, "library": lib, "specs": leg_specs}
		_rig_cache[cache_key] = data

	var skel := Skeleton3D.new()
	skel.name = "Skeleton3D"
	var torso_pos := Vector3(0.0, float(leg_specs.get("torso_y", 0.78)), float(leg_specs.get("torso_z", -0.22)))
	var head_pos: Vector3 = leg_specs.get("head", Vector3(0.01, 0.96, 0.24))
	var fl: Vector2 = leg_specs.get("fl", Vector2(0.175, 0.11))
	var fr: Vector2 = leg_specs.get("fr", Vector2(-0.085, 0.10))
	var bl: Vector2 = leg_specs.get("bl", Vector2(0.180, -0.56))
	var br: Vector2 = leg_specs.get("br", Vector2(-0.085, -0.62))

	var shoulder_y := float(leg_specs.get("shoulder_y", SHOULDER_Y))
	var hip_y := float(leg_specs.get("hip_y", HIP_Y))
	var knee_y := float(leg_specs.get("knee_y", KNEE_Y))

	_add_bone(skel, "Torso", -1, torso_pos)
	_add_bone(skel, "Head", 0, head_pos - torso_pos)
	_add_bone(skel, "LegFL_Upper", 0, Vector3(fl.x, shoulder_y, fl.y) - torso_pos)
	_add_bone(skel, "LegFL_Lower", 2, Vector3(0.0, knee_y - shoulder_y, 0.0))
	_add_bone(skel, "LegFR_Upper", 0, Vector3(fr.x, shoulder_y, fr.y) - torso_pos)
	_add_bone(skel, "LegFR_Lower", 4, Vector3(0.0, knee_y - shoulder_y, 0.0))
	_add_bone(skel, "LegBL_Upper", 0, Vector3(bl.x, hip_y, bl.y) - torso_pos)
	_add_bone(skel, "LegBL_Lower", 6, Vector3(0.0, knee_y - hip_y, 0.0))
	_add_bone(skel, "LegBR_Upper", 0, Vector3(br.x, hip_y, br.y) - torso_pos)
	_add_bone(skel, "LegBR_Lower", 8, Vector3(0.0, knee_y - hip_y, 0.0))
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

	var anim := AnimationPlayer.new()
	anim.name = "RiggedAnimPlayer"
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
	var fl: Vector2 = specs.get("fl", Vector2(0.175, 0.11))
	var fr: Vector2 = specs.get("fr", Vector2(-0.085, 0.10))
	var bl: Vector2 = specs.get("bl", Vector2(0.180, -0.56))
	var br: Vector2 = specs.get("br", Vector2(-0.085, -0.62))
	var leg_centers := [fl, fr, bl, br]
	var shoulder_y := float(specs.get("shoulder_y", SHOULDER_Y))
	var hip_y := float(specs.get("hip_y", HIP_Y))
	var knee_y := float(specs.get("knee_y", KNEE_Y))
	var leg_radius := float(specs.get("leg_radius", LEG_PILLAR_RADIUS))
	var leg_vert_min_y := float(specs.get("leg_vert_min_y", 0.42))
	var leg_hips := [shoulder_y, shoulder_y, hip_y, hip_y]
	var head_z: float = float(specs.get("head_z", 0.24))
	var head_y: float = float(specs.get("head_y", 0.90))
	var head_z_span: float = float(specs.get("head_z_span", 0.28))
	var head_y_span: float = float(specs.get("head_y_span", 0.30))
	var pre_rotate_y: float = float(specs.get("pre_rotate_y", 0.0))
	var bake_rest_color: bool = bool(specs.get("bake_rest_color", false))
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
		var colors: PackedColorArray
		if bake_rest_color:
			colors = PackedColorArray()
			colors.resize(vcount)
		var bones := PackedInt32Array()
		bones.resize(vcount * 4)
		var weights := PackedFloat32Array()
		weights.resize(vcount * 4)

		for i in range(vcount):
			var v := verts[i]
			if bake_rest_color:
				colors[i] = Color(clampf(v.x + 0.5, 0.0, 1.0), clampf(v.y, 0.0, 1.0), clampf(v.z * 0.5 + 0.5, 0.0, 1.0), 1.0)
			var b0 := 0
			var b1 := 0
			var b2 := 0
			var w0 := 1.0
			var w1 := 0.0
			var w2 := 0.0

			# Neck / head region
			if v.z > head_z and v.y > head_y:
				var hz := clampf((v.z - head_z) / head_z_span, 0.0, 1.0)
				var hy := clampf((v.y - head_y) / head_y_span, 0.0, 1.0)
				var wh := smoothstep(0.0, 1.0, minf(hz, hy))
				b0 = 0
				b1 = 1
				w0 = 1.0 - wh
				w1 = wh
			else:
				# Nearest of the 4 leg columns (FL=0, FR=1, BL=2, BR=3)
				var best_leg := -1
				var best_dist := INF
				for li in range(4):
					var lc: Vector2 = leg_centers[li]
					var d := Vector2(v.x - lc.x, v.z - lc.y).length()
					if d < best_dist:
						best_dist = d
						best_leg = li
				if best_leg >= 0 and best_dist < leg_radius and v.y < leg_hips[best_leg]:
					var rad_w := 1.0 - smoothstep(leg_radius * 0.58, leg_radius, best_dist)
					var hip_val := float(leg_hips[best_leg])
					var vert_w := 1.0 - smoothstep(leg_vert_min_y, hip_val, v.y)
					var leg_w := clampf(rad_w * vert_w, 0.0, 1.0)
					if leg_w > 0.001:
						var upper_idx := 2 + best_leg * 2
						var lower_idx := upper_idx + 1
						var low_frac := 1.0 - smoothstep(knee_y - knee_y * 0.22, knee_y + knee_y * 0.22, v.y)
						b0 = 0
						w0 = 1.0 - leg_w
						b1 = upper_idx
						w1 = leg_w * (1.0 - low_frac)
						b2 = lower_idx
						w2 = leg_w * low_frac

			var base := i * 4
			bones[base] = b0
			bones[base + 1] = b1
			bones[base + 2] = b2
			bones[base + 3] = 0
			var wsum := w0 + w1 + w2
			if wsum <= 0.0001:
				w0 = 1.0
				w1 = 0.0
				w2 = 0.0
				wsum = 1.0
			weights[base] = w0 / wsum
			weights[base + 1] = w1 / wsum
			weights[base + 2] = w2 / wsum
			weights[base + 3] = 0.0

		if bake_rest_color:
			arrays[Mesh.ARRAY_COLOR] = colors
		arrays[Mesh.ARRAY_BONES] = bones
		arrays[Mesh.ARRAY_WEIGHTS] = weights
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		var mat := src.surface_get_material(surf)
		if mat != null:
			out.surface_set_material(surf, mat)
	return out

static func _build_animation_library(specs: Dictionary) -> AnimationLibrary:
	var lib := AnimationLibrary.new()
	var torso_pos := Vector3(0.0, float(specs.get("torso_y", 0.78)), float(specs.get("torso_z", -0.22)))
	var bob_scale := float(specs.get("bob_scale", 1.0))
	lib.add_animation(&"Idle", _make_idle_anim(torso_pos, bob_scale))
	lib.add_animation(&"Walk", _make_walk_anim(torso_pos, false, bob_scale))
	lib.add_animation(&"Gallop", _make_walk_anim(torso_pos, true, bob_scale))
	return lib

static func _make_idle_anim(torso_pos: Vector3, bob_scale := 1.0) -> Animation:
	var anim := Animation.new()
	anim.length = 3.2
	anim.loop_mode = Animation.LOOP_LINEAR
	var t_pos := anim.add_track(Animation.TYPE_POSITION_3D)
	anim.track_set_path(t_pos, "Skeleton3D:Torso")
	var t_head := anim.add_track(Animation.TYPE_ROTATION_3D)
	anim.track_set_path(t_head, "Skeleton3D:Head")
	for step in range(9):
		var t := float(step) * 0.4
		var ph := TAU * t / anim.length
		anim.position_track_insert_key(t_pos, t, torso_pos + Vector3(0.0, sin(ph) * 0.008 * bob_scale, 0.0))
		var pitch := -0.06 + sin(ph) * 0.08
		var yaw := sin(ph * 0.5) * 0.10
		anim.rotation_track_insert_key(t_head, t, Quaternion.from_euler(Vector3(pitch, yaw, 0.0)))
	for bname in ["LegFL_Upper", "LegFL_Lower", "LegFR_Upper", "LegFR_Lower", "LegBL_Upper", "LegBL_Lower", "LegBR_Upper", "LegBR_Lower"]:
		var tr := anim.add_track(Animation.TYPE_ROTATION_3D)
		anim.track_set_path(tr, "Skeleton3D:" + bname)
		anim.rotation_track_insert_key(tr, 0.0, Quaternion.IDENTITY)
		anim.rotation_track_insert_key(tr, anim.length, Quaternion.IDENTITY)
	return anim

static func _make_walk_anim(torso_pos: Vector3, gallop: bool, bob_scale := 1.0) -> Animation:
	var anim := Animation.new()
	anim.length = 0.62 if gallop else 1.10
	anim.loop_mode = Animation.LOOP_LINEAR
	var samples := 16

	var t_pos := anim.add_track(Animation.TYPE_POSITION_3D)
	anim.track_set_path(t_pos, "Skeleton3D:Torso")
	var t_rot := anim.add_track(Animation.TYPE_ROTATION_3D)
	anim.track_set_path(t_rot, "Skeleton3D:Torso")
	var t_head := anim.add_track(Animation.TYPE_ROTATION_3D)
	anim.track_set_path(t_head, "Skeleton3D:Head")

	var legs := [
		{"u": "LegFL_Upper", "l": "LegFL_Lower", "phase": 0.0, "amp": 0.46 if gallop else 0.30},
		{"u": "LegBR_Upper", "l": "LegBR_Lower", "phase": 0.52 if gallop else 0.04, "amp": 0.44 if gallop else 0.28},
		{"u": "LegFR_Upper", "l": "LegFR_Lower", "phase": 0.12 if gallop else 0.50, "amp": 0.46 if gallop else 0.30},
		{"u": "LegBL_Upper", "l": "LegBL_Lower", "phase": 0.62 if gallop else 0.54, "amp": 0.44 if gallop else 0.28},
	]
	var leg_tracks := []
	for lg in legs:
		var tu := anim.add_track(Animation.TYPE_ROTATION_3D)
		anim.track_set_path(tu, "Skeleton3D:" + lg.u)
		var tl := anim.add_track(Animation.TYPE_ROTATION_3D)
		anim.track_set_path(tl, "Skeleton3D:" + lg.l)
		leg_tracks.append({"u": tu, "l": tl, "phase": float(lg.phase), "amp": float(lg.amp)})

	for s in range(samples + 1):
		var frac := float(s) / float(samples)
		var t := frac * anim.length
		var ph := TAU * frac
		var bob := absf(sin(ph * (1.0 if gallop else 2.0))) * (0.045 if gallop else 0.018) * bob_scale
		anim.position_track_insert_key(t_pos, t, torso_pos + Vector3(0.0, bob, 0.0))
		var torso_pitch := sin(ph) * (0.08 if gallop else 0.018)
		anim.rotation_track_insert_key(t_rot, t, Quaternion.from_euler(Vector3(torso_pitch, 0.0, 0.0)))
		anim.rotation_track_insert_key(t_head, t, Quaternion.from_euler(Vector3(-torso_pitch * 0.75 + sin(ph) * 0.05, 0.0, 0.0)))

		for lt in leg_tracks:
			var lph := ph + TAU * float(lt.phase)
			# Negative X rotation swings hoof forward (+Z); knee folds back (+X) during forward swing lift.
			var swing := -sin(lph) * float(lt.amp)
			var lift := maxf(0.0, cos(lph))
			var knee := lift * (0.55 if gallop else 0.36)
			anim.rotation_track_insert_key(lt.u, t, Quaternion.from_euler(Vector3(swing, 0.0, 0.0)))
			anim.rotation_track_insert_key(lt.l, t, Quaternion.from_euler(Vector3(knee, 0.0, 0.0)))

	return anim

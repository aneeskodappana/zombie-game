extends RefCounted
## Simplifies overly dense imported meshes using Godot's built-in ImporterMesh LOD generator
## while preserving vertex attributes (UVs, normals, skinning bones/weights) and materials.

static var _cache: Dictionary = {}

static func simplify_mesh(mesh: Mesh, target_tris: int) -> Mesh:
	if not (mesh is ArrayMesh):
		return mesh
	var am := mesh as ArrayMesh
	var key := "%d:%d" % [am.get_instance_id(), target_tris]
	if _cache.has(key):
		return _cache[key]

	var total_tris := 0
	for s in range(am.get_surface_count()):
		var arr := am.surface_get_arrays(s)
		if arr.is_empty():
			continue
		var idx = arr[Mesh.ARRAY_INDEX]
		if idx != null and idx.size() > 0:
			total_tris += idx.size() / 3
		elif arr[Mesh.ARRAY_VERTEX] != null:
			total_tris += arr[Mesh.ARRAY_VERTEX].size() / 3
	if total_tris <= target_tris:
		return mesh

	var out := ArrayMesh.new()
	var changed := false
	for s in range(am.get_surface_count()):
		var arr := am.surface_get_arrays(s)
		var mat := am.surface_get_material(s)
		var surf_name := am.surface_get_name(s)
		if arr.is_empty() or arr[Mesh.ARRAY_VERTEX] == null:
			continue
		var idx = arr[Mesh.ARRAY_INDEX]
		var s_tris: int = (idx.size() / 3) if (idx != null and idx.size() > 0) else (arr[Mesh.ARRAY_VERTEX].size() / 3)
		var bs_count := am.get_blend_shape_count()
		# Preserve blend-shape surfaces untouched so facial/tongue morphs stay valid.
		if s_tris <= target_tris or bs_count > 0:
			out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
			var si := out.get_surface_count() - 1
			if mat != null:
				out.surface_set_material(si, mat)
			if not surf_name.is_empty():
				out.surface_set_name(si, surf_name)
			continue

		var im := ImporterMesh.new()
		im.add_surface(Mesh.PRIMITIVE_TRIANGLES, arr, [], {}, mat)
		im.generate_lods(180.0, 180.0, [])
		var lod_count := im.get_surface_lod_count(0)
		if lod_count > 0:
			var chosen_idx: PackedInt32Array = im.get_surface_lod_indices(0, lod_count - 1)
			for l in range(lod_count):
				var candidate: PackedInt32Array = im.get_surface_lod_indices(0, l)
				chosen_idx = candidate
				if candidate.size() / 3 <= target_tris:
					break
			var new_arr := arr.duplicate()
			new_arr[Mesh.ARRAY_INDEX] = chosen_idx
			out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, new_arr)
			changed = true
		else:
			out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		var si := out.get_surface_count() - 1
		if mat != null:
			out.surface_set_material(si, mat)
		if not surf_name.is_empty():
			out.surface_set_name(si, surf_name)

	if not changed:
		return mesh
	_cache[key] = out
	return out

static func simplify_scene_meshes(root_node: Node, target_tris: int) -> void:
	for node in root_node.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi.mesh != null:
			mi.mesh = simplify_mesh(mi.mesh, target_tris)

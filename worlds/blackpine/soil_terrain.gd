extends StaticBody3D

const LEVEL := 2.5
const CELL := 0.55
const HATCH := Vector2(0.0, -12.8)
const SHED := Vector2(-10.6, -22.7)
const SOLAR := Vector2(9.7, -22.4)
const VEHICLE_PAD := Vector2(7.4, -16.5)
const GATE := Vector2(0.0, -28.1)
const TOWER_STAIRS := Vector2(7.4, -26.15)
const LARA_SITE := Vector2(-98.0, -38.0)
const MAYA_SITE := Vector2(96.0, -38.0)

const PAVED_ROADS := [
	[Vector2(0.0, -28.1), Vector2(0.0, -68.0)],
	[Vector2(-396.0, -64.0), Vector2(-225.0, -76.0), Vector2(-126.0, -65.0), Vector2(-60.0, -68.0), Vector2(0.0, -68.0), Vector2(62.0, -70.0), Vector2(126.0, -65.0), Vector2(235.0, -82.0), Vector2(396.0, -66.0)],
	[Vector2(0.0, -68.0), Vector2(-2.0, -112.0), Vector2(-4.0, -182.0), Vector2(-14.0, -340.0), Vector2(8.0, -576.0)],
	[Vector2(-396.0, -320.0), Vector2(-175.0, -346.0), Vector2(-14.0, -340.0), Vector2(178.0, -330.0), Vector2(396.0, -355.0)],
]

const SOIL_ROADS := [
	[Vector2(-58.0, -68.0), Vector2(-72.0, -34.0), Vector2(-66.0, 6.0), Vector2(-135.0, 36.0), Vector2(-285.0, 44.0), Vector2(-362.0, -18.0), Vector2(-342.0, -190.0), Vector2(-225.0, -212.0)],
	[Vector2(54.0, -69.5), Vector2(72.0, -40.0), Vector2(66.0, -10.0), Vector2(148.0, 24.0), Vector2(292.0, 34.0), Vector2(358.0, -182.0), Vector2(228.0, -206.0)],
	[Vector2(-86.5, -42.0), Vector2(-72.0, -44.0), Vector2(-58.0, -68.0)],
	[Vector2(84.5, -38.0), Vector2(72.0, -40.0)],
	[Vector2(-46.0, -68.0), Vector2(-52.0, -96.0), Vector2(-28.0, -114.0), Vector2(-2.0, -112.0), Vector2(24.0, -96.0)],
	[Vector2(-46.0, -68.0), Vector2(-64.0, -116.0), Vector2(-104.0, -152.0), Vector2(-168.0, -230.0), Vector2(-296.0, -262.0), Vector2(-352.0, -455.0), Vector2(-190.0, -518.0), Vector2(-10.0, -482.0)],
	[Vector2(30.0, -69.0), Vector2(24.0, -96.0), Vector2(54.0, -134.0), Vector2(130.0, -205.0), Vector2(256.0, -252.0), Vector2(342.0, -445.0), Vector2(195.0, -525.0), Vector2(12.0, -490.0)],
]

static func _hash2(ix: float, iz: float) -> float:
	var h: float = sin(ix * 127.1 + iz * 311.7) * 43758.5453123
	return h - floorf(h)

static func _noise2(x: float, z: float) -> float:
	var ix: float = floorf(x)
	var iz: float = floorf(z)
	var fx: float = x - ix
	var fz: float = z - iz
	var ux: float = fx * fx * (3.0 - 2.0 * fx)
	var uz: float = fz * fz * (3.0 - 2.0 * fz)
	var a := _hash2(ix, iz)
	var b := _hash2(ix + 1.0, iz)
	var c := _hash2(ix, iz + 1.0)
	var d := _hash2(ix + 1.0, iz + 1.0)
	return lerpf(lerpf(a, b, ux), lerpf(c, d, ux), uz) * 2.0 - 1.0

static func polyline_distance(point: Vector2, lines: Array) -> float:
	var best := INF
	for line in lines:
		for i in range(line.size() - 1):
			best = minf(best, _line_distance(point, line[i], line[i + 1]))
	return best

static func paved_amount(point: Vector2) -> float:
	var d := polyline_distance(point, PAVED_ROADS)
	return clampf(1.0 - d / 4.2, 0.0, 1.0)

static func soil_road_amount(point: Vector2) -> float:
	var d := polyline_distance(point, SOIL_ROADS)
	var edges := sin(point.x * 0.95 - point.y * 0.61) * 0.28
	return 1.0 - smoothstep(1.65, 2.95, d + edges)

static func road_distance(point: Vector2) -> float:
	return minf(polyline_distance(point, PAVED_ROADS), polyline_distance(point, SOIL_ROADS))

static func elevation(x: float, z: float) -> float:
	var point := Vector2(x, z)
	var rolling := sin(x * 0.23 + sin(z * 0.12)) * 0.32 + cos(z * 0.24 - x * 0.16) * 0.22
	var broad := _noise2(x * 0.14, z * 0.14) * 0.44
	var mid := _noise2(x * 0.38 + 11.3, z * 0.38 - 7.1) * 0.24
	var fine := _noise2(x * 0.92 - 4.7, z * 0.92 + 19.2) * 0.095
	var micro := _noise2(x * 1.85 + 2.1, z * 1.85 + 5.9) * 0.036
	var outer_hills := smoothstep(46.0, 145.0, point.length()) * (_noise2(x * 0.032 + 4.1, z * 0.032 - 2.3) * 2.4 + _noise2(x * 0.08, z * 0.08) * 0.85 + 0.35)
	var inside_yard := (1.0 - smoothstep(13.0, 19.0, absf(x))) * (1.0 - smoothstep(-28.0, -32.0, z)) * smoothstep(-10.0, -14.0, z)
	var yard_scale := lerpf(1.0, 0.52, inside_yard)
	var d_paved := polyline_distance(point, PAVED_ROADS)
	var d_soil := polyline_distance(point, SOIL_ROADS)
	# Paved highways stay evenly crowned for driving; dirt roads retain light ruts & undulation.
	var road_tame := lerpf(0.18, 1.0, smoothstep(2.8, 6.2, d_paved)) * lerpf(0.45, 1.0, smoothstep(1.8, 4.5, d_soil))
	var road_crown := (1.0 - smoothstep(0.0, 2.8, d_paved)) * 0.06
	var bumps := ((rolling + broad) * yard_scale + (mid + fine) * lerpf(1.0, 0.72, inside_yard) + micro + outer_hills) * road_tame
	var trail := minf(_line_distance(point, HATCH, SHED), _line_distance(point, HATCH, SOLAR))
	var drive_lane := _line_distance(point, VEHICLE_PAD, GATE)
	var worn := lerpf(0.28, 1.0, smoothstep(1.35, 3.6, minf(trail, drive_lane)))
	var fixtures := smoothstep(3.0, 6.8, point.distance_to(SHED)) * smoothstep(3.7, 7.4, point.distance_to(SOLAR))
	var vehicle_flat := smoothstep(2.8, 6.2, point.distance_to(VEHICLE_PAD))
	var threshold := smoothstep(1.70, 5.1, point.distance_to(HATCH))
	var gate_flat := smoothstep(1.4, 3.6, point.distance_to(GATE))
	var tower_flat := smoothstep(1.0, 2.7, point.distance_to(TOWER_STAIRS))
	var east_bank := smoothstep(0, 22.0, absf(x) - 15.0) * sin(z * 0.11) * 0.28 * road_tame
	var lara_flat := 1.0 - smoothstep(13.5, 22.0, maxf(absf(x - LARA_SITE.x), absf(z - LARA_SITE.y)))
	var maya_flat := 1.0 - smoothstep(13.5, 22.0, maxf(absf(x - MAYA_SITE.x), absf(z - MAYA_SITE.y)))
	var outpost_scale := 1.0 - maxf(lara_flat, maya_flat)
	return LEVEL + road_crown + (bumps * worn + east_bank) * fixtures * threshold * vehicle_flat * gate_flat * tower_flat * outpost_scale

static func trail_amount(point: Vector2) -> float:
	var distance := minf(_line_distance(point, HATCH, SHED), _line_distance(point, HATCH, SOLAR))
	var drive := _line_distance(point, VEHICLE_PAD, GATE)
	var edges := sin(point.x * 1.22 - point.y * 0.73) * 0.30
	var local_trail := 1.0 - smoothstep(0.45, 1.72, minf(distance, drive) + edges)
	return maxf(local_trail, soil_road_amount(point))

static func _line_distance(point: Vector2, start: Vector2, end: Vector2) -> float:
	var span := end - start
	var fraction := clampf((point - start).dot(span) / span.length_squared(), 0.0, 1.0)
	return point.distance_to(start + span * fraction)

func generate(zone: Rect2, soil: ShaderMaterial, solid := true, step := CELL, cutouts: Array[Rect2] = []) -> void:
	if solid:
		add_to_group("soft_ground")
	var mesh := MeshInstance3D.new()
	var surface := ArrayMesh.new()
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var tangents := PackedFloat32Array()
	var uvs := PackedVector2Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	var count_x := maxi(2, roundi(zone.size.x / step) + 1)
	var count_z := maxi(2, roundi(zone.size.y / step) + 1)
	var dx_step := zone.size.x / float(count_x - 1)
	var dz_step := zone.size.y / float(count_z - 1)
	for row in range(count_z):
		for col in range(count_x):
			var x := zone.position.x + zone.size.x * float(col) / float(count_x - 1)
			var z := zone.position.y + zone.size.y * float(row) / float(count_z - 1)
			var y := elevation(x, z)
			vertices.append(Vector3(x, y, z))
			var dx := (elevation(x + 0.18, z) - elevation(x - 0.18, z)) / 0.36
			var dz := (elevation(x, z + 0.18) - elevation(x, z - 0.18)) / 0.36
			normals.append(Vector3(-dx, 1.0, -dz).normalized())
			var tangent := Vector3(1.0, dx, 0.0).normalized()
			tangents.append_array(PackedFloat32Array([tangent.x, tangent.y, tangent.z, -1.0]))
			uvs.append(Vector2(x, z))
			var pt := Vector2(x, z)
			var avg_y := (elevation(x + 0.9, z) + elevation(x - 0.9, z) + elevation(x, z + 0.9) + elevation(x, z - 0.9)) * 0.25
			var curvature := y - avg_y
			var ridge := clampf(0.5 + curvature * 4.5, 0.0, 1.0)
			var hollow := clampf(0.5 - curvature * 5.2, 0.0, 1.0)
			colors.append(Color(ridge, hollow, paved_amount(pt), trail_amount(pt)))
			if col < count_x - 1 and row < count_z - 1:
				var skip := false
				if not cutouts.is_empty():
					var mid := Vector2(x + dx_step * 0.5, z + dz_step * 0.5)
					for hole in cutouts:
						if hole.has_point(mid):
							skip = true
							break
				if not skip:
					var origin := row * count_x + col
					indices.append_array(PackedInt32Array([origin, origin + 1, origin + count_x,
						origin + 1, origin + count_x + 1, origin + count_x]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TANGENT] = tangents
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	surface.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.mesh = surface
	mesh.material_override = soil
	add_child(mesh)
	if not solid:
		return
	var contact := CollisionShape3D.new()
	var shape := surface.create_trimesh_shape()
	shape.backface_collision = true
	contact.shape = shape
	add_child(contact)

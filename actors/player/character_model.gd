extends Node3D

const ARISSA := preload("res://art/characters/arissa.glb")
const LARA := preload("res://art/characters/lara-croft.glb")
const MESH_OPT := preload("res://core/mesh_opt.gd")
const MOTION := preload("res://actors/shared/human_motion.gd")
const SIDEARM := preload("res://art/sidearm/sidearm.gltf")
const REVOLVER := preload("res://art/sidearm/rustworn-revolver.glb")
const SNIPER := preload("res://art/sidearm/sniper.glb")
const REVOLVER_GRIP := Vector3(0.302, -0.143, 0.0)
const REVOLVER_MUZZLE := Vector3(-0.473, 0.223, 0.0)
const REVOLVER_AXES := Basis(Vector3.UP, -PI * 0.5)
const REVOLVER_SCALE := 0.26
const SNIPER_GRIP := Vector3(0.15, -0.12, 0.0)
const SNIPER_MUZZLE := Vector3(5.31, 0.36, 0.0)
const SNIPER_AXES := Basis(Vector3.UP, PI * 0.5)
const SNIPER_SCALE := 0.16
# The prop’s origin sits inside the curled palm. Its barrel points along hand-local Y.
const PALM_OFFSET := Vector3(-0.014, 0.073, -0.031)
const PALM_AXES := Basis(Vector3.BACK, Vector3.LEFT, Vector3.DOWN)
const SUPPORT_AXES := Basis(Vector3.UP, Vector3.FORWARD, Vector3.LEFT)
const PROP_GRIP := Vector3(-0.024, -0.010, 0.0)
const PROP_MUZZLE := Vector3(0.174, 0.064, 0.0)
const PROP_AXES := Basis(Vector3.UP, PI * 0.5)

var motion := MOTION.new()
var sidearm: Node3D
var barrel: Marker3D
var flash: OmniLight3D
var pistol_prop: Node3D
var revolver_prop: Node3D
var sniper_prop: Node3D
var crossbow_prop: Node3D
var flamethrower_prop: Node3D
var holster: Node3D
var holstered_revolver: Node3D
var leg_socket_offset := Transform3D.IDENTITY
var hip_offset := Vector3.ZERO
var revolver_selected := false
var sniper_selected := false
var crossbow_selected := false
var flamethrower_selected := false

func build(parent: Node3D, character: PackedScene = ARISSA, gait: GaitStyle = null) -> void:
	parent.add_child(self)
	motion.create(character, self)
	MESH_OPT.simplify_scene_meshes(self, 22000)
	if gait != null:
		# Measures the clips' real stride speeds and adds the style layer.
		motion.calibrate(gait)
	elif character == LARA or character == ARISSA:
		motion.walk_cycle_speed = 1.80
		motion.run_cycle_speed = 4.61
	hip_offset = to_local(motion.bone_transform("hips", true).origin)
	sidearm = Node3D.new()
	sidearm.name = "RightPalmSocket"
	add_child(sidearm)
	pistol_prop = SIDEARM.instantiate()
	pistol_prop.name = "TexturedSidearm"
	pistol_prop.transform = Transform3D(PROP_AXES, -(PROP_AXES * PROP_GRIP))
	sidearm.add_child(pistol_prop)
	revolver_prop = _revolver(sidearm)
	revolver_prop.hide()
	sniper_prop = _sniper(sidearm)
	sniper_prop.hide()
	crossbow_prop = _crossbow(sidearm)
	crossbow_prop.hide()
	flamethrower_prop = _flamethrower(sidearm)
	flamethrower_prop.hide()
	_build_leg_holster()
	barrel = Marker3D.new()
	barrel.name = "Muzzle"
	barrel.position = PROP_AXES * (PROP_MUZZLE - PROP_GRIP)
	sidearm.add_child(barrel)
	flash = OmniLight3D.new()
	flash.position = barrel.position
	flash.light_color = Color("#ffb86a")
	flash.light_energy = 2.7
	flash.omni_range = 5.8
	sidearm.add_child(flash)
	flash.hide()
	sidearm.hide()

func _revolver(mount: Node3D) -> Node3D:
	var prop: Node3D = REVOLVER.instantiate()
	prop.name = "RustwornRevolver"
	var prop_basis := REVOLVER_AXES.scaled_local(Vector3.ONE * REVOLVER_SCALE)
	prop.transform = Transform3D(prop_basis, -(prop_basis * REVOLVER_GRIP))
	mount.add_child(prop)
	return prop

func _sniper(mount: Node3D) -> Node3D:
	var prop: Node3D = SNIPER.instantiate()
	prop.name = "TacticalSniper"
	var prop_basis := SNIPER_AXES.scaled_local(Vector3.ONE * SNIPER_SCALE)
	prop.transform = Transform3D(prop_basis, -(prop_basis * SNIPER_GRIP))
	mount.add_child(prop)
	return prop

func _crossbow(mount: Node3D) -> Node3D:
	var prop := Node3D.new()
	prop.name = "HuntingCrossbow"
	var wood_mat := StandardMaterial3D.new()
	wood_mat.albedo_color = Color("#5d402c")
	wood_mat.roughness = 0.85
	var steel_mat := StandardMaterial3D.new()
	steel_mat.albedo_color = Color("#3e4347")
	steel_mat.metallic = 0.65
	steel_mat.roughness = 0.42
	var string_mat := StandardMaterial3D.new()
	string_mat.albedo_color = Color("#d8d1be")
	# Stock & rail oriented along -Z forward in hand space (PROP_AXES rotates +X -> -Z)
	var stock := MeshInstance3D.new()
	var stock_box := BoxMesh.new()
	stock_box.size = Vector3(0.055, 0.065, 0.54)
	stock.mesh = stock_box
	stock.material_override = wood_mat
	stock.position = Vector3(0.0, 0.01, -0.18)
	prop.add_child(stock)
	var rail := MeshInstance3D.new()
	var rail_box := BoxMesh.new()
	rail_box.size = Vector3(0.035, 0.025, 0.46)
	rail.mesh = rail_box
	rail.material_override = steel_mat
	rail.position = Vector3(0.0, 0.05, -0.26)
	prop.add_child(rail)
	# Prod / bow limbs
	for side in [-1.0, 1.0]:
		var limb := MeshInstance3D.new()
		var limb_box := BoxMesh.new()
		limb_box.size = Vector3(0.28, 0.022, 0.036)
		limb.mesh = limb_box
		limb.material_override = steel_mat
		limb.position = Vector3(side * 0.14, 0.045, -0.44)
		limb.rotation.y = side * -0.34
		prop.add_child(limb)
		var cord := MeshInstance3D.new()
		var cord_box := BoxMesh.new()
		cord_box.size = Vector3(0.27, 0.008, 0.008)
		cord.mesh = cord_box
		cord.material_override = string_mat
		cord.position = Vector3(side * 0.13, 0.048, -0.33)
		cord.rotation.y = side * 0.46
		prop.add_child(cord)
	mount.add_child(prop)
	return prop

func _flamethrower(mount: Node3D) -> Node3D:
	var prop := Node3D.new()
	prop.name = "Flamethrower"
	var body_mat := StandardMaterial3D.new()
	body_mat.albedo_color = Color("#2f3337")
	body_mat.metallic = 0.72
	body_mat.roughness = 0.45
	var tank_mat := StandardMaterial3D.new()
	tank_mat.albedo_color = Color("#b83a1e")
	tank_mat.metallic = 0.35
	tank_mat.roughness = 0.38
	var brass_mat := StandardMaterial3D.new()
	brass_mat.albedo_color = Color("#9b7b43")
	brass_mat.metallic = 0.78
	brass_mat.roughness = 0.36
	var pilot_mat := StandardMaterial3D.new()
	pilot_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	pilot_mat.albedo_color = Color("#ff9d2e")

	var chassis := MeshInstance3D.new()
	var chassis_box := BoxMesh.new()
	chassis_box.size = Vector3(0.074, 0.092, 0.44)
	chassis.mesh = chassis_box
	chassis.material_override = body_mat
	chassis.position = Vector3(0.0, 0.015, -0.18)
	prop.add_child(chassis)

	var guard_bar := MeshInstance3D.new()
	var guard_box := BoxMesh.new()
	guard_box.size = Vector3(0.038, 0.022, 0.32)
	guard_bar.mesh = guard_box
	guard_bar.material_override = body_mat
	guard_bar.position = Vector3(0.0, 0.076, -0.18)
	prop.add_child(guard_bar)

	for side in [-1.0, 1.0]:
		var tank := MeshInstance3D.new()
		var tank_cyl := CylinderMesh.new()
		tank_cyl.top_radius = 0.036
		tank_cyl.bottom_radius = 0.036
		tank_cyl.height = 0.28
		tank_cyl.radial_segments = 14
		tank.mesh = tank_cyl
		tank.material_override = tank_mat
		tank.rotation.x = PI * 0.5
		tank.position = Vector3(side * 0.042, -0.055, -0.20)
		prop.add_child(tank)

		var cap := MeshInstance3D.new()
		var cap_cyl := CylinderMesh.new()
		cap_cyl.top_radius = 0.039
		cap_cyl.bottom_radius = 0.039
		cap_cyl.height = 0.035
		cap_cyl.radial_segments = 14
		cap.mesh = cap_cyl
		cap.material_override = brass_mat
		cap.rotation.x = PI * 0.5
		cap.position = Vector3(side * 0.042, -0.055, -0.34)
		prop.add_child(cap)

	var barrel_tube := MeshInstance3D.new()
	var tube_cyl := CylinderMesh.new()
	tube_cyl.top_radius = 0.021
	tube_cyl.bottom_radius = 0.023
	tube_cyl.height = 0.38
	tube_cyl.radial_segments = 14
	barrel_tube.mesh = tube_cyl
	barrel_tube.material_override = body_mat
	barrel_tube.rotation.x = PI * 0.5
	barrel_tube.position = Vector3(0.0, 0.032, -0.45)
	prop.add_child(barrel_tube)

	var nozzle := MeshInstance3D.new()
	var nozzle_cyl := CylinderMesh.new()
	nozzle_cyl.top_radius = 0.030
	nozzle_cyl.bottom_radius = 0.026
	nozzle_cyl.height = 0.08
	nozzle_cyl.radial_segments = 14
	nozzle.mesh = nozzle_cyl
	nozzle.material_override = brass_mat
	nozzle.rotation.x = PI * 0.5
	nozzle.position = Vector3(0.0, 0.032, -0.61)
	prop.add_child(nozzle)

	var igniter := MeshInstance3D.new()
	var igniter_box := BoxMesh.new()
	igniter_box.size = Vector3(0.016, 0.024, 0.065)
	igniter.mesh = igniter_box
	igniter.material_override = body_mat
	igniter.position = Vector3(0.0, 0.004, -0.61)
	prop.add_child(igniter)

	var pilot := MeshInstance3D.new()
	var pilot_sphere := SphereMesh.new()
	pilot_sphere.radius = 0.013
	pilot_sphere.height = 0.026
	pilot_sphere.radial_segments = 8
	pilot_sphere.rings = 4
	pilot.mesh = pilot_sphere
	pilot.material_override = pilot_mat
	pilot.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pilot.position = Vector3(0.0, 0.008, -0.648)
	prop.add_child(pilot)

	mount.add_child(prop)
	return prop

func _build_leg_holster() -> void:
	holster = Node3D.new()
	holster.name = "RightCalfHolster"
	add_child(holster)
	var shin := motion.bone_transform("shin.R", true)
	var ankle := motion.bone_transform("foot.R", true)
	var rest := global_basis.orthonormalized()
	var anchor := ankle.origin.lerp(shin.origin, 0.62) + rest * Vector3(0.077, 0.0, 0.003)
	leg_socket_offset = shin.affine_inverse() * Transform3D(rest, anchor)

	var holder := Node3D.new()
	holder.rotation.x = -PI * 0.5
	holster.add_child(holder)
	holstered_revolver = _revolver(holder)

	var leather := StandardMaterial3D.new()
	leather.albedo_texture = preload("res://art/realistic/leather.png")
	leather.albedo_color = Color("#494038")
	leather.roughness = 0.97
	var backing := BoxMesh.new()
	backing.size = Vector3(0.027, 0.178, 0.096)
	_holster_piece(backing, Vector3(-0.033, -0.071, 0.013), leather)
	var band := CylinderMesh.new()
	band.top_radius = 0.065
	band.bottom_radius = 0.062
	band.height = 0.022
	band.radial_segments = 20
	_holster_piece(band, Vector3(-0.074, -0.070, 0.005), leather)
	_holster_piece(band, Vector3(-0.074, -0.152, 0.005), leather)
	var cradle := BoxMesh.new()
	cradle.size = Vector3(0.106, 0.070, 0.092)
	_holster_piece(cradle, Vector3(-0.003, -0.174, -0.001), leather)
	holster.global_transform = motion.bone_transform("shin.R") * leg_socket_offset

func _holster_piece(mesh: PrimitiveMesh, at: Vector3, finish: Material) -> void:
	var piece := MeshInstance3D.new()
	piece.position = at
	piece.mesh = mesh
	piece.material_override = finish
	holster.add_child(piece)

func use_revolver(selected: bool) -> void:
	use_weapon_kind(selected, false)

func use_weapon_kind(revolver: bool, sniper := false, crossbow := false, flamethrower := false) -> void:
	revolver_selected = revolver and not sniper and not crossbow and not flamethrower
	sniper_selected = sniper and not crossbow and not flamethrower
	crossbow_selected = crossbow and not flamethrower
	flamethrower_selected = flamethrower
	pistol_prop.visible = not revolver_selected and not sniper_selected and not crossbow_selected and not flamethrower_selected
	revolver_prop.visible = revolver_selected
	sniper_prop.visible = sniper_selected
	crossbow_prop.visible = crossbow_selected
	flamethrower_prop.visible = flamethrower_selected
	holstered_revolver.visible = not revolver_selected
	if flamethrower_selected:
		barrel.position = Vector3(0.0, 0.032, -0.66)
	elif crossbow_selected:
		barrel.position = Vector3(0.0, 0.055, -0.50)
	elif sniper_selected:
		barrel.position = SNIPER_AXES * ((SNIPER_MUZZLE - SNIPER_GRIP) * SNIPER_SCALE)
	elif revolver_selected:
		barrel.position = REVOLVER_AXES * ((REVOLVER_MUZZLE - REVOLVER_GRIP) * REVOLVER_SCALE)
	else:
		barrel.position = PROP_AXES * (PROP_MUZZLE - PROP_GRIP)
	flash.position = barrel.position

func drive_pose(seat: Transform3D, wheel: Vector3, steering: float, delta := 0.0) -> void:
	global_transform = seat.translated_local(-hip_offset)
	motion.seat_pose(seat, wheel, steering, delta)
	holster.global_transform = motion.bone_transform("shin.R") * leg_socket_offset
	sidearm.hide()
	flash.hide()

func passenger_pose(seat: Transform3D, delta := 0.0) -> void:
	global_transform = seat.translated_local(-hip_offset)
	motion.passenger_seat_pose(seat, delta)
	holster.global_transform = motion.bone_transform("shin.R") * leg_socket_offset
	sidearm.hide()
	flash.hide()

func animate(delta: float, speed: float, running: bool, aiming: bool, equipped: bool, loading: bool, recoil: float, pitch: float, sneaking := false, look_yaw := 0.0, turn_rate := 0.0, breath_effort := 0.0, airborne := false, vertical_vel := 0.0, vault_weight := 0.0) -> void:
	var ready := equipped and (aiming or loading)
	motion.move(delta, speed, running, ready, pitch, recoil, loading, sneaking, look_yaw, turn_rate, breath_effort, airborne, vertical_vel, vault_weight)
	holster.global_transform = motion.bone_transform("shin.R") * leg_socket_offset
	sidearm.visible = equipped
	if not equipped:
		motion.curl_grip(false, 0.0)
		return
	motion.curl_grip(true, motion.aim_weight * 0.69)
	if motion.aim_weight > 0.0:
		var kick_scale := 0.09 if flamethrower_selected else (0.42 if sniper_selected else (0.34 if revolver_selected else 0.29))
		var pitch_angle := pitch + recoil * kick_scale if not loading else -0.45
		var pose := Basis.from_euler(Vector3(pitch_angle, 0.0, -0.46 if loading else -0.03))
		motion.align_hand("R", global_basis.orthonormalized() * pose * PALM_AXES.inverse(), motion.aim_weight)
	sidearm.global_transform = motion.palm_socket(PALM_OFFSET, PALM_AXES)
	if motion.aim_weight > 0.0:
		var support := Vector3(-0.025, -0.022, -0.26) if ((sniper_selected or crossbow_selected or flamethrower_selected) and not loading) \
			else (Vector3(-0.047, -0.054, 0.071) if not loading else Vector3(-0.055, -0.078, 0.078))
		motion.support_left_hand(sidearm.to_global(support))
		motion.align_hand("L", sidearm.global_basis * SUPPORT_AXES, motion.aim_weight)
	flash.visible = (recoil > 0.20) if flamethrower_selected else (recoil > 0.72 and not crossbow_selected)

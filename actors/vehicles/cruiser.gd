class_name Cruiser
extends VehicleBody3D
## Drivable car using Godot's built-in VehicleBody3D: real suspension, tyre grip,
## mass and slopes come from the physics engine, paired with a horizon-stabilized
## chase/cockpit camera rig for comfortable driving.

signal struck_infected(walker: Node3D, point: Vector3, direction: Vector3, impact_speed: float)
signal vehicle_destroyed(at: Vector3)

const FIRE_FX := preload("res://core/fire_fx.gd")
const MAX_HULL_HEALTH := 100.0

@export var model: PackedScene = preload("res://art/vehicles/street-cruiser.glb")
@export_group("Driving")
@export var top_speed := 13.5
@export var reverse_speed := 5.5
## Newtons per driven wheel (all four wheels are driven for off-road stability).
@export var engine_power := 2600.0
@export var brake_force := 75.0
@export var coast_brake := 4.0
@export var parking_brake := 12.0
@export var max_wheel_angle := deg_to_rad(32.0)
## VehicleBody3D pushes along +Z; this model faces -Z. Flip to 1.0 if the car drives backwards.
@export var engine_sign := -1.0
## Minimum speed (m/s) at which hitting an infected knocks it down.
@export var knockdown_speed := 1.6
@export_group("Pushing through infected")
## Resisting force (N) each infected pressed against the bumper puts on the car.
@export var push_resistance := 1500.0
## Total push resistance never exceeds this share of full engine force, so the car always crawls on.
@export var push_resistance_cap := 0.55
## Slowest speed (m/s) a pushed infected is shoved away from the car.
@export var min_shove_speed := 0.8
@export_group("Suspension")
@export var wheel_radius := 0.45
@export var suspension_rest := 0.20
@export var suspension_travel := 0.24
@export var suspension_stiffness := 140.0
@export var wheel_grip := 2.6
@export_group("")

const HULL_HEIGHT := 1.06
const HULL_SIZE := Vector3(1.84, 0.96, 3.92)
const SEAT := Vector3(-0.43, 0.0, 0.20)
const DRIVER_HIPS := Vector3(-0.43, 0.95, 0.35)
const COPILOT_SEAT := Vector3(0.45, 0.0, 0.20)
const COPILOT_HIPS := Vector3(0.45, 0.95, 0.35)
const COPILOT_VIEW_OFFSET := Vector3(0.45, 1.68, 0.16)
const WHEEL_CENTER := Vector3(-0.425, 1.40, -0.06)
const DOOR := Vector3(-1.08, 0.92, 0.21)
const PASSENGER := Vector3(0.51, 0.87, 0.34)
const WHEEL_NAMES := [&"WheelFrontLeft", &"WheelFrontRight", &"WheelRearLeft", &"WheelRearRight"]
const REAR_PITCH := -0.22
const COCKPIT_PITCH := -0.08
const LOOK_SENSITIVITY := 0.0024
const ORBIT_LENGTH := 5.2
const ORBIT_PIVOT := Vector3(0.0, 1.95, 0.0)
const COCKPIT_OFFSET := Vector3(-0.43, 1.72, 0.14)

var occupied := false
@export var ai_controlled := false
@export var hull_tint := Color.WHITE
## Signed forward speed in m/s (positive = forward).
var speed := 0.0
var steering_pose := 0.0
var wheel_roll := 0.0
var wheels: Array[Node3D] = []
var physics_wheels: Array[VehicleWheel3D] = []
var camera: Camera3D
var orbit_yaw: Node3D
var orbit_arm: SpringArm3D
var cockpit_camera: Camera3D
var visual: Node3D
var engine: AudioStreamPlayer3D
var bump_sound: AudioStreamPlayer3D
var dash_light: OmniLight3D
var headlamps: Array[SpotLight3D] = []
var fill_lamp: SpotLight3D
var tail_light: OmniLight3D
var _headlamp_lens_mats: Array[StandardMaterial3D] = []
var _taillamp_lens_mats: Array[StandardMaterial3D] = []
var headlight_mode := 1  # 0 = Off, 1 = Low Beam, 2 = High Beam
var spawn_transform := Transform3D.IDENTITY
var bumper: Area3D
## Infected recently knocked down by the car, mapped to the time (s) they may be struck again.
var _struck_until := {}
var _wheel_body_cooldown := {}
var _clock := 0.0
var _wheel_rest_y: Array[float] = []
var _wheel_bump_lift := [0.0, 0.0, 0.0, 0.0]
var _chase_yaw := 0.0
var _chase_pitch := REAR_PITCH
var _chase_pos := Vector3.ZERO
var _camera_dist := ORBIT_LENGTH
var _mouse_idle := 0.0
var _cockpit_look := Vector2.ZERO
var _cockpit_pitch_smooth := 0.0
var hull_health := MAX_HULL_HEALTH
var burning := false
var destroyed := false
var burn_time := 0.0
var fire_exposure := 0.0
var _in_fire := false
var _fire_fx: GPUParticles3D
var _smoke_fx: GPUParticles3D
var _fire_light: OmniLight3D
var _fire_source: Node3D
var _wreck_burn_timer := 0.0
var _hull_mats: Array[StandardMaterial3D] = []
var _hit_audio_cd := 0.0
var _flood_depth := 0.0
var _wake_fx: GPUParticles3D

func _ready() -> void:
	collision_layer = Layers.VEHICLE | Layers.WORLD
	# Infected are kinematic (infinite mass), so the car must not collide with them directly
	# or a few of them become a wall. The bumper area below pushes them instead.
	collision_mask = Layers.BLOCKING | Layers.VEHICLE_BLOCKER
	mass = 1250.0
	linear_damp = 0.08
	angular_damp = 1.8
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3(0.0, 0.12, -0.05)
	add_to_group("vehicles")
	spawn_transform = global_transform
	var collision := CollisionShape3D.new()
	var hull := BoxShape3D.new()
	hull.size = HULL_SIZE
	collision.position.y = HULL_HEIGHT
	collision.shape = hull
	add_child(collision)
	bumper = Area3D.new()
	bumper.name = "Bumper"
	bumper.collision_layer = 0
	bumper.collision_mask = Layers.ENEMY
	bumper.monitorable = false
	var bumper_shape := CollisionShape3D.new()
	var bumper_box := BoxShape3D.new()
	bumper_box.size = HULL_SIZE + Vector3(0.7, 0.0, 0.7)
	bumper_shape.shape = bumper_box
	bumper_shape.position.y = HULL_HEIGHT
	bumper.add_child(bumper_shape)
	add_child(bumper)
	visual = Node3D.new()
	var exterior := model.instantiate()
	visual.add_child(exterior)
	add_child(visual)
	_collect_hull_materials(exterior)
	if hull_tint != Color.WHITE:
		for mat in _hull_mats:
			mat.albedo_color = mat.albedo_color * hull_tint
	_fire_source = Node3D.new()
	_fire_source.name = "VehicleFireSource"
	_fire_source.position = Vector3(0.0, 0.9, -0.4)
	_fire_source.add_to_group("fire_sources")
	_fire_source.set_meta("fire_radius", 2.35)
	_fire_source.set_meta("fire_active", false)
	add_child(_fire_source)
	for wheel_name in WHEEL_NAMES:
		var mesh_wheel := exterior.find_child(wheel_name, true, false) as Node3D
		wheels.append(mesh_wheel)
		_wheel_rest_y.append(mesh_wheel.position.y if mesh_wheel != null else wheel_radius)
	_build_physics_wheels()
	brake = parking_brake
	if not ai_controlled:
		_setup_cameras()
	for x in [-0.72, 0.72]:
		var lamp := SpotLight3D.new()
		lamp.position = Vector3(x, 1.03, -2.05)
		lamp.rotation.x = -0.09
		lamp.light_color = Color("#fff0cc")
		lamp.light_energy = 9.5
		lamp.spot_range = 52.0
		lamp.spot_angle = 38.0
		lamp.spot_attenuation = 0.58
		lamp.hide()
		visual.add_child(lamp)
		headlamps.append(lamp)

		var lens := MeshInstance3D.new()
		var lens_sph := SphereMesh.new()
		lens_sph.radius = 0.11
		lens_sph.height = 0.16
		lens.mesh = lens_sph
		lens.position = Vector3(x, 0.99, -1.96)
		lens.scale = Vector3(1.1, 0.85, 0.55)
		var lmat := StandardMaterial3D.new()
		lmat.albedo_color = Color("#fff4d8")
		lmat.emission_enabled = true
		lmat.emission = Color("#ffe4a8")
		lmat.emission_energy_multiplier = 0.0
		lens.material_override = lmat
		visual.add_child(lens)
		_headlamp_lens_mats.append(lmat)

		var tail_lens := MeshInstance3D.new()
		var tail_box := BoxMesh.new()
		tail_box.size = Vector3(0.24, 0.10, 0.06)
		tail_lens.mesh = tail_box
		tail_lens.position = Vector3(x, 0.99, 1.97)
		var tmat := StandardMaterial3D.new()
		tmat.albedo_color = Color("#5a1212")
		tmat.emission_enabled = true
		tmat.emission = Color("#ff2a1f")
		tmat.emission_energy_multiplier = 0.0
		tail_lens.material_override = tmat
		visual.add_child(tail_lens)
		_taillamp_lens_mats.append(tmat)

	fill_lamp = SpotLight3D.new()
	fill_lamp.position = Vector3(0.0, 1.08, -2.02)
	fill_lamp.rotation.x = -0.22
	fill_lamp.light_color = Color("#ffe6ba")
	fill_lamp.light_energy = 4.2
	fill_lamp.spot_range = 24.0
	fill_lamp.spot_angle = 58.0
	fill_lamp.spot_attenuation = 0.72
	fill_lamp.hide()
	visual.add_child(fill_lamp)

	tail_light = OmniLight3D.new()
	tail_light.position = Vector3(0.0, 1.00, 2.20)
	tail_light.light_color = Color("#ff3022")
	tail_light.light_energy = 0.55
	tail_light.omni_range = 4.5
	tail_light.hide()
	visual.add_child(tail_light)

	dash_light = OmniLight3D.new()
	dash_light.position = Vector3(-0.55, 1.39, -0.46)
	dash_light.light_color = Color("#f0cf9b")
	dash_light.light_energy = 0.85
	dash_light.omni_range = 1.45
	dash_light.hide()
	visual.add_child(dash_light)
	if DisplayServer.get_name() != "headless":
		engine = AudioStreamPlayer3D.new()
		engine.stream = _engine_sample()
		engine.volume_db = -27.0 if ai_controlled else -23.0
		if ai_controlled:
			engine.max_distance = 52.0
		add_child(engine)
		bump_sound = AudioStreamPlayer3D.new()
		bump_sound.stream = _bump_sample()
		bump_sound.volume_db = -14.0 if ai_controlled else -11.0
		add_child(bump_sound)

## One VehicleWheel3D per model wheel, placed where the model's wheel sits.
func _build_physics_wheels() -> void:
	for index in range(wheels.size()):
		var mesh_wheel := wheels[index]
		var wheel := VehicleWheel3D.new()
		wheel.name = "Physics" + String(WHEEL_NAMES[index])
		var center := to_local(mesh_wheel.global_position) if mesh_wheel != null else Vector3(0.8 * (1 if index % 2 else -1), wheel_radius, -1.4 if index < 2 else 1.4)
		# The suspension hangs below its mount, so mount it slightly above the wheel centre
		# so static ride height lands right at the modelled wheel height.
		wheel.position = center + Vector3.UP * (suspension_rest * 0.35)
		wheel.use_as_steering = index < 2
		wheel.use_as_traction = true
		wheel.wheel_radius = wheel_radius
		wheel.wheel_rest_length = suspension_rest
		wheel.suspension_travel = suspension_travel
		wheel.suspension_stiffness = suspension_stiffness
		wheel.suspension_max_force = 18000.0
		wheel.damping_compression = 0.85
		wheel.damping_relaxation = 0.88
		wheel.wheel_friction_slip = wheel_grip
		wheel.wheel_roll_influence = 0.025
		add_child(wheel)
		physics_wheels.append(wheel)

func _physics_process(delta: float) -> void:
	speed = linear_velocity.dot(-global_basis.z)
	var distance := speed * delta
	wheel_roll = wrapf(wheel_roll - distance / wheel_radius, -PI, PI)
	_update_wheels(delta)
	_stabilize_chassis()
	_hit_audio_cd = maxf(0.0, _hit_audio_cd - delta)
	_update_flood_drag()
	_update_fire_and_health(delta)
	if destroyed or not occupied:
		engine_force = 0.0
		brake = minf(parking_brake, absf(speed) * 18.0) if absf(speed) > 0.03 else 2.5
		if _clock > 0.8 and linear_velocity.length_squared() < 0.16 and angular_velocity.length_squared() < 0.04:
			linear_velocity = Vector3.ZERO
			angular_velocity = Vector3.ZERO
			sleeping = true
	_clock += delta
	if not destroyed:
		_push_infected()
		_ride_over_bodies(delta)
		_check_small_trees()


func _check_small_trees() -> void:
	var flat_vel := Vector3(linear_velocity.x, 0.0, linear_velocity.z)
	if flat_vel.length_squared() < 0.36:
		return
	var parent_node: Node = get_parent()
	if parent_node == null:
		return
	var world: Variant = parent_node if parent_node is World else parent_node.get("world")
	if world == null or not world.has_method("knock_down_small_trees"):
		return
	var hits: int = world.knock_down_small_trees(
		global_transform,
		Vector2(HULL_SIZE.x * 0.5, HULL_SIZE.z * 0.5),
		flat_vel
	)
	if hits <= 0:
		return
	linear_velocity.x *= pow(0.88, hits)
	linear_velocity.z *= pow(0.88, hits)
	apply_torque_impulse(global_basis.x * (-180.0 * minf(float(hits), 3.0)))
	if bump_sound != null and _hit_audio_cd <= 0.0:
		bump_sound.pitch_scale = randf_range(0.85, 1.05)
		bump_sound.play()
		_hit_audio_cd = 0.16

func _process(delta: float) -> void:
	if not occupied or ai_controlled:
		return
	_mouse_idle += delta
	# Use physics-interpolated transform and keep chase rig upright so there is zero 60Hz judder or horizon tilt.
	var interp := get_global_transform_interpolated()
	var target_pos := interp.origin + ORBIT_PIVOT
	var horiz_blend := 1.0 - exp(-22.0 * delta)
	var vert_blend := 1.0 - exp(-7.5 * delta)
	_chase_pos.x = lerpf(_chase_pos.x, target_pos.x, horiz_blend)
	_chase_pos.z = lerpf(_chase_pos.z, target_pos.z, horiz_blend)
	_chase_pos.y = lerpf(_chase_pos.y, target_pos.y, vert_blend)
	var interp_yaw := interp.basis.get_euler().y
	if absf(speed) > 1.0 and _mouse_idle > 0.75:
		var travel_yaw := interp_yaw if speed >= 0.0 else wrapf(interp_yaw + PI, -PI, PI)
		var align_rate := clampf(absf(speed) / top_speed, 0.25, 1.0) * 2.4
		_chase_yaw = lerp_angle(_chase_yaw, travel_yaw, 1.0 - exp(-align_rate * delta))
	orbit_yaw.global_position = _chase_pos
	orbit_yaw.global_rotation = Vector3(0.0, _chase_yaw, 0.0)
	orbit_arm.rotation.x = _chase_pitch
	# Smooth spring-arm distance so driving past obstacles never snaps the background zoom.
	var desired_dist := orbit_arm.get_hit_length()
	var dist_rate := 18.0 if desired_dist < _camera_dist else 5.5
	_camera_dist = lerpf(_camera_dist, desired_dist, 1.0 - exp(-dist_rate * delta))
	camera.global_position = orbit_arm.to_global(Vector3(0.0, 0.0, _camera_dist))
	camera.global_basis = orbit_arm.global_basis

	if cockpit_camera.current:
		var flat_fwd := Vector3(-interp.basis.z.x, 0.0, -interp.basis.z.z)
		if flat_fwd.length_squared() > 0.001:
			flat_fwd = flat_fwd.normalized()
		else:
			flat_fwd = Vector3.FORWARD
		var car_pitch := asin(clampf(-interp.basis.z.y, -0.5, 0.5)) * 0.25
		_cockpit_pitch_smooth = lerpf(_cockpit_pitch_smooth, car_pitch, 1.0 - exp(-6.0 * delta))
		var horizon_basis := Basis.looking_at(flat_fwd, Vector3.UP)
		cockpit_camera.global_position = interp * COCKPIT_OFFSET
		cockpit_camera.global_basis = (horizon_basis * Basis.from_euler(Vector3(COCKPIT_PITCH + _cockpit_pitch_smooth + _cockpit_look.y, _cockpit_look.x, 0.0))).orthonormalized()

func _stabilize_chassis() -> void:
	if global_position.y < -1.5 or global_basis.y.y < 0.15:
		var safe_pos := global_position
		if safe_pos.y < 1.0:
			safe_pos = spawn_transform.origin
		else:
			safe_pos.y += 0.65
		global_transform = Transform3D(Basis(Vector3.UP, rotation.y), safe_pos)
		linear_velocity = Vector3.ZERO
		angular_velocity = Vector3.ZERO
		reset_physics_interpolation()
		return
	# Smoothly recover only on steep roll/pitch (> ~14 deg) without chattering on small bumps.
	var up_dot := global_basis.y.dot(Vector3.UP)
	if up_dot < 0.97:
		var righting := global_basis.y.cross(Vector3.UP)
		var damp := Vector3(angular_velocity.x, 0.0, angular_velocity.z)
		apply_torque(righting * 4200.0 - damp * 520.0)

func _setup_cameras() -> void:
	orbit_yaw = Node3D.new()
	orbit_yaw.top_level = true
	orbit_yaw.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	orbit_yaw.position = global_position + ORBIT_PIVOT
	add_child(orbit_yaw)
	orbit_arm = SpringArm3D.new()
	orbit_arm.rotation.x = REAR_PITCH
	orbit_arm.spring_length = ORBIT_LENGTH
	orbit_arm.collision_mask = Layers.SOLID
	var sweep := SphereShape3D.new()
	sweep.radius = 0.18
	orbit_arm.shape = sweep
	orbit_arm.add_excluded_object(get_rid())
	_exclude_tree_trunks.call_deferred()
	orbit_yaw.add_child(orbit_arm)
	var arm_tip := Node3D.new()
	orbit_arm.add_child(arm_tip)
	camera = Camera3D.new()
	camera.top_level = true
	camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	camera.fov = 74
	camera.near = 0.10
	orbit_arm.add_child(camera)
	cockpit_camera = Camera3D.new()
	cockpit_camera.top_level = true
	cockpit_camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	cockpit_camera.fov = 76
	cockpit_camera.near = 0.05
	visual.add_child(cockpit_camera)

func _exclude_tree_trunks() -> void:
	if not is_inside_tree():
		return
	for trunk in get_tree().get_nodes_in_group("forest_trunk"):
		if trunk is CollisionObject3D:
			orbit_arm.add_excluded_object((trunk as CollisionObject3D).get_rid())

func look(delta: Vector2) -> void:
	var motion := delta * LOOK_SENSITIVITY
	if cockpit_camera.current:
		_cockpit_look.x = clampf(_cockpit_look.x - motion.x, -1.35, 1.35)
		_cockpit_look.y = clampf(_cockpit_look.y - motion.y, -0.52, 0.34)
	else:
		_mouse_idle = 0.0
		_chase_yaw = wrapf(_chase_yaw - motion.x, -PI, PI)
		_chase_pitch = clampf(_chase_pitch - motion.y, -0.95, 0.18)

func toggle_view() -> void:
	if cockpit_camera.current:
		camera.make_current()
	else:
		_cockpit_look = Vector2.ZERO
		cockpit_camera.make_current()

func drive(delta: float, steering_input: float, throttle: float, braking: bool) -> void:
	if absf(throttle) > 0.01 or absf(steering_input) > 0.01 or braking:
		sleeping = false
	var steer_rate := 12.0 if absf(steering_input) < 0.05 else 9.0
	steering_pose = lerpf(steering_pose, steering_input, minf(1.0, delta * steer_rate))
	var flood_scale := lerpf(1.0, 0.36, clampf(_flood_depth / 0.42, 0.0, 1.0)) if _flood_depth > 0.05 else 1.0
	var limit := (top_speed if throttle >= 0.0 else reverse_speed) * flood_scale
	var eff_power := engine_power * lerpf(1.0, 0.60, clampf(_flood_depth / 0.42, 0.0, 1.0)) if _flood_depth > 0.05 else engine_power
	var opposing := absf(speed) > 0.45 and speed * throttle < 0.0
	if braking or opposing:
		engine_force = 0.0
		brake = minf(brake_force, absf(speed) * 24.0) if absf(speed) < 2.0 else brake_force
	elif absf(throttle) > 0.01 and absf(speed) < limit:
		engine_force = engine_sign * throttle * eff_power
		brake = 0.0
	else:
		engine_force = 0.0
		brake = minf(parking_brake, absf(speed) * 16.0) if absf(speed) < 0.5 else coast_brake
		if absf(throttle) < 0.01 and absf(speed) < 0.25 and linear_velocity.length_squared() < 0.10 and angular_velocity.length_squared() < 0.03:
			linear_velocity = Vector3.ZERO
			angular_velocity = Vector3.ZERO
			sleeping = true
	var grip := lerpf(1.0, 0.50, clampf(absf(speed) / top_speed, 0.0, 1.0))
	steering = -steering_pose * max_wheel_angle * grip
	var braking_active := braking or opposing
	for tmat in _taillamp_lens_mats:
		tmat.emission_energy_multiplier = (3.4 if braking_active else 1.2) if (occupied and headlight_mode > 0) else (2.2 if braking_active else 0.0)
	if tail_light != null:
		tail_light.visible = occupied and (headlight_mode > 0 or braking_active)
		tail_light.light_energy = 1.35 if braking_active else 0.55
	if engine != null:
		engine.pitch_scale = 0.85 + absf(speed) * 0.062 + absf(throttle) * 0.10

## Infected touching the bumper are shoved aside (or knocked down at speed), and each one
## pushed drags on the car, so ploughing through a crowd is slow and heavy but never stops it.
func _push_infected() -> void:
	var half := HULL_SIZE * 0.5
	var flat_velocity := Vector3(linear_velocity.x, 0.0, linear_velocity.z)
	var car_speed := flat_velocity.length()
	var pushing := 0
	for body in bumper.get_overlapping_bodies():
		if body is WildAnimal:
			(body as WildAnimal).startle_from(global_position, 22.0)
			continue
		var walker := body as Enemy
		if walker == null or not walker.is_in_group("wanderers") or walker.down_time > 0.0:
			continue
		if burning:
			walker.ignite(5.5, true)
		if walker.burn_time > 0.0:
			ignite(5.5, true)
		# Outward normal from the nearest point on the hull's footprint to the infected.
		var local := to_local(walker.global_position)
		var nearest := Vector3(clampf(local.x, -half.x, half.x), 0.0, clampf(local.z, -half.z, half.z))
		var outward := Vector3(local.x, 0.0, local.z) - nearest
		var pinned := outward.length_squared() < 0.0001
		if pinned:
			outward = Vector3(signf(local.x), 0.0, 0.0) if half.x - absf(local.x) < half.z - absf(local.z) else Vector3(0.0, 0.0, signf(local.z))
		var normal := global_basis * outward.normalized()
		normal.y = 0.0
		normal = normal.normalized()
		var closing := maxf(0.0, flat_velocity.dot(normal))
		# Fast impacts knock them down; one pinned under the hull (e.g. against a wall) goes down too.
		if closing >= knockdown_speed or (pinned and closing > 0.1):
			if _clock >= float(_struck_until.get(walker.get_instance_id(), 0.0)):
				_struck_until[walker.get_instance_id()] = _clock + 0.5
				struck_infected.emit(walker, walker.global_position + Vector3.UP * 0.9, flat_velocity.normalized(), maxf(closing, knockdown_speed))
			continue
		# Only push zombies aside when actually driving; stationary vehicles let zombies stay in contact and attack.
		if car_speed > 0.65 and closing > 0.25:
			var side := global_basis.x * signf(local.x if absf(local.x) > 0.05 else 1.0)
			side.y = 0.0
			walker.shove(normal * maxf(closing, min_shove_speed) * 1.15 + side.normalized() * 0.35)
			pushing += 1
	if pushing > 0 and flat_velocity.length() > 0.15:
		var cap := push_resistance_cap * 4.0 * engine_power
		apply_central_force(-flat_velocity.normalized() * minf(push_resistance * pushing, cap))
	if _struck_until.size() > 32:
		for id in _struck_until.keys():
			if _struck_until[id] < _clock:
				_struck_until.erase(id)

## Gives each wheel an asymmetric suspension jiggle and tire hop when rolling over lying-down bodies.
func _ride_over_bodies(delta: float) -> void:
	for i in range(4):
		_wheel_bump_lift[i] = move_toward(_wheel_bump_lift[i], 0.0, delta * 0.72)
	if absf(speed) <= 0.35 or not is_inside_tree():
		return
	var lying: Array[Enemy] = []
	for node in get_tree().get_nodes_in_group("wanderers"):
		var walker := node as Enemy
		if walker != null and walker.down_time > 0.0:
			lying.append(walker)
	for node in get_tree().get_nodes_in_group("corpses"):
		var corpse := node as Enemy
		if corpse != null:
			lying.append(corpse)
	if lying.is_empty():
		return
	var flat_vel := Vector3(linear_velocity.x, 0.0, linear_velocity.z)
	var move_dir := flat_vel.normalized() if flat_vel.length_squared() > 0.01 else -global_basis.z
	var speed_factor := clampf(absf(speed) / 5.5, 0.30, 1.0)
	for i in range(mini(4, physics_wheels.size())):
		var pw := physics_wheels[i]
		var patch := pw.global_position + Vector3.DOWN * (wheel_radius * 0.55)
		var wheel_offset := pw.global_position - global_position
		for body in lying:
			if absf(patch.y - body.global_position.y) > 0.85:
				continue
			var p0 := body.global_position
			var p1 := p0 + body.global_basis.z * (0.9 * body.body_scale)
			var nearest := _closest_xz_on_segment(patch, p0, p1)
			var dist_xz := Vector2(patch.x - nearest.x, patch.z - nearest.z).length()
			var hit_radius := 0.44 * body.body_scale
			if dist_xz >= hit_radius:
				continue
			var key := "%d:%d" % [i, body.get_instance_id()]
			if _clock >= float(_wheel_body_cooldown.get(key, 0.0)):
				_wheel_body_cooldown[key] = _clock + 0.36
				sleeping = false
				var lateral := global_basis.x * randf_range(-130.0, 130.0) * speed_factor
				var jolt := Vector3.UP * (560.0 * speed_factor) - move_dir * (150.0 * speed_factor) + lateral
				apply_impulse(jolt, wheel_offset)
				_wheel_bump_lift[i] = maxf(_wheel_bump_lift[i], 0.095 * speed_factor)
				if bump_sound != null and not bump_sound.playing:
					bump_sound.global_position = patch
					bump_sound.pitch_scale = randf_range(0.80, 1.08)
					bump_sound.play()
			else:
				var climb := (1.0 - dist_xz / hit_radius) * speed_factor
				apply_force(Vector3.UP * (2400.0 * climb), wheel_offset)
	if _wheel_body_cooldown.size() > 64:
		for key in _wheel_body_cooldown.keys():
			if _wheel_body_cooldown[key] < _clock:
				_wheel_body_cooldown.erase(key)

func _closest_xz_on_segment(point: Vector3, a: Vector3, b: Vector3) -> Vector3:
	var span := Vector2(b.x - a.x, b.z - a.z)
	var len_sq := span.length_squared()
	if len_sq < 0.0001:
		return a
	var t := clampf(Vector2(point.x - a.x, point.z - a.z).dot(span) / len_sq, 0.0, 1.0)
	return a.lerp(b, t)

## Called by a KillZone if the car ever falls out of the level.
func respawn() -> void:
	global_transform = spawn_transform
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	hull_health = MAX_HULL_HEALTH
	burning = false
	destroyed = false
	burn_time = 0.0
	fire_exposure = 0.0
	if _fire_fx != null:
		_fire_fx.emitting = false
	if _smoke_fx != null:
		_smoke_fx.emitting = false
	if _fire_light != null:
		_fire_light.visible = false
	if _fire_source != null:
		_fire_source.set_meta("fire_active", false)
	reset_physics_interpolation()

func set_occupied(value: bool) -> void:
	if destroyed and value:
		return
	occupied = value
	sleeping = false
	steering_pose = 0.0
	engine_force = 0.0
	brake = 0.0 if value else parking_brake
	_update_wheels(0.0)
	if occupied and headlight_mode == 0:
		headlight_mode = 1
	_apply_headlight_state()
	dash_light.visible = occupied
	if engine != null:
		if occupied:
			engine.play()
		else:
			engine.stop()
	if occupied and not ai_controlled:
		_chase_yaw = rotation.y
		_chase_pitch = REAR_PITCH
		_chase_pos = global_position + ORBIT_PIVOT
		_camera_dist = ORBIT_LENGTH
		_mouse_idle = 1.0
		_cockpit_look = Vector2.ZERO
		_cockpit_pitch_smooth = 0.0
		orbit_yaw.global_position = _chase_pos
		orbit_yaw.global_rotation = Vector3(0.0, _chase_yaw, 0.0)
		orbit_arm.rotation.x = _chase_pitch
		camera.global_position = orbit_arm.to_global(Vector3(0.0, 0.0, _camera_dist))
		camera.global_basis = orbit_arm.global_basis
		camera.make_current()

func _update_wheels(delta: float) -> void:
	var front_yaw := Basis(Vector3.UP, steering)
	var roll := Basis(Vector3.RIGHT, wheel_roll)
	var blend := minf(1.0, delta * 24.0) if delta > 0.0 else 1.0
	for index in range(wheels.size()):
		var mesh_wheel := wheels[index]
		if mesh_wheel == null:
			continue
		mesh_wheel.basis = front_yaw * roll if index < 2 else roll
		if index < physics_wheels.size():
			var target_y := clampf(physics_wheels[index].position.y + _wheel_bump_lift[index], _wheel_rest_y[index] - 0.18, _wheel_rest_y[index] + 0.22)
			mesh_wheel.position.y = lerpf(mesh_wheel.position.y, target_y, blend)

func door_position() -> Vector3:
	return to_global(DOOR)

func closest_entry_point(from: Vector3) -> Vector3:
	var local := to_local(from)
	var half := HULL_SIZE * 0.5
	var clamped := Vector3(
		clampf(local.x, -half.x - 0.15, half.x + 0.15),
		clampf(local.y, 0.35, 1.35),
		clampf(local.z, -half.z - 0.15, half.z + 0.15)
	)
	return to_global(clamped)

func seat_position() -> Vector3:
	return to_global(SEAT)

func driver_frame() -> Transform3D:
	return get_global_transform_interpolated() * Transform3D(Basis.IDENTITY, DRIVER_HIPS)

func copilot_frame() -> Transform3D:
	return get_global_transform_interpolated() * Transform3D(Basis.IDENTITY, COPILOT_HIPS)

func copilot_seat_position() -> Vector3:
	return to_global(COPILOT_SEAT)

func copilot_view_transform() -> Transform3D:
	var interp := get_global_transform_interpolated()
	var flat_fwd := Vector3(-interp.basis.z.x, 0.0, -interp.basis.z.z)
	if flat_fwd.length_squared() < 0.001:
		flat_fwd = Vector3.FORWARD
	else:
		flat_fwd = flat_fwd.normalized()
	var horizon := Basis.looking_at(flat_fwd, Vector3.UP)
	return Transform3D(horizon, interp * COPILOT_VIEW_OFFSET)

func passenger_frame() -> Transform3D:
	return get_global_transform_interpolated() * Transform3D(Basis.IDENTITY, PASSENGER)

func driver_wheel() -> Vector3:
	return WHEEL_CENTER - DRIVER_HIPS

func copilot_exit_position(body: CollisionShape3D, player_rid: RID) -> Vector3:
	for offset in [Vector3(1.62, 0, 0.20), Vector3(-1.62, 0, 0.20), Vector3(0, 0, 2.78)]:
		var ground := _ground_below(to_global(offset))
		if ground.is_empty():
			continue
		var candidate: Vector3 = ground.position + Vector3.UP * 0.06
		var query := PhysicsShapeQueryParameters3D.new()
		query.shape = body.shape
		query.transform = Transform3D(Basis.IDENTITY, candidate + body.position)
		query.collision_mask = Layers.WORLD | Layers.ENEMY
		query.exclude = [player_rid, get_rid()]
		if get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty():
			return candidate
	return Vector3.INF

## A free spot beside the car for the driver to step out, found with a shape query.
func exit_position(body: CollisionShape3D, player_rid: RID) -> Vector3:
	for offset in [Vector3(-1.58, 0, 0.20), Vector3(1.58, 0, 0.20), Vector3(0, 0, 2.78)]:
		var ground := _ground_below(to_global(offset))
		if ground.is_empty():
			continue
		var candidate: Vector3 = ground.position + Vector3.UP * 0.06
		var query := PhysicsShapeQueryParameters3D.new()
		query.shape = body.shape
		query.transform = Transform3D(Basis.IDENTITY, candidate + body.position)
		query.collision_mask = Layers.WORLD | Layers.ENEMY
		query.exclude = [player_rid, get_rid()]
		if get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty():
			return candidate
	return Vector3.INF

func _collect_hull_materials(node: Node) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh != null:
			for i in range(mi.mesh.get_surface_count()):
				var mat := mi.get_surface_override_material(i) as StandardMaterial3D
				if mat == null:
					var src := mi.mesh.surface_get_material(i) as StandardMaterial3D
					if src != null:
						mat = src.duplicate() as StandardMaterial3D
						mi.set_surface_override_material(i, mat)
				if mat != null:
					_hull_mats.append(mat)
	for child in node.get_children():
		_collect_hull_materials(child)

func _ensure_fire_fx() -> void:
	if _fire_fx == null:
		_fire_fx = FIRE_FX.make_flame_particles(0.70, 26, Vector2(0.72, 0.95), 1.9)
		_fire_fx.position = Vector3(0.0, 1.05, -1.05)
		_fire_fx.emitting = false
		visual.add_child(_fire_fx)
	if _smoke_fx == null:
		_smoke_fx = FIRE_FX.make_smoke_particles(0.65, 18, Vector2(1.25, 1.25))
		_smoke_fx.position = Vector3(0.0, 1.25, -1.10)
		_smoke_fx.emitting = false
		visual.add_child(_smoke_fx)
	if _fire_light == null:
		_fire_light = OmniLight3D.new()
		_fire_light.position = Vector3(0.0, 1.55, -1.05)
		_fire_light.light_color = Color("#ff7e29")
		_fire_light.light_energy = 2.6
		_fire_light.omni_range = 10.5
		_fire_light.visible = false
		visual.add_child(_fire_light)

func ignite(duration := 6.5, in_source := false) -> void:
	if destroyed:
		return
	burning = true
	burn_time = maxf(burn_time, duration)
	if in_source:
		_in_fire = true
	_ensure_fire_fx()
	_fire_fx.emitting = true
	_smoke_fx.emitting = true
	_fire_light.visible = true
	if _fire_source != null:
		_fire_source.set_meta("fire_active", true)

func take_damage(amount: float, from_fire := false) -> void:
	if destroyed or amount <= 0.0:
		return
	hull_health = maxf(0.0, hull_health - amount)
	if not from_fire and bump_sound != null and _hit_audio_cd <= 0.0:
		_hit_audio_cd = 0.28
		bump_sound.global_position = global_position + Vector3.UP * 0.8
		bump_sound.pitch_scale = randf_range(0.75, 1.02)
		bump_sound.play()
	if hull_health <= 45.0:
		_ensure_fire_fx()
		_smoke_fx.emitting = true
	if hull_health <= 20.0 and not burning:
		ignite(8.0, false)
	if hull_health <= 0.0:
		_destroy()

func _update_fire_and_health(delta: float) -> void:
	if destroyed:
		if _wreck_burn_timer > 0.0:
			_wreck_burn_timer = maxf(0.0, _wreck_burn_timer - delta)
			if _fire_light != null:
				_fire_light.light_energy = 2.4 + 0.8 * sin(_clock * 11.0)
			if _wreck_burn_timer <= 0.0:
				burning = false
				if _fire_fx != null:
					_fire_fx.emitting = false
				if _fire_light != null:
					_fire_light.visible = false
				if _fire_source != null:
					_fire_source.set_meta("fire_active", false)
		return
	if FIRE_FX.in_fire_source(self, 1.45, self):
		ignite(6.5, true)
	if burning:
		fire_exposure += delta * (1.8 if _in_fire else 1.0)
		burn_time = maxf(0.0, burn_time - delta)
		if _fire_light != null:
			_fire_light.light_energy = 2.4 + 0.8 * sin(_clock * 11.0)
		var dps := (10.0 if _in_fire else 3.8) + fire_exposure * (3.5 if _in_fire else 1.4)
		take_damage(dps * delta, true)
		if not destroyed and burn_time <= 0.0 and hull_health > 20.0:
			burning = false
			if _fire_fx != null:
				_fire_fx.emitting = false
			if _fire_light != null:
				_fire_light.visible = false
			if _fire_source != null:
				_fire_source.set_meta("fire_active", false)
	else:
		fire_exposure = maxf(0.0, fire_exposure - delta * 0.4)
	_in_fire = false

func _destroy() -> void:
	if destroyed:
		return
	destroyed = true
	burning = true
	_wreck_burn_timer = 16.0
	engine_force = 0.0
	brake = parking_brake
	for lamp in headlamps:
		lamp.visible = false
	if fill_lamp != null:
		fill_lamp.visible = false
	if tail_light != null:
		tail_light.visible = false
	for lmat in _headlamp_lens_mats:
		lmat.emission_energy_multiplier = 0.0
	for tmat in _taillamp_lens_mats:
		tmat.emission_energy_multiplier = 0.0
	dash_light.visible = false
	if engine != null:
		engine.stop()
	if bump_sound != null:
		bump_sound.global_position = global_position
		bump_sound.pitch_scale = 0.62
		bump_sound.play()
	_ensure_fire_fx()
	_fire_fx.emitting = true
	_smoke_fx.emitting = true
	_fire_light.visible = true
	if _fire_source != null:
		_fire_source.set_meta("fire_active", true)
	for mat in _hull_mats:
		mat.albedo_color = mat.albedo_color.darkened(0.68)
	vehicle_destroyed.emit(global_position)

func cycle_headlights() -> String:
	headlight_mode = (headlight_mode + 1) % 3
	_apply_headlight_state()
	match headlight_mode:
		1:
			return "Headlights: Low Beam."
		2:
			return "Headlights: High Beam."
		_:
			return "Headlights: Off."

func _apply_headlight_state() -> void:
	var active := occupied and not destroyed and headlight_mode > 0
	var high := headlight_mode == 2
	for lamp in headlamps:
		lamp.visible = active
		lamp.rotation.x = -0.055 if high else -0.095
		lamp.light_energy = 16.0 if high else 9.5
		lamp.spot_range = 85.0 if high else 52.0
		lamp.spot_angle = 45.0 if high else 38.0
		lamp.spot_attenuation = 0.48 if high else 0.58
	if fill_lamp != null:
		fill_lamp.visible = active
		fill_lamp.light_energy = 6.0 if high else 4.2
	for lmat in _headlamp_lens_mats:
		lmat.emission_energy_multiplier = (4.2 if high else 2.6) if active else 0.0
	for tmat in _taillamp_lens_mats:
		tmat.emission_energy_multiplier = 1.2 if active else 0.0
	if tail_light != null:
		tail_light.visible = active

func _ground_below(at: Vector3) -> Dictionary:
	var ray := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 1.7, at - Vector3.UP * 2.0, Layers.WORLD, [get_rid()])
	return get_world_3d().direct_space_state.intersect_ray(ray)

func _engine_sample() -> AudioStreamWAV:
	const SAMPLE_RATE := 12000
	var data := PackedByteArray()
	data.resize(SAMPLE_RATE)
	for i in range(SAMPLE_RATE / 2):
		var phase := TAU * 28.0 * i / SAMPLE_RATE
		var pulse := 0.36 * sin(phase) + 0.18 * sin(phase * 2.0) + 0.12 * sin(phase * 3.0)
		data.encode_s16(i * 2, int(pulse * 26000.0))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = SAMPLE_RATE
	stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	stream.loop_end = SAMPLE_RATE / 2
	stream.data = data
	return stream

func _bump_sample() -> AudioStreamWAV:
	const SAMPLE_RATE := 16000
	const DURATION := 0.14
	var count := int(SAMPLE_RATE * DURATION)
	var data := PackedByteArray()
	data.resize(count * 2)
	for i in range(count):
		var t := float(i) / SAMPLE_RATE
		var thump := sin(TAU * (68.0 - t * 180.0) * t) * exp(-t * 26.0) * 0.72
		var thud := sin(TAU * 135.0 * t) * exp(-t * 44.0) * 0.28
		data.encode_s16(i * 2, int(clampf(thump + thud, -1.0, 1.0) * 28000.0))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = SAMPLE_RATE
	stream.data = data
	return stream

func _update_flood_drag() -> void:
	var parent_node: Node = get_parent()
	var world: Variant = parent_node if parent_node is World else (parent_node.get("world") if parent_node != null else null)
	if world == null or not world.has_method("flood_depth_at"):
		_flood_depth = 0.0
	else:
		_flood_depth = float(world.call("flood_depth_at", global_position))
	var flat_vel := Vector3(linear_velocity.x, 0.0, linear_velocity.z)
	var moving_in_water := _flood_depth > 0.05 and flat_vel.length_squared() > 0.09
	if moving_in_water:
		var drag_coeff := clampf(_flood_depth * 2.3, 0.0, 1.3) * mass * 0.45
		apply_central_force(-flat_vel * drag_coeff)
	if moving_in_water and absf(speed) > 0.85:
		_ensure_wake_fx()
		_wake_fx.emitting = true
	elif _wake_fx != null:
		_wake_fx.emitting = false

func _ensure_wake_fx() -> void:
	if _wake_fx != null:
		return
	var proc := ParticleProcessMaterial.new()
	proc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	proc.emission_box_extents = Vector3(0.95, 0.08, 1.8)
	proc.direction = Vector3(0.0, 1.0, 0.0)
	proc.spread = 48.0
	proc.initial_velocity_min = 0.9
	proc.initial_velocity_max = 2.1
	proc.gravity = Vector3(0.0, -7.5, 0.0)
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(0.76, 0.84, 0.82, 0.55)
	mat.roughness = 0.35
	var quad := QuadMesh.new()
	quad.size = Vector2(0.22, 0.22)
	quad.material = mat
	_wake_fx = GPUParticles3D.new()
	_wake_fx.name = "FloodWake"
	_wake_fx.amount = 36
	_wake_fx.lifetime = 0.55
	_wake_fx.local_coords = false
	_wake_fx.position = Vector3(0.0, 0.28, 0.0)
	_wake_fx.process_material = proc
	_wake_fx.draw_pass_1 = quad
	_wake_fx.emitting = false
	visual.add_child(_wake_fx)

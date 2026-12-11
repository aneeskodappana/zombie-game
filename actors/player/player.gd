class_name Player
extends CharacterBody3D
## Third-person player body. Movement numbers are exported so they can be tuned
## in the Inspector per scene; gravity comes from the project physics settings.

const MODEL := preload("res://actors/player/character_model.gd")
const CHARACTER_OPTIONS := {
	"Arissa": MODEL.ARISSA,
	"Lara Croft": MODEL.LARA,
	"Maya": preload("res://art/characters/maya.glb"),
}
## How each character walks and runs (see actors/shared/gait_style.gd).
const CHARACTER_GAITS := {
	"Arissa": preload("res://actors/shared/gaits/feminine.tres"),
	"Lara Croft": preload("res://actors/shared/gaits/feminine.tres"),
	"Maya": preload("res://actors/shared/gaits/feminine.tres"),
}
@export var character_name := "Arissa"

@export_group("Movement")
@export var walk_speed := 2.30
@export var tired_walk_speed := 1.68
@export var run_speed := 4.90
@export var sneak_speed := 0.95
@export var aim_speed_factor := 0.69
@export var traction_soft := 15.0
@export var traction_hard := 23.0
@export var jump_velocity := 6.85
@export var vault_velocity := 9.35
## Multiplies the project gravity (9.8). 1.75 keeps the old snappy fall of 17 m/s².
@export var gravity_scale := 1.75
@export_group("")

var spawn_point := Vector3.ZERO

@onready var eyes: Node3D = $Eyes
@onready var shoulder: SpringArm3D = $Eyes/Shoulder
@onready var camera: Camera3D = $Eyes/Shoulder/Camera3D

@onready var face_arm: SpringArm3D = $FaceArm
@onready var face_camera: Camera3D = $FaceArm/FaceCamera

var equipped := false
var torch := false
var uv_mode := false
var first_person := false
var hurt := 0.0
var aiming := false
var running := false
var actor: Node3D
var flashlight: SpotLight3D
var kick := 0.0
var step_phase := 0
var scope_zoom_index := 0
var scope_blend := 0.0
var _cam_dist := 3.05
var _base_fov := 73.0
var _anim_speed := 0.0
var _coyote_timer := 0.0
var _jump_buffer := 0.0
var _vault_timer := 0.0
var _vault_dir := Vector3.ZERO
var _was_on_floor := true
var _max_fall_speed := 0.0
var _cam_trauma := 0.0
var _fov_kick := 0.0

func _ready() -> void:
	collision_layer = Layers.PLAYER
	collision_mask = Layers.BLOCKING | Layers.ENEMY | Layers.SMALL_TREE
	shoulder.collision_mask = Layers.SOLID
	face_arm.collision_mask = Layers.SOLID
	spawn_point = global_position
	shoulder.add_excluded_object(get_rid())
	face_arm.add_excluded_object(get_rid())
	camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	flashlight = SpotLight3D.new()
	flashlight.name = "Torch"
	flashlight.light_color = Color("#ffe2ac")
	flashlight.light_energy = 3.7
	flashlight.spot_range = 24.0
	flashlight.spot_angle = 25.0
	flashlight.spot_attenuation = 0.78
	flashlight.shadow_enabled = true
	flashlight.position = Vector3(0.29, -0.22, -0.31)
	eyes.add_child(flashlight)
	flashlight.hide()
	actor = MODEL.new()
	actor.build($BodyVisual, CHARACTER_OPTIONS[character_name], CHARACTER_GAITS.get(character_name))
	_cam_dist = shoulder.spring_length
	_base_fov = camera.fov
	_sync_camera(0.0)

func next_character() -> void:
	var options := CHARACTER_OPTIONS.keys()
	character_name = options[(options.find(character_name) + 1) % options.size()]
	var previous := actor
	actor = MODEL.new()
	actor.build($BodyVisual, CHARACTER_OPTIONS[character_name], CHARACTER_GAITS.get(character_name))
	_cam_dist = shoulder.spring_length
	_base_fov = camera.fov
	_sync_camera(0.0)
	actor.transform = previous.transform
	actor.visible = previous.visible
	actor.use_weapon_kind(previous.revolver_selected, previous.sniper_selected, previous.crossbow_selected, previous.flamethrower_selected)
	var session = get_parent()
	if session.driving():
		actor.drive_pose(session.cruiser.driver_frame(), session.cruiser.driver_wheel(), session.cruiser.steering_pose, 0.0)
	else:
		actor.animate(0.0, 0.0, false, false, equipped, false, 0.0, eyes.rotation.x)
	previous.hide()
	previous.queue_free()

func toggle_first_person() -> void:
	first_person = not first_person
	_sync_camera(0.0)

func toggle_uv_mode() -> void:
	uv_mode = not uv_mode
	if uv_mode:
		torch = true
		flashlight.light_color = Color("#9b5eff")
		flashlight.light_energy = 4.4
		flashlight.spot_range = 17.5
		flashlight.spot_angle = 29.0
	else:
		flashlight.light_color = Color("#ffe2ac")
		flashlight.light_energy = 3.7
		flashlight.spot_range = 24.0
		flashlight.spot_angle = 25.0

func set_face_view(enabled: bool) -> void:
	if enabled:
		face_arm.spring_length = 0.92
		face_arm.rotation = Vector3(0.03, actor.rotation.y + PI - deg_to_rad(22.0), 0)
		face_camera.make_current()
		actor.show()
	else:
		camera.make_current()
	$FaceArm/FaceCamera/Fill.visible = enabled

func _unhandled_input(event: InputEvent) -> void:
	if face_camera.current and event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			face_arm.spring_length = clampf(face_arm.spring_length - 0.08, 0.52, 1.45)
			get_viewport().set_input_as_handled()
			return
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			face_arm.spring_length = clampf(face_arm.spring_length + 0.08, 0.52, 1.45)
			get_viewport().set_input_as_handled()
			return
	if aiming:
		var levels := _zoom_levels()
		if levels.size() > 1:
			if event is InputEventMouseButton and event.pressed:
				if event.button_index == MOUSE_BUTTON_WHEEL_UP:
					step_scope_zoom(1)
					get_viewport().set_input_as_handled()
					return
				elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
					step_scope_zoom(-1)
					get_viewport().set_input_as_handled()
					return
			elif event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_Z:
				cycle_scope_zoom()
				get_viewport().set_input_as_handled()
				return
	if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and event is InputEventMouseMotion:
		if face_camera.current:
			face_arm.rotate_y(-event.relative.x * 0.003)
			face_arm.rotation.x = clampf(face_arm.rotation.x - event.relative.y * 0.002, -0.35, 0.35)
			return
		var zoom_scale := clampf(camera.fov / maxf(_base_fov, 1.0), 0.10, 1.0)
		var sensitivity := (0.00145 if aiming else 0.0023) * zoom_scale
		rotate_y(-event.relative.x * sensitivity)
		eyes.rotation.x = clampf(eyes.rotation.x - event.relative.y * sensitivity, -1.05, 1.11)

func _physics_process(delta: float) -> void:
	var game = get_parent()
	var walking := Vector2.ZERO
	var active: bool = not game.blocked()
	aiming = active and equipped and Input.is_action_pressed("aim")
	if active:
		walking = Input.get_vector("walk_left", "walk_right", "walk_up", "walk_down")
	var movement := transform.basis * Vector3(walking.x, 0.0, walking.y)
	var speed := walk_speed if game.rules.energy > game.rules.config.tired_energy else tired_walk_speed
	var soft: bool = game.outdoors
	var sneaking := active and Input.is_action_pressed("sneak")
	var sprint_held := (
		Input.is_physical_key_pressed(KEY_SHIFT)
		or Input.is_key_pressed(KEY_SHIFT)
		or Input.is_action_pressed("sprint")
	)
	running = (
		active and not sneaking and not aiming and sprint_held
		and walking.length_squared() > 0.01 and game.rules.energy > game.rules.config.sprint_min_energy
	)
	var grounded := is_on_floor()
	if grounded:
		_coyote_timer = 0.12
		if not _was_on_floor and _max_fall_speed > 3.2 and active:
			game.feedback.footstep(soft, true, false)
		_max_fall_speed = 0.0
	else:
		_coyote_timer = maxf(0.0, _coyote_timer - delta)
		_max_fall_speed = maxf(_max_fall_speed, -velocity.y)
	if active and Input.is_action_just_pressed("jump"):
		_jump_buffer = 0.13
	else:
		_jump_buffer = maxf(0.0, _jump_buffer - delta)
	_vault_timer = maxf(0.0, _vault_timer - delta)

	if sneaking:
		speed = sneak_speed
	elif aiming:
		speed *= aim_speed_factor
	elif running:
		speed = run_speed
		game.rules.energy = maxf(0.0, game.rules.energy - delta * game.rules.config.sprint_energy_cost)
	if game.world != null and game.world.has_method("flood_depth_at"):
		var flood_depth: float = float(game.world.call("flood_depth_at", global_position))
		if flood_depth > 0.08:
			speed *= lerpf(1.0, 0.68, clampf(flood_depth / 0.45, 0.0, 1.0))

	if _jump_buffer > 0.0 and _coyote_timer > 0.0 and active:
		_jump_buffer = 0.0
		_coyote_timer = 0.0
		var move_dir := movement.normalized() if movement.length_squared() > 0.01 else (-global_basis.z * Vector3(1.0, 0.0, 1.0)).normalized()
		var vault_boost := _detect_vault_velocity(move_dir)
		if vault_boost > 0.0:
			velocity.y = vault_boost
			_vault_timer = 0.42
			_vault_dir = move_dir
		else:
			velocity.y = jump_velocity
		game.rules.energy = maxf(0.0, game.rules.energy - 2.5)
	elif not grounded and _vault_timer <= 0.0 and active and movement.length_squared() > 0.04:
		var mantle_boost := _detect_vault_velocity(movement.normalized(), 0.95)
		if mantle_boost > 0.0 and velocity.y > -2.5:
			velocity.y = maxf(velocity.y, mantle_boost * 0.86)
			_vault_timer = 0.34
			_vault_dir = movement.normalized()

	var traction := (traction_soft if soft else traction_hard) if grounded else 9.0
	var target_vx := movement.x * speed
	var target_vz := movement.z * speed
	if _vault_timer > 0.0 and _vault_dir.length_squared() > 0.01:
		var vault_speed := maxf(speed, 4.15)
		target_vx = _vault_dir.x * vault_speed
		target_vz = _vault_dir.z * vault_speed
	velocity.x = move_toward(velocity.x, target_vx, delta * traction)
	velocity.z = move_toward(velocity.z, target_vz, delta * traction)
	if not grounded:
		velocity += get_gravity() * gravity_scale * delta
	floor_snap_length = 0.0 if (not grounded or velocity.y > 0.0) else 0.55
	move_and_slide()
	var on_floor_now := is_on_floor()
	_was_on_floor = on_floor_now
	hurt = maxf(0, hurt - delta)
	kick = maxf(0.0, kick - delta * 5.8)
	actor.visible = face_camera.current or _cam_dist > 0.76
	var visual_heading := actor.rotation.y
	if aiming or kick > 0.2:
		visual_heading = 0.0
	elif walking.length_squared() > 0.02:
		visual_heading = atan2(-walking.x, -walking.y)
	var prior_yaw := actor.rotation.y
	actor.rotation.y = lerp_angle(actor.rotation.y, visual_heading, minf(delta * (14.0 if aiming else 8.5), 1.0))
	var turn_rate := wrapf(actor.rotation.y - prior_yaw, -PI, PI) / maxf(delta, 0.001)
	var travel := get_real_velocity()
	var measured_speed := Vector2(travel.x, travel.z).length()
	_anim_speed = lerpf(_anim_speed, measured_speed, 1.0 - exp(-14.0 * delta))
	var rel_look := wrapf(-actor.rotation.y, -PI, PI)
	var look_yaw := clampf(rel_look, -0.75, 0.75) if absf(rel_look) < 1.35 else 0.0
	var breath_effort := clampf(1.0 - game.rules.energy / 100.0, 0.0, 1.0)
	actor.animate(delta, _anim_speed, running, aiming or kick > 0.05, equipped, game.rules.reloading > 0, kick, eyes.rotation.x, sneaking, look_yaw, turn_rate, breath_effort, not on_floor_now, velocity.y, clampf(_vault_timer / 0.42, 0.0, 1.0))
	var phase: float = actor.motion.gait_phase
	if character_name in ["Arissa", "Lara Croft"] and actor.motion.active_clip in [&"walk", &"run"]:
		var contact_phase := 0.38 if actor.motion.active_clip == &"run" else 0.34
		phase = fposmod(phase - contact_phase, 1.0)
	var new_step := int(phase * 2.0)
	if new_step != step_phase and measured_speed > 0.52 and on_floor_now and active:
		game.feedback.footstep(soft, running, sneaking)
	step_phase = new_step
	flashlight.visible = torch

## Probes ahead for a fence, gate, or crossable obstacle so Space vaults cleanly over it.
func _detect_vault_velocity(dir: Vector3, probe_dist := 1.65) -> float:
	if dir.length_squared() < 0.01:
		return 0.0
	var space := get_world_3d().direct_space_state
	if space == null:
		return 0.0
	var flat_dir := Vector3(dir.x, 0.0, dir.z).normalized()
	var mask := Layers.FENCE | Layers.GATE | Layers.BLOCKING
	var exclude := [get_rid()]
	var forward_hit := {}
	for h: float in [0.95, 0.50, 1.45]:
		var from: Vector3 = global_position + Vector3.UP * h
		var q := PhysicsRayQueryParameters3D.create(from, from + flat_dir * probe_dist, mask, exclude)
		var hit := space.intersect_ray(q)
		if not hit.is_empty():
			forward_hit = hit
			break
	if forward_hit.is_empty():
		return 0.0
	var hit_col: Object = forward_hit.get("collider")
	var is_fence_or_gate := false
	if hit_col is CollisionObject3D:
		is_fence_or_gate = ((hit_col as CollisionObject3D).collision_layer & (Layers.FENCE | Layers.GATE)) != 0
	var head_origin := global_position + Vector3.UP * 1.60
	var ceil_q := PhysicsRayQueryParameters3D.create(head_origin, head_origin + Vector3.UP * 2.95, Layers.SOLID, exclude)
	if not space.intersect_ray(ceil_q).is_empty():
		return 0.0
	var hit_pt: Vector3 = forward_hit.position
	# Check downward above the barrier to find its top surface (up to 2.55m above feet).
	var top_probe_x := hit_pt.x + flat_dir.x * 0.14
	var top_probe_z := hit_pt.z + flat_dir.z * 0.14
	var down_from := Vector3(top_probe_x, global_position.y + 2.85, top_probe_z)
	var down_to := Vector3(top_probe_x, global_position.y + 0.10, top_probe_z)
	var down_q := PhysicsRayQueryParameters3D.create(down_from, down_to, mask, exclude)
	down_q.hit_from_inside = true
	var top_hit := space.intersect_ray(down_q)
	var barrier_top := global_position.y + (2.25 if is_fence_or_gate else 1.25)
	if not top_hit.is_empty():
		barrier_top = top_hit.position.y
	elif not is_fence_or_gate:
		# Tall wall or ceiling structure taller than 2.85m: don't fake-vault through walls.
		return 0.0
	var clear_h := barrier_top - global_position.y
	if clear_h < 0.75 or clear_h > 2.50:
		return 0.0
	# Ensure far side has open air over the barrier so player can land across it.
	var across_start := Vector3(hit_pt.x - flat_dir.x * 0.15, barrier_top + 0.35, hit_pt.z - flat_dir.z * 0.15)
	var across_end := across_start + flat_dir * 1.15
	var clear_q := PhysicsRayQueryParameters3D.create(across_start, across_end, mask, exclude)
	clear_q.hit_from_inside = true
	if not space.intersect_ray(clear_q).is_empty():
		return 0.0
	var g := absf(get_gravity().y) * gravity_scale
	var apex := clear_h + 0.28
	return clampf(sqrt(2.0 * g * apex), jump_velocity, vault_velocity)

## Called by a KillZone when the player falls out of the level.
func respawn() -> void:
	global_position = spawn_point
	velocity = Vector3.ZERO

func fire_flash() -> void:
	kick = 1.0

func add_shot_impulse(trauma: float, fov_punch: float) -> void:
	_cam_trauma = minf(1.0, _cam_trauma + trauma)
	_fov_kick = clampf(_fov_kick + fov_punch, -6.5, 6.5)

func set_seated(seated: bool) -> void:
	velocity = Vector3.ZERO
	running = false
	aiming = false
	kick = 0.0
	_coyote_timer = 0.0
	_jump_buffer = 0.0
	_vault_timer = 0.0
	_was_on_floor = true
	_max_fall_speed = 0.0
	$Body.disabled = seated
	set_physics_process(not seated)
	set_process(not seated)
	set_process_unhandled_input(not seated)
	if seated:
		flashlight.hide()
		actor.show()
	else:
		actor.transform = Transform3D.IDENTITY
		actor.animate(0.0, 0.0, false, false, equipped, false, 0.0, 0.0)
		eyes.rotation.x = -0.11
		_cam_dist = shoulder.spring_length
		_sync_camera(0.0)
		camera.make_current()

func reset_scope_zoom() -> void:
	scope_zoom_index = 0

func step_scope_zoom(delta_step: int) -> void:
	var levels := _zoom_levels()
	if levels.is_empty():
		return
	scope_zoom_index = clampi(scope_zoom_index + delta_step, 0, levels.size() - 1)

func cycle_scope_zoom() -> void:
	var levels := _zoom_levels()
	if levels.is_empty():
		return
	scope_zoom_index = (scope_zoom_index + 1) % levels.size()

func _zoom_levels() -> PackedFloat32Array:
	var game = get_parent()
	if game == null or not game.has_method("current_weapon"):
		return PackedFloat32Array()
	var weapon: WeaponData = game.current_weapon()
	if weapon == null:
		return PackedFloat32Array()
	if not weapon.zoom_levels.is_empty():
		return weapon.zoom_levels
	if weapon.zoom_fov > 0.0:
		return PackedFloat32Array([weapon.zoom_fov])
	return PackedFloat32Array()

func target_zoom_fov() -> float:
	var levels := _zoom_levels()
	if levels.is_empty():
		return 0.0
	var idx := clampi(scope_zoom_index, 0, levels.size() - 1)
	return levels[idx]

func scope_magnification() -> float:
	var z_fov := target_zoom_fov()
	return _base_fov / maxf(z_fov, 1.0) if z_fov > 0.0 else 1.0

func _sync_camera(delta: float) -> void:
	if delta > 0.0:
		_cam_trauma = maxf(0.0, _cam_trauma - delta * 2.8)
		_fov_kick = lerpf(_fov_kick, 0.0, 1.0 - exp(-12.0 * delta))
	var zoom_fov := target_zoom_fov()
	var scoped_aim := aiming and zoom_fov > 0.0
	var fp_active := first_person or scoped_aim
	var target_len := 0.0 if fp_active else (2.25 if aiming else 3.05)
	var target_x := 0.0 if fp_active else (0.72 if aiming else 0.58)
	var target_fov := (zoom_fov if scoped_aim else (62.0 if aiming else (74.5 if running else _base_fov))) + _fov_kick
	if delta <= 0.0:
		shoulder.spring_length = target_len
		shoulder.position.x = target_x
		_cam_dist = 0.0 if fp_active else shoulder.get_hit_length()
		camera.fov = target_fov
		scope_blend = 1.0 if scoped_aim else 0.0
	else:
		var arm_rate := 18.0 if fp_active else 9.0
		var arm_blend := 1.0 - exp(-arm_rate * delta)
		shoulder.spring_length = lerpf(shoulder.spring_length, target_len, arm_blend)
		shoulder.position.x = lerpf(shoulder.position.x, target_x, arm_blend)
		var hit_dist := 0.0 if fp_active else shoulder.get_hit_length()
		var dist_rate := 32.0 if fp_active else (22.0 if hit_dist < _cam_dist else 6.5)
		_cam_dist = minf(lerpf(_cam_dist, hit_dist, 1.0 - exp(-dist_rate * delta)), hit_dist)
		var fov_rate := 13.0 if scoped_aim else 9.5
		camera.fov = lerpf(camera.fov, target_fov, 1.0 - exp(-fov_rate * delta))
		var target_scope := clampf(1.0 - _cam_dist / 1.1, 0.0, 1.0) if scoped_aim else 0.0
		scope_blend = lerpf(scope_blend, target_scope, 1.0 - exp(-16.0 * delta))
	actor.visible = face_camera.current or _cam_dist > 0.76
	camera.global_position = shoulder.to_global(Vector3(0.0, 0.0, _cam_dist))
	var shake := _cam_trauma * _cam_trauma
	var shake_x := (randf_range(-1.0, 1.0) * 0.022) * shake
	var shake_y := (randf_range(-1.0, 1.0) * 0.022) * shake
	var shake_z := (randf_range(-1.0, 1.0) * 0.030) * shake
	camera.global_basis = (shoulder.global_basis * Basis.from_euler(Vector3(kick * 0.015 + shake_x, shake_y, shake_z))).orthonormalized()

func _process(delta: float) -> void:
	if camera.current:
		_sync_camera(delta)

func muzzle_position() -> Vector3:
	if actor != null and actor.visible:
		return actor.barrel.global_position
	return eyes.global_position + (-eyes.global_basis.z * 0.48 + eyes.global_basis.x * 0.16 - eyes.global_basis.y * 0.12)

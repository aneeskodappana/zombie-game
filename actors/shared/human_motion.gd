extends RefCounted

var skeleton: Skeleton3D
var model: Node3D
var player: AnimationPlayer
var bones := {}
var active_clip: StringName
var walk_cycle_speed := 1.75
var run_cycle_speed := 4.55
var pace_factor := 1.0
var aim_weight := 0.0
var gait_phase := 0.0
var grip_mesh: MeshInstance3D
var grip_shape := -1
var support_shape := -1
## Optional style layer (hip sway, step width, arm carriage, stride stretch). Null = clips as authored.
var gait: GaitStyle
## How far the clip's stride is stretched so the feet keep pace with the body.
var stride_scale := 1.0
var _neutral := {}
const MIN_FOOT_GAP := 0.045
var _layer_weight := 0.0
var _run_weight := 0.0
var _fwd := Vector3.FORWARD
var _up := Vector3.UP
var _right := Vector3.RIGHT
var _life_time := 0.0
var _breath_phase := 0.0
var _breath_rate := 1.0
var _idle_weight := 1.0
var _look_yaw := 0.0
var _look_pitch := 0.0
var _bank := 0.0
var _air_weight := 0.0
var _collapse_start := 0.0
var _collapse_starts := {}
var _cloak_bones: Array[int] = []
var _cloak_rest: Array[Quaternion] = []
var _cloak_lift := 0.09
var _cloak_sway := 0.0

const ZOMBIE_PACK_PATH := "res://art/characters/mixamo-zombie-anims.glb"
const ZOMBIE_LOOP_CLIPS := [
	&"infected_idle", &"idle_twitch", &"idle_alert", &"idle_look",
	&"idle_sway", &"idle_scratch", &"idle_agony",
	&"shamble", &"walk_brisk", &"walk_creep", &"chase",
	&"crawl", &"crawl_fast", &"bite_ground",
]
const STRIDE_CLIPS := [
	&"walk", &"sneak_walk", &"run",
	&"shamble", &"walk_brisk", &"walk_creep", &"chase", &"crawl", &"crawl_fast",
]
static var _zombie_pack_cache := {}

func create(asset: PackedScene, parent: Node3D, forward_positive_z := true, tint := Color.WHITE) -> void:
	model = asset.instantiate()
	model.rotation.y = PI if forward_positive_z else 0.0
	parent.add_child(model)
	_apply_surface(model, tint)
	skeleton = _find(model, "Skeleton3D") as Skeleton3D
	player = _find(model, "AnimationPlayer") as AnimationPlayer
	if skeleton == null or player == null:
		return
	bones["upper_arm.R"] = _bone(["RightArm", "upper_arm.R"])
	bones["forearm.R"] = _bone(["RightForeArm", "forearm.R"])
	bones["hand.R"] = _bone(["RightHand", "hand.R"])
	bones["upper_arm.L"] = _bone(["LeftArm", "upper_arm.L"])
	bones["forearm.L"] = _bone(["LeftForeArm", "forearm.L"])
	bones["hand.L"] = _bone(["LeftHand", "hand.L"])
	bones["head"] = _bone(["Head", "head"])
	bones["neck"] = _bone(["Neck", "neck"])
	bones["hips"] = _bone(["Hips", "hips"])
	bones["spine"] = _bone(["Spine", "spine"])
	bones["chest"] = _bone(["Chest", "Spine02", "Spine2"])
	bones["clavicle.L"] = _bone(["clavicle.L", "LeftShoulder"])
	bones["clavicle.R"] = _bone(["clavicle.R", "RightShoulder"])
	bones["thigh.R"] = _bone(["RightUpLeg", "thigh.R"])
	bones["shin.R"] = _bone(["RightLeg", "shin.R"])
	bones["foot.R"] = _bone(["RightFoot", "foot.R"])
	bones["thigh.L"] = _bone(["LeftUpLeg", "thigh.L"])
	bones["shin.L"] = _bone(["LeftLeg", "shin.L"])
	bones["foot.L"] = _bone(["LeftFoot", "foot.L"])
	_cloak_bones.clear()
	_cloak_rest.clear()
	for ci in range(1, 7):
		var c_idx := skeleton.find_bone("Cloak%d" % ci)
		if c_idx >= 0:
			_cloak_bones.append(c_idx)
			_cloak_rest.append(skeleton.get_bone_global_rest(c_idx).basis.orthonormalized().get_rotation_quaternion())
	_cache_axes()
	player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	if player.has_animation(&"walk"):
		_find_grip(model)
		_add_standing_pose()
		_add_sneak_walk()
	for clip in player.get_animation_list():
		if clip in [&"standing", &"idle", &"walk", &"sneak_walk", &"run", &"shamble", &"chase", &"infected_idle"]:
			player.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
	_collapse_start = _find_collapse_start(&"death")
	_collapse_starts[&"death"] = _collapse_start

func _cache_axes() -> void:
	if skeleton == null or model == null:
		return
	var to_holder := Basis.IDENTITY
	var node: Node = skeleton
	while node != null and node != model.get_parent():
		to_holder = (node as Node3D).basis * to_holder if node is Node3D else to_holder
		node = node.get_parent()
	var from_holder := to_holder.inverse()
	_fwd = (from_holder * Vector3.FORWARD).normalized()
	_up = (from_holder * Vector3.UP).normalized()
	_right = (from_holder * Vector3.RIGHT).normalized()

func move(delta: float, speed: float, running: bool, aim: bool, pitch: float, recoil := 0.0, loading := false, sneaking := false, look_yaw := 0.0, turn_rate := 0.0, breath_effort := 0.0, airborne := false, vertical_vel := 0.0, vault_weight := 0.0) -> void:
	var rate := 1.0
	var clip := &"standing"
	var stretch := 1.0
	_air_weight = move_toward(_air_weight, 1.0 if airborne else 0.0, delta * (12.0 if airborne else 9.5))
	if not airborne and speed > 0.16:
		# Blend into the run once the body has accelerated beyond walking speed.
		var easing_out_of_run := active_clip == &"run" and speed > 2.65
		if not sneaking and not aim and ((running and speed > 2.45) or easing_out_of_run):
			clip = &"run"
			rate = speed / run_cycle_speed
			if gait != null and rate > gait.max_run_rate:
				# Past a natural cadence, lengthen the stride instead so the feet don't skate.
				stretch = minf(rate / gait.max_run_rate, gait.max_stride_scale)
				rate = speed / (run_cycle_speed * stretch)
			rate = clampf(rate, 0.56, 1.8 if gait != null else 1.26)
		else:
			clip = &"sneak_walk" if sneaking else &"walk"
			rate = speed / (1.75 if sneaking else walk_cycle_speed)
			if gait != null and rate > gait.max_walk_rate:
				stretch = minf(rate / gait.max_walk_rate, gait.max_stride_scale)
				rate = speed / (walk_cycle_speed * stretch)
			rate = clampf(rate, 0.36, 1.8 if gait != null else 1.38)
	stride_scale = move_toward(stride_scale, stretch, delta * 2.5)
	_tick(clip, delta, rate, 0.12 if airborne else 0.17)
	if gait != null and not airborne:
		_apply_gait(clip, delta, speed)
	aim_weight = move_toward(aim_weight, 1.0 if aim else 0.0, delta * (11.0 if aim else 5.0))
	if recoil > 0.0:
		aim_weight = maxf(aim_weight, minf(1.0, recoil * 1.13))
	_apply_human_life(delta, speed, running, aim, pitch, look_yaw, turn_rate, breath_effort)
	if _air_weight > 0.01 and skeleton != null:
		_apply_jump_pose(_air_weight, vertical_vel, vault_weight)
	if not _cloak_bones.is_empty() and skeleton != null:
		_apply_cloak(delta, speed, running, turn_rate, airborne, vertical_vel)
	if aim_weight > 0.0 and skeleton != null:
		_place_wrist(pitch, recoil, loading)

## Athletic mid-air jump and fence-vault pose using two-bone IK so knees stay anatomical.
func _apply_jump_pose(weight: float, vertical_vel: float, vault_weight: float) -> void:
	var w := clampf(weight, 0.0, 1.0)
	var tuck := clampf(vertical_vel * 0.085 + 0.55 + vault_weight * 0.45, 0.22, 1.0) * w
	var spine: int = bones.get("spine", -1)
	if spine >= 0:
		var lean := (0.14 + vault_weight * 0.18) * w
		_swing(spine, _up, (_up + _fwd * lean).normalized())
		skeleton.force_update_all_bone_transforms()
	for side_idx in range(2):
		var side := "L" if side_idx == 0 else "R"
		var thigh: int = bones.get("thigh." + side, -1)
		var shin: int = bones.get("shin." + side, -1)
		var foot: int = bones.get("foot." + side, -1)
		if mini(thigh, mini(shin, foot)) < 0:
			continue
		var hip_pos := skeleton.get_bone_global_pose(thigh).origin
		var leg_len := hip_pos.distance_to(skeleton.get_bone_global_pose(foot).origin)
		var lead := 1.0 if side_idx == 0 else -0.45
		var foot_dir := (-_up * (1.0 - 0.38 * tuck) + _fwd * (0.28 * lead + 0.24 * vault_weight)).normalized()
		var target_local := hip_pos + foot_dir * (leg_len * (1.0 - 0.26 * tuck))
		var pole_local := hip_pos + _fwd * 0.65 - _up * 0.25
		_place_limb(thigh, shin, foot, skeleton.to_global(target_local), skeleton.to_global(pole_local), w * 0.92)
	if aim_weight < 0.7:
		var arm_w := w * (1.0 - aim_weight) * 0.72
		for side_idx in range(2):
			var side := "L" if side_idx == 0 else "R"
			var upper: int = bones.get("upper_arm." + side, -1)
			var lower: int = bones.get("forearm." + side, -1)
			var hand: int = bones.get("hand." + side, -1)
			if mini(upper, mini(lower, hand)) < 0:
				continue
			var sh_pos := skeleton.get_bone_global_pose(upper).origin
			var lat := _right * (-1.0 if side_idx == 0 else 1.0)
			var target_local := sh_pos + (lat * 0.24 + _fwd * 0.26 - _up * 0.22).normalized() * 0.44
			var pole_local := sh_pos - _fwd * 0.45 + lat * 0.25 - _up * 0.25
			_place_limb(upper, lower, hand, skeleton.to_global(target_local), skeleton.to_global(pole_local), arm_w)

## Adds natural human breathing, idle weight shift, head/neck look tracking, and turn banking.
func _apply_human_life(delta: float, speed: float, running: bool, aim: bool, pitch: float, look_yaw: float, turn_rate: float, breath_effort: float) -> void:
	if skeleton == null or delta <= 0.0:
		return
	_life_time += delta
	var target_rate := (1.55 if running else (1.18 if speed > 0.2 else 1.0)) + breath_effort * 0.45
	_breath_rate = lerpf(_breath_rate, target_rate, minf(1.0, delta * 1.6))
	_breath_phase = fposmod(_breath_phase + delta * 0.24 * _breath_rate, 1.0)
	var p := _breath_phase * TAU
	var breath := 0.78 * sin(p) + 0.22 * sin(p * 2.0 - 0.55)
	var breath_amp := 1.0 + breath_effort * 0.55 + (0.35 if running else 0.0)
	_idle_weight = move_toward(_idle_weight, 1.0 if (speed < 0.20 and not aim) else 0.0, delta * 2.8)
	_look_yaw = lerpf(_look_yaw, clampf(look_yaw, -0.78, 0.78), minf(1.0, delta * 7.5))
	_look_pitch = lerpf(_look_pitch, clampf(pitch, -0.45, 0.45), minf(1.0, delta * 8.0))
	var target_bank := clampf(-turn_rate * 0.032, -0.085, 0.085) * clampf(speed / 2.2, 0.0, 1.0) * (1.0 - aim_weight)
	_bank = lerpf(_bank, target_bank, minf(1.0, delta * 7.0))

	var glance_yaw := (sin(_life_time * 0.53) * 0.045 + sin(_life_time * 0.23 + 1.4) * 0.025) * _idle_weight * (1.0 - aim_weight)
	var glance_pitch := sin(_life_time * 0.37 + 0.8) * 0.020 * _idle_weight * (1.0 - aim_weight)
	var total_yaw := _look_yaw + glance_yaw
	var total_pitch := _look_pitch + glance_pitch
	var hip_shift := sin(_life_time * 0.68) * 0.017 * _idle_weight

	var hips: int = bones.get("hips", -1)
	if hips >= 0 and absf(hip_shift) > 0.0001:
		_rotate_bone(hips, 0.0, 0.0, hip_shift)

	var spine: int = bones.get("spine", -1)
	if spine >= 0:
		_rotate_bone(spine, -0.009 * breath * breath_amp, 0.0, -hip_shift * 0.75 + _bank * 0.55)

	var chest: int = bones.get("chest", -1)
	if chest >= 0:
		_rotate_bone(chest, -0.016 * breath * breath_amp + total_pitch * 0.14, total_yaw * 0.18, _bank * 0.45)

	var clav_l: int = bones.get("clavicle.L", -1)
	if clav_l >= 0:
		_rotate_bone(clav_l, 0.0, 0.0, -0.012 * breath * breath_amp)
	var clav_r: int = bones.get("clavicle.R", -1)
	if clav_r >= 0:
		_rotate_bone(clav_r, 0.0, 0.0, 0.012 * breath * breath_amp)

	var neck: int = bones.get("neck", -1)
	if neck >= 0:
		_rotate_bone(neck, total_pitch * 0.34, total_yaw * 0.34, 0.0)

	var head: int = bones.get("head", -1)
	if head >= 0:
		_rotate_bone(head, total_pitch * 0.52, total_yaw * 0.48, 0.0)

func _rotate_bone(index: int, pitch: float, yaw: float, roll: float) -> void:
	var q := Quaternion(_up, yaw) * Quaternion(_right, pitch) * Quaternion(_fwd, roll)
	_set_global_rotation(index, (q * _global_rotation(index)).normalized())

## Streams and ripples multi-segment cloaks backward with movement speed, turning, and jumps
## so legs remain clearly visible while walking and running.
func _apply_cloak(delta: float, speed: float, running: bool, turn_rate: float, airborne: bool, vertical_vel: float) -> void:
	var speed_t := clampf(speed / 4.8, 0.0, 1.0)
	var target_lift := lerpf(0.10, 1.50, pow(speed_t, 0.68))
	if running and speed > 2.5:
		target_lift = maxf(target_lift, 1.38)
	if airborne:
		target_lift = maxf(target_lift, 1.10) + clampf(-vertical_vel * 0.045, -0.05, 0.36)
	var target_sway := clampf(turn_rate * 0.055, -0.24, 0.24) + sin(gait_phase * TAU) * (0.11 * speed_t)
	var dt := maxf(delta, 0.001)
	_cloak_lift = lerpf(_cloak_lift, target_lift, minf(1.0, dt * (10.5 if target_lift > _cloak_lift else 5.5)))
	_cloak_sway = lerpf(_cloak_sway, target_sway, minf(1.0, dt * 8.0))

	const CURVE := [0.40, 0.64, 0.80, 0.91, 0.97, 1.0]
	var wave_freq := 3.2 + speed * 2.1
	var wave_amp := 0.025 + speed_t * 0.10 + (0.06 if airborne else 0.0)
	for i in range(_cloak_bones.size()):
		var c_idx := _cloak_bones[i]
		var frac: float = CURVE[mini(i, CURVE.size() - 1)]
		var flutter := sin(_life_time * wave_freq - float(i) * 0.85) * wave_amp * frac
		var lift := clampf(_cloak_lift * frac + flutter, 0.02, 1.68)
		var sway := _cloak_sway * frac + cos(_life_time * (wave_freq * 0.7) - float(i) * 0.7) * (wave_amp * 0.45 * frac)
		var q := Quaternion(_right, -lift) * Quaternion(_fwd, sway)
		_set_global_rotation(c_idx, (q * _cloak_rest[i]).normalized())

## Measures the clips and enables the style layer. Call once after create().
func calibrate(style: GaitStyle) -> void:
	gait = style
	if skeleton == null or player == null or not player.has_animation(&"walk"):
		return
	_cache_axes()
	for clip in [&"walk", &"run"]:
		if player.has_animation(clip):
			var measured := _measure_stride(clip)
			if measured > 0.2:
				if clip == &"walk":
					walk_cycle_speed = measured
				else:
					run_cycle_speed = measured
	var standing := player.get_animation(&"standing")
	var skeleton_path := str(player.get_node(player.root_node).get_path_to(skeleton))
	for label in ["thigh.L", "thigh.R", "shin.L", "shin.R", "upper_arm.L", "upper_arm.R", "forearm.L", "forearm.R"]:
		var index: int = bones.get(label, -1)
		if index < 0:
			continue
		var path := NodePath("%s:%s" % [skeleton_path, skeleton.get_bone_name(index)])
		var track := standing.find_track(path, Animation.TYPE_ROTATION_3D) if standing != null else -1
		_neutral[index] = standing.rotation_track_interpolate(track, 0.0) if track >= 0 \
			else skeleton.get_bone_rest(index).basis.orthonormalized().get_rotation_quaternion()
	player.stop()
	active_clip = &""

## Ground speed (m/s) a clip's planted foot travels backward at playback rate 1.
func _measure_stride(clip: StringName) -> float:
	var animation := player.get_animation(clip)
	player.play(clip)
	var samples := 80
	var step := animation.length / samples
	var speeds: Array[float] = []
	for label in ["foot.L", "foot.R"]:
		var foot: int = bones.get(label, -1)
		if foot < 0:
			continue
		var heights: Array[float] = []
		var reach: Array[float] = []
		for i in range(samples + 1):
			player.seek(step * i, true)
			skeleton.force_update_all_bone_transforms()
			var at := skeleton.get_bone_global_pose(foot).origin
			heights.append(at.dot(_up))
			reach.append(at.dot(_fwd))
		var lowest: float = heights.min()
		for i in range(1, samples + 1):
			if heights[i] < lowest + 0.012 and heights[i - 1] < lowest + 0.012:
				var travel := reach[i - 1] - reach[i]
				if travel > 0.0:
					speeds.append(travel / step)
	if speeds.is_empty():
		return 0.0
	speeds.sort()
	return speeds[speeds.size() / 2]

## Style layer on top of the walk/run clip: stride stretch, hip sway and twist with the
## torso held steady, narrower steps, and arm carriage.
func _apply_gait(clip: StringName, delta: float, speed: float) -> void:
	var striding := clip in [&"walk", &"sneak_walk", &"run"]
	_layer_weight = move_toward(_layer_weight, clampf(speed / 1.0, 0.0, 1.0) if striding else 0.0, delta * 4.0)
	_run_weight = move_toward(_run_weight, 1.0 if clip == &"run" else 0.0, delta * 4.0)
	if _layer_weight <= 0.001 or skeleton == null:
		return
	var w := _layer_weight
	var hips: int = bones.get("hips", -1)
	var spine: int = bones.get("spine", -1)
	var thighs := [bones.get("thigh.L", -1), bones.get("thigh.R", -1)]
	var feet := [bones.get("foot.L", -1), bones.get("foot.R", -1)]
	if hips < 0 or spine < 0 or mini(thighs[0], thighs[1]) < 0 or mini(feet[0], feet[1]) < 0:
		return
	# 1. Stretch the stride (thigh and knee swing) when the clip alone can't keep pace.
	var stretch := 1.0 + (stride_scale - 1.0) * w
	if stretch > 1.001:
		for side in range(2):
			_scale_swing(thighs[side], stretch)
		skeleton.force_update_all_bone_transforms()
	var foot_l := skeleton.get_bone_global_pose(feet[0]).origin
	var foot_r := skeleton.get_bone_global_pose(feet[1]).origin
	var ahead := clampf((foot_l - foot_r).dot(_fwd) / 0.45, -1.0, 1.0)
	var lift := clampf((foot_l - foot_r).dot(_up) / 0.12, -1.0, 1.0)
	var share := lerpf(1.0, gait.run_sway_share, _run_weight) * w
	var thigh_rotation := [_global_rotation(thighs[0]), _global_rotation(thighs[1])]
	var spine_rotation := _global_rotation(spine)
	# 2. Pelvis: drop on the swinging side and turn toward the leading leg.
	var across := (skeleton.get_bone_global_pose(thighs[1]).origin - skeleton.get_bone_global_pose(thighs[0]).origin).normalized()
	var tilted := across + _up * tan(deg_to_rad(gait.hip_sway)) * lift * share - _fwd * tan(deg_to_rad(gait.hip_twist)) * ahead * share
	var pelvis := Quaternion(across, tilted.normalized())
	_set_global_rotation(hips, pelvis * _global_rotation(hips))
	# 3. Spine takes back most of it so the shoulders stay level, and leans into a run.
	var lean := Quaternion(_up, (_up + _fwd * tan(deg_to_rad(gait.run_lean * _run_weight * w))).normalized())
	_set_global_rotation(spine, lean * Quaternion.IDENTITY.slerp(pelvis, 1.0 - gait.torso_counter) * spine_rotation)
	# 4. Legs keep their clip placement, with each foot pulled toward the centre line.
	var narrow := gait.step_narrowing * w * lerpf(1.0, 0.6, _run_weight)
	for side in range(2):
		var thigh: int = thighs[side]
		_set_global_rotation(thigh, thigh_rotation[side])
		if narrow > 0.0:
			var hip_at := skeleton.get_bone_global_pose(thigh).origin
			var leg := skeleton.get_bone_global_pose(feet[side]).origin - hip_at
			var centre := skeleton.get_bone_global_pose(hips).origin
			var outward := signf((hip_at - centre).dot(_right))
			# Pull the foot in, but never past a small gap from the centre line.
			var lateral := (hip_at + leg - centre).dot(_right) * outward
			var pull := clampf(lateral - MIN_FOOT_GAP, 0.0, narrow)
			if pull > 0.0:
				_set_global_rotation(thigh, Quaternion(leg.normalized(), (leg - _right * outward * pull).normalized()) * thigh_rotation[side])
	# 5. Arms: swing size, elbows drawn in and bent. Faded out while aiming.
	var arm_weight := w * (1.0 - aim_weight)
	if arm_weight > 0.001:
		var swing := lerpf(1.0, lerpf(gait.arm_swing, gait.run_arm_pump, _run_weight), arm_weight)
		for side in ["L", "R"]:
			var upper: int = bones.get("upper_arm." + side, -1)
			var lower: int = bones.get("forearm." + side, -1)
			var wrist: int = bones.get("hand." + side, -1)
			if mini(upper, mini(lower, wrist)) < 0:
				continue
			_scale_swing(upper, swing)
			_scale_swing(lower, swing)
			skeleton.force_update_all_bone_transforms()
			var shoulder_at := skeleton.get_bone_global_pose(upper).origin
			var elbow_at := skeleton.get_bone_global_pose(lower).origin
			var outward := signf((shoulder_at - skeleton.get_bone_global_pose(spine).origin).dot(_right))
			if gait.arm_carry_inward > 0.0:
				var arm := elbow_at - shoulder_at
				var drawn := arm - _right * outward * gait.arm_carry_inward * arm_weight
				_set_global_rotation(upper, Quaternion(arm.normalized(), drawn.normalized()) * _global_rotation(upper))
			if gait.elbow_bend > 0.0:
				elbow_at = skeleton.get_bone_global_pose(lower).origin
				var forearm := skeleton.get_bone_global_pose(wrist).origin - elbow_at
				var bent := forearm.normalized() + _fwd * tan(deg_to_rad(gait.elbow_bend * arm_weight))
				_set_global_rotation(lower, Quaternion(forearm.normalized(), bent.normalized()) * _global_rotation(lower))

## Scales how far a bone has turned away from its standing pose.
func _scale_swing(index: int, amount: float) -> void:
	if index < 0 or not _neutral.has(index):
		return
	var neutral: Quaternion = _neutral[index]
	var turn := (neutral.inverse() * skeleton.get_bone_pose_rotation(index)).normalized()
	if turn.w < 0.0:
		turn = -turn  # shortest arc, or scaling flips the limb the long way round
	var angle := turn.get_angle()
	if angle < 0.0001:
		return
	var axis := turn.get_axis()
	if axis.length_squared() < 0.000001:
		return
	skeleton.set_bone_pose_rotation(index, (neutral * Quaternion(axis.normalized(), angle * amount)).normalized())

func _global_rotation(index: int) -> Quaternion:
	return skeleton.get_bone_global_pose(index).basis.orthonormalized().get_rotation_quaternion()

func _set_global_rotation(index: int, rotation: Quaternion) -> void:
	var parent := skeleton.get_bone_parent(index)
	var local := rotation
	if parent >= 0:
		local = _global_rotation(parent).inverse() * rotation
	skeleton.set_bone_pose_rotation(index, local.normalized())
	skeleton.force_update_all_bone_transforms()

func seat_pose(seat: Transform3D, wheel: Vector3, steering: float, delta := 0.0) -> void:
	_tick(&"standing", 0.0, 1.0, 0.0)
	player.seek(0.0, true)
	aim_weight = 0.0
	_life_time += delta
	_breath_phase = fposmod(_breath_phase + delta * 0.23, 1.0)
	var breath := sin(_breath_phase * TAU)
	var spine: int = bones["spine"]
	var up := skeleton.global_basis.inverse() * seat.basis.y
	var forward_lean := -seat.basis.z + seat.basis.x * steering * 0.24
	_swing(spine, up, up + skeleton.global_basis.inverse() * forward_lean * 0.19)
	skeleton.force_update_all_bone_transforms()
	var chest: int = bones.get("chest", -1)
	if chest >= 0:
		_rotate_bone(chest, -0.015 * breath, steering * -0.06, -steering * 0.04)
	var neck: int = bones.get("neck", -1)
	if neck >= 0:
		_rotate_bone(neck, -0.02, steering * -0.11, 0.0)
	var head: int = bones.get("head", -1)
	if head >= 0:
		_rotate_bone(head, 0.015 * sin(_life_time * 0.45), steering * -0.18 + sin(_life_time * 0.31) * 0.03, 0.0)
	for side in ["L", "R"]:
		var sign_side := 1.0 if side == "R" else -1.0
		var ankle: int = bones["foot." + side]
		var foot_at := seat * Vector3(sign_side * 0.112, -0.30, -0.48 if side == "R" else -0.43)
		var knee_pole := seat * Vector3(sign_side * 0.17, -0.03, -0.47)
		_place_limb(bones["thigh." + side], bones["shin." + side], ankle, foot_at, knee_pole, 1.0)
		_align_bone(ankle, bone_transform("foot." + side, true).basis, 1.0)
		var wheel_angle := (0.14 if side == "R" else PI - 0.14) - steering * 0.38
		var rim_radius := 0.242
		var rim_x := rim_radius * cos(wheel_angle)
		var rim_y := rim_radius * sin(wheel_angle)
		# Place the wrist right at the outer rim edge so the palm and curled fingers wrap around the rim.
		var hand_at := wheel + Vector3(rim_x, rim_y - 0.012, -rim_y * 0.90 + 0.012)
		var elbow_pole := seat * Vector3(sign_side * 0.28, 0.12, -0.06)
		_place_arm(side, seat * hand_at, elbow_pole, 1.0)
		var fingers := (seat.basis * Vector3(-sign_side * 0.34, -0.18, -0.92)).normalized()
		var back_of_hand := (seat.basis * Vector3(sign_side * 0.90, 0.24, -0.36)).normalized()
		var hand_x := fingers.cross(back_of_hand).normalized()
		back_of_hand = hand_x.cross(fingers).normalized()
		align_hand(side, Basis(hand_x, fingers, back_of_hand), 0.92)
	curl_grip(true, 0.88)
	if not _cloak_bones.is_empty() and skeleton != null:
		const SEAT_CURVE := [0.30, 0.52, 0.70, 0.84, 0.94, 1.0]
		for i in range(_cloak_bones.size()):
			var q := Quaternion(_right, -0.78 * SEAT_CURVE[mini(i, SEAT_CURVE.size() - 1)])
			_set_global_rotation(_cloak_bones[i], (q * _cloak_rest[i]).normalized())

func passenger_seat_pose(seat: Transform3D, delta := 0.0) -> void:
	_tick(&"standing", 0.0, 1.0, 0.0)
	player.seek(0.0, true)
	aim_weight = 0.0
	_life_time += delta
	_breath_phase = fposmod(_breath_phase + delta * 0.22, 1.0)
	var breath := sin(_breath_phase * TAU)
	var spine: int = bones["spine"]
	var up := skeleton.global_basis.inverse() * seat.basis.y
	var forward_lean := -seat.basis.z
	_swing(spine, up, up + skeleton.global_basis.inverse() * forward_lean * 0.14)
	skeleton.force_update_all_bone_transforms()
	var chest: int = bones.get("chest", -1)
	if chest >= 0:
		_rotate_bone(chest, -0.014 * breath, 0.0, 0.0)
	var head: int = bones.get("head", -1)
	if head >= 0:
		_rotate_bone(head, 0.015 * sin(_life_time * 0.40), sin(_life_time * 0.28) * 0.14, 0.0)
	for side in ["L", "R"]:
		var sign_side := 1.0 if side == "R" else -1.0
		var ankle: int = bones["foot." + side]
		var foot_at := seat * Vector3(sign_side * 0.11, -0.30, -0.45)
		var knee_pole := seat * Vector3(sign_side * 0.16, -0.03, -0.46)
		_place_limb(bones["thigh." + side], bones["shin." + side], ankle, foot_at, knee_pole, 1.0)
		_align_bone(ankle, bone_transform("foot." + side, true).basis, 1.0)
		var lap_at := seat * Vector3(sign_side * 0.16, -0.04, -0.26)
		var elbow_pole := seat * Vector3(sign_side * 0.26, 0.04, 0.02)
		_place_arm(side, lap_at, elbow_pole, 0.90)
	curl_grip(false, 0.0)
	if not _cloak_bones.is_empty() and skeleton != null:
		const SEAT_CURVE := [0.30, 0.52, 0.70, 0.84, 0.94, 1.0]
		for i in range(_cloak_bones.size()):
			var q := Quaternion(_right, -0.78 * SEAT_CURVE[mini(i, SEAT_CURVE.size() - 1)])
			_set_global_rotation(_cloak_bones[i], (q * _cloak_rest[i]).normalized())

func _add_sneak_walk() -> void:
	var library := player.get_animation_library(&"")
	if library.has_animation(&"sneak_walk"):
		return
	var spine := skeleton.find_bone("Spine02")
	if spine < 0:
		library.add_animation(&"sneak_walk", library.get_animation(&"walk"))
		return
	var walk := library.get_animation(&"walk").duplicate() as Animation
	var root := player.get_node(player.root_node)
	var path := NodePath("%s:Spine02" % root.get_path_to(skeleton))
	var track := walk.find_track(path, Animation.TYPE_ROTATION_3D)
	if track >= 0:
		var parent_basis := skeleton.get_bone_global_rest(skeleton.get_bone_parent(spine)).basis
		var right := skeleton.global_basis.inverse() * model.global_basis.x
		var lean := Quaternion((parent_basis.inverse() * right).normalized(), deg_to_rad(10.0))
		for key in range(walk.track_get_key_count(track)):
			var rotation: Quaternion = walk.track_get_key_value(track, key)
			walk.track_set_key_value(track, key, (lean * rotation).normalized())
	library.add_animation(&"sneak_walk", walk)

func _add_standing_pose() -> void:
	var library := player.get_animation_library(&"")
	if library.has_animation(&"standing"):
		return
	if library.has_animation(&"idle"):
		library.add_animation(&"standing", library.get_animation(&"idle"))
		return
	var walking := player.get_animation(&"walk")
	var destination_root := player.get_node(player.root_node)
	var skeleton_path := str(destination_root.get_path_to(skeleton))
	var standing := Animation.new()
	standing.length = 3.2
	for index in range(skeleton.get_bone_count()):
		var label := String(skeleton.get_bone_name(index))
		var path := NodePath("%s:%s" % [skeleton_path, label])
		var rest := skeleton.get_bone_rest(index)
		var pose_rotation := rest.basis.orthonormalized().get_rotation_quaternion()
		if label in ["LeftArm", "RightArm"]:
			pose_rotation = _relax_shoulder(index, label.begins_with("Left"))
		elif label in ["LeftForeArm", "RightForeArm", "LeftHand", "RightHand"]:
			pose_rotation = _settled_arm(walking, path, pose_rotation)
		_pose_track(standing, Animation.TYPE_POSITION_3D, path, rest.origin)
		_pose_track(standing, Animation.TYPE_ROTATION_3D, path, pose_rotation)
		_pose_track(standing, Animation.TYPE_SCALE_3D, path, rest.basis.get_scale())
	library.add_animation(&"standing", standing)

func _relax_shoulder(index: int, is_left: bool) -> Quaternion:
	var elbow := skeleton.find_bone("LeftForeArm" if is_left else "RightForeArm")
	var rest := skeleton.get_bone_global_rest(index)
	var current := skeleton.get_bone_global_rest(elbow).origin - rest.origin
	var direction := model.global_basis * Vector3(0.14 if is_left else -0.14, -1.0, 0.035)
	var desired := skeleton.global_basis.inverse() * direction
	var settle := Quaternion(current.normalized(), desired.normalized())
	var rotation := settle * rest.basis.orthonormalized().get_rotation_quaternion()
	var parent := skeleton.get_bone_parent(index)
	return (skeleton.get_bone_global_rest(parent).basis.orthonormalized().get_rotation_quaternion().inverse() * rotation).normalized()

func _settled_arm(walking: Animation, path: NodePath, neutral: Quaternion) -> Quaternion:
	var index := walking.find_track(path, Animation.TYPE_ROTATION_3D)
	if index < 0:
		return neutral
	var average: Quaternion = walking.rotation_track_interpolate(index, 0.0)
	for step in range(1, 12):
		var at := walking.length * float(step) / 12.0
		average = average.slerp(walking.rotation_track_interpolate(index, at), 1.0 / float(step + 1))
	return neutral.slerp(average, 0.78)

func _pose_track(animation: Animation, type: Animation.TrackType, path: NodePath, value: Variant) -> void:
	var track := animation.add_track(type)
	animation.track_set_path(track, path)
	animation.track_insert_key(track, 0.0, value)
	animation.track_insert_key(track, animation.length, value)


## Installs the shared Mixamo Zombie Pack animations onto Mixamo-rigged zombies.
func install_zombie_pack() -> void:
	if skeleton == null or player == null:
		return
	var hips_idx := skeleton.find_bone("Hips")
	if hips_idx < 0 or skeleton.find_bone("Spine2") < 0 or skeleton.find_bone("LeftToeBase") < 0:
		return
	var pack := _get_zombie_pack()
	if pack.is_empty():
		return
	var source_hips_len: float = maxf(1.0, float(pack.get("hips_len", 114.47)))
	var target_hips_len: float = maxf(1.0, skeleton.get_bone_rest(hips_idx).origin.length())
	var scale_ratio: float = target_hips_len / source_hips_len
	var root_node := player.get_node(player.root_node)
	var skel_path := str(root_node.get_path_to(skeleton))
	var library := player.get_animation_library(&"")
	var anims: Dictionary = pack.get("anims", {})
	for clip_name in anims:
		if library.has_animation(clip_name):
			continue
		var src_anim := anims[clip_name] as Animation
		if src_anim == null:
			continue
		var cloned := _retarget_mixamo_clip(src_anim, skel_path, scale_ratio)
		cloned.loop_mode = Animation.LOOP_LINEAR if clip_name in ZOMBIE_LOOP_CLIPS else Animation.LOOP_NONE
		library.add_animation(clip_name, cloned)
	for clip in player.get_animation_list():
		if clip in ZOMBIE_LOOP_CLIPS:
			player.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
	for dclip in [&"death", &"death_forward", &"stumble_fall"]:
		if player.has_animation(dclip) and not _collapse_starts.has(dclip):
			_collapse_starts[dclip] = _find_collapse_start(dclip)

static func _get_zombie_pack() -> Dictionary:
	if not _zombie_pack_cache.is_empty():
		return _zombie_pack_cache
	if not ResourceLoader.exists(ZOMBIE_PACK_PATH):
		return {}
	var packed := load(ZOMBIE_PACK_PATH) as PackedScene
	if packed == null:
		return {}
	var inst := packed.instantiate()
	var sk := _find_static(inst, "Skeleton3D") as Skeleton3D
	var ap := _find_static(inst, "AnimationPlayer") as AnimationPlayer
	if sk == null or ap == null:
		inst.free()
		return {}
	var hips_idx := sk.find_bone("Hips")
	var hips_len := sk.get_bone_rest(hips_idx).origin.length() if hips_idx >= 0 else 114.47
	var anims := {}
	for clip in ap.get_animation_list():
		anims[clip] = ap.get_animation(clip).duplicate()
	inst.free()
	_zombie_pack_cache = { "hips_len": hips_len, "anims": anims }
	return _zombie_pack_cache

static func _find_static(node: Node, type_name: String) -> Node:
	if node.is_class(type_name):
		return node
	for child in node.get_children():
		var res := _find_static(child, type_name)
		if res != null:
			return res
	return null

func _retarget_mixamo_clip(src: Animation, skel_path: String, scale_ratio: float) -> Animation:
	var out := Animation.new()
	out.length = src.length
	out.step = src.step
	for t in range(src.get_track_count()):
		var raw_path := str(src.track_get_path(t))
		var colon := raw_path.find(":")
		if colon < 0:
			continue
		var bone_name := raw_path.substr(colon + 1)
		if skeleton.find_bone(bone_name) < 0:
			continue
		var ttype := src.track_get_type(t)
		var new_track := out.add_track(ttype)
		out.track_set_path(new_track, NodePath("%s:%s" % [skel_path, bone_name]))
		out.track_set_interpolation_type(new_track, src.track_get_interpolation_type(t))
		out.track_set_interpolation_loop_wrap(new_track, src.track_get_interpolation_loop_wrap(t))
		var is_hips_pos := (bone_name == "Hips" and ttype == Animation.TYPE_POSITION_3D)
		for k in range(src.track_get_key_count(t)):
			var time := src.track_get_key_time(t, k)
			var val: Variant = src.track_get_key_value(t, k)
			if is_hips_pos and val is Vector3 and not is_equal_approx(scale_ratio, 1.0):
				val = (val as Vector3) * scale_ratio
			out.track_insert_key(new_track, time, val, src.track_get_key_transition(t, k))
	return out

func has_clip(clip_name: StringName) -> bool:
	return player != null and player.has_animation(clip_name)

func clip_length(clip_name: StringName, fallback := 1.0) -> float:
	if player != null and player.has_animation(clip_name):
		return player.get_animation(clip_name).length
	return fallback

func play_zombie_clip(clip: StringName, delta: float, rate := 1.0, transition := 0.16, restart := false, hit_back := 0.0, hit_twist := 0.0) -> void:
	if player == null:
		return
	if not player.has_animation(clip):
		clip = &"infected_idle"
	if restart and player.has_animation(clip):
		player.play(clip, transition)
		player.seek(0.0, true)
		active_clip = clip
		player.speed_scale = rate
		player.advance(delta)
		if skeleton != null:
			skeleton.force_update_all_bone_transforms()
	else:
		_tick(clip, delta, rate, transition)
	if skeleton != null and (absf(hit_back) > 0.001 or absf(hit_twist) > 0.001):
		_apply_hit_recoil(hit_back, hit_twist)

func stagger(delta: float, speed: float, chase: bool, attacking: bool, stunned: bool, hit_back := 0.0, hit_twist := 0.0) -> void:
	var clip := &"infected_idle"
	var rate := pace_factor
	var transition := 0.18 if not attacking else 0.095
	var recoiling := stunned or absf(hit_back) > 0.08 or absf(hit_twist) > 0.08
	if attacking:
		clip = &"strike"
		rate = 1.7 * pace_factor
	elif recoiling:
		if has_clip(&"hit_flinch"):
			clip = &"hit_flinch"
			rate = 1.35 * pace_factor
		else:
			# Slow the shamble stride instead of snapping into a stiff flinch or upright idle pose.
			clip = &"shamble"
			rate = clampf(maxf(speed, 0.34) / 1.32, 0.28, 0.72) * pace_factor
		transition = 0.12
	elif speed > 0.22:
		if chase and speed > 2.45:
			clip = &"chase"
			rate = clampf(speed / 3.55, 0.55, 1.42) * pace_factor
		else:
			clip = &"shamble"
			rate = clampf(speed / 1.32, 0.46, 1.65) * pace_factor
	_tick(clip, delta, rate, transition)
	if skeleton != null and (absf(hit_back) > 0.001 or absf(hit_twist) > 0.001):
		_apply_hit_recoil(hit_back, hit_twist)

func _apply_hit_recoil(hit_back: float, hit_twist: float) -> void:
	var spine: int = bones.get("spine", -1)
	if spine >= 0:
		_rotate_bone(spine, hit_back * 0.42, hit_twist * 0.30, hit_twist * 0.18)
	var chest: int = bones.get("chest", -1)
	if chest >= 0:
		_rotate_bone(chest, hit_back * 0.34, hit_twist * 0.28, 0.0)
	var neck: int = bones.get("neck", -1)
	if neck >= 0:
		_rotate_bone(neck, hit_back * 0.24, hit_twist * 0.18, 0.0)
	var head: int = bones.get("head", -1)
	if head >= 0:
		_rotate_bone(head, hit_back * 0.40, hit_twist * 0.26, 0.0)
	var arm_l: int = bones.get("upper_arm.L", -1)
	if arm_l >= 0:
		_rotate_bone(arm_l, hit_back * 0.34, 0.0, -absf(hit_back) * 0.28)
	var arm_r: int = bones.get("upper_arm.R", -1)
	if arm_r >= 0:
		_rotate_bone(arm_r, hit_back * 0.34, 0.0, absf(hit_back) * 0.28)
	skeleton.force_update_all_bone_transforms()

func fall(delta: float, clip: StringName = &"death") -> void:
	var target := clip if has_clip(clip) else &"death"
	_tick(target, delta, 1.0, 0.08)

func fall_length(clip: StringName = &"death") -> float:
	var target := clip if has_clip(clip) else &"death"
	return player.get_animation(target).length if player != null and player.has_animation(target) else 1.0

func collapse_start_time(clip: StringName = &"death") -> float:
	var target := clip if has_clip(clip) else &"death"
	if _collapse_starts.has(target):
		return float(_collapse_starts[target])
	return _collapse_start

func _find_collapse_start(clip: StringName = &"death") -> float:
	if player == null or not player.has_animation(clip) or skeleton == null:
		return 0.0
	var anim := player.get_animation(clip)
	var hips: int = bones.get("hips", -1)
	if hips < 0 or anim.length <= 0.2:
		return 0.0
	player.play(clip, 0.0)
	player.seek(0.0, true)
	skeleton.force_update_all_bone_transforms()
	var use_local_hips := skeleton.get_bone_parent(hips) < 0
	var stand_y := (skeleton.get_bone_pose_position(hips) if use_local_hips else skeleton.get_bone_global_pose(hips).origin).dot(_up)
	if stand_y <= 0.05:
		return 0.0
	var drop_at := 0.0
	var sample_t := 0.04
	while sample_t < anim.length:
		player.seek(sample_t, true)
		skeleton.force_update_all_bone_transforms()
		var hy := (skeleton.get_bone_pose_position(hips) if use_local_hips else skeleton.get_bone_global_pose(hips).origin).dot(_up)
		if hy < stand_y * 0.66:
			drop_at = maxf(0.0, sample_t - 0.02)
			break
		sample_t += 0.04
	player.stop()
	active_clip = &""
	if player.has_animation(&"infected_idle"):
		player.play(&"infected_idle", 0.0)
		player.seek(0.0, true)
	else:
		skeleton.reset_bone_poses()
	skeleton.force_update_all_bone_transforms()
	return drop_at

func begin_fall(start_seconds: float, blend := 0.14, clip: StringName = &"death") -> void:
	var target := clip if has_clip(clip) else &"death"
	if player == null or not player.has_animation(target):
		return
	player.play(target, blend)
	player.speed_scale = 1.0
	player.seek(start_seconds, false)
	player.advance(0.0)
	active_clip = target
	if skeleton != null:
		skeleton.force_update_all_bone_transforms()

func advance_fall(delta: float, seconds: float, hit_back := 0.0, hit_twist := 0.0, clip: StringName = &"death") -> void:
	var target := clip if has_clip(clip) else &"death"
	if player == null or not player.has_animation(target):
		return
	if active_clip != target:
		begin_fall(seconds, 0.12, target)
	else:
		player.advance(delta)
	if skeleton != null:
		skeleton.force_update_all_bone_transforms()
		if absf(hit_back) > 0.001 or absf(hit_twist) > 0.001:
			_apply_hit_recoil(hit_back, hit_twist)

func sample_fall(seconds: float, clip: StringName = &"death") -> void:
	var target := clip if has_clip(clip) else &"death"
	if active_clip != target:
		fall(0.0, target)
	if player != null and player.has_animation(target):
		player.seek(clampf(seconds, 0.0, player.get_animation(target).length), true)
	if skeleton != null:
		skeleton.force_update_all_bone_transforms()

func sample_clip(clip: StringName, seconds: float, blend := 0.14) -> void:
	if player == null or not player.has_animation(clip):
		return
	if active_clip != clip:
		player.play(clip, blend)
		active_clip = clip
	player.speed_scale = 0.0
	player.seek(clampf(seconds, 0.0, player.get_animation(clip).length), true)
	if skeleton != null:
		skeleton.force_update_all_bone_transforms()

func _tick(clip: StringName, delta: float, speed: float, transition: float) -> void:
	if player == null or not player.has_animation(clip):
		return
	if active_clip != clip:
		var last_anim := player.get_animation(active_clip) if active_clip != &"" else null
		var old_phase := player.current_animation_position / last_anim.length if last_anim != null and last_anim.length > 0.001 else 0.0
		var was_stride := active_clip in STRIDE_CLIPS
		player.play(clip, transition)
		if was_stride and clip in STRIDE_CLIPS:
			player.seek(old_phase * player.get_animation(clip).length)
		active_clip = clip
	player.speed_scale = speed
	player.advance(delta)
	if player.is_playing() and player.current_animation_length > 0.001:
		gait_phase = player.current_animation_position / player.current_animation_length
	if skeleton != null:
		skeleton.force_update_all_bone_transforms()

func wrist_world_position() -> Vector3:
	var wrist: int = bones.get("hand.R", -1)
	if skeleton == null or wrist < 0:
		return model.global_position + Vector3(0.30, 1.0, 0)
	return skeleton.to_global(skeleton.get_bone_global_pose(wrist).origin)

func _place_wrist(pitch: float, recoil: float, loading: bool) -> void:
	var holder := model.get_parent() as Node3D
	var aim_position := Vector3(0.17 + recoil * 0.035, 1.35 + sin(pitch) * 0.39 + recoil * 0.105, -0.38 + recoil * 0.145)
	if loading:
		aim_position = Vector3(0.13, 1.21, -0.27)
	_place_arm("R", holder.to_global(aim_position), holder.to_global(Vector3(0.61, 0.94, -0.22)), aim_weight)

func support_left_hand(target: Vector3) -> void:
	var holder := model.get_parent() as Node3D
	_place_arm("L", target, holder.to_global(Vector3(-0.55, 0.99, -0.23)), aim_weight)

func align_hand(side: String, weapon_rotation: Basis, strength: float) -> void:
	var wrist: int = bones.get("hand." + side, -1)
	_align_bone(wrist, weapon_rotation, strength)

func _align_bone(index: int, world_rotation: Basis, strength: float) -> void:
	if skeleton == null or index < 0:
		return
	var skeleton_world_rotation := skeleton.global_basis.orthonormalized().get_rotation_quaternion()
	var desired := skeleton_world_rotation.inverse() * world_rotation.get_rotation_quaternion()
	var current := skeleton.get_bone_global_pose(index).basis.orthonormalized().get_rotation_quaternion()
	var parent := skeleton.get_bone_parent(index)
	var parent_rotation := skeleton.get_bone_global_pose(parent).basis.orthonormalized().get_rotation_quaternion()
	skeleton.set_bone_pose_rotation(index, (parent_rotation.inverse() * current.slerp(desired, strength)).normalized())
	skeleton.force_update_all_bone_transforms()

func bone_transform(label: String, at_rest := false) -> Transform3D:
	var index: int = bones.get(label, -1)
	if skeleton == null or index < 0:
		return model.global_transform.orthonormalized()
	var pose := skeleton.get_bone_global_rest(index) if at_rest else skeleton.get_bone_global_pose(index)
	return (skeleton.global_transform * pose).orthonormalized()

func palm_socket(offset: Vector3, prop_basis: Basis) -> Transform3D:
	var wrist: int = bones.get("hand.R", -1)
	if skeleton == null or wrist < 0:
		return Transform3D(model.global_basis.orthonormalized(), wrist_world_position())
	var wrist_basis := (skeleton.global_basis * skeleton.get_bone_global_pose(wrist).basis).orthonormalized()
	return Transform3D(wrist_basis * prop_basis, wrist_world_position() + wrist_basis * offset)

func curl_grip(equipped: bool, support: float) -> void:
	if grip_mesh == null:
		return
	if grip_shape >= 0:
		grip_mesh.set_blend_shape_value(grip_shape, 0.94 if equipped else 0.0)
	if support_shape >= 0:
		grip_mesh.set_blend_shape_value(support_shape, support)

func _find_grip(node: Node) -> void:
	if node is MeshInstance3D and node.mesh is ArrayMesh:
		for index in range(node.mesh.get_blend_shape_count()):
			match node.mesh.get_blend_shape_name(index):
				&"SidearmGrip":
					grip_mesh = node
					grip_shape = index
				&"SupportGrip":
					grip_mesh = node
					support_shape = index
	for child in node.get_children():
		_find_grip(child)

func _place_arm(side: String, target: Vector3, pole_point: Vector3, weight: float) -> void:
	var upper: int = bones.get("upper_arm." + side, -1)
	var lower: int = bones.get("forearm." + side, -1)
	var wrist: int = bones.get("hand." + side, -1)
	_place_limb(upper, lower, wrist, target, pole_point, weight)

func _place_limb(upper: int, lower: int, tip: int, target: Vector3, pole_point: Vector3, weight: float) -> void:
	if skeleton == null or mini(upper, mini(lower, tip)) < 0:
		return
	var goal := skeleton.to_local(target)
	var root := skeleton.get_bone_global_pose(upper).origin
	var middle := skeleton.get_bone_global_pose(lower).origin
	var end := skeleton.get_bone_global_pose(tip).origin
	var reach := end.lerp(goal, weight) - root
	var a := root.distance_to(middle)
	var b := middle.distance_to(end)
	if a < 0.001 or b < 0.001 or reach.length() < 0.001:
		return
	var span := clampf(reach.length(), absf(a - b) + 0.004, (a + b) * 0.98)
	var toward := reach.normalized()
	var pole := skeleton.to_local(pole_point) - root
	pole = (pole - toward * pole.dot(toward)).normalized()
	var along := (a * a - b * b + span * span) / (2.0 * span)
	var bend := sqrt(maxf(0.0, a * a - along * along))
	var joint := root + toward * along + pole * bend
	_swing(upper, middle - root, joint - root)
	skeleton.force_update_all_bone_transforms()
	var actual_joint := skeleton.get_bone_global_pose(lower).origin
	_swing(lower, skeleton.get_bone_global_pose(tip).origin - actual_joint, root + toward * span - actual_joint)
	skeleton.force_update_all_bone_transforms()

func _swing(index: int, current: Vector3, desired: Vector3) -> void:
	if current.length_squared() < 0.001 or desired.length_squared() < 0.001:
		return
	var pose := skeleton.get_bone_global_pose(index)
	var offset := Quaternion(current.normalized(), desired.normalized())
	var rotation := offset * pose.basis.orthonormalized().get_rotation_quaternion()
	var parent := skeleton.get_bone_parent(index)
	if parent >= 0:
		rotation = skeleton.get_bone_global_pose(parent).basis.orthonormalized().get_rotation_quaternion().inverse() * rotation
	skeleton.set_bone_pose_rotation(index, rotation.normalized())

func _bone(options: Array[String]) -> int:
	for label in options:
		var index := skeleton.find_bone(label)
		if index >= 0:
			return index
	return -1

func _find(node: Node, type_name: String) -> Node:
	if node.is_class(type_name):
		return node
	for child in node.get_children():
		var result := _find(child, type_name)
		if result != null:
			return result
	return null

func _apply_surface(node: Node, tint: Color) -> void:
	if node is MeshInstance3D and node.mesh != null:
		for index in range(node.mesh.get_surface_count()):
			var original := node.mesh.surface_get_material(index) as StandardMaterial3D
			if original == null:
				continue
			var surface := original.duplicate() as StandardMaterial3D
			var arrays: Array = node.mesh.surface_get_arrays(index)
			var vertex_colors = arrays[Mesh.ARRAY_COLOR]
			if vertex_colors != null and not vertex_colors.is_empty():
				surface.vertex_color_use_as_albedo = true
			surface.albedo_color *= tint
			var mat_name := original.resource_name.to_lower()
			if tint == Color.WHITE:
				if "skin" in mat_name:
					surface.rim_enabled = true
					surface.rim = 0.14
					surface.rim_tint = 0.85
					surface.metallic_specular = 0.36
					surface.roughness = maxf(0.68, surface.roughness) if surface.roughness_texture != null else 0.58
				elif "lips" in mat_name:
					surface.rim_enabled = true
					surface.rim = 0.10
					surface.rim_tint = 0.80
					surface.metallic_specular = 0.45
					surface.roughness = 0.58 if surface.roughness_texture != null else 0.42
				elif "hair" in mat_name:
					surface.metallic_specular = 0.40
					surface.roughness = maxf(0.62, surface.roughness) if surface.roughness_texture != null else 0.52
				elif "lenses" in mat_name:
					surface.albedo_color = Color(0.24, 0.20, 0.22)
					surface.roughness_texture = null
					surface.metallic_texture = null
					surface.roughness = 0.08
					surface.metallic = 0.22
					surface.clearcoat_enabled = true
					surface.clearcoat = 0.92
					surface.clearcoat_roughness = 0.08
				elif "brass" in mat_name:
					surface.roughness_texture = null
					surface.metallic_texture = null
					surface.roughness = 0.36
					surface.metallic = 0.85
				elif "leather" in mat_name:
					surface.roughness = maxf(0.62, surface.roughness) if surface.roughness_texture != null else 0.56
				else:
					surface.roughness = maxf(0.70, surface.roughness)
			else:
				surface.roughness = maxf(0.74, surface.roughness)
			node.set_surface_override_material(index, surface)
	for child in node.get_children():
		_apply_surface(child, tint)

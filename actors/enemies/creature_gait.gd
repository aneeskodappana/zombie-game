extends RefCounted

const STRIDE_LENGTHS := [1.02, 1.08, 0.96]
const STEP_HEIGHTS := [0.22, 0.19, 0.26]
const BODY_BOBS := [0.035, 0.025, 0.037]
const CRAWLER := 1
const WRAITH := 2

class Limb:
	var skeleton: Skeleton3D
	var upper: int
	var lower: int
	var end: int
	var anchor: Vector3
	var rest_end: Vector3
	var upper_direction: Vector3
	var lower_direction: Vector3
	var bend_direction: Vector3
	var upper_length: float
	var lower_length: float

	func _init(rig: Skeleton3D, prefix: String) -> void:
		skeleton = rig
		upper = rig.find_bone(prefix + "Upper")
		lower = rig.find_bone(prefix + "Lower")
		end = rig.find_bone(prefix + "End")
		anchor = rig.get_bone_global_rest(upper).origin
		var joint := rig.get_bone_global_rest(lower).origin
		rest_end = rig.get_bone_global_rest(end).origin
		upper_length = anchor.distance_to(joint)
		lower_length = joint.distance_to(rest_end)
		upper_direction = anchor.direction_to(joint)
		lower_direction = joint.direction_to(rest_end)
		bend_direction = upper_direction.slide(anchor.direction_to(rest_end)).normalized()

	func place(target: Vector3, roll: float) -> void:
		var toward := anchor.direction_to(target)
		var distance := clampf(anchor.distance_to(target), absf(upper_length - lower_length) + 0.001, upper_length + lower_length - 0.001)
		var along := (upper_length * upper_length - lower_length * lower_length + distance * distance) / (2.0 * distance)
		var lift := sqrt(maxf(0.0, upper_length * upper_length - along * along))
		var joint := anchor + toward * along + bend_direction.slide(toward).normalized() * lift
		var first_turn := Quaternion(upper_direction, anchor.direction_to(joint))
		var second_turn := Quaternion(lower_direction, joint.direction_to(anchor + toward * distance))
		skeleton.set_bone_pose_rotation(upper, first_turn)
		skeleton.set_bone_pose_rotation(lower, first_turn.inverse() * second_turn)
		skeleton.set_bone_pose_rotation(end, second_turn.inverse() * Quaternion(Vector3.RIGHT, roll))

	func reset() -> void:
		skeleton.reset_bone_pose(upper)
		skeleton.reset_bone_pose(lower)
		skeleton.reset_bone_pose(end)

var skeleton: Skeleton3D
var legs: Array[Limb] = []
var arms: Array[Limb] = []
var tail := PackedInt32Array()
var phase := 0.0
var weight := 0.0
var creature_index: int
var stride := 0.0
var stance_fraction := 0.62
var leg_stance: Array[Vector3] = []
var arm_stance: Array[Vector3] = []

func _init(model: Node3D, variant: int) -> void:
	creature_index = variant
	var rigs := model.find_children("*", "Skeleton3D", true, false)
	if rigs.is_empty():
		return
	skeleton = rigs[0] as Skeleton3D
	legs = [Limb.new(skeleton, "LegA"), Limb.new(skeleton, "LegB")]
	arms = [Limb.new(skeleton, "ArmA"), Limb.new(skeleton, "ArmB")]
	leg_stance = _centered_stance(legs)
	arm_stance = _centered_stance(arms)
	if creature_index == WRAITH:
		# Separate the two spectral tips as they step out from beneath the robe.
		leg_stance[0].x -= 0.11
		leg_stance[1].x += 0.11
	for name in ["TailUpper", "TailLower", "TailEnd", "TailTip"]:
		var bone := skeleton.find_bone(name)
		if bone >= 0:
			tail.append(bone)

func _centered_stance(limbs: Array[Limb]) -> Array[Vector3]:
	var a := limbs[0].rest_end
	var b := limbs[1].rest_end
	a.z = (a.z + b.z) * 0.5
	b.z = a.z
	return [a, b]

func step(delta: float, speed: float, scale: float) -> float:
	if skeleton == null:
		return 0.0
	var running := smoothstep(1.4, 3.3, speed)
	stride = float(STRIDE_LENGTHS[creature_index]) * lerpf(1.0, 1.29, running)
	stance_fraction = lerpf(0.62, 0.51, running)
	var height := float(STEP_HEIGHTS[creature_index]) + 0.035 * running
	var grounded_hands := creature_index == CRAWLER
	phase = fposmod(phase + speed * delta / (stride * scale), 1.0)
	weight = move_toward(weight, smoothstep(0.05, 0.6, speed), delta * 5.5)
	var bob := float(BODY_BOBS[creature_index]) * weight * sin(phase * TAU * 2.0)
	for side in range(2):
		var foot_phase := fposmod(phase + side * 0.5, 1.0)
		var hand_phase := fposmod(foot_phase + 0.5, 1.0)
		_step_limb(legs[side], foot_phase, leg_stance[side], height, bob, 0.19)
		if grounded_hands:
			_step_limb(arms[side], hand_phase, arm_stance[side], height * 0.78, bob, 0.12)
		else:
			var arm: Limb = arms[side]
			var offset := Vector3(0.0, sin(hand_phase * TAU - 0.75) * 0.055, cos(hand_phase * TAU) * 0.17)
			arm.place(arm.rest_end + offset * weight, sin(hand_phase * TAU) * 0.17 * weight)
	for index in range(tail.size()):
		var swing := sin(phase * TAU - 0.63 * index) * 0.20 * weight
		skeleton.set_bone_pose_rotation(tail[index], Quaternion(Vector3.UP, swing))
	return bob * scale

func _step_limb(limb: Limb, step_phase: float, neutral: Vector3, height: float, bob: float, tip_roll: float) -> void:
	# The contact moves backward at body speed. The free limb lifts and swings forward.
	var half_stance := stride * stance_fraction * 0.5
	var swing := clampf((step_phase - stance_fraction) / (1.0 - stance_fraction), 0.0, 1.0)
	var offset := half_stance - stride * minf(step_phase, stance_fraction)
	offset += 2.0 * half_stance * smoothstep(0.0, 1.0, swing)
	var lift := sin(PI * swing)
	var target := limb.rest_end.lerp(neutral + Vector3(0.0, height * lift, offset), weight)
	target.y -= bob
	limb.place(target, tip_roll * sin(TAU * swing) * weight)

func collapse(progress: float) -> void:
	if skeleton == null:
		return
	var t := clampf(progress, 0.0, 1.0)
	weight = 0.0
	for leg in legs:
		var flat_leg := Vector3(leg.rest_end.x * 1.15, lerpf(leg.rest_end.y, leg.anchor.y - 0.12, 0.38), leg.rest_end.z - 0.28)
		leg.place(leg.rest_end.lerp(flat_leg, t), -0.35 * t)
	for arm in arms:
		var splay_x := signf(arm.rest_end.x) * maxf(absf(arm.rest_end.x), 0.22) * 1.18
		var flat_arm := Vector3(splay_x, lerpf(arm.rest_end.y, arm.anchor.y - 0.18, 0.55), arm.rest_end.z + (0.18 if creature_index == CRAWLER else -0.10))
		arm.place(arm.rest_end.lerp(flat_arm, t), 0.25 * t)
	for index in range(tail.size()):
		skeleton.set_bone_pose_rotation(tail[index], Quaternion(Vector3.RIGHT, -0.18 * t))

func reset() -> void:
	if weight <= 0.0:
		return
	weight = 0.0
	for leg in legs:
		leg.reset()
	for arm in arms:
		arm.reset()
	for bone in tail:
		skeleton.reset_bone_pose(bone)

class_name RescueAnimal
extends CharacterBody3D
## A named animal in distress inside a grounded environmental scenario
## (tied to a stake/rod, injured beside a blood spill, tangled in wire, or
## trapped between two wrecked vehicles). Never uses artificial glowing circles.

signal rescued_signal(animal_id: String)

const MESH_OPT := preload("res://core/mesh_opt.gd")
const RESCUE_SPECS := {
	"fox": {
		"model": "res://art/animals/fox.glb",
		"scale": 0.0084,
		"facing_yaw": PI,
		"radius": 0.28,
		"height": 0.65,
		"hurt_clip": "Survey",
		"idle_clip": "Survey",
		"prompt": "E  Untie rope from iron rod & free Pip",
	},
	"deer": {
		"model": "res://art/animals/Deer.glb",
		"scale": 0.34,
		"facing_yaw": PI,
		"radius": 0.38,
		"height": 1.30,
		"hurt_clip": "AnimalArmature|Idle_Headlow",
		"idle_clip": "AnimalArmature|Idle",
		"prompt": "E  Treat wound & comfort Willow",
	},
	"owl": {
		"model": "res://art/animals/owl-real.glb",
		"scale": 0.96,
		"facing_yaw": PI,
		"radius": 0.24,
		"height": 0.55,
		"hurt_clip": "",
		"idle_clip": "",
		"prompt": "E  Cut tangled wire & free Barnaby",
	},
	"shepherd": {
		"model": "res://art/animals/Husky.glb",
		"scale": 0.30,
		"facing_yaw": PI,
		"radius": 0.34,
		"height": 0.90,
		"hurt_clip": "AnimalArmature|Idle_2_HeadLow",
		"idle_clip": "AnimalArmature|Idle",
		"prompt": "E  Pull jammed debris & free Max",
	},
}

var animal_id := "fox"
var display_name := "Pip"
var rescued := false
var rescue_pos := Vector3.ZERO
var sanctuary_pos := Vector3.ZERO
var visual: Node3D
var protect_area: Area3D
var _restraint_node: Node3D
var _phase := 0.0
var _happy_timer := 0.0
var _base_yaw := PI
var _anim: AnimationPlayer
var _hurt_clip := &""
var _idle_clip := &""
var _prompt_text := ""
var _whimper_audio: AudioStreamPlayer3D
var _whimper_timer := 2.5

func _ready() -> void:
	collision_layer = 0
	collision_mask = Layers.BLOCKING
	_phase = randf() * TAU
	var cfg: Dictionary = RESCUE_SPECS.get(animal_id, RESCUE_SPECS["fox"])
	_base_yaw = float(cfg.facing_yaw)
	_prompt_text = str(cfg.get("prompt", "E  Rescue & comfort %s" % display_name))

	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = float(cfg.radius)
	cap.height = maxf(float(cfg.radius) * 2.1, float(cfg.height))
	col.shape = cap
	col.position.y = cap.height * 0.5
	add_child(col)

	protect_area = Area3D.new()
	protect_area.name = "RescueProtectArea"
	protect_area.collision_layer = Layers.ANIMAL
	protect_area.collision_mask = 0
	protect_area.monitoring = false
	protect_area.monitorable = false
	var pcol := CollisionShape3D.new()
	var pbox := BoxShape3D.new()
	pbox.size = Vector3(float(cfg.radius) * 2.5, float(cfg.height) * 1.1, float(cfg.radius) * 2.5)
	pcol.shape = pbox
	pcol.position.y = pbox.size.y * 0.5
	protect_area.add_child(pcol)
	add_child(protect_area)

	var ps := load(str(cfg.model)) as PackedScene
	if ps != null:
		visual = ps.instantiate() as Node3D
		visual.scale = Vector3.ONE * float(cfg.scale)
		visual.rotation.y = _base_yaw
		add_child(visual)
		for m in visual.find_children("*", "MeshInstance3D", true, false):
			var mi := m as MeshInstance3D
			mi.mesh = MESH_OPT.simplify_mesh(mi.mesh, 16000)
			mi.visibility_range_end = 90.0
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var anims := visual.find_children("*", "AnimationPlayer", true, false)
		if not anims.is_empty():
			_anim = anims[0] as AnimationPlayer
			for clip in _anim.get_animation_list():
				_anim.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
			_hurt_clip = StringName(cfg.get("hurt_clip", ""))
			_idle_clip = StringName(cfg.get("idle_clip", ""))
			if _hurt_clip != &"" and _anim.has_animation(_hurt_clip):
				_anim.play(_hurt_clip)

	_build_scenario_props()

	if DisplayServer.get_name() != "headless":
		_whimper_audio = AudioStreamPlayer3D.new()
		_whimper_audio.stream = _make_whimper_sample()
		_whimper_audio.volume_db = -14.0
		_whimper_audio.max_distance = 22.0
		add_child(_whimper_audio)

	add_to_group("rescue_animals")

func rescue_action_prompt() -> String:
	return _prompt_text if not rescued else ("E  Pet & feed %s" % display_name)

func _build_scenario_props() -> void:
	_restraint_node = Node3D.new()
	_restraint_node.name = "RescueScenarioProps"
	add_child(_restraint_node)

	var iron_mat := StandardMaterial3D.new()
	iron_mat.albedo_color = Color("#4d443f")
	iron_mat.metallic = 0.55
	iron_mat.roughness = 0.72

	var wood_mat := StandardMaterial3D.new()
	wood_mat.albedo_color = Color("#5a4332")
	wood_mat.roughness = 0.92

	var rope_mat := StandardMaterial3D.new()
	rope_mat.albedo_color = Color("#a88c64")
	rope_mat.roughness = 0.95

	if animal_id == "fox":
		# Tied by a frayed rope to an iron stake/rod beside a fallen crate.
		var rod := _prop_cyl(Vector3(0.72, 0.36, -0.52), 0.032, 0.85, iron_mat, _restraint_node)
		rod.rotation = Vector3(0.12, 0.0, -0.14)
		_prop_rope(Vector3(0.68, 0.52, -0.49), Vector3(0.0, 0.38, -0.22), 0.015, rope_mat, _restraint_node)
		var crate := _prop_box(Vector3(-0.72, 0.22, -0.62), Vector3(0.55, 0.44, 0.48), wood_mat, _restraint_node)
		crate.rotation.y = 0.38
	elif animal_id == "deer":
		# Injured beside a dark blood spill, fallen mossy branch, and abandoned field pouch.
		_add_blood_spill(Vector3(0.15, 0.02, -0.10), 1.35, _restraint_node)
		_add_blood_spill(Vector3(-0.35, 0.02, 0.28), 0.75, _restraint_node)
		var branch := _prop_cyl(Vector3(-0.48, 0.16, 0.18), 0.08, 1.85, wood_mat, _restraint_node)
		branch.rotation = Vector3(0.18, 0.55, PI * 0.46)
		var kit_mat := StandardMaterial3D.new()
		kit_mat.albedo_color = Color("#8f342d")
		kit_mat.roughness = 0.85
		_prop_box(Vector3(0.85, 0.08, 0.45), Vector3(0.32, 0.14, 0.24), kit_mat, _restraint_node)
		if visual != null:
			visual.position.y = -0.16
			visual.rotation.z = 0.26
	elif animal_id == "owl":
		# Caught on a broken fence rod with tangled dark wire coils.
		var perch := _prop_box(Vector3(0.0, 0.16, 0.0), Vector3(0.75, 0.32, 0.65), wood_mat, _restraint_node)
		perch.rotation.y = 0.25
		var rod := _prop_cyl(Vector3(0.45, 0.55, 0.12), 0.028, 1.35, iron_mat, _restraint_node)
		rod.rotation = Vector3(0.24, 0.12, 0.62)
		var wire_mat := StandardMaterial3D.new()
		wire_mat.albedo_color = Color("#242629")
		wire_mat.metallic = 0.7
		wire_mat.roughness = 0.55
		for i in range(3):
			var loop := MeshInstance3D.new()
			var torus := TorusMesh.new()
			torus.inner_radius = 0.24 + float(i) * 0.05
			torus.outer_radius = 0.265 + float(i) * 0.05
			loop.mesh = torus
			loop.material_override = wire_mat
			loop.position = Vector3(0.05, 0.36 + float(i) * 0.07, 0.0)
			loop.rotation = Vector3(0.42 * float(i + 1), 0.7 * float(i), 0.25)
			_restraint_node.add_child(loop)
		if visual != null:
			visual.position.y = 0.32
	elif animal_id == "shepherd":
		# Wedged by fallen timber/plank between the two wrecked vehicles.
		var plank := _prop_box(Vector3(0.0, 0.38, -0.58), Vector3(1.55, 0.10, 0.28), wood_mat, _restraint_node)
		plank.rotation = Vector3(0.22, 0.08, -0.14)
		var plank2 := _prop_box(Vector3(0.0, 0.34, 0.62), Vector3(1.45, 0.10, 0.26), wood_mat, _restraint_node)
		plank2.rotation = Vector3(-0.18, -0.06, 0.12)
		_prop_rope(Vector3(-0.42, 0.45, -0.45), Vector3(0.0, 0.44, -0.18), 0.014, rope_mat, _restraint_node)

func _prop_box(at: Vector3, sz: Vector3, mat: Material, parent: Node3D) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = sz
	mi.mesh = b
	mi.material_override = mat
	mi.position = at
	parent.add_child(mi)
	return mi

func _prop_cyl(at: Vector3, r: float, h: float, mat: Material, parent: Node3D) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var c := CylinderMesh.new()
	c.top_radius = r * 0.9
	c.bottom_radius = r
	c.height = h
	mi.mesh = c
	mi.material_override = mat
	mi.position = at
	parent.add_child(mi)
	return mi

func _prop_rope(from_pt: Vector3, to_pt: Vector3, r: float, mat: Material, parent: Node3D) -> void:
	var delta := to_pt - from_pt
	var dist := delta.length()
	if dist < 0.05:
		return
	var mi := MeshInstance3D.new()
	var c := CylinderMesh.new()
	c.top_radius = r
	c.bottom_radius = r
	c.height = dist
	mi.mesh = c
	mi.material_override = mat
	mi.position = from_pt.lerp(to_pt, 0.5)
	mi.basis = Basis(Quaternion(Vector3.UP, delta.normalized()))
	parent.add_child(mi)

func _add_blood_spill(at: Vector3, sz: float, parent: Node3D) -> void:
	var img := Image.create_empty(48, 48, false, Image.FORMAT_RGBA8)
	var noise := FastNoiseLite.new()
	noise.seed = 412
	noise.frequency = 0.18
	for y in range(48):
		for x in range(48):
			var d := Vector2(x - 23.5, (y - 23.5) * 1.15).length() / 23.5
			var g := noise.get_noise_2d(x, y)
			var a := clampf(1.0 - smoothstep(0.18, 0.94, d + g * 0.45), 0.0, 1.0)
			img.set_pixel(x, y, Color(0.28 + g * 0.06, 0.025, 0.03, a * 0.92))
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = ImageTexture.create_from_image(img)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.roughness = 0.42
	var decal := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(sz, sz * 0.85)
	decal.mesh = plane
	decal.material_override = mat
	decal.position = at
	decal.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(decal)

func complete_rescue() -> void:
	if rescued:
		return
	rescued = true
	_happy_timer = 1.5
	if _restraint_node != null:
		_restraint_node.visible = false
	if visual != null:
		visual.position.y = 0.0
		visual.rotation.z = 0.0
	if _anim != null and _idle_clip != &"" and _anim.has_animation(_idle_clip):
		_anim.play(_idle_clip, 0.25)
	rescued_signal.emit(animal_id)

func relocate_to_sanctuary() -> void:
	if sanctuary_pos != Vector3.ZERO:
		global_position = sanctuary_pos
		velocity = Vector3.ZERO
		if visual != null:
			visual.position.y = 0.0
			visual.rotation.z = 0.0

func comfort_pulse() -> void:
	_happy_timer = 0.95

func step(delta: float, player_pos: Vector3) -> void:
	_phase += delta
	if _happy_timer > 0.0:
		_happy_timer = maxf(0.0, _happy_timer - delta)
		if visual != null:
			visual.position.y = absf(sin(_happy_timer * 13.0)) * 0.14
	elif visual != null and rescued:
		visual.position.y = lerpf(visual.position.y, 0.0, minf(1.0, delta * 10.0))

	if not rescued:
		var d := global_position.distance_to(player_pos)
		if _whimper_audio != null and d < 20.0:
			_whimper_timer -= delta
			if _whimper_timer <= 0.0:
				_whimper_timer = randf_range(4.5, 7.5)
				_whimper_audio.pitch_scale = 1.35 if animal_id == "fox" else (1.55 if animal_id == "owl" else 0.95)
				_whimper_audio.play()
		if visual != null:
			if _anim == null:
				visual.rotation.z = sin(_phase * 4.5) * 0.03
			if d < 14.0 and animal_id != "deer":
				var toward := player_pos - global_position
				toward.y = 0.0
				if toward.length_squared() > 0.05:
					rotation.y = lerp_angle(rotation.y, atan2(-toward.x, -toward.z), minf(1.0, delta * 3.5))
		return

	# Once rescued, settle happily inside Shelter 07's Sanctuary Pen once player steps away or enters shelter.
	if sanctuary_pos != Vector3.ZERO and global_position.distance_to(sanctuary_pos) > 3.0:
		if global_position.distance_to(player_pos) > 22.0 or player_pos.z > -15.0:
			relocate_to_sanctuary()
	elif visual != null:
		visual.rotation.z = 0.0
		visual.rotation.y = _base_yaw if _anim != null else (_base_yaw + sin(_phase * 1.1) * 0.18)

func _make_whimper_sample() -> AudioStreamWAV:
	const SR := 16000
	const DUR := 0.32
	var count := int(SR * DUR)
	var bytes := PackedByteArray()
	bytes.resize(count * 2)
	var phase := 0.0
	for i in range(count):
		var t := float(i) / float(SR)
		var env := sin(PI * clampf(t / DUR, 0.0, 1.0)) * exp(-t * 3.5)
		var freq := lerpf(560.0, 390.0, clampf(t / DUR, 0.0, 1.0))
		phase += TAU * freq / float(SR)
		var wave := (sin(phase) * 0.65 + sin(phase * 2.0) * 0.18) * env
		bytes.encode_s16(i * 2, int(clampf(wave, -1.0, 1.0) * 18000.0))
	var s := AudioStreamWAV.new()
	s.format = AudioStreamWAV.FORMAT_16_BITS
	s.mix_rate = SR
	s.data = bytes
	return s

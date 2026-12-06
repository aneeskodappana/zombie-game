class_name RescueAnimal
extends CharacterBody3D
## A named animal in distress inside a grounded environmental scenario
## (tied to a stake/rod, injured beside a blood spill, tangled in wire, or
## trapped between two wrecked vehicles). Never uses artificial glowing circles.

signal rescued_signal(animal_id: String)

const MESH_OPT := preload("res://core/mesh_opt.gd")
const QUADRUPED_RIG := preload("res://core/quadruped_rig.gd")
const BIRD_RIG := preload("res://core/bird_rig.gd")
const TIGER_COAT_SHADER := preload("res://actors/wildlife/tiger_coat.gdshader")
const RESCUE_SPECS := {
	"fox": {
		"model": "res://art/animals/fox-real.glb",
		"scale": 1.15,
		"facing_yaw": PI,
		"radius": 0.28,
		"height": 0.65,
		"rig_key": "fox_real",
		"rig_specs": {
			"pre_rotate_y": -0.4360,
			"torso_y": 0.28,
			"torso_z": -0.04,
			"head": Vector3(-0.03, 0.39, 0.17),
			"head_z": 0.11,
			"head_y": 0.30,
			"head_z_span": 0.10,
			"head_y_span": 0.11,
			"shoulder_y": 0.24,
			"hip_y": 0.24,
			"knee_y": 0.12,
			"leg_vert_min_y": 0.14,
			"leg_radius": 0.085,
			"fl": Vector2(0.10, 0.08),
			"fr": Vector2(-0.13, 0.08),
			"bl": Vector2(0.11, -0.13),
			"br": Vector2(-0.15, -0.15),
			"bob_scale": 0.42,
		},
		"hurt_clip": "Idle",
		"idle_clip": "Idle",
		"run_clip": "Gallop",
		"run_speed": 5.4,
		"prompt": "E  Untie rope from iron rod & free Pip",
	},
	"deer": {
		"model": "res://art/animals/reindeer-real.glb",
		"scale": 0.78,
		"facing_yaw": PI,
		"radius": 0.38,
		"height": 1.30,
		"rig_key": "reindeer_real",
		"hurt_clip": "Idle",
		"idle_clip": "Idle",
		"run_clip": "Gallop",
		"run_speed": 6.0,
		"prompt": "E  Treat wound & comfort Willow",
	},
	"owl": {
		"model": "res://art/animals/owl-real.glb",
		"scale": 0.96,
		"facing_yaw": PI,
		"radius": 0.24,
		"height": 0.55,
		"hurt_clip": "Idle",
		"idle_clip": "Idle",
		"run_clip": "Fly",
		"takeoff_clip": "TakeOff",
		"run_speed": 6.8,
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
		"run_clip": "AnimalArmature|Gallop",
		"run_speed": 5.8,
		"prompt": "E  Pull jammed debris & free Max",
	},
	"tiger": {
		"model": "res://art/animals/lynx-real.glb",
		"scale": 1.24,
		"facing_yaw": PI,
		"radius": 0.38,
		"height": 1.00,
		"shader": "tiger",
		"rig_key": "tiger_real",
		"rig_specs": {
			"pre_rotate_y": -0.5943,
			"bake_rest_color": true,
			"torso_y": 0.42,
			"torso_z": -0.05,
			"head": Vector3(-0.01, 0.56, 0.32),
			"head_z": 0.24,
			"head_y": 0.42,
			"head_z_span": 0.14,
			"head_y_span": 0.16,
			"shoulder_y": 0.34,
			"hip_y": 0.34,
			"knee_y": 0.17,
			"leg_vert_min_y": 0.21,
			"leg_radius": 0.105,
			"fl": Vector2(0.10, 0.27),
			"fr": Vector2(-0.05, 0.27),
			"bl": Vector2(0.11, -0.22),
			"br": Vector2(-0.07, -0.32),
			"bob_scale": 0.55,
		},
		"hurt_clip": "Idle",
		"idle_clip": "Idle",
		"run_clip": "Gallop",
		"run_speed": 6.4,
		"prompt": "E  Unlatch rusted hunter cage & free Raja",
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
var _run_clip := &""
var _takeoff_clip := &""
var _run_speed := 5.8
var _leaving := false
var _in_sanctuary := false
var _leave_timer := 0.0
var _leave_dir := Vector3.FORWARD
var _terrain_basis := Basis.IDENTITY
var _prompt_text := ""
var _whimper_audio: AudioStreamPlayer3D
var _whimper_timer := 2.5

func _ready() -> void:
	collision_layer = 0
	collision_mask = Layers.BLOCKING
	floor_snap_length = 0.55
	floor_max_angle = deg_to_rad(52.0)
	_phase = randf() * TAU
	var cfg: Dictionary = RESCUE_SPECS.get(animal_id, RESCUE_SPECS["fox"])
	_base_yaw = float(cfg.facing_yaw)
	_run_speed = float(cfg.get("run_speed", 5.8))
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
		var use_tiger_shader := str(cfg.get("shader", "")) == "tiger"
		var tiger_mat: ShaderMaterial = null
		if use_tiger_shader:
			tiger_mat = ShaderMaterial.new()
			tiger_mat.shader = TIGER_COAT_SHADER
		for m in visual.find_children("*", "MeshInstance3D", true, false):
			var mi := m as MeshInstance3D
			mi.mesh = MESH_OPT.simplify_mesh(mi.mesh, 16000)
			mi.visibility_range_end = 90.0
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			if tiger_mat != null:
				for s in range(mi.mesh.get_surface_count()):
					mi.set_surface_override_material(s, tiger_mat)
		if cfg.has("rig_key"):
			QUADRUPED_RIG.build_deertype_rig(visual, str(cfg.rig_key), cfg.get("rig_specs", {}))
		elif animal_id == "owl":
			BIRD_RIG.build_bird_rig(visual, "owl")
			_hurt_clip = &"Idle"
			_idle_clip = &"Idle"
		var anims := visual.find_children("*", "AnimationPlayer", true, false)
		if not anims.is_empty():
			_anim = anims[0] as AnimationPlayer
			for clip in _anim.get_animation_list():
				_anim.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
			_hurt_clip = StringName(cfg.get("hurt_clip", ""))
			_idle_clip = StringName(cfg.get("idle_clip", ""))
			_run_clip = StringName(cfg.get("run_clip", ""))
			_takeoff_clip = StringName(cfg.get("takeoff_clip", ""))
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
		_prop_rope(Vector3(0.68, 0.52, -0.49), Vector3(0.0, 0.36, -0.10), 0.015, rope_mat, _restraint_node)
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
	elif animal_id == "tiger":
		# Trapped inside a rusted iron poacher cage with a jammed latch.
		for sx: float in [-0.72, 0.72]:
			for sz: float in [-0.95, 0.95]:
				_prop_cyl(Vector3(sx, 0.62, sz), 0.028, 1.24, iron_mat, _restraint_node)
		for bar_z: float in [-0.95, -0.35, 0.25, 0.95]:
			_prop_box(Vector3(0.0, 1.22, bar_z), Vector3(1.52, 0.05, 0.05), iron_mat, _restraint_node)
		for bar_y: float in [0.35, 0.78, 1.18]:
			_prop_box(Vector3(-0.72, bar_y, 0.0), Vector3(0.04, 0.04, 1.96), iron_mat, _restraint_node)
			_prop_box(Vector3(0.72, bar_y, 0.0), Vector3(0.04, 0.04, 1.96), iron_mat, _restraint_node)
			_prop_box(Vector3(0.0, bar_y, -0.95), Vector3(1.48, 0.04, 0.04), iron_mat, _restraint_node)
		_prop_box(Vector3(0.0, 0.62, 0.95), Vector3(1.42, 0.07, 0.07), iron_mat, _restraint_node)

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
	_happy_timer = 0.45
	_leaving = true
	_in_sanctuary = false
	_leave_timer = 6.5
	var toward := sanctuary_pos - global_position if sanctuary_pos != Vector3.ZERO else Vector3(0.0, 0.0, 1.0)
	toward.y = 0.0
	if animal_id == "shepherd":
		# Exit cleanly out from between the two flanking vehicle wrecks before turning toward sanctuary.
		toward = Vector3(0.0, 0.0, 1.0)
	_leave_dir = toward.normalized() if toward.length_squared() > 0.01 else Vector3(0.0, 0.0, 1.0)
	if _restraint_node != null:
		_restraint_node.visible = false
	if visual != null:
		visual.position.y = 0.0
		visual.basis = Basis(Vector3.UP, _base_yaw)
		if animal_id == "owl":
			BIRD_RIG.set_wings_open(visual, true)
	if _anim != null:
		var start_clip := _takeoff_clip if (_takeoff_clip != &"" and _anim.has_animation(_takeoff_clip)) else _run_clip
		if start_clip != &"" and _anim.has_animation(start_clip):
			_anim.play(start_clip, 0.18)
			_anim.speed_scale = 1.15
	rescued_signal.emit(animal_id)

func relocate_to_sanctuary() -> void:
	_leaving = false
	_in_sanctuary = true
	_terrain_basis = Basis.IDENTITY
	if sanctuary_pos != Vector3.ZERO:
		global_position = sanctuary_pos
		velocity = Vector3.ZERO
	if visual != null:
		visual.position.y = 0.0
		visual.basis = Basis(Vector3.UP, _base_yaw)
		if animal_id == "owl":
			BIRD_RIG.set_wings_open(visual, false)
	if _anim != null and _idle_clip != &"" and _anim.has_animation(_idle_clip):
		_anim.play(_idle_clip, 0.22)
		_anim.speed_scale = 1.0

func comfort_pulse() -> void:
	_happy_timer = 0.95

func _sample_ground_y(world_x: float, world_z: float) -> float:
	var space := get_world_3d().direct_space_state
	if space == null:
		return global_position.y
	var ray := PhysicsRayQueryParameters3D.create(Vector3(world_x, global_position.y + 1.8, world_z), Vector3(world_x, global_position.y - 2.4, world_z), Layers.WORLD, [get_rid()])
	var hit := space.intersect_ray(ray)
	return hit.position.y if not hit.is_empty() else global_position.y

func _align_to_terrain(delta: float, spd: float) -> void:
	if visual == null:
		return
	var cfg: Dictionary = RESCUE_SPECS.get(animal_id, RESCUE_SPECS["fox"])
	var rad := float(cfg.get("radius", 0.30))
	var half_len := clampf(rad * 1.4, 0.24, 0.65)
	var half_w := clampf(rad * 0.85, 0.14, 0.35)
	var fwd := -global_basis.z
	fwd.y = 0.0
	fwd = fwd.normalized() if fwd.length_squared() > 0.001 else Vector3.FORWARD
	var right := global_basis.x
	right.y = 0.0
	right = right.normalized() if right.length_squared() > 0.001 else Vector3.RIGHT
	var h_c := _sample_ground_y(global_position.x, global_position.z)
	var p_f := global_position + fwd * half_len
	var p_b := global_position - fwd * half_len
	var p_r := global_position + right * half_w
	var p_l := global_position - right * half_w
	var h_f := _sample_ground_y(p_f.x, p_f.z)
	var h_b := _sample_ground_y(p_b.x, p_b.z)
	var h_r := _sample_ground_y(p_r.x, p_r.z)
	var h_l := _sample_ground_y(p_l.x, p_l.z)
	var target_y := maxf(h_c, lerpf(h_c, (h_f + h_b + h_l + h_r) * 0.25, 0.30))
	if global_position.y < h_c - 0.02:
		global_position.y = h_c + 0.01
		velocity.y = maxf(velocity.y, 0.0)
	elif not is_on_floor() and velocity.y <= 0.15 and global_position.y <= target_y + 0.55:
		global_position.y = move_toward(global_position.y, target_y + 0.01, delta * maxf(7.5, spd * 1.6))
	var pitch := clampf(atan2(h_f - h_b, 2.0 * half_len), -deg_to_rad(30.0), deg_to_rad(30.0))
	var roll := clampf(atan2(h_l - h_r, 2.0 * half_w), -deg_to_rad(20.0), deg_to_rad(20.0))
	var target_basis := Basis.from_euler(Vector3(pitch, 0.0, roll)).orthonormalized()
	_terrain_basis = _terrain_basis.orthonormalized().slerp(target_basis, 1.0 - exp(-12.0 * delta)).orthonormalized()
	visual.basis = _terrain_basis * Basis(Vector3.UP, _base_yaw)

func step(delta: float, player_pos: Vector3) -> void:
	_phase += delta
	if _happy_timer > 0.0 and not _leaving:
		_happy_timer = maxf(0.0, _happy_timer - delta)
		if visual != null:
			visual.position.y = absf(sin(_happy_timer * 13.0)) * 0.14
	elif visual != null and rescued and not _leaving:
		visual.position.y = lerpf(visual.position.y, 0.0, minf(1.0, delta * 10.0))

	if not rescued:
		var d := global_position.distance_to(player_pos)
		if _whimper_audio != null and d < 20.0:
			_whimper_timer -= delta
			if _whimper_timer <= 0.0:
				_whimper_timer = randf_range(4.5, 7.5)
				_whimper_audio.pitch_scale = 0.68 if animal_id == "tiger" else (1.35 if animal_id == "fox" else (1.55 if animal_id == "owl" else 0.95))
				_whimper_audio.play()
		if visual != null:
			if _anim == null:
				var base_tilt := 0.26 if animal_id == "deer" else 0.0
				visual.rotation.z = base_tilt + sin(_phase * 4.5) * 0.03
			if d < 14.0 and animal_id != "deer":
				var toward := player_pos - global_position
				toward.y = 0.0
				if toward.length_squared() > 0.05:
					rotation.y = lerp_angle(rotation.y, atan2(-toward.x, -toward.z), minf(1.0, delta * 3.5))
		return

	if _leaving:
		_leave_timer -= delta
		if animal_id == "owl":
			# Bird takes off upward and flies away toward the sanctuary ridge.
			if _anim != null and _run_clip != &"" and _leave_timer < 5.6 and _anim.current_animation != _run_clip:
				_anim.play(_run_clip, 0.22)
				_anim.speed_scale = 1.08
			var to_goal := sanctuary_pos - global_position if sanctuary_pos != Vector3.ZERO else _leave_dir * 30.0
			var flat_goal := Vector3(to_goal.x, 0.0, to_goal.z)
			if flat_goal.length_squared() > 1.0:
				_leave_dir = flat_goal.normalized()
			var climb := lerpf(4.6, 1.8, clampf((6.5 - _leave_timer) / 3.0, 0.0, 1.0))
			var fly_vel := _leave_dir * _run_speed + Vector3.UP * climb
			global_position += fly_vel * delta
			rotation.y = lerp_angle(rotation.y, atan2(-_leave_dir.x, -_leave_dir.z), minf(1.0, delta * 6.0))
			if visual != null:
				visual.position.y = sin(_phase * 10.0) * 0.03
				visual.basis = Basis.from_euler(Vector3(-0.24, 0.0, 0.0)) * Basis(Vector3.UP, _base_yaw)
		else:
			# Quadruped runs away smoothly across terrain toward the sanctuary.
			if sanctuary_pos != Vector3.ZERO and global_position.distance_to(rescue_pos) > 3.2:
				var to_sanc := sanctuary_pos - global_position
				to_sanc.y = 0.0
				if to_sanc.length_squared() > 1.0:
					_leave_dir = _leave_dir.lerp(to_sanc.normalized(), minf(1.0, delta * 3.0)).normalized()
			if _anim != null and _run_clip != &"" and _anim.current_animation != _run_clip:
				_anim.play(_run_clip, 0.18)
			if _anim != null:
				_anim.speed_scale = 1.08
			velocity.x = move_toward(velocity.x, _leave_dir.x * _run_speed, delta * 14.0)
			velocity.z = move_toward(velocity.z, _leave_dir.z * _run_speed, delta * 14.0)
			if is_on_floor():
				velocity.y = -0.15
			else:
				velocity.y -= 18.0 * delta
			move_and_slide()
			if is_on_floor():
				apply_floor_snap()
			if is_on_wall():
				_leave_dir = Vector3(-_leave_dir.z, 0.0, _leave_dir.x).normalized()
			var spd := Vector2(velocity.x, velocity.z).length()
			if spd > 0.2:
				rotation.y = lerp_angle(rotation.y, atan2(-velocity.x, -velocity.z), minf(1.0, delta * 8.0))
			_align_to_terrain(delta, spd)

		var dist_from_player := Vector2(global_position.x - player_pos.x, global_position.z - player_pos.z).length()
		var dist_from_trap := Vector2(global_position.x - rescue_pos.x, global_position.z - rescue_pos.z).length()
		if _leave_timer <= 0.0 or (dist_from_trap > 24.0 and dist_from_player > 20.0) or player_pos.z > -15.0:
			relocate_to_sanctuary()
		return

	# Once rescued, settle happily inside Shelter 07's Sanctuary Pen once player steps away or enters shelter.
	if not _in_sanctuary and sanctuary_pos != Vector3.ZERO and global_position.distance_to(sanctuary_pos) > 3.0:
		if global_position.distance_to(player_pos) > 22.0 or player_pos.z > -15.0:
			relocate_to_sanctuary()
	elif visual != null:
		visual.basis = Basis(Vector3.UP, _base_yaw if _anim != null else (_base_yaw + sin(_phase * 1.1) * 0.18))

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

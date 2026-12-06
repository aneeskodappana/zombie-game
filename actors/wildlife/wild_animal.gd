class_name WildAnimal
extends CharacterBody3D
## Roaming forest wildlife rendered with realistic CC0 PBR 3D animal models
## (reindeer, moose, lynx, tiger, timber wolf, shepherd, raccoon).

signal died

const MESH_OPT := preload("res://core/mesh_opt.gd")
const QUADRUPED_RIG := preload("res://core/quadruped_rig.gd")
const TIGER_COAT_SHADER := preload("res://actors/wildlife/tiger_coat.gdshader")
const SPECIES_DEFS := {
	"deer": {
		"model": "res://art/animals/reindeer-real.glb",
		"scale": 0.80,
		"facing_yaw": PI,
		"radius": 0.44,
		"height": 1.46,
		"health": 2,
		"walk": 1.65,
		"run": 6.20,
		"hp_box": Vector3(0.60, 1.05, 1.42),
		"tint": Color.WHITE,
		"coat": {0: Color(0.96, 0.90, 0.82)},
		"rig_key": "reindeer_real",
		"idle_clips": ["Idle"],
		"walk_clip": "Walk",
		"run_clip": "Gallop",
		"walk_ref": 1.55,
		"run_ref": 5.20,
		"run_threshold": 2.80,
	},
	"stag": {
		"model": "res://art/animals/reindeer-real.glb",
		"scale": 0.96,
		"facing_yaw": PI,
		"radius": 0.52,
		"height": 1.85,
		"health": 3,
		"walk": 1.55,
		"run": 6.50,
		"hp_box": Vector3(0.75, 1.40, 1.85),
		"tint": Color.WHITE,
		"coat": {0: Color(0.78, 0.70, 0.62)},
		"rig_key": "reindeer_real",
		"idle_clips": ["Idle"],
		"walk_clip": "Walk",
		"run_clip": "Gallop",
		"walk_ref": 1.55,
		"run_ref": 5.60,
		"run_threshold": 2.80,
	},
	"wolf": {
		"model": "res://art/animals/Wolf.glb",
		"scale": 0.32,
		"facing_yaw": PI,
		"radius": 0.34,
		"height": 0.85,
		"health": 2,
		"walk": 1.85,
		"run": 6.60,
		"hp_box": Vector3(0.45, 0.72, 1.10),
		"tint": Color.WHITE,
		"idle_clips": ["AnimalArmature|Idle", "AnimalArmature|Idle_2", "AnimalArmature|Idle_2_HeadLow"],
		"walk_clip": "AnimalArmature|Walk",
		"run_clip": "AnimalArmature|Gallop",
		"walk_ref": 1.75,
		"run_ref": 5.60,
		"run_threshold": 2.90,
	},
	"lynx": {
		"model": "res://art/animals/lynx-real.glb",
		"scale": 0.96,
		"facing_yaw": PI,
		"radius": 0.30,
		"height": 0.78,
		"health": 2,
		"walk": 1.75,
		"run": 6.40,
		"hp_box": Vector3(0.42, 0.68, 1.00),
		"tint": Color.WHITE,
		"rig_key": "lynx_real",
		"rig_specs": {
			"pre_rotate_y": -0.5943,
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
		"idle_clips": ["Idle"],
		"walk_clip": "Walk",
		"run_clip": "Gallop",
		"walk_ref": 1.50,
		"run_ref": 5.30,
		"run_threshold": 2.60,
	},
	"fox": {
		"model": "res://art/animals/fox-real.glb",
		"scale": 1.18,
		"facing_yaw": PI,
		"radius": 0.26,
		"height": 0.64,
		"health": 1,
		"walk": 1.65,
		"run": 5.90,
		"hp_box": Vector3(0.38, 0.58, 0.92),
		"tint": Color(1.05, 0.72, 0.46),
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
		"idle_clips": ["Idle"],
		"walk_clip": "Walk",
		"run_clip": "Gallop",
		"walk_ref": 1.45,
		"run_ref": 5.00,
		"run_threshold": 2.50,
	},
	"stray": {
		"model": "res://art/animals/husky-real.glb",
		"scale": 1.05,
		"facing_yaw": PI,
		"radius": 0.34,
		"height": 0.86,
		"health": 2,
		"walk": 1.80,
		"run": 6.20,
		"hp_box": Vector3(0.45, 0.76, 1.10),
		"tint": Color.WHITE,
		"rig_key": "husky_real",
		"rig_specs": {
			"pre_rotate_y": 3.5852,
			"torso_y": 0.42,
			"torso_z": 0.02,
			"head": Vector3(-0.04, 0.58, 0.35),
			"head_z": 0.24,
			"head_y": 0.44,
			"head_z_span": 0.14,
			"head_y_span": 0.15,
			"shoulder_y": 0.34,
			"hip_y": 0.34,
			"knee_y": 0.17,
			"leg_vert_min_y": 0.20,
			"leg_radius": 0.095,
			"fl": Vector2(0.11, 0.30),
			"fr": Vector2(-0.13, 0.34),
			"bl": Vector2(0.05, -0.19),
			"br": Vector2(-0.13, -0.19),
			"bob_scale": 0.55,
		},
		"idle_clips": ["Idle"],
		"walk_clip": "Walk",
		"run_clip": "Gallop",
		"walk_ref": 1.60,
		"run_ref": 5.40,
		"run_threshold": 2.80,
	},
	"raccoon": {
		"model": "res://art/animals/raccoon-real.glb",
		"scale": 1.15,
		"facing_yaw": PI,
		"radius": 0.24,
		"height": 0.48,
		"health": 1,
		"walk": 1.35,
		"run": 4.70,
		"hp_box": Vector3(0.34, 0.44, 0.56),
		"tint": Color.WHITE,
		"rig_key": "raccoon_real",
		"rig_specs": {
			"pre_rotate_y": -0.3654,
			"torso_y": 0.22,
			"torso_z": -0.02,
			"head": Vector3(0.04, 0.31, 0.09),
			"head_z": 0.05,
			"head_y": 0.23,
			"head_z_span": 0.08,
			"head_y_span": 0.09,
			"shoulder_y": 0.18,
			"hip_y": 0.18,
			"knee_y": 0.09,
			"leg_vert_min_y": 0.10,
			"leg_radius": 0.068,
			"fl": Vector2(0.05, 0.10),
			"fr": Vector2(-0.07, 0.09),
			"bl": Vector2(0.08, -0.09),
			"br": Vector2(-0.09, -0.09),
			"bob_scale": 0.35,
		},
		"idle_clips": ["Idle"],
		"walk_clip": "Walk",
		"run_clip": "Gallop",
		"walk_ref": 1.25,
		"run_ref": 4.20,
		"run_threshold": 2.20,
	},
	"moose": {
		"model": "res://art/animals/moose-real.glb",
		"scale": 0.90,
		"facing_yaw": PI,
		"radius": 0.62,
		"height": 2.20,
		"health": 5,
		"walk": 1.50,
		"run": 6.40,
		"hp_box": Vector3(0.95, 1.80, 2.20),
		"tint": Color.WHITE,
		"rig_key": "moose_real",
		"rig_specs": {
			"pre_rotate_y": 0.1408,
			"torso_y": 1.24,
			"torso_z": -0.35,
			"head": Vector3(0.01, 1.72, 0.72),
			"head_z": 0.36,
			"head_y": 1.32,
			"head_z_span": 0.36,
			"head_y_span": 0.40,
			"shoulder_y": 1.06,
			"hip_y": 1.08,
			"knee_y": 0.52,
			"leg_vert_min_y": 0.65,
			"leg_radius": 0.30,
			"fl": Vector2(0.34, 0.11),
			"fr": Vector2(-0.18, 0.10),
			"bl": Vector2(0.22, -1.04),
			"br": Vector2(-0.30, -1.05),
			"bob_scale": 1.25,
		},
		"idle_clips": ["Idle"],
		"walk_clip": "Walk",
		"run_clip": "Gallop",
		"walk_ref": 1.45,
		"run_ref": 5.50,
		"run_threshold": 2.75,
	},
	"tiger": {
		"model": "res://art/animals/lynx-real.glb",
		"scale": 1.48,
		"facing_yaw": PI,
		"radius": 0.42,
		"height": 1.18,
		"health": 4,
		"walk": 1.75,
		"run": 7.20,
		"hp_box": Vector3(0.58, 0.98, 1.48),
		"tint": Color.WHITE,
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
		"idle_clips": ["Idle"],
		"walk_clip": "Walk",
		"run_clip": "Gallop",
		"walk_ref": 1.45,
		"run_ref": 5.80,
		"run_threshold": 2.80,
	},
}

static var _scene_cache: Dictionary = {}
static var _flash_mat: StandardMaterial3D
static var _tiger_mat: ShaderMaterial

var species := "deer"
var health: Health
var dead := false
var home := Vector3.ZERO
var goal := Vector3.ZERO
var visual: Node3D
var hit_area: Area3D
var rng := RandomNumberGenerator.new()
var walk_speed := 1.6
var run_speed := 6.5
var flee_timer := 0.0
var flee_dir := Vector3.ZERO
var pause_timer := 0.0
var _base_yaw := PI
var _gait_phase := 0.0
var _anim: AnimationPlayer
var _active_clip := &""
var _idle_clip := &""
var _walk_clip := &""
var _run_clip := &""
var _walk_ref := 1.65
var _run_ref := 5.6
var _run_threshold := 2.8
var _meshes: Array[MeshInstance3D] = []
var _base_overrides: Array[Dictionary] = []
var _hit_flash := 0.0
var _terrain_basis := Basis.IDENTITY
var _fall_progress := 0.0
var _predator_attack_cd := 0.0
var _call_cd := 0.0
var _call_audio: AudioStreamPlayer3D

func _ready() -> void:
	set_process(false)
	rng.randomize()
	_gait_phase = rng.randf() * TAU
	var cfg: Dictionary = SPECIES_DEFS.get(species, SPECIES_DEFS["deer"])
	walk_speed = float(cfg.walk) * rng.randf_range(0.90, 1.12)
	run_speed = float(cfg.run) * rng.randf_range(0.92, 1.10)
	_base_yaw = float(cfg.facing_yaw)
	home = global_position
	goal = _pick_wander_target()

	collision_layer = 0
	collision_mask = Layers.BLOCKING | Layers.FENCE | Layers.GATE | Layers.SMALL_TREE
	floor_snap_length = 0.65
	floor_max_angle = deg_to_rad(52.0)

	health = Health.new()
	health.name = "Health"
	health.reset(int(cfg.health))
	health.died.connect(die)
	add_child(health)

	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = float(cfg.radius)
	cap.height = maxf(float(cfg.radius) * 2.1, float(cfg.height))
	col.shape = cap
	col.position.y = cap.height * 0.5
	add_child(col)

	hit_area = Area3D.new()
	hit_area.name = "AnimalProtectArea"
	hit_area.collision_layer = Layers.ANIMAL
	hit_area.collision_mask = 0
	hit_area.monitoring = false
	hit_area.monitorable = false
	var hb_col := CollisionShape3D.new()
	var hb_box := BoxShape3D.new()
	var box_sz: Vector3 = cfg.hp_box
	hb_box.size = box_sz
	hb_col.shape = hb_box
	hb_col.position.y = box_sz.y * 0.5
	hit_area.add_child(hb_col)
	add_child(hit_area)

	var model_path: String = str(cfg.model)
	if not _scene_cache.has(model_path):
		_scene_cache[model_path] = load(model_path) as PackedScene
	var ps: PackedScene = _scene_cache[model_path]
	if ps != null:
		visual = ps.instantiate() as Node3D
		visual.scale = Vector3.ONE * float(cfg.scale)
		visual.rotation.y = _base_yaw
		add_child(visual)
		var custom_mat: Material = _get_tiger_mat() if str(cfg.get("shader", "")) == "tiger" else null
		_prepare_visual(visual, cfg.tint, cfg.get("coat", {}), custom_mat)
		if cfg.has("rig_key"):
			QUADRUPED_RIG.build_deertype_rig(visual, str(cfg.rig_key), cfg.get("rig_specs", {}))
		var anims := visual.find_children("*", "AnimationPlayer", true, false)
		if not anims.is_empty():
			_anim = anims[0] as AnimationPlayer
			for clip in _anim.get_animation_list():
				_anim.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
			var idles: Array = cfg.get("idle_clips", [])
			if not idles.is_empty():
				_idle_clip = StringName(idles[rng.randi_range(0, idles.size() - 1)])
			_walk_clip = StringName(cfg.get("walk_clip", ""))
			_run_clip = StringName(cfg.get("run_clip", ""))
			_walk_ref = float(cfg.get("walk_ref", 1.65))
			_run_ref = float(cfg.get("run_ref", 5.6))
			_run_threshold = float(cfg.get("run_threshold", 2.8))
			_play_clip(_idle_clip, 1.0)
			if _anim != null and _idle_clip != &"" and _anim.has_animation(_idle_clip):
				_anim.seek(rng.randf() * _anim.get_animation(_idle_clip).length, true)

	if DisplayServer.get_name() != "headless" and species in ["tiger", "wolf", "moose", "lynx"]:
		_call_audio = AudioStreamPlayer3D.new()
		_call_audio.stream = _make_call_sample(species)
		_call_audio.volume_db = -10.0 if species == "tiger" else -13.0
		_call_audio.max_distance = 38.0
		add_child(_call_audio)
		_call_cd = rng.randf_range(4.0, 11.0)

	add_to_group("wildlife")

func step(delta: float, player_pos: Vector3, car_pos: Vector3, ground_world: World, player_sneaking := false, zombies: Array = []) -> void:
	if dead:
		return
	if _hit_flash > 0.0:
		_hit_flash = maxf(0.0, _hit_flash - delta)
		if _hit_flash <= 0.0:
			_apply_flash(false)
	_predator_attack_cd = maxf(0.0, _predator_attack_cd - delta)
	_call_cd = maxf(0.0, _call_cd - delta)

	var is_predator := species in ["tiger", "wolf"]
	var dist_player := global_position.distance_to(player_pos)
	var dist_car := global_position.distance_to(car_pos) if car_pos != Vector3.INF else INF
	var threat := INF
	var threat_pos := player_pos
	var player_scare_dist := (3.2 if player_sneaking else 6.0) if species == "tiger" else (4.8 if player_sneaking else 12.0)
	if dist_player < player_scare_dist:
		threat = dist_player
		threat_pos = player_pos
		if is_predator and _call_cd <= 0.0:
			_play_call()
	if dist_car < 17.5 and dist_car < threat:
		threat = dist_car
		threat_pos = car_pos
	if threat < INF:
		flee_timer = maxf(flee_timer, 4.0)
		var away := global_position - threat_pos
		away.y = 0.0
		if away.length_squared() > 0.01:
			flee_dir = away.normalized()

	var hunt_target: Enemy = null
	if is_predator and flee_timer <= 0.0 and not zombies.is_empty():
		var sense := 18.0 if species == "tiger" else 13.5
		var best_zd := sense
		for z in zombies:
			if not is_instance_valid(z) or not (z is Enemy):
				continue
			var walker := z as Enemy
			if walker.is_in_group("corpses") or walker.health.is_dead():
				continue
			var zd := global_position.distance_to(walker.global_position)
			if zd < best_zd:
				best_zd = zd
				hunt_target = walker

	var desired := Vector3.ZERO
	var target_speed := walk_speed
	if flee_timer > 0.0:
		flee_timer -= delta
		target_speed = run_speed
		desired = flee_dir * target_speed
		if global_position.z > -32.0 and absf(global_position.x) < 20.0:
			desired.z = -run_speed
		if absf(global_position.x) > 382.0:
			desired.x = -signf(global_position.x) * run_speed
		if global_position.z < -562.0:
			desired.z = run_speed
		elif global_position.z > 76.0:
			desired.z = -run_speed
	elif hunt_target != null:
		var to_z := hunt_target.global_position - global_position
		to_z.y = 0.0
		var zd := to_z.length()
		if _call_cd <= 0.0:
			_play_call()
		if zd > 1.55:
			desired = to_z.normalized() * (run_speed * 0.90)
		elif _predator_attack_cd <= 0.0:
			_predator_attack_cd = 2.6 if species == "tiger" else 3.4
			var push_dir := to_z.normalized() if zd > 0.01 else Vector3.FORWARD
			hunt_target.stun = maxf(hunt_target.stun, 1.2)
			hunt_target.shove_velocity = push_dir * (5.2 if species == "tiger" else 3.6)
			hunt_target.hear_sound(global_position, 18.0, 6.0, true)
			hunt_target.health.damage(1, hunt_target.global_position + Vector3.UP * 0.8, push_dir)
			_play_call(true)
	elif pause_timer > 0.0:
		pause_timer -= delta
		if pause_timer <= 0.0:
			goal = _pick_wander_target()
		if species == "moose" and _call_cd <= 0.0 and dist_player < 35.0:
			_play_call()
	else:
		var off := goal - global_position
		off.y = 0.0
		if off.length() < 1.35 or is_on_wall():
			pause_timer = rng.randf_range(1.6, 5.2)
			if is_on_wall():
				goal = _pick_wander_target()
		else:
			desired = off.normalized() * walk_speed

	velocity.x = move_toward(velocity.x, desired.x, delta * 12.0)
	velocity.z = move_toward(velocity.z, desired.z, delta * 12.0)
	if is_on_floor():
		velocity.y = -0.15
	else:
		velocity.y -= 18.0 * delta
	move_and_slide()
	if is_on_floor():
		apply_floor_snap()

	var ground_vel := Vector2(velocity.x, velocity.z)
	var spd := ground_vel.length()
	if spd > 0.16:
		rotation.y = lerp_angle(rotation.y, atan2(-ground_vel.x, -ground_vel.y), minf(delta * 7.5, 1.0))
	_align_to_terrain(delta, spd, ground_world)
	_update_procedural_motion(delta, spd)

func startle_from(source: Vector3, radius := 36.0) -> void:
	if dead:
		return
	if global_position.distance_to(source) <= radius:
		var away := global_position - source
		away.y = 0.0
		flee_dir = away.normalized() if away.length_squared() > 0.01 else Vector3(0, 0, -1)
		flee_timer = 4.6
		pause_timer = 0.0

func react_to_hit(_shot_dir: Vector3) -> void:
	## Animals are protected and never take damage; gunshots only startle them away.
	startle_from(global_position, 20.0)

func die() -> void:
	## Animals are never killed in The Last Girl: Wild Escape.
	pass

func _process(delta: float) -> void:
	if visual == null:
		set_process(false)
		return
	_fall_progress = minf(1.0, _fall_progress + delta * 3.4)
	visual.rotation.z = lerpf(0.0, PI * 0.48, _fall_progress)
	visual.position.y = lerpf(0.0, 0.14, _fall_progress)
	if _fall_progress >= 1.0:
		set_process(false)

func _pick_wander_target() -> Vector3:
	for _attempt in range(8):
		var off := Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(8.0, 26.0)
		var tx := clampf(home.x + off.x, -380.0, 380.0)
		var tz := clampf(home.z + off.y, -560.0, 74.0)
		if absf(tx) < 20.0 and tz > -32.0:
			tz = -36.0
		return Vector3(tx, home.y, tz)
	return home

func _play_clip(clip: StringName, rate := 1.0) -> void:
	if _anim == null or clip == &"" or not _anim.has_animation(clip):
		return
	if _active_clip != clip:
		_anim.play(clip, 0.22)
		_active_clip = clip
	_anim.speed_scale = rate

func _sample_ground_y(world_x: float, world_z: float, ground_world: World) -> float:
	if ground_world != null:
		return ground_world.surface_height(world_x, world_z)
	var space := get_world_3d().direct_space_state
	if space == null:
		return global_position.y
	var ray := PhysicsRayQueryParameters3D.create(Vector3(world_x, global_position.y + 1.8, world_z), Vector3(world_x, global_position.y - 2.4, world_z), Layers.WORLD, [get_rid()])
	var hit := space.intersect_ray(ray)
	return hit.position.y if not hit.is_empty() else global_position.y

func _align_to_terrain(delta: float, spd: float, ground_world: World) -> void:
	var cfg: Dictionary = SPECIES_DEFS.get(species, SPECIES_DEFS["deer"])
	var box_sz: Vector3 = cfg.get("hp_box", Vector3(0.5, 0.9, 1.1))
	var half_len := clampf(box_sz.z * 0.38, 0.22, 0.95)
	var half_w := clampf(box_sz.x * 0.36, 0.14, 0.45)
	var fwd := -global_basis.z
	fwd.y = 0.0
	fwd = fwd.normalized() if fwd.length_squared() > 0.001 else Vector3.FORWARD
	var right := global_basis.x
	right.y = 0.0
	right = right.normalized() if right.length_squared() > 0.001 else Vector3.RIGHT

	var h_c := _sample_ground_y(global_position.x, global_position.z, ground_world)
	var p_f := global_position + fwd * half_len
	var p_b := global_position - fwd * half_len
	var p_r := global_position + right * half_w
	var p_l := global_position - right * half_w
	var h_f := _sample_ground_y(p_f.x, p_f.z, ground_world)
	var h_b := _sample_ground_y(p_b.x, p_b.z, ground_world)
	var h_r := _sample_ground_y(p_r.x, p_r.z, ground_world)
	var h_l := _sample_ground_y(p_l.x, p_l.z, ground_world)

	# Keep the body seated cleanly on crests and dips without sinking or hovering over bumps.
	var stance_avg := (h_f + h_b + h_l + h_r) * 0.25
	var target_y := maxf(h_c, lerpf(h_c, stance_avg, 0.30))
	if global_position.y < h_c - 0.02:
		global_position.y = h_c + 0.01
		velocity.y = maxf(velocity.y, 0.0)
	elif not is_on_floor() and velocity.y <= 0.15 and global_position.y <= target_y + 0.55:
		var snap_rate := maxf(7.5, spd * 1.65)
		global_position.y = move_toward(global_position.y, target_y + 0.01, delta * snap_rate)
		if absf(global_position.y - (target_y + 0.01)) < 0.02:
			velocity.y = 0.0

	var max_pitch := deg_to_rad(32.0)
	var max_roll := deg_to_rad(22.0)
	var pitch := clampf(atan2(h_f - h_b, 2.0 * half_len), -max_pitch, max_pitch)
	var roll := clampf(atan2(h_l - h_r, 2.0 * half_w), -max_roll, max_roll)
	var target_basis := Basis.from_euler(Vector3(pitch, 0.0, roll)).orthonormalized()
	var blend := 1.0 - exp(-12.0 * delta)
	_terrain_basis = _terrain_basis.orthonormalized().slerp(target_basis, blend).orthonormalized()

func _update_procedural_motion(delta: float, spd: float) -> void:
	if visual == null:
		return
	if _anim != null:
		visual.position.y = 0.0
		visual.basis = _terrain_basis * Basis(Vector3.UP, _base_yaw)
		if spd > 0.22:
			if spd >= _run_threshold and _run_clip != &"":
				_play_clip(_run_clip, clampf(spd / maxf(_run_ref, 0.5), 0.72, 1.48))
			else:
				_play_clip(_walk_clip, clampf(spd / maxf(_walk_ref, 0.5), 0.62, 1.55))
		else:
			_play_clip(_idle_clip, 0.92)
		return
	if spd > 0.22:
		var gallop_t := clampf(spd / maxf(run_speed, 1.0), 0.18, 1.0)
		_gait_phase += delta * lerpf(5.8, 13.5, gallop_t)
		visual.position.y = absf(sin(_gait_phase)) * (0.04 + 0.11 * gallop_t)
		var gait_rot := Basis.from_euler(Vector3(sin(_gait_phase) * (0.04 + 0.07 * gallop_t), _base_yaw, cos(_gait_phase * 0.5) * 0.04))
		visual.basis = _terrain_basis * gait_rot
	else:
		_gait_phase += delta * 1.9
		visual.position.y = lerpf(visual.position.y, 0.0, minf(1.0, delta * 8.0))
		var yaw_off := sin(_gait_phase * 0.65) * 0.12
		visual.basis = _terrain_basis * Basis(Vector3.UP, _base_yaw + yaw_off)

func _get_tiger_mat() -> ShaderMaterial:
	if _tiger_mat == null:
		_tiger_mat = ShaderMaterial.new()
		_tiger_mat.shader = TIGER_COAT_SHADER
	return _tiger_mat

func _prepare_visual(node: Node, tint: Color, coat: Dictionary = {}, custom_mat: Material = null) -> void:
	if node is MeshInstance3D and node.mesh != null:
		var mi := node as MeshInstance3D
		mi.mesh = MESH_OPT.simplify_mesh(mi.mesh, 18000)
		mi.visibility_range_end = 85.0
		mi.visibility_range_end_margin = 12.0
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var ov_map := {}
		if custom_mat != null:
			for s in range(mi.mesh.get_surface_count()):
				mi.set_surface_override_material(s, custom_mat)
				ov_map[s] = custom_mat
		elif not coat.is_empty():
			for s in coat.keys():
				var idx := int(s)
				if idx >= 0 and idx < mi.mesh.get_surface_count():
					var src := mi.mesh.surface_get_material(idx) as StandardMaterial3D
					var mat := (src.duplicate() as StandardMaterial3D) if src != null else StandardMaterial3D.new()
					mat.albedo_color = coat[s]
					mat.roughness = maxf(0.86, mat.roughness)
					mi.set_surface_override_material(idx, mat)
					ov_map[idx] = mat
		elif tint != Color.WHITE and mi.mesh.get_surface_count() > 0:
			var src := mi.mesh.surface_get_material(0) as StandardMaterial3D
			if src != null:
				var tinted := src.duplicate() as StandardMaterial3D
				tinted.albedo_color = tinted.albedo_color * tint
				tinted.roughness = maxf(0.84, tinted.roughness)
				mi.set_surface_override_material(0, tinted)
				ov_map[0] = tinted
		_meshes.append(mi)
		_base_overrides.append(ov_map)
	for child in node.get_children():
		_prepare_visual(child, tint, coat, custom_mat)

func _apply_flash(active: bool) -> void:
	if active and _flash_mat == null:
		_flash_mat = StandardMaterial3D.new()
		_flash_mat.albedo_color = Color(0.86, 0.25, 0.20)
		_flash_mat.emission_enabled = true
		_flash_mat.emission = Color(0.48, 0.08, 0.06)
		_flash_mat.emission_energy_multiplier = 0.28
		_flash_mat.roughness = 0.85
	for i in range(_meshes.size()):
		var mi := _meshes[i]
		if not is_instance_valid(mi) or mi.mesh == null:
			continue
		var ov_map: Dictionary = _base_overrides[i]
		for s in range(mi.mesh.get_surface_count()):
			if active:
				mi.set_surface_override_material(s, _flash_mat)
			else:
				mi.set_surface_override_material(s, ov_map.get(s, null))

func _play_call(urgent := false) -> void:
	if _call_audio == null:
		return
	_call_cd = 5.5 if urgent else rng.randf_range(9.0, 16.0)
	_call_audio.pitch_scale = rng.randf_range(0.88, 1.10)
	_call_audio.play()

func _make_call_sample(sp: String) -> AudioStreamWAV:
	const SR := 16000
	var dur := 0.45 if sp == "tiger" else (0.55 if sp == "moose" else 0.34)
	var count := int(SR * dur)
	var bytes := PackedByteArray()
	bytes.resize(count * 2)
	var phase := 0.0
	var f0 := 96.0 if sp == "tiger" else (115.0 if sp == "moose" else 240.0)
	var f1 := 68.0 if sp == "tiger" else (142.0 if sp == "moose" else 340.0)
	for i in range(count):
		var t := float(i) / float(SR)
		var u := clampf(t / dur, 0.0, 1.0)
		var env := sin(PI * u) * exp(-t * 2.2)
		var freq := lerpf(f0, f1, u) + sin(t * 42.0) * (14.0 if sp == "tiger" else 4.0)
		phase += TAU * freq / float(SR)
		var rasp := sin(phase * 0.5) * 0.25 if sp == "tiger" else 0.0
		var wave := (sin(phase) * 0.62 + sin(phase * 2.0) * 0.26 + sin(phase * 3.0) * 0.14 + rasp) * env
		bytes.encode_s16(i * 2, int(clampf(wave, -1.0, 1.0) * 20000.0))
	var s := AudioStreamWAV.new()
	s.format = AudioStreamWAV.FORMAT_16_BITS
	s.mix_rate = SR
	s.data = bytes
	return s

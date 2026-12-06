class_name WildAnimal
extends CharacterBody3D
## Roaming forest wildlife rendered with realistic CC0 PBR 3D animal models
## (reindeer, moose, lynx, timber wolf, shepherd, raccoon).

signal died

const MESH_OPT := preload("res://core/mesh_opt.gd")
const SPECIES_DEFS := {
	"deer": {
		"model": "res://art/animals/Deer.glb",
		"scale": 0.36,
		"facing_yaw": PI,
		"radius": 0.44,
		"height": 1.46,
		"health": 2,
		"walk": 1.65,
		"run": 6.20,
		"hp_box": Vector3(0.60, 1.05, 1.42),
		"tint": Color.WHITE,
		"idle_clips": ["AnimalArmature|Idle", "AnimalArmature|Idle_2", "AnimalArmature|Eating"],
		"walk_clip": "AnimalArmature|Walk",
		"run_clip": "AnimalArmature|Gallop",
		"walk_ref": 1.65,
		"run_ref": 5.80,
		"run_threshold": 2.80,
	},
	"stag": {
		"model": "res://art/animals/Stag.glb",
		"scale": 0.38,
		"facing_yaw": PI,
		"radius": 0.52,
		"height": 2.05,
		"health": 3,
		"walk": 1.55,
		"run": 6.50,
		"hp_box": Vector3(0.75, 1.40, 1.85),
		"tint": Color.WHITE,
		"idle_clips": ["AnimalArmature|Idle", "AnimalArmature|Idle_2", "AnimalArmature|Eating"],
		"walk_clip": "AnimalArmature|Walk",
		"run_clip": "AnimalArmature|Gallop",
		"walk_ref": 1.55,
		"run_ref": 5.90,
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
		"model": "res://art/animals/fox.glb",
		"scale": 0.0096,
		"facing_yaw": PI,
		"radius": 0.30,
		"height": 0.78,
		"health": 2,
		"walk": 1.75,
		"run": 6.40,
		"hp_box": Vector3(0.42, 0.68, 1.00),
		"tint": Color(0.86, 0.78, 0.70),
		"idle_clips": ["Survey"],
		"walk_clip": "Walk",
		"run_clip": "Run",
		"walk_ref": 1.65,
		"run_ref": 4.90,
		"run_threshold": 2.60,
	},
	"fox": {
		"model": "res://art/animals/fox.glb",
		"scale": 0.0082,
		"facing_yaw": PI,
		"radius": 0.26,
		"height": 0.66,
		"health": 1,
		"walk": 1.65,
		"run": 5.90,
		"hp_box": Vector3(0.38, 0.58, 0.92),
		"tint": Color.WHITE,
		"idle_clips": ["Survey"],
		"walk_clip": "Walk",
		"run_clip": "Run",
		"walk_ref": 1.60,
		"run_ref": 4.80,
		"run_threshold": 2.50,
	},
	"stray": {
		"model": "res://art/animals/Husky.glb",
		"scale": 0.30,
		"facing_yaw": PI,
		"radius": 0.34,
		"height": 0.92,
		"health": 2,
		"walk": 1.80,
		"run": 6.20,
		"hp_box": Vector3(0.45, 0.76, 1.10),
		"tint": Color(1.0, 0.94, 0.86),
		"idle_clips": ["AnimalArmature|Idle", "AnimalArmature|Idle_2", "AnimalArmature|Eating"],
		"walk_clip": "AnimalArmature|Walk",
		"run_clip": "AnimalArmature|Gallop",
		"walk_ref": 1.75,
		"run_ref": 5.60,
		"run_threshold": 2.90,
	},
	"raccoon": {
		"model": "res://art/animals/fox.glb",
		"scale": 0.0064,
		"facing_yaw": PI,
		"radius": 0.24,
		"height": 0.48,
		"health": 1,
		"walk": 1.35,
		"run": 4.70,
		"hp_box": Vector3(0.34, 0.44, 0.56),
		"tint": Color(0.62, 0.60, 0.58),
		"idle_clips": ["Survey"],
		"walk_clip": "Walk",
		"run_clip": "Run",
		"walk_ref": 1.35,
		"run_ref": 4.20,
		"run_threshold": 2.20,
	},
}

static var _scene_cache: Dictionary = {}
static var _flash_mat: StandardMaterial3D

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
var _base_overrides: Array[Material] = []
var _hit_flash := 0.0
var _fall_progress := 0.0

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
	floor_snap_length = 0.45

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
		_prepare_visual(visual, cfg.tint)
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

	add_to_group("wildlife")

func step(delta: float, player_pos: Vector3, car_pos: Vector3, ground_world: World, player_sneaking := false) -> void:
	if dead:
		return
	if _hit_flash > 0.0:
		_hit_flash = maxf(0.0, _hit_flash - delta)
		if _hit_flash <= 0.0:
			_apply_flash(false)

	var dist_player := global_position.distance_to(player_pos)
	var dist_car := global_position.distance_to(car_pos) if car_pos != Vector3.INF else INF
	var threat := INF
	var threat_pos := player_pos
	var player_scare_dist := 4.8 if player_sneaking else 12.0
	if dist_player < player_scare_dist:
		threat = dist_player
		threat_pos = player_pos
	if dist_car < 17.5 and dist_car < threat:
		threat = dist_car
		threat_pos = car_pos
	if threat < INF:
		flee_timer = maxf(flee_timer, 4.0)
		var away := global_position - threat_pos
		away.y = 0.0
		if away.length_squared() > 0.01:
			flee_dir = away.normalized()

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
	elif pause_timer > 0.0:
		pause_timer -= delta
		if pause_timer <= 0.0:
			goal = _pick_wander_target()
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
		velocity.y = -0.02
	else:
		velocity.y -= 16.0 * delta
	move_and_slide()

	if ground_world != null:
		var floor_y := ground_world.surface_height(global_position.x, global_position.z)
		if global_position.y < floor_y - 0.15:
			global_position.y = floor_y + 0.02

	var ground_vel := Vector2(velocity.x, velocity.z)
	var spd := ground_vel.length()
	if spd > 0.16:
		rotation.y = lerp_angle(rotation.y, atan2(-ground_vel.x, -ground_vel.y), minf(delta * 7.5, 1.0))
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

func _update_procedural_motion(delta: float, spd: float) -> void:
	if visual == null:
		return
	if _anim != null:
		visual.position.y = 0.0
		visual.rotation = Vector3(0.0, _base_yaw, 0.0)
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
		visual.rotation.x = sin(_gait_phase) * (0.04 + 0.07 * gallop_t)
		visual.rotation.z = cos(_gait_phase * 0.5) * 0.04
		visual.rotation.y = _base_yaw
	else:
		_gait_phase += delta * 1.9
		visual.position.y = lerpf(visual.position.y, 0.0, minf(1.0, delta * 8.0))
		visual.rotation.x = lerpf(visual.rotation.x, 0.0, minf(1.0, delta * 8.0))
		visual.rotation.z = lerpf(visual.rotation.z, 0.0, minf(1.0, delta * 8.0))
		visual.rotation.y = _base_yaw + sin(_gait_phase * 0.65) * 0.12

func _prepare_visual(node: Node, tint: Color) -> void:
	if node is MeshInstance3D and node.mesh != null:
		var mi := node as MeshInstance3D
		mi.mesh = MESH_OPT.simplify_mesh(mi.mesh, 18000)
		mi.visibility_range_end = 85.0
		mi.visibility_range_end_margin = 12.0
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var ov: Material = null
		if tint != Color.WHITE and mi.mesh.get_surface_count() > 0:
			var src := mi.mesh.surface_get_material(0) as StandardMaterial3D
			if src != null:
				var tinted := src.duplicate() as StandardMaterial3D
				tinted.albedo_color = tinted.albedo_color * tint
				tinted.roughness = maxf(0.84, tinted.roughness)
				mi.set_surface_override_material(0, tinted)
				ov = tinted
		_meshes.append(mi)
		_base_overrides.append(ov)
	for child in node.get_children():
		_prepare_visual(child, tint)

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
		for s in range(mi.mesh.get_surface_count()):
			if active:
				mi.set_surface_override_material(s, _flash_mat)
			else:
				mi.set_surface_override_material(s, _base_overrides[i] if s == 0 else null)

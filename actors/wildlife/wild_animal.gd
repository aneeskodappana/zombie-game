class_name WildAnimal
extends CharacterBody3D
## Roaming forest wildlife (deer, stag, fox, wolf, stray dog).
## Reacts to nearby footsteps, vehicles, and gunshots, and can be hunted/shot.

signal died

const SPECIES_DEFS := {
	"deer": {
		"model": "res://art/animals/Deer.glb",
		"scale": 0.37,
		"radius": 0.42,
		"height": 1.35,
		"health": 2,
		"walk": 1.55,
		"run": 6.4,
		"hp_box": Vector3(0.55, 0.95, 1.35),
	},
	"stag": {
		"model": "res://art/animals/Stag.glb",
		"scale": 0.36,
		"radius": 0.46,
		"height": 1.55,
		"health": 3,
		"walk": 1.50,
		"run": 6.8,
		"hp_box": Vector3(0.62, 1.15, 1.48),
	},
	"wolf": {
		"model": "res://art/animals/Wolf.glb",
		"scale": 0.34,
		"radius": 0.34,
		"height": 0.92,
		"health": 2,
		"walk": 1.85,
		"run": 6.9,
		"hp_box": Vector3(0.45, 0.72, 1.25),
	},
	"fox": {
		"model": "res://art/animals/fox.glb",
		"scale": 0.0085,
		"radius": 0.25,
		"height": 0.62,
		"health": 1,
		"walk": 1.65,
		"run": 5.8,
		"hp_box": Vector3(0.36, 0.55, 0.92),
	},
	"stray": {
		"model": "res://art/animals/Husky.glb",
		"scale": 0.32,
		"radius": 0.30,
		"height": 0.85,
		"health": 2,
		"walk": 1.75,
		"run": 6.1,
		"hp_box": Vector3(0.42, 0.68, 1.12),
	},
}

var species := "deer"
var health: Health
var dead := false
var home := Vector3.ZERO
var goal := Vector3.ZERO
var visual: Node3D
var anim: AnimationPlayer
var hit_area: Area3D
var rng := RandomNumberGenerator.new()
var walk_speed := 1.6
var run_speed := 6.2
var flee_timer := 0.0
var flee_dir := Vector3.ZERO
var pause_timer := 0.0
var active_clip := &""
var _hit_mats: Array[Dictionary] = []
var _hit_flash := 0.0
var _fall_progress := 0.0

func _ready() -> void:
	set_process(false)
	rng.randomize()
	var cfg: Dictionary = SPECIES_DEFS.get(species, SPECIES_DEFS["deer"])
	walk_speed = cfg.walk * rng.randf_range(0.90, 1.12)
	run_speed = cfg.run * rng.randf_range(0.92, 1.10)
	home = global_position
	goal = _pick_wander_target()

	collision_layer = 0
	collision_mask = Layers.BLOCKING | Layers.FENCE | Layers.GATE
	floor_snap_length = 0.45

	health = Health.new()
	health.name = "Health"
	health.reset(cfg.health)
	health.died.connect(die)
	add_child(health)

	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = cfg.radius
	cap.height = maxf(cfg.radius * 2.1, cfg.height)
	col.shape = cap
	col.position.y = cap.height * 0.5
	add_child(col)

	hit_area = Area3D.new()
	hit_area.name = "AnimalHitbox"
	hit_area.collision_layer = Layers.ENEMY
	hit_area.collision_mask = 0
	hit_area.monitoring = false
	hit_area.monitorable = false
	var hb_col := CollisionShape3D.new()
	var hb_box := BoxShape3D.new()
	hb_box.size = cfg.hp_box
	hb_col.shape = hb_box
	hb_col.position.y = cfg.hp_box.y * 0.5
	hit_area.add_child(hb_col)
	add_child(hit_area)

	var ps := load(cfg.model) as PackedScene
	if ps != null:
		visual = ps.instantiate() as Node3D
		visual.scale = Vector3.ONE * cfg.scale
		visual.rotation.y = PI
		add_child(visual)
		_collect_materials(visual)
		var aps := visual.find_children("*", "AnimationPlayer", true, false)
		if not aps.is_empty():
			anim = aps[0] as AnimationPlayer
			for clip_name in anim.get_animation_list():
				if not ("Death" in String(clip_name)):
					anim.get_animation(clip_name).loop_mode = Animation.LOOP_LINEAR
	add_to_group("wildlife")

func step(delta: float, player_pos: Vector3, car_pos: Vector3, ground_world: World) -> void:
	if dead:
		return
	if _hit_flash > 0.0:
		_hit_flash = maxf(0.0, _hit_flash - delta)
		_apply_flash(_hit_flash / 0.16)

	var dist_player := global_position.distance_to(player_pos)
	var dist_car := global_position.distance_to(car_pos) if car_pos != Vector3.INF else INF
	var threat := INF
	var threat_pos := player_pos
	if dist_player < 11.5:
		threat = dist_player
		threat_pos = player_pos
	if dist_car < 16.0 and dist_car < threat:
		threat = dist_car
		threat_pos = car_pos
	if threat < INF:
		flee_timer = maxf(flee_timer, 3.8)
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
		# Steer away from perimeter fence and outer map borders cleanly.
		if global_position.z > -32.0 and absf(global_position.x) < 20.0:
			desired.z = -run_speed
		if absf(global_position.x) > 112.0:
			desired.x = -signf(global_position.x) * run_speed
		if global_position.z < -168.0:
			desired.z = run_speed
		elif global_position.z > 18.0:
			desired.z = -run_speed
	elif pause_timer > 0.0:
		pause_timer -= delta
		if pause_timer <= 0.0:
			goal = _pick_wander_target()
	else:
		var off := goal - global_position
		off.y = 0.0
		if off.length() < 1.2 or is_on_wall():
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
	if spd > 0.12:
		rotation.y = lerp_angle(rotation.y, atan2(-ground_vel.x, -ground_vel.y), minf(delta * 6.5, 1.0))
	_update_animation(spd)

func startle_from(source: Vector3, radius := 34.0) -> void:
	if dead:
		return
	if global_position.distance_to(source) <= radius:
		var away := global_position - source
		away.y = 0.0
		flee_dir = away.normalized() if away.length_squared() > 0.01 else Vector3(0, 0, -1)
		flee_timer = 4.6
		pause_timer = 0.0

func react_to_hit(shot_dir: Vector3) -> void:
	if dead:
		return
	_hit_flash = 0.16
	_apply_flash(1.0)
	var flat := Vector3(shot_dir.x, 0.0, shot_dir.z)
	if flat.length_squared() > 0.001:
		flee_dir = flat.normalized()
		velocity += flee_dir * 2.4
	flee_timer = 5.5
	pause_timer = 0.0

func die() -> void:
	if dead:
		return
	dead = true
	remove_from_group("wildlife")
	add_to_group("corpses")
	collision_layer = 0
	collision_mask = 0
	hit_area.collision_layer = 0
	velocity = Vector3.ZERO
	_hit_flash = 0.0
	_apply_flash(0.0)
	var death_clip := _pick_anim(["AnimalArmature|Death", "Death"])
	if anim != null and not death_clip.is_empty():
		anim.play(death_clip, 0.12)
		anim.speed_scale = 1.0
	else:
		set_process(true)
	get_tree().create_timer(55.0).timeout.connect(queue_free)
	died.emit()

func _process(delta: float) -> void:
	if visual == null:
		set_process(false)
		return
	_fall_progress = minf(1.0, _fall_progress + delta * 3.4)
	visual.rotation.z = lerpf(0.0, PI * 0.48, _fall_progress)
	visual.position.y = lerpf(0.0, 0.12, _fall_progress)
	if _fall_progress >= 1.0:
		set_process(false)

func _pick_wander_target() -> Vector3:
	for _attempt in range(8):
		var off := Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(5.0, 18.0)
		var tx := clampf(home.x + off.x, -110.0, 110.0)
		var tz := clampf(home.z + off.y, -165.0, 16.0)
		if absf(tx) < 20.0 and tz > -32.0:
			tz = -36.0
		return Vector3(tx, home.y, tz)
	return home

func _pick_anim(candidates: Array[String]) -> StringName:
	if anim == null:
		return &""
	for c in candidates:
		if anim.has_animation(StringName(c)):
			return StringName(c)
	return &""

func _update_animation(spd: float) -> void:
	if anim == null:
		return
	var target := &""
	var rate := 1.0
	if spd > walk_speed * 1.45:
		target = _pick_anim(["AnimalArmature|Gallop", "Run"])
		rate = clampf(spd / maxf(run_speed * 0.72, 1.0), 0.75, 1.45)
	elif spd > 0.25:
		target = _pick_anim(["AnimalArmature|Walk", "Walk"])
		rate = clampf(spd / maxf(walk_speed, 0.8), 0.65, 1.4)
	else:
		target = _pick_anim(["AnimalArmature|Eating", "AnimalArmature|Idle_2", "AnimalArmature|Idle", "Survey"])
	if not target.is_empty() and active_clip != target:
		anim.play(target, 0.18)
		active_clip = target
	anim.speed_scale = rate

func _collect_materials(node: Node) -> void:
	if node is MeshInstance3D and node.mesh != null:
		var mi := node as MeshInstance3D
		for i in range(mi.mesh.get_surface_count()):
			var src := mi.mesh.surface_get_material(i) as StandardMaterial3D
			if src == null:
				continue
			var dup := src.duplicate() as StandardMaterial3D
			dup.albedo_color = dup.albedo_color * Color(0.84, 0.84, 0.84)
			dup.roughness = maxf(0.82, dup.roughness)
			mi.set_surface_override_material(i, dup)
			_hit_mats.append({
				"mat": dup,
				"albedo": dup.albedo_color,
				"em_on": dup.emission_enabled,
				"em": dup.emission,
				"energy": dup.emission_energy_multiplier,
			})
	for child in node.get_children():
		_collect_materials(child)

func _apply_flash(weight: float) -> void:
	var t := clampf(weight, 0.0, 1.0)
	for entry in _hit_mats:
		var m: StandardMaterial3D = entry.mat
		if t > 0.01:
			m.emission_enabled = true
			m.emission = Color(0.45, 0.06, 0.05)
			m.emission_energy_multiplier = 0.22 * t
			m.albedo_color = Color(entry.albedo).lerp(Color(0.82, 0.22, 0.18), t * 0.35)
		else:
			m.emission_enabled = entry.em_on
			m.emission = entry.em
			m.emission_energy_multiplier = entry.energy
			m.albedo_color = entry.albedo

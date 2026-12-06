class_name GameSession
extends Node3D
## Runs one play session: loads a World scene, places the player, car and dog,
## and handles weapons, enemies and the survival clock. World-specific content
## (stations, objectives, gates, spawn spots) lives in the World, not here.

const FEEDBACK := preload("res://game/combat_feedback.gd")
const MESH_OPT := preload("res://core/mesh_opt.gd")
const FIRE_FX := preload("res://core/fire_fx.gd")
const DECOY_SCENE := preload("res://game/decoy_projectile.gd")
const ROSTER_SCRIPT := preload("res://core/companion_roster.gd")
const INVESTIGATION_SCRIPT := preload("res://core/investigation_manager.gd")
const RESCUE_ANIMAL_SCRIPT := preload("res://actors/wildlife/rescue_animal.gd")
const HUMAN_ALLY_SCRIPT := preload("res://actors/companion/human_ally.gd")
const SAVE_MANAGER := preload("res://core/save_manager.gd")

## The world to play. Swap this for another world scene to change levels.
@export var world_scene: PackedScene = preload("res://worlds/blackpine/blackpine.tscn")
@export var weapons: Array[WeaponData] = [
	preload("res://items/data/sidearm.tres"),
	preload("res://items/data/revolver.tres"),
	preload("res://items/data/sniper.tres"),
	preload("res://items/data/crossbow.tres"),
]
@export var spawn_vehicle := true
@export var spawn_companion := true
## Max distance to use a station.
@export var interact_range := 2.85

@onready var eli: Player = $Eli

var world: World
var rules: SurvivalRules
var roster: RefCounted
var investigation: RefCounted
var guide := false
var down := false
var mouse_released := false
var fire_pending := false
var decoys := 4
var solar_upgraded := false
var sanctuary_upgraded := false
var photo_flash := 0.0
var in_cover := false
var stealth_state := "QUIET"
var _sanctuary_heal_cd := 0.0
var zombies: Array[Enemy] = []
var spawned_day := -1
var creature_spawn_time := 0.0
var session_elapsed := 0.0
var _initial_distant_spawned := false
var hit_timer := 0.0
var outdoors := false
var eligible: StringName = &""
var sky_update := 0.0
var noise_time := 0.0
var threat_distance := INF
var heartbeat := 0.0
var hit_feedback := 0.0
var hit_kind := 0
var practice_hits := 0
var shots_fired := 0
var weapon_slot := 0
var weapon_ammo: Array[Vector2i] = []
var infected_downed := 0
var feedback: Node3D
var cruiser: Cruiser
var dog: Companion
var ally: Node3D
var current_world_path := "res://worlds/blackpine/blackpine.tscn"
var _stealth_target: Enemy = null

func _ready() -> void:
	if world_scene != null and not world_scene.resource_path.is_empty():
		current_world_path = world_scene.resource_path
	world = world_scene.instantiate() as World
	world.name = "World"
	add_child(world)
	move_child(world, 0)
	get_window().title = "The Last Girl: Wild Escape — %s" % world.display_name
	rules = SurvivalRules.new(world.survival if world.survival != null else SurvivalConfig.new())
	rules.survivor = eli
	roster = ROSTER_SCRIPT.new()
	investigation = INVESTIGATION_SCRIPT.new()
	if has_node("HUD") and $HUD.has_method("attach_overlays"):
		$HUD.attach_overlays(self)
	creature_spawn_time = 4.0
	_place(eli, world.marker(^"PlayerStart"))
	eli.spawn_point = eli.global_position
	eli.equipped = true
	for weapon in weapons:
		weapon_ammo.append(Vector2i(weapon.magazine, weapon.starting_reserve))
	_equip_slot(0)
	feedback = FEEDBACK.new()
	add_child(feedback)
	var vehicle_start := world.marker(^"VehicleStart")
	if spawn_vehicle and vehicle_start != null:
		cruiser = Cruiser.new()
		cruiser.name = "StreetCruiser"
		cruiser.transform = vehicle_start.global_transform
		cruiser.position.y = world.surface_height(cruiser.position.x, cruiser.position.z) + 0.08
		add_child(cruiser)
		cruiser.struck_infected.connect(_cruiser_hit)
		cruiser.vehicle_destroyed.connect(_on_cruiser_destroyed)
	if spawn_companion:
		dog = Companion.new()
		dog.name = "Companion"
		_place(dog, world.marker(^"CompanionStart"))
		add_child(dog)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	for list in [world.wave_enemies, world.roaming_enemies]:
		for kind in list:
			if kind != null and kind.model != null:
				var preview: Node = kind.model.instantiate()
				MESH_OPT.simplify_scene_meshes(preview, 22000)
				preview.free()

func _place(node: Node3D, at: Node3D) -> void:
	if at != null:
		node.global_transform = at.global_transform

func driving() -> bool:
	return cruiser != null and cruiser.occupied

func ui_modal_open() -> bool:
	return has_node("HUD") and $HUD.has_method("is_modal_open") and $HUD.is_modal_open()

func blocked() -> bool:
	return down or guide or mouse_released or eli.face_camera.current or ui_modal_open()

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and is_node_ready():
		mouse_released = true
		fire_pending = false
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _input(event: InputEvent) -> void:
	if event.is_action_pressed("fullscreen") and DisplayServer.get_name() != "headless":
		var is_fullscreen := DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED if is_fullscreen else DisplayServer.WINDOW_MODE_FULLSCREEN)
	elif event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_F5:
		rules.say(SAVE_MANAGER.save_game(self))
		get_viewport().set_input_as_handled()
	elif event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_F9:
		rules.say(SAVE_MANAGER.load_game(self))
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("journal") and not down and not guide and not eli.face_camera.current:
		if has_node("HUD") and $HUD.has_method("toggle_journal"):
			$HUD.toggle_journal()
		fire_pending = false
		get_viewport().set_input_as_handled()
	elif ui_modal_open():
		if event.is_action_pressed("release_mouse") and has_node("HUD") and $HUD.has_method("close_modals"):
			$HUD.close_modals()
			get_viewport().set_input_as_handled()
		return
	elif not driving() and not down and not guide and event.is_action_pressed("face_inspect"):
		eli.set_face_view(not eli.face_camera.current)
		mouse_released = false
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		fire_pending = false
		get_viewport().set_input_as_handled()
	elif not driving() and not down and not guide and not mouse_released and not eli.face_camera.current and event.is_action_pressed("vehicle_view"):
		eli.toggle_first_person()
		rules.say("First-person view." if eli.first_person else "Third-person view.")
		get_viewport().set_input_as_handled()
	elif is_node_ready() and eli.face_camera.current:
		if event.is_action_pressed("change_character"):
			eli.next_character()
			get_viewport().set_input_as_handled()
		elif event.is_action_pressed("release_mouse") or (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT):
			eli.set_face_view(false)
			mouse_released = true
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		elif event is InputEventMouseButton and event.pressed and mouse_released:
			mouse_released = false
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		return
	elif event.is_action_pressed("map"):
		guide = not guide
		mouse_released = guide
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if guide or down else Input.MOUSE_MODE_CAPTURED
	elif mouse_released and not guide and not down and event.is_action_pressed("change_character"):
		eli.next_character()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("release_mouse"):
		guide = false
		mouse_released = true
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif driving() and not blocked():
		if event.is_action_pressed("vehicle_view"):
			cruiser.toggle_view()
			get_viewport().set_input_as_handled()
		elif event is InputEventMouseMotion:
			cruiser.look(event.relative)
			get_viewport().set_input_as_handled()

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		if down or guide or eli.face_camera.current or ui_modal_open():
			return
		if mouse_released:
			mouse_released = false
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		else:
			fire_pending = true
		get_viewport().set_input_as_handled()

func _physics_process(delta: float) -> void:
	if down:
		if Input.is_action_just_pressed("restart"):
			get_tree().reload_current_scene()
		return
	if blocked():
		fire_pending = false
		return
	world.step(delta)
	if Input.is_action_just_pressed("gate"):
		var message := world.handle_action(self, eli.global_position)
		if not message.is_empty():
			rules.say(message)
	var request_fire := fire_pending
	fire_pending = false
	hit_feedback = maxf(0.0, hit_feedback - delta)
	hit_timer = maxf(0.0, hit_timer - delta)
	photo_flash = maxf(0.0, photo_flash - delta * 2.8)
	var game_min_dt := delta * rules.clock_rate()
	rules.medic_bonus = 1.25 if (roster.ally_contacted and roster.ally_role == "Medic") else 1.0
	rules.advance_clock(game_min_dt)
	roster.step(delta, game_min_dt)
	if sanctuary_upgraded:
		_sanctuary_heal_cd -= delta
		if _sanctuary_heal_cd <= 0.0:
			_sanctuary_heal_cd = 10.0
			for cid in roster.animals:
				var a: Dictionary = roster.animals[cid]
				if a.rescued:
					a.happiness = minf(100.0, float(a.happiness) + 1.5)
	if roster.ally_contacted and roster.ally_role == "Mechanic" and is_instance_valid(cruiser) and not cruiser.destroyed and not driving() and cruiser.global_position.z > -32.0:
		cruiser.hull_health = minf(100.0, cruiser.hull_health + delta * 1.4)
	noise_time = maxf(0, noise_time - delta)
	world.set_time_of_day(rules.minutes)
	rules.notice_time = maxf(0, rules.notice_time - delta)
	rules.cooldown = maxf(0, rules.cooldown - delta)
	if rules.reloading > 0:
		rules.reloading -= delta
		if rules.reloading <= 0:
			rules._finish_reload()
	if eli.torch:
		var drain_mult := 0.65 if solar_upgraded else 1.0
		rules.torch_charge = maxf(0, rules.torch_charge - delta * rules.config.torch_drain * drain_mult)
		if rules.torch_charge <= 0:
			eli.torch = false
			rules.say("Torch empty. Recharge at the dock once daylight returns.")
	outdoors = world.is_outdoors(eli.global_position)
	in_cover = world.is_in_cover(eli.global_position)
	if driving():
		_drive(delta)
		return
	if is_instance_valid(dog) and not dog.dead:
		if Input.is_action_just_pressed("dog_command"):
			dog.waiting = not dog.waiting
			rules.say("Scout is waiting." if dog.waiting else "Scout is following.")
		dog.follow(delta, eli.global_position)
		if dog.detect_threats(zombies, roster.threat_sense_bonus()):
			rules.say("Scout growls softly — infected nearby (%dm)!" % int(round(dog.nearest_threat_dist)))
	if is_instance_valid(ally):
		ally.call("step", delta, eli.global_position, zombies, feedback, false)
	_update_interaction()
	if Input.is_action_just_pressed("interact") and not eligible.is_empty():
		if eligible == &"cruiser":
			_enter_cruiser()
			return
		elif eligible == &"human_ally_care":
			interact_human_ally()
		elif eligible == &"stealth_takedown":
			_perform_stealth_takedown()
		elif not world.try_interact(eligible, self):
			rules.interact(eligible)
	if Input.is_action_just_pressed("torch"):
		if rules.torch_charge > 0:
			eli.torch = not eli.torch
		else:
			rules.say("Torch empty. Visit the torch dock.")
	if Input.is_action_just_pressed("uv_light"):
		if rules.torch_charge > 0:
			eli.toggle_uv_mode()
			rules.say("UV Blacklight ON — scan for hidden markings." if eli.uv_mode else "Standard Flashlight mode.")
		else:
			rules.say("Torch empty. Visit the torch dock.")
	if Input.is_action_just_pressed("decoy"):
		_throw_decoy()
	if Input.is_action_just_pressed("companion_ability"):
		_trigger_companion_ability()
	if Input.is_action_just_pressed("photo"):
		_take_field_photo()
	for slot in range(weapons.size()):
		if Input.is_action_just_pressed("weapon_%d" % (slot + 1)):
			_select_weapon(slot)
	if Input.is_action_just_pressed("reload"):
		var before: float = rules.reloading
		rules._start_reload()
		if before <= 0.0 and rules.reloading > 0 and DisplayServer.get_name() != "headless":
			feedback.reload.play()
	if request_fire:
		_fire()
	if Input.is_action_just_pressed("wait_sun") and eligible == &"charger":
		_skip_to_sun()
	_update_patrol(delta)

func _process(delta: float) -> void:
	if driving():
		eli.actor.drive_pose(cruiser.driver_frame(), cruiser.driver_wheel(), cruiser.steering_pose, delta)
		if is_instance_valid(dog) and not dog.dead and dog.riding:
			dog.ride(cruiser.passenger_frame())

func _drive(delta: float) -> void:
	var steering := Input.get_axis("walk_left", "walk_right")
	var throttle := Input.get_axis("walk_down", "walk_up")
	var handbrake := Input.is_action_pressed("jump") or Input.is_key_pressed(KEY_SPACE)
	cruiser.drive(delta, steering, throttle, handbrake)
	eli.global_position = cruiser.seat_position()
	eli.rotation.y = cruiser.rotation.y
	if is_instance_valid(dog) and not dog.dead and not dog.riding:
		dog.follow(delta, eli.global_position)
	if is_instance_valid(ally):
		ally.call("step", delta, eli.global_position, zombies, feedback, true)
	if Input.is_action_just_pressed("torch"):
		rules.say(cruiser.cycle_headlights())
	if Input.is_action_just_pressed("interact"):
		_exit_cruiser()
	_update_patrol(delta)

func _skip_to_sun() -> void:
	var config := rules.config
	if not rules.daylight():
		rules.advance_clock(fposmod(config.dawn - rules.minutes, 1440.0))
		rules.say("Daybreak. The panels are charging. Output peaks at 11:40.")
	elif not rules.peak():
		rules.advance_clock(fposmod(config.peak_start - rules.minutes, 1440.0))
		rules.say("The clouds thin. The 50-minute peak window is open.")
	else:
		rules.say("The peak window is already open.")
	sky_update = 0.0

# --- Weapons -----------------------------------------------------------------

func current_weapon() -> WeaponData:
	return weapons[weapon_slot]

func weapon_name() -> String:
	return current_weapon().display_name

func _equip_slot(slot: int) -> void:
	weapon_slot = slot
	var weapon := current_weapon()
	rules.ammo_capacity = weapon.magazine
	rules.reload_seconds = weapon.reload_seconds
	rules.loaded = weapon_ammo[slot].x
	rules.reserve = weapon_ammo[slot].y
	eli.reset_scope_zoom()
	eli.actor.use_weapon_kind(weapon.uses_revolver_model, weapon.uses_sniper_model, weapon.uses_crossbow_model)

func weapon_reserve(slot: int) -> int:
	if slot == weapon_slot:
		return rules.reserve
	return weapon_ammo[slot].y if slot >= 0 and slot < weapon_ammo.size() else 0

func add_weapon_reserve(slot: int, amount: int) -> void:
	if slot == weapon_slot:
		rules.reserve += amount
	elif slot >= 0 and slot < weapon_ammo.size():
		weapon_ammo[slot].y += amount

func _select_weapon(slot: int) -> void:
	if slot == weapon_slot:
		return
	if rules.reloading > 0.0:
		rules.say("Finish reloading before switching weapons.")
		return
	weapon_ammo[weapon_slot] = Vector2i(rules.loaded, rules.reserve)
	_equip_slot(slot)
	rules.say(current_weapon().pickup_message)

func _fire() -> void:
	if not eli.equipped:
		rules.say("The sidearm is in the workshop supply locker.")
		return
	if rules.cooldown > 0 or rules.reloading > 0:
		return
	var weapon := current_weapon()
	rules.cooldown = weapon.cooldown
	if rules.loaded <= 0:
		if DisplayServer.get_name() != "headless":
			feedback.dry.play()
		rules.say("Empty. R to reload." if rules.reserve > 0 else "No ammunition left.")
		return
	rules.loaded -= 1
	shots_fired += 1
	noise_time = weapon.noise_seconds
	var camera: Camera3D = eli.camera
	var center := camera.get_viewport().get_visible_rect().size * 0.5
	var eye := camera.project_ray_origin(center)
	var forward := camera.project_ray_normal(center)
	var far_point := eye + forward * weapon.range_m
	# Compassionate survival rule: never allow firing directly at any animal.
	var animal_check := _animal_ray(eye, far_point)
	if not animal_check.is_empty():
		rules.loaded += 1
		shots_fired -= 1
		noise_time = 0.0
		rules.say("Friendly fire disabled — animals are never targets.")
		return
	var aim_hit := _shot_ray(eye, far_point, Layers.SHOTS)
	if aim_hit.is_empty():
		var assisted := _target_near_crosshair(camera, center, eye, weapon.range_m)
		if not assisted.is_empty():
			aim_hit = assisted
	var aim_at: Vector3 = aim_hit.position if not aim_hit.is_empty() else far_point
	var muzzle: Vector3 = eli.muzzle_position()
	eli.fire_flash()
	if not weapon.quiet:
		world.alert_wildlife(eli.global_position, 38.0)
	var revolver := weapon.uses_revolver_model
	var sniper := weapon.uses_sniper_model
	var guard := _shot_ray(eli.eyes.global_position, muzzle, Layers.SOLID | Layers.BARS)
	if not guard.is_empty():
		feedback.fired(eli.eyes.global_position, guard.position, revolver, sniper)
		feedback.impact(guard.position, guard.normal, false)
		return
	var obstruction := _shot_ray(muzzle, aim_at, Layers.SOLID | Layers.BARS)
	if not obstruction.is_empty() and muzzle.distance_to(obstruction.position) < muzzle.distance_to(aim_at) - 0.044:
		aim_hit = obstruction
		aim_at = obstruction.position
	feedback.fired(muzzle, aim_at, revolver, sniper)
	if not aim_hit.is_empty():
		_apply_bullet_hit(aim_hit, weapon.damage, weapon.uses_crossbow_model)

func _animal_ray(from: Vector3, to: Vector3) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(from, to, Layers.ANIMAL, [eli.get_rid()])
	query.hit_from_inside = true
	query.collide_with_areas = true
	return get_world_3d().direct_space_state.intersect_ray(query)

func _shot_ray(from: Vector3, to: Vector3, mask: int) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(from, to, mask, [eli.get_rid()])
	query.hit_from_inside = true
	query.collide_with_areas = (mask & Layers.ENEMY) != 0
	return get_world_3d().direct_space_state.intersect_ray(query)

## Small aim assist: a few rays around the crosshair that only count if they hit an enemy.
func _target_near_crosshair(camera: Camera3D, center: Vector2, origin: Vector3, reach: float) -> Dictionary:
	var tolerance := camera.get_viewport().get_visible_rect().size.y * 0.014
	for direction in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT, Vector2(0.707, -0.707), Vector2(-0.707, -0.707)]:
		var ray := camera.project_ray_normal(center + direction * tolerance)
		var candidate := _shot_ray(origin, origin + ray * reach, Layers.SHOTS)
		if not candidate.is_empty() and _infected_hit(candidate.collider) != null:
			return candidate
	return {}

func _apply_bullet_hit(hit: Dictionary, damage: int, is_bolt := false) -> void:
	var collider: Node3D = hit.collider
	var walker := _infected_hit(collider)
	if walker != null:
		var headshot := walker.is_headshot(hit.position, collider)
		var dealt := walker.health.current if headshot else damage
		var will_die := dealt >= walker.health.current
		hit_feedback = 0.28 if (headshot or will_die) else 0.20
		hit_kind = 2 if (headshot or will_die) else 1
		var hit_pos: Vector3 = hit.position
		var bullet_dir: Vector3 = (hit_pos - eli.eyes.global_position).normalized()
		walker.react_to_hit(hit_pos, bullet_dir, headshot, will_die)
		_damage_infected(walker, dealt, hit_pos, hit.normal, false, headshot)
		if is_bolt and will_die and randf() < 0.70:
			rules.reserve += 1
			rules.say("Silent hit — crossbow bolt recovered.")
	elif _corpse_hit(collider) != null:
		var corpse := _corpse_hit(collider)
		var hit_pos: Vector3 = hit.position
		var bullet_dir: Vector3 = (hit_pos - eli.eyes.global_position).normalized()
		corpse.react_to_corpse_shot(hit_pos, bullet_dir, 1.4 if damage >= 2 else 1.0)
		feedback.blood(hit_pos, hit.normal, false, false)
	else:
		var steel_target := collider.is_in_group("practice_target")
		var steel_surface := steel_target or collider.is_in_group("steel_surface")
		feedback.impact(hit.position, hit.normal, steel_surface)
		if steel_target:
			practice_hits += 1
			hit_feedback = 0.2
			hit_kind = 1
		elif is_bolt and randf() < 0.50:
			rules.reserve += 1

func _infected_hit(collider: Node3D) -> Enemy:
	var body := collider.get_parent() if collider is Area3D else collider
	return body as Enemy if body is Enemy and body.is_in_group("wanderers") else null

func _corpse_hit(collider: Node3D) -> Enemy:
	var body := collider.get_parent() if collider is Area3D else collider
	return body as Enemy if body is Enemy and body.is_in_group("corpses") else null

func _cruiser_hit(walker: Node3D, at: Vector3, direction: Vector3, impact_speed: float) -> void:
	if not walker is Enemy:
		return
	walker.knock_down(direction)
	_damage_infected(walker, 2 if impact_speed >= 6.6 else 1, at, direction, true)

func _damage_infected(walker: Enemy, amount: int, at: Vector3, direction: Vector3, vehicle := false, headshot := false) -> void:
	if not walker.is_in_group("wanderers"):
		return
	feedback.blood(at, direction, vehicle, headshot)
	walker.health.damage(amount, at, direction)
	if not walker.health.is_dead():
		return
	infected_downed += 1
	zombies.erase(walker)
	feedback.blood_stain(walker.global_position + walker.global_basis.z * 0.38 + Vector3.UP * 0.22, 1.35 if headshot else 1.1)
	rules.say("Headshot." if headshot else "Infected down.")

# --- Interaction and vehicle -------------------------------------------------

func _update_interaction() -> void:
	var from: Vector3 = eli.eyes.global_position
	var body_pos: Vector3 = eli.global_position
	var forward: Vector3 = -eli.camera.global_basis.z
	var flat_forward := Vector3(forward.x, 0.0, forward.z)
	if flat_forward.length_squared() > 0.0001:
		flat_forward = flat_forward.normalized()
	else:
		flat_forward = -eli.global_basis.z
	eligible = &""
	var best_score := INF
	var points := world.interaction_points()
	points.merge(world.dynamic_points(self), true)
	if world.is_outdoors(body_pos) and cruiser != null and not cruiser.destroyed:
		points[&"cruiser"] = cruiser.closest_entry_point(from)
	if is_instance_valid(ally) and not driving():
		points[&"human_ally_care"] = ally.global_position + Vector3.UP * 1.1
	for station in points:
		var at: Vector3 = points[station]
		var offset := at - from
		var distance := offset.length()
		var flat_off := Vector3(at.x - body_pos.x, 0.0, at.z - body_pos.z)
		var flat_dist := flat_off.length()
		var max_reach := 2.6 if station == &"cruiser" else interact_range
		if station != &"cruiser" and distance > max_reach and flat_dist > max_reach * 0.90:
			continue
		if station == &"cruiser" and flat_dist > max_reach:
			continue
		if absf(at.y - body_pos.y) > 2.5:
			continue
		var dir3 := offset / maxf(distance, 0.001)
		var dir2 := flat_off / maxf(flat_dist, 0.001)
		var aim_dot := maxf(forward.dot(dir3), flat_forward.dot(dir2))
		var touching: bool = flat_dist <= 1.15 or (station == &"cruiser" and flat_dist <= 1.35)
		var very_close: bool = flat_dist <= 1.65 or (station == &"cruiser" and flat_dist <= 1.95)
		var min_dot := -1.0 if touching else (-0.35 if very_close else 0.05)
		if aim_dot < min_dot:
			continue
		var query := PhysicsRayQueryParameters3D.create(from, at, Layers.SOLID)
		var excl: Array[RID] = [eli.get_rid()]
		if cruiser != null:
			excl.append(cruiser.get_rid())
		query.exclude = excl
		var obstruction := get_world_3d().direct_space_state.intersect_ray(query)
		if not obstruction.is_empty() and from.distance_to(obstruction.position) < distance - 0.30:
			continue
		var score := flat_dist - aim_dot * 0.45
		if score < best_score:
			best_score = score
			eligible = station
	rules.nearest = eligible
	_stealth_target = null
	if eligible.is_empty() and not driving() and Input.is_action_pressed("sneak"):
		_stealth_target = _find_stealth_takedown_target()
		if _stealth_target != null:
			eligible = &"stealth_takedown"

func prompt() -> String:
	var action := world.action_prompt(eli.global_position)
	var interact_txt := ""
	if driving():
		interact_txt = "F  Headlights     V  Cockpit     E  Get out" if absf(cruiser.speed) < 0.5 else "F  Headlights     V  Cockpit"
	elif eligible == &"cruiser":
		interact_txt = "E  Drive the cruiser"
	elif eligible == &"human_ally_care" and is_instance_valid(ally):
		interact_txt = str(ally.call("action_prompt"))
	elif eligible == &"stealth_takedown":
		interact_txt = "E  Silent Takedown"
	else:
		var special := world.prompt_for(eligible, self)
		interact_txt = special if not special.is_empty() else rules.prompt()
	if not action.is_empty() and not interact_txt.is_empty():
		return "%s     %s" % [action, interact_txt]
	return action if not action.is_empty() else interact_txt

func _enter_cruiser() -> void:
	eli.set_seated(true)
	eli.global_position = cruiser.seat_position()
	eli.reset_physics_interpolation()
	cruiser.set_occupied(true)
	eli.actor.drive_pose(cruiser.driver_frame(), cruiser.driver_wheel(), cruiser.steering_pose, 0.0)
	eli.actor.reset_physics_interpolation()
	if is_instance_valid(dog) and not dog.dead and not dog.waiting:
		dog.ride(cruiser.passenger_frame())
		dog.reset_physics_interpolation()
	rules.say("Move the mouse to look around. Press V for cockpit view.")

func _exit_cruiser() -> void:
	if absf(cruiser.speed) >= 0.5:
		rules.say("Brake before getting out.")
		return
	var exit_point := cruiser.exit_position(eli.get_node("Body"), eli.get_rid())
	if exit_point == Vector3.INF:
		rules.say("The doors are blocked. Move the cruiser before getting out.")
		return
	cruiser.set_occupied(false)
	eli.global_position = exit_point
	eli.rotation.y = cruiser.rotation.y
	eli.reset_physics_interpolation()
	eli.set_seated(false)
	if is_instance_valid(dog) and not dog.dead:
		dog.leave_vehicle(cruiser.to_global(Vector3(1.63, 0.0, 0.55)), exit_point)
		dog.reset_physics_interpolation()

func _force_exit_destroyed_cruiser() -> void:
	var exit_point := cruiser.exit_position(eli.get_node("Body"), eli.get_rid())
	if exit_point == Vector3.INF:
		exit_point = cruiser.global_position + cruiser.global_basis.x * 2.1 + Vector3.UP * 0.25
	cruiser.set_occupied(false)
	eli.global_position = exit_point
	eli.rotation.y = cruiser.rotation.y
	eli.reset_physics_interpolation()
	eli.set_seated(false)
	if is_instance_valid(dog) and not dog.dead:
		dog.leave_vehicle(cruiser.to_global(Vector3(1.63, 0.0, 0.55)), exit_point)
		dog.reset_physics_interpolation()

func _damage_player(amount: float, notice := "") -> void:
	rules.health = maxf(0.0, rules.health - amount)
	eli.hurt = maxf(eli.hurt, 0.30)
	if rules.health <= 0.0:
		down = true
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif not notice.is_empty():
		rules.say(notice)

func _on_cruiser_destroyed(at: Vector3) -> void:
	if driving():
		_force_exit_destroyed_cruiser()
		_damage_player(35.0, "The cruiser exploded!")
	for walker in zombies.duplicate():
		if not is_instance_valid(walker):
			continue
		var d: float = (walker as Node3D).global_position.distance_to(at)
		if d <= 4.5:
			walker.ignite(6.0, true)
			var push_dir: Vector3 = (walker as Node3D).global_position - at
			push_dir.y = 0.0
			walker.knock_down(push_dir.normalized() if push_dir.length_squared() > 0.01 else Vector3.FORWARD)
			_damage_infected(walker, 2, walker.global_position + Vector3.UP * 0.8, Vector3.UP, true)
	feedback.impact(at + Vector3.UP * 0.9, Vector3.UP, true)

func _on_enemy_died(walker: Enemy) -> void:
	zombies.erase(walker)

# --- Enemies -----------------------------------------------------------------

func _alive(kind: EnemyData) -> bool:
	for walker in zombies:
		if walker.data == kind:
			return true
	return false

func _update_patrol(delta: float) -> void:
	threat_distance = INF
	heartbeat = maxf(0.0, heartbeat - delta)
	session_elapsed += delta
	var outdoors_now: bool = world.is_outdoors(eli.global_position)
	var exposed: bool = world.is_exposed(eli.global_position) or (outdoors_now and world.is_gate_open())
	if outdoors_now and not _initial_distant_spawned:
		_initial_distant_spawned = true
		for _i in range(2):
			_spawn_distant_enemy()
	if exposed and spawned_day != rules.day:
		spawned_day = rules.day
		var sites := world.wave_sites()
		for index in range(mini(sites.size(), world.wave_enemies.size())):
			var enemy_idx := (index + maxi(0, rules.day - 1) * sites.size()) % world.wave_enemies.size()
			var kind: EnemyData = world.wave_enemies[enemy_idx]
			if _alive(kind):
				continue
			var site: Vector3 = sites[index]
			var spawn := site + Vector3(randf_range(-0.65, 0.65), 0, randf_range(-0.65, 0.65))
			spawn.y = world.surface_height(spawn.x, spawn.z) + 0.035
			_spawn_enemy(kind, spawn)
		if not world.wave_message.is_empty():
			rules.say(world.wave_message)
	if outdoors_now:
		_update_roaming_spawns(delta)
	var sneaking := not driving() and Input.is_action_pressed("sneak")
	var elevated_sneak := sneaking and world.on_watchtower(eli.global_position)
	var noisy: bool = driving() or (noise_time > 0.0 and not elevated_sneak) or (eli.running and not sneaking)
	var torch_on: bool = eli.torch and not driving()
	var sight_mult: float = roster.stealth_sight_multiplier() * (0.55 if (sneaking and in_cover) else (0.78 if in_cover else 1.0))
	var storm_hearing := 0.72 if weather_label() == "STORM" else 1.0
	var hearing_mult: float = roster.hearing_deterrent_multiplier() * storm_hearing
	var is_night := not rules.daylight()
	if not exposed:
		stealth_state = "SHELTER"
	elif noisy:
		stealth_state = "LOUD"
	elif sneaking and in_cover:
		stealth_state = "HIDDEN"
	elif sneaking:
		stealth_state = "QUIET"
	else:
		stealth_state = "EXPOSED"
	if outdoors_now and not driving() and FIRE_FX.in_fire_source(eli, 0.15):
		_damage_player(14.0 * delta)
	for walker in zombies.duplicate():
		if not is_instance_valid(walker):
			continue
		var siege_point: Vector3 = Vector3.INF if exposed else world.fence_approach_point(eli.global_position, walker.bias)
		var landed: bool = walker.step(delta, eli.global_position, exposed, noisy, torch_on, sneaking, siege_point, cruiser, sight_mult, is_night, hearing_mult)
		if exposed and walker.alert:
			threat_distance = minf(threat_distance, walker.position.distance_to(eli.position))
		if landed and hit_timer <= 0.0:
			hit_timer = rules.config.hit_protection_seconds
			_damage_player(walker.data.damage, "You were hit. Run for the hatch.")
	if threat_distance < 10.0 and heartbeat <= 0.0:
		heartbeat = lerpf(0.67, 1.24, threat_distance / 10.0)
		if DisplayServer.get_name() != "headless":
			feedback.threat.play()

func _target_zombie_count() -> int:
	var day_bonus := maxi(0, rules.day - rules.config.start_day) * 2
	return mini(20, 3 + int(session_elapsed / 22.0) + day_bonus)

func _pick_distant_enemy_kind() -> EnemyData:
	var pool: Array[EnemyData] = []
	for kind in world.wave_enemies:
		if kind != null and (session_elapsed >= 45.0 or kind.speed_range.y <= 2.5):
			pool.append(kind)
	if session_elapsed >= 60.0:
		for kind in world.roaming_enemies:
			if kind != null:
				pool.append(kind)
	if pool.is_empty():
		pool = world.wave_enemies if not world.wave_enemies.is_empty() else world.roaming_enemies
	return pool.pick_random() if not pool.is_empty() else null

func _update_roaming_spawns(delta: float) -> void:
	creature_spawn_time -= delta
	if creature_spawn_time > 0.0:
		return
	var ramp := clampf(session_elapsed / 180.0, 0.0, 1.0)
	creature_spawn_time = randf_range(lerpf(8.5, 3.5, ramp), lerpf(13.0, 6.0, ramp))
	if zombies.size() >= _target_zombie_count():
		return
	_spawn_distant_enemy()

func _spawn_distant_enemy() -> void:
	var kind := _pick_distant_enemy_kind()
	if kind == null:
		return
	var space := get_world_3d().direct_space_state
	var clearance := SphereShape3D.new()
	clearance.radius = 1.05
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = clearance
	query.collision_mask = Layers.BLOCKING | Layers.ENEMY | Layers.VEHICLE
	query.collide_with_areas = true
	for attempt in range(16):
		var spawn := world.distant_spawn_candidate(eli.global_position)
		if spawn == Vector3.INF:
			var offset := Vector2.from_angle(randf() * TAU) * randf_range(world.roaming_distance.x, world.roaming_distance.y)
			spawn = eli.global_position + Vector3(offset.x, 0.0, offset.y)
			spawn.y = world.surface_height(spawn.x, spawn.z)
		elif Vector2(spawn.x - eli.global_position.x, spawn.z - eli.global_position.z).length() < 28.0:
			continue
		var ray := PhysicsRayQueryParameters3D.create(spawn + Vector3.UP * 3.0, spawn - Vector3.UP, Layers.WORLD)
		var ground := space.intersect_ray(ray)
		if ground.is_empty() or not world.can_spawn_enemy_at(ground.position, ground.collider):
			continue
		query.transform.origin = ground.position + Vector3.UP * 1.25
		if space.intersect_shape(query, 1).is_empty():
			_spawn_enemy(kind, ground.position + Vector3.UP * 0.035)
			return

func _spawn_enemy(kind: EnemyData, spawn: Vector3) -> void:
	var walker := Enemy.new()
	walker.data = kind
	walker.breath_audio = feedback.growl
	walker.floor_height = world.enemy_floor_height
	walker.position = spawn
	walker.died.connect(_on_enemy_died.bind(walker))
	add_child(walker)
	zombies.append(walker)

# --- HUD helpers ---------------------------------------------------------------

func destination() -> Vector3:
	return world.objective_target(self)

func destination_name() -> String:
	return world.objective_name(self)

# --- Wild Escape: Decoys, Companions, Investigation, Sanctuary & Photo ------

func _throw_decoy() -> void:
	if decoys <= 0:
		rules.say("No decoys left. Craft more at the Workshop Workbench.")
		return
	decoys -= 1
	var proj := DECOY_SCENE.new()
	add_child(proj)
	var dir := -eli.camera.global_basis.z
	proj.launch(eli.eyes.global_position + dir * 0.65, dir)
	proj.impacted.connect(_on_decoy_impact)
	rules.say("Decoy thrown (%d left)." % decoys)

func _on_decoy_impact(at: Vector3) -> void:
	var lured := 0
	for walker in zombies:
		if is_instance_valid(walker) and not walker.is_in_group("corpses"):
			if walker.global_position.distance_to(at) <= 28.0:
				walker.hear_sound(at, 28.0, 9.5, true)
				lured += 1
	if lured > 0:
		rules.say("Distraction drew %d infected toward the chime!" % lured)

func _trigger_companion_ability() -> void:
	if is_instance_valid(dog) and not dog.dead:
		var lead := world.nearest_discovery_target(eli.global_position, self)
		if not lead.is_empty():
			dog.start_scent_trail(lead.pos)
			roster.scent_trail_timer = 14.0
			roster.scent_target_pos = lead.pos
			roster.scent_target_label = str(lead.label)
			rules.say("Scout picked up a scent: %s (%dm)." % [lead.label, int(lead.dist)])
		else:
			rules.say("Scout sniffs the wind — all nearby leads discovered!")
	if roster.is_rescued("owl"):
		var bonus := 1.2 if (roster.ally_contacted and roster.ally_role == "Navigator") else 1.0
		roster.owl_scout_timer = 35.0 * bonus
		rules.say("Barnaby the Owl circles overhead — clues & threats revealed on minimap!")

func _take_field_photo() -> void:
	photo_flash = 1.0
	var cam := eli.camera
	var origin := cam.global_position
	var fwd := -cam.global_basis.z
	var best_id := ""
	var best_title := ""
	var best_note := ""
	var best_score := 0.55

	for node in get_tree().get_nodes_in_group("rescue_animals"):
		if is_instance_of(node, RESCUE_ANIMAL_SCRIPT):
			var r: Node3D = node
			var off: Vector3 = (r.global_position + Vector3.UP * 0.4) - origin
			var d: float = off.length()
			if d < 28.0 and fwd.dot(off.normalized()) > best_score:
				best_score = fwd.dot(off.normalized())
				best_id = "animal_" + str(r.get("animal_id"))
				best_title = "%s (%s)" % [str(r.get("display_name")), "Safe at Sanctuary" if bool(r.get("rescued")) else "Needs Rescue"]
				best_note = "Captured a field photo of %s in Blackpine Ridge." % str(r.get("display_name"))

	if best_id.is_empty():
		for node in get_tree().get_nodes_in_group("wildlife"):
			if node is WildAnimal:
				var w := node as WildAnimal
				var off := (w.global_position + Vector3.UP * 0.5) - origin
				if off.length() < 34.0 and fwd.dot(off.normalized()) > best_score:
					best_score = fwd.dot(off.normalized())
					best_id = "wild_" + w.species
					best_title = "Wild %s" % w.species.capitalize()
					best_note = "Observed a peaceful %s roaming the Blackpine pines." % w.species

	if best_id.is_empty():
		for cid in investigation.clues:
			var c: Dictionary = investigation.clues[cid]
			if c.found:
				continue
			var cnode: Node3D = world._clue_nodes.get(cid) if world.get("_clue_nodes") != null else null
			if is_instance_valid(cnode):
				var off := cnode.global_position - origin
				if off.length() < 14.0 and fwd.dot(off.normalized()) > 0.72:
					best_id = "clue_" + cid
					best_title = "Evidence: " + c.title
					best_note = "Photographed crime scene evidence at %s." % c.location

	if best_id.is_empty():
		best_id = "vista_%d_%d" % [rules.day, int(rules.minutes) / 30]
		best_title = "Blackpine Ridge (%s)" % rules.clock()
		best_note = "Field survey snapshot taken during %s." % ("daylight" if rules.daylight() else "nightfall")

	if investigation.add_photo(best_id, best_title, best_note, rules.day, rules.clock()):
		rules.say("Photo saved: %s (+5 Salvage)." % best_title)
	else:
		rules.say("Photo snapped: %s (already in journal)." % best_title)

func open_workbench() -> void:
	if has_node("HUD") and $HUD.has_method("open_workbench"):
		$HUD.open_workbench()

func interact_sanctuary_bowl() -> void:
	if roster.rescued_count() == 0:
		rules.say("No animals in the Sanctuary yet.")
		return
	if rules.feed > 0 and rules.water >= 2.0:
		rules.feed -= 1
		rules.water -= 2.0
		var count: int = roster.feed_sanctuary()
		for r in get_tree().get_nodes_in_group("rescue_animals"):
			if is_instance_of(r, RESCUE_ANIMAL_SCRIPT) and bool(r.get("rescued")):
				r.call("comfort_pulse")
		if is_instance_valid(dog):
			dog.comfort_react()
		rules.say("Nourished and comforted %d Sanctuary companions!" % count)
	else:
		rules.say("Sanctuary feeding needs 1 Animal Feed and 2L water.")

func interact_dog() -> void:
	if not is_instance_valid(dog):
		return
	dog.comfort_react()
	var dog_info: Dictionary = roster.animals.get("dog", {})
	if float(dog_info.get("hunger", 100.0)) < 82.0 and rules.feed > 0:
		rules.feed -= 1
		rules.say(roster.feed("dog"))
	else:
		rules.say(roster.comfort("dog"))

func interact_clue(cid: String) -> void:
	var c: Dictionary = investigation.clues.get(cid, {})
	if c.is_empty():
		return
	var found: Dictionary = investigation.discover_clue(cid)
	if not found.is_empty():
		if world.has_method("mark_clue_collected"):
			world.mark_clue_collected(cid)
		rules.say("Clue logged: %s (+8 Salvage). Press J for Evidence Board." % found.title)

func interact_rescue_animal(r: Node3D) -> void:
	if not bool(r.get("rescued")):
		for walker in zombies:
			if is_instance_valid(walker) and not walker.is_in_group("corpses"):
				if walker.alert and walker.global_position.distance_to(r.global_position) < 9.5:
					rules.say("Distract (Q) or clear the alerted infected before rescuing %s!" % str(r.get("display_name")))
					return
		r.call("complete_rescue")
		var info: Dictionary = roster.rescue(str(r.get("animal_id")))
		investigation.salvage += 12
		rules.say("Rescued %s! Ability unlocked: %s (+12 Salvage)." % [str(r.get("display_name")), info.get("ability", "Companion")])
	else:
		r.call("comfort_pulse")
		var aid := str(r.get("animal_id"))
		var info: Dictionary = roster.animals.get(aid, {})
		if float(info.get("hunger", 100.0)) < 82.0 and rules.feed > 0:
			rules.feed -= 1
			rules.say(roster.feed(aid))
		else:
			rules.say(roster.comfort(aid))

func interact_radio() -> void:
	if (rules.heard or investigation.solved_count() >= 1) and has_node("HUD") and $HUD.has_method("open_radio_ally"):
		$HUD.open_radio_ally()
		return
	rules.interact("radio")
	if rules.heard and has_node("HUD") and $HUD.has_method("open_radio_ally"):
		$HUD.open_radio_ally()

func phase_countdown() -> String:
	var config := rules.config
	var label := "DAYBREAK IN"
	var seconds := 0
	if not rules.daylight():
		seconds = int(ceil(fposmod(config.dawn - rules.minutes, 1440.0) / config.night_rate))
	elif rules.minutes < config.peak_start:
		label = "PEAK SUN IN"
		seconds = int(ceil((config.peak_start - rules.minutes) / config.day_rate))
	elif rules.peak():
		label = "PEAK ENDS IN"
		seconds = int(ceil((config.peak_end - rules.minutes) / config.peak_rate))
	else:
		label = "NIGHTFALL IN"
		seconds = int(ceil((config.dusk - rules.minutes) / config.day_rate))
	return "%s  %02d:%02d" % [label, seconds / 60, seconds % 60]

func weather_label() -> String:
	if world != null and world.has_method("get_weather_label"):
		return str(world.call("get_weather_label"))
	return "CLEAR"

func sync_human_ally() -> void:
	if roster == null or not roster.ally_contacted:
		if is_instance_valid(ally):
			ally.queue_free()
			ally = null
		return
	if not is_instance_valid(ally):
		ally = HUMAN_ALLY_SCRIPT.new()
		ally.name = "HumanAlly"
		add_child(ally)
		var spawn_pt := eli.global_position + Vector3(-1.8, 0.1, 0.8)
		var marker_pt := world.marker(^"CompanionStart") if world != null else null
		if marker_pt != null and marker_pt.global_position.distance_to(eli.global_position) < 28.0:
			spawn_pt = marker_pt.global_position + Vector3(-1.2, 0.05, 0.0)
		ally.global_position = spawn_pt
	ally.call("configure", roster.ally_name, roster.ally_gender, roster.ally_role)

func interact_human_ally() -> void:
	if not is_instance_valid(ally):
		return
	if bool(ally.call("can_medic_patch")) and rules.health < 92.0:
		ally.call("use_medic_patch")
		rules.health = minf(100.0, rules.health + 18.0)
		rules.say("%s patched your wounds (+18 Health)." % str(ally.get("ally_name")))
	else:
		rules.say(str(ally.call("toggle_follow")))

func _find_stealth_takedown_target() -> Enemy:
	if not is_instance_valid(eli) or eli.global_position == Vector3.ZERO:
		return null
	var best: Enemy = null
	var best_d := 2.15
	for walker in zombies:
		if not is_instance_valid(walker) or walker.is_in_group("corpses") or walker.health.is_dead():
			continue
		if walker.alert:
			continue
		var off := eli.global_position - walker.global_position
		off.y = 0.0
		var d := off.length()
		if d < best_d and d > 0.1:
			var enemy_fwd := -walker.global_basis.z
			enemy_fwd.y = 0.0
			if enemy_fwd.length_squared() > 0.01 and enemy_fwd.normalized().dot(off / d) < 0.35:
				best_d = d
				best = walker
	return best

func _perform_stealth_takedown() -> void:
	var walker := _stealth_target
	_stealth_target = null
	if not is_instance_valid(walker) or walker.is_in_group("corpses"):
		return
	var hit_pos := walker.global_position + Vector3.UP * 1.15
	var dir := (walker.global_position - eli.global_position).normalized()
	walker.react_to_hit(hit_pos, dir, true, true)
	_damage_infected(walker, walker.health.current, hit_pos, dir, false, true)
	rules.say("Silent takedown.")

func switch_world(scene_path: String, notice_msg := "") -> void:
	var packed := load(scene_path) as PackedScene
	if packed == null:
		rules.say("Could not load area: " + scene_path)
		return
	if driving() and is_instance_valid(cruiser):
		_force_exit_destroyed_cruiser()
	weapon_ammo[weapon_slot] = Vector2i(rules.loaded, rules.reserve)
	for z in zombies:
		if is_instance_valid(z):
			z.queue_free()
	zombies.clear()
	if is_instance_valid(world):
		remove_child(world)
		world.queue_free()
	current_world_path = scene_path
	world = packed.instantiate() as World
	world.name = "World"
	add_child(world)
	move_child(world, 0)
	get_window().title = "The Last Girl: Wild Escape — %s" % world.display_name
	_place(eli, world.marker(^"PlayerStart"))
	eli.spawn_point = eli.global_position
	eli.velocity = Vector3.ZERO
	eli.reset_physics_interpolation()
	var vehicle_start := world.marker(^"VehicleStart")
	if is_instance_valid(cruiser) and vehicle_start != null:
		cruiser.transform = vehicle_start.global_transform
		cruiser.position.y = world.surface_height(cruiser.position.x, cruiser.position.z) + 0.08
		cruiser.linear_velocity = Vector3.ZERO
		cruiser.angular_velocity = Vector3.ZERO
		cruiser.reset_physics_interpolation()
	if is_instance_valid(dog):
		_place(dog, world.marker(^"CompanionStart"))
		dog.last_leader = eli.global_position
		dog.velocity = Vector3.ZERO
		dog.reset_physics_interpolation()
	if is_instance_valid(ally):
		ally.global_position = eli.global_position + Vector3(-1.6, 0.08, 0.6)
		ally.velocity = Vector3.ZERO
	spawned_day = -1
	session_elapsed = 0.0
	creature_spawn_time = 6.0
	_initial_distant_spawned = false
	if not notice_msg.is_empty():
		rules.say(notice_msg)

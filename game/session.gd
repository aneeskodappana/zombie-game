class_name GameSession
extends Node3D
## Runs one play session: loads a World scene, places the player, car and dog,
## and handles weapons, enemies and the survival clock. World-specific content
## (stations, objectives, gates, spawn spots) lives in the World, not here.

const FEEDBACK := preload("res://game/combat_feedback.gd")

## The world to play. Swap this for another world scene to change levels.
@export var world_scene: PackedScene = preload("res://worlds/blackpine/blackpine.tscn")
@export var weapons: Array[WeaponData] = [
	preload("res://items/data/sidearm.tres"),
	preload("res://items/data/revolver.tres"),
	preload("res://items/data/sniper.tres"),
]
@export var spawn_vehicle := true
@export var spawn_companion := true
## Max distance to use a station.
@export var interact_range := 2.32

@onready var eli: Player = $Eli

var world: World
var rules: SurvivalRules
var guide := false
var down := false
var mouse_released := false
var fire_pending := false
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

func _ready() -> void:
	world = world_scene.instantiate() as World
	world.name = "World"
	add_child(world)
	move_child(world, 0)
	get_window().title = "The Long Night — %s" % world.display_name
	rules = SurvivalRules.new(world.survival if world.survival != null else SurvivalConfig.new())
	rules.survivor = eli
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
	if spawn_companion:
		dog = Companion.new()
		dog.name = "Companion"
		_place(dog, world.marker(^"CompanionStart"))
		add_child(dog)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _place(node: Node3D, at: Node3D) -> void:
	if at != null:
		node.global_transform = at.global_transform

func driving() -> bool:
	return cruiser != null and cruiser.occupied

func blocked() -> bool:
	return down or guide or mouse_released or eli.face_camera.current

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and is_node_ready():
		mouse_released = true
		fire_pending = false
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _input(event: InputEvent) -> void:
	if event.is_action_pressed("fullscreen") and DisplayServer.get_name() != "headless":
		var is_fullscreen := DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED if is_fullscreen else DisplayServer.WINDOW_MODE_FULLSCREEN)
	elif not driving() and not down and not guide and event.is_action_pressed("vehicle_view"):
		eli.set_face_view(not eli.face_camera.current)
		mouse_released = false
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		fire_pending = false
		get_viewport().set_input_as_handled()
	elif is_node_ready() and eli.face_camera.current:
		if event.is_action_pressed("release_mouse"):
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
		if down or guide or eli.face_camera.current:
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
	rules.advance_clock(delta * rules.clock_rate())
	noise_time = maxf(0, noise_time - delta)
	world.set_time_of_day(rules.minutes)
	rules.notice_time = maxf(0, rules.notice_time - delta)
	rules.cooldown = maxf(0, rules.cooldown - delta)
	if rules.reloading > 0:
		rules.reloading -= delta
		if rules.reloading <= 0:
			rules._finish_reload()
	if eli.torch:
		rules.torch_charge = maxf(0, rules.torch_charge - delta * rules.config.torch_drain)
		if rules.torch_charge <= 0:
			eli.torch = false
			rules.say("Torch empty. Recharge at the dock once daylight returns.")
	outdoors = world.is_outdoors(eli.global_position)
	if driving():
		_drive(delta)
		return
	if is_instance_valid(dog) and not dog.dead:
		if Input.is_action_just_pressed("dog_command"):
			dog.waiting = not dog.waiting
			rules.say("Dog is waiting." if dog.waiting else "Dog is following.")
		dog.follow(delta, eli.global_position)
	_update_interaction()
	if Input.is_action_just_pressed("interact") and not eligible.is_empty():
		if eligible == &"cruiser":
			_enter_cruiser()
			return
		elif not world.try_interact(eligible, self):
			rules.interact(eligible)
	if Input.is_action_just_pressed("torch"):
		if rules.torch_charge > 0:
			eli.torch = not eli.torch
		else:
			rules.say("Torch empty. Visit the torch dock.")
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
	eli.actor.use_weapon_kind(weapon.uses_revolver_model, weapon.uses_sniper_model)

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
	var aim_hit := _shot_ray(eye, far_point, Layers.SHOTS)
	if aim_hit.is_empty() or (_infected_hit(aim_hit.collider) == null and _companion_hit(aim_hit.collider) == null and _wildlife_hit(aim_hit.collider) == null and _crow_hit(aim_hit.collider) == null):
		var assisted := _target_near_crosshair(camera, center, eye, weapon.range_m)
		if not assisted.is_empty():
			aim_hit = assisted
	var aim_at: Vector3 = aim_hit.position if not aim_hit.is_empty() else far_point
	var muzzle: Vector3 = eli.muzzle_position()
	eli.fire_flash()
	world.alert_wildlife(eli.global_position, 38.0)
	var revolver := weapon.uses_revolver_model
	var sniper := weapon.uses_sniper_model
	var guard := _shot_ray(eli.eyes.global_position, muzzle, Layers.SOLID)
	if not guard.is_empty():
		feedback.fired(eli.eyes.global_position, guard.position, revolver, sniper)
		feedback.impact(guard.position, guard.normal, false)
		return
	var obstruction := _shot_ray(muzzle, aim_at, Layers.SOLID)
	if not obstruction.is_empty() and muzzle.distance_to(obstruction.position) < muzzle.distance_to(aim_at) - 0.044:
		aim_hit = obstruction
		aim_at = obstruction.position
	feedback.fired(muzzle, aim_at, revolver, sniper)
	if not aim_hit.is_empty():
		_apply_bullet_hit(aim_hit, weapon.damage)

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
		if not candidate.is_empty() and (_infected_hit(candidate.collider) != null or _companion_hit(candidate.collider) != null or _wildlife_hit(candidate.collider) != null or _crow_hit(candidate.collider) != null):
			return candidate
	return {}

func _apply_bullet_hit(hit: Dictionary, damage: int) -> void:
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
	elif _companion_hit(collider) != null:
		var buddy := _companion_hit(collider)
		var hit_pos: Vector3 = hit.position
		var headshot := buddy.is_headshot(hit_pos, collider)
		var dealt := buddy.health.current if headshot else damage
		var will_die := dealt >= buddy.health.current
		hit_feedback = 0.28 if (headshot or will_die) else 0.20
		hit_kind = 2 if (headshot or will_die) else 1
		var bullet_dir: Vector3 = (hit_pos - eli.eyes.global_position).normalized()
		buddy.react_to_hit(hit_pos, bullet_dir, headshot, will_die)
		feedback.blood(hit_pos, hit.normal, false, headshot)
		buddy.health.damage(dealt, hit_pos, hit.normal)
		if buddy.dead:
			feedback.blood_stain(buddy.global_position + Vector3.UP * 0.20, 0.95)
			rules.say("Dog down.")
	elif _wildlife_hit(collider) != null:
		var animal := _wildlife_hit(collider)
		var hit_pos: Vector3 = hit.position
		var will_die := damage >= animal.health.current
		hit_feedback = 0.24 if will_die else 0.18
		hit_kind = 2 if will_die else 1
		var bullet_dir: Vector3 = (hit_pos - eli.eyes.global_position).normalized()
		animal.react_to_hit(bullet_dir)
		feedback.blood(hit_pos, hit.normal, false, false)
		animal.health.damage(damage, hit_pos, hit.normal)
		if animal.dead:
			feedback.blood_stain(animal.global_position + Vector3.UP * 0.18, 1.0)
			rules.say("%s down." % animal.species.capitalize())
	elif _crow_hit(collider) != null:
		var crow := _crow_hit(collider)
		var hit_pos: Vector3 = hit.position
		hit_feedback = 0.24
		hit_kind = 2
		var bullet_dir: Vector3 = (hit_pos - eli.eyes.global_position).normalized()
		crow.shoot_down(bullet_dir)
		feedback.blood(hit_pos, hit.normal, false, false)
		rules.say("Crow shot down.")
	else:
		var steel_target := collider.is_in_group("practice_target")
		feedback.impact(hit.position, hit.normal, steel_target)
		if steel_target:
			practice_hits += 1
			hit_feedback = 0.2
			hit_kind = 1

func _infected_hit(collider: Node3D) -> Enemy:
	var body := collider.get_parent() if collider is Area3D else collider
	return body as Enemy if body is Enemy and body.is_in_group("wanderers") else null

func _companion_hit(collider: Node3D) -> Companion:
	var body := collider.get_parent() if collider is Area3D else collider
	return body as Companion if is_instance_valid(body) and body is Companion and not (body as Companion).dead else null

func _wildlife_hit(collider: Node3D) -> WildAnimal:
	var body := collider.get_parent() if collider is Area3D else collider
	return body as WildAnimal if is_instance_valid(body) and body is WildAnimal and not (body as WildAnimal).dead else null

func _crow_hit(collider: Node3D) -> Crow:
	var body := collider.get_parent() if collider is Area3D else collider
	return body as Crow if is_instance_valid(body) and body is Crow and not (body as Crow).dead else null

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
	var forward: Vector3 = -eli.camera.global_basis.z
	eligible = &""
	var closest := interact_range
	var points := world.interaction_points()
	points.merge(world.dynamic_points(self), true)
	if outdoors and cruiser != null:
		points[&"cruiser"] = cruiser.door_position()
	for station in points:
		var at: Vector3 = points[station]
		var offset := at - from
		var distance := offset.length()
		if distance > closest or forward.dot(offset.normalized()) < 0.23:
			continue
		var query := PhysicsRayQueryParameters3D.create(from, at, Layers.SOLID)
		if station == &"cruiser":
			query.exclude = [cruiser.get_rid()]
		var obstruction := get_world_3d().direct_space_state.intersect_ray(query)
		if not obstruction.is_empty() and from.distance_to(obstruction.position) < distance - 0.25:
			continue
		closest = distance
		eligible = station
	rules.nearest = eligible

func prompt() -> String:
	var action := world.action_prompt(eli.global_position)
	if not action.is_empty():
		return action
	if driving():
		return "E  Get out" if absf(cruiser.speed) < 0.5 else ""
	if eligible == &"cruiser":
		return "E  Drive the cruiser"
	var special := world.prompt_for(eligible, self)
	return special if not special.is_empty() else rules.prompt()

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
			var kind: EnemyData = world.wave_enemies[index]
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
	for walker in zombies.duplicate():
		var siege_point: Vector3 = Vector3.INF if exposed else world.fence_approach_point(eli.global_position, walker.bias)
		var landed: bool = walker.step(delta, eli.global_position, exposed, noisy, torch_on, sneaking, siege_point)
		if exposed and walker.alert:
			threat_distance = minf(threat_distance, walker.position.distance_to(eli.position))
		if landed and hit_timer <= 0.0:
			hit_timer = rules.config.hit_protection_seconds
			rules.health = maxf(0, rules.health - walker.data.damage)
			eli.hurt = 0.30
			if rules.health <= 0:
				down = true
				Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
			else:
				rules.say("You were hit. Run for the hatch.")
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
	add_child(walker)
	zombies.append(walker)

# --- HUD helpers ---------------------------------------------------------------

func destination() -> Vector3:
	return world.objective_target(self)

func destination_name() -> String:
	return world.objective_name(self)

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

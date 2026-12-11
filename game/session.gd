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
const SURVIVOR_NPC_SCRIPT := preload("res://actors/companion/survivor_npc.gd")
const SAVE_MANAGER := preload("res://core/save_manager.gd")
const SHED_SHAMBLER := preload("res://actors/enemies/data/shambler.tres")
const BLACKPINE_PATH := "res://worlds/blackpine/blackpine.tscn"

## The world to play. Swap this for another world scene to change levels.
@export var world_scene: PackedScene = preload("res://worlds/blackpine/blackpine.tscn")
@export var weapons: Array[WeaponData] = [
	preload("res://items/data/sidearm.tres"),
	preload("res://items/data/revolver.tres"),
	preload("res://items/data/sniper.tres"),
	preload("res://items/data/crossbow.tres"),
	preload("res://items/data/flamethrower.tres"),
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
var _shed_patrol: Enemy
var _shed_patrol_started := false
var _relay_patrol_started := false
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
var survivor_neighbors: Array[Node3D] = []
var neighbor_cruisers: Array[Cruiser] = []
var manning_mg := false
var mg_loaded := 500
var mg_reserve := 2500
var mg_cooldown := 0.0
var mg_reloading := 0.0
var mg_yaw := 0.0
var mg_pitch := -0.14
var mg_recoil := 0.0
var mg_camera: Camera3D
var copilot_car: Cruiser = null
var copilot_driver: Node3D = null
var copilot_cockpit := false
var copilot_camera: Camera3D
var _copilot_yaw := 0.0
var _copilot_pitch := -0.18
var current_world_path := BLACKPINE_PATH
var _stealth_target: Enemy = null
var cine_camera: Camera3D
var cine_active := false
var cine_letterbox := 0.0
var cine_flash := 0.0
var _cine_timer := 0.0
var _cine_duration := 1.25
var _cine_cooldown := 0.0
var _cine_target: Enemy = null
var _cine_focus := Vector3.ZERO
var _cine_cam_start := Vector3.ZERO
var _cine_cam_end := Vector3.ZERO
var _cine_return_cam: Camera3D = null
var _slowmo_timer := 0.0
var _slowmo_duration := 0.0
var _last_real_usec := 0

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
	_spawn_neighbor_survivors()
	mg_camera = Camera3D.new()
	mg_camera.name = "WatchtowerMGCamera"
	mg_camera.fov = 66.0
	mg_camera.near = 0.08
	add_child(mg_camera)
	copilot_camera = Camera3D.new()
	copilot_camera.name = "CopilotCamera"
	copilot_camera.fov = 74.0
	copilot_camera.near = 0.08
	copilot_camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(copilot_camera)
	cine_camera = Camera3D.new()
	cine_camera.name = "CinematicShotCamera"
	cine_camera.fov = 46.0
	cine_camera.near = 0.08
	cine_camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(cine_camera)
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

func riding_copilot() -> bool:
	return copilot_car != null and is_instance_valid(copilot_car)

func ui_modal_open() -> bool:
	return has_node("HUD") and $HUD.has_method("is_modal_open") and $HUD.is_modal_open()

func blocked() -> bool:
	return down or guide or mouse_released or eli.face_camera.current or ui_modal_open()

func _exit_tree() -> void:
	Engine.time_scale = 1.0

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and is_node_ready():
		mouse_released = true
		fire_pending = false
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _input(event: InputEvent) -> void:
	if cine_active and _cine_timer >= 0.18:
		if event is InputEventMouseButton and event.pressed:
			_end_cinematic_shot()
			get_viewport().set_input_as_handled()
			return
		elif event is InputEventKey and event.pressed and not event.echo and event.physical_keycode in [KEY_SPACE, KEY_ESCAPE]:
			_end_cinematic_shot()
			get_viewport().set_input_as_handled()
			return
	if event.is_action_pressed("fullscreen") and DisplayServer.get_name() != "headless":
		var is_fullscreen := DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED if is_fullscreen else DisplayServer.WINDOW_MODE_FULLSCREEN)
	elif event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_F5:
		rules.say(SAVE_MANAGER.save_game(self))
		get_viewport().set_input_as_handled()
	elif event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_F9:
		rules.say(SAVE_MANAGER.load_game(self, SAVE_MANAGER.quick_load_path()))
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
	elif not driving() and not riding_copilot() and not manning_mg and not down and not guide and event.is_action_pressed("face_inspect"):
		eli.set_face_view(not eli.face_camera.current)
		mouse_released = false
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		fire_pending = false
		get_viewport().set_input_as_handled()
	elif not driving() and not riding_copilot() and not manning_mg and not down and not guide and not mouse_released and not eli.face_camera.current and event.is_action_pressed("vehicle_view"):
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
	elif riding_copilot() and not blocked():
		if event.is_action_pressed("vehicle_view"):
			copilot_cockpit = not copilot_cockpit
			get_viewport().set_input_as_handled()
		elif event is InputEventMouseMotion:
			_copilot_yaw = wrapf(_copilot_yaw - event.relative.x * 0.0024, -PI, PI)
			_copilot_pitch = clampf(_copilot_pitch - event.relative.y * 0.0022, -0.75, 0.35)
			get_viewport().set_input_as_handled()
	elif manning_mg and not blocked():
		if event is InputEventMouseMotion:
			mg_yaw = clampf(mg_yaw - event.relative.x * 0.0022, -2.15, 2.15)
			mg_pitch = clampf(mg_pitch - event.relative.y * 0.0020, -0.74, 0.36)
			get_viewport().set_input_as_handled()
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
	if riding_copilot():
		_step_copilot(delta)
		return
	if manning_mg:
		_step_watchtower_mg(delta, request_fire)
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
	_step_neighbor_survivors(delta)
	_update_interaction()
	if Input.is_action_just_pressed("interact") and not eligible.is_empty():
		if eligible == &"cruiser":
			_enter_cruiser()
			return
		elif eligible == &"human_ally_care":
			interact_human_ally()
		elif String(eligible).begins_with("neighbor_"):
			_interact_neighbor(String(eligible).substr(9))
		elif String(eligible).begins_with("copilot_"):
			_enter_copilot_by_name(String(eligible).substr(8))
		elif eligible == &"stealth_takedown":
			_perform_stealth_takedown()
		elif not world.try_interact(eligible, self):
			var shelter_was_active := rules.shelter_mission_active()
			rules.interact(eligible)
			if shelter_was_active and rules.shelter_step == SurvivalRules.ShelterStep.COMPLETE:
				var completion := "Shelter 07 restored. Follow Convoy 4 started." if convoy_mission_active() else rules.notice
				_save_mission_checkpoint(completion)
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
	var hold_flame := eli.equipped and current_weapon().uses_flamethrower_model and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
	if request_fire or hold_flame:
		_fire()
	if Input.is_action_just_pressed("wait_sun") and eligible == &"charger":
		_skip_to_sun()
	_update_patrol(delta)

func _process(delta: float) -> void:
	_step_cinematic(delta)
	if driving():
		eli.actor.drive_pose(cruiser.driver_frame(), cruiser.driver_wheel(), cruiser.steering_pose, delta)
		if is_instance_valid(dog) and not dog.dead and dog.riding:
			dog.ride(cruiser.passenger_frame())
	elif riding_copilot():
		eli.actor.passenger_pose(copilot_car.copilot_frame(), delta)
		_sync_copilot_camera()
		if is_instance_valid(dog) and not dog.dead and dog.riding:
			dog.ride(copilot_car.passenger_frame())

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
	_step_neighbor_survivors(delta)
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
	eli.actor.use_weapon_kind(weapon.uses_revolver_model, weapon.uses_sniper_model, weapon.uses_crossbow_model, weapon.uses_flamethrower_model)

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
		rules.cooldown = maxf(weapon.cooldown, 0.35)
		if DisplayServer.get_name() != "headless":
			feedback.dry.play()
		if weapon.uses_flamethrower_model:
			rules.say("Tank empty. R to refuel." if rules.reserve > 0 else "No fuel left.")
		else:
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
	var muzzle: Vector3 = eli.muzzle_position()
	eli.fire_flash()
	if not weapon.uses_flamethrower_model:
		var shot_trauma := 0.34 if weapon.uses_sniper_model else (0.18 if weapon.uses_revolver_model else 0.12)
		var shot_fov := 3.4 if weapon.uses_sniper_model else (1.8 if weapon.uses_revolver_model else 1.2)
		eli.add_shot_impulse(shot_trauma, shot_fov)
	if not weapon.quiet:
		world.alert_wildlife(eli.global_position, 38.0)
	if weapon.uses_flamethrower_model:
		_fire_flamethrower(weapon, eye, forward, far_point, muzzle)
		return
	var aim_hit := _shot_ray(eye, far_point, Layers.SHOTS)
	if aim_hit.is_empty():
		var assisted := _target_near_crosshair(camera, center, eye, weapon.range_m)
		if not assisted.is_empty():
			aim_hit = assisted
	var aim_at: Vector3 = aim_hit.position if not aim_hit.is_empty() else far_point
	var revolver := weapon.uses_revolver_model
	var sniper := weapon.uses_sniper_model
	var crossbow := weapon.uses_crossbow_model
	var guard := _shot_ray(eli.eyes.global_position, muzzle, Layers.SOLID | Layers.BARS)
	if not guard.is_empty():
		feedback.fired(eli.eyes.global_position, guard.position, revolver, sniper, crossbow)
		feedback.impact(guard.position, guard.normal, false)
		return
	var obstruction := _shot_ray(muzzle, aim_at, Layers.SOLID | Layers.BARS)
	if not obstruction.is_empty() and muzzle.distance_to(obstruction.position) < muzzle.distance_to(aim_at) - 0.044:
		aim_hit = obstruction
		aim_at = obstruction.position
	feedback.fired(muzzle, aim_at, revolver, sniper, crossbow)
	if not aim_hit.is_empty():
		_apply_bullet_hit(aim_hit, weapon.damage, weapon.uses_crossbow_model)

func _fire_flamethrower(weapon: WeaponData, eye: Vector3, forward: Vector3, far_point: Vector3, muzzle: Vector3) -> void:
	var guard := _shot_ray(eli.eyes.global_position, muzzle, Layers.SOLID | Layers.BARS)
	if not guard.is_empty():
		var guard_dir := (muzzle - eli.eyes.global_position).normalized()
		feedback.flame_burst(eli.eyes.global_position, guard_dir, eli.eyes.global_position.distance_to(guard.position))
		return
	var aim_hit := _shot_ray(eye, far_point, Layers.SOLID | Layers.BARS)
	var target_pt: Vector3 = aim_hit.position if not aim_hit.is_empty() else far_point
	var stream_dir := (target_pt - muzzle).normalized()
	if stream_dir.length_squared() < 0.01:
		stream_dir = forward
	var obstruction := _shot_ray(muzzle, muzzle + stream_dir * weapon.range_m, Layers.SOLID | Layers.BARS)
	var stream_len: float = weapon.range_m if obstruction.is_empty() else muzzle.distance_to(obstruction.position)
	feedback.flame_burst(muzzle, stream_dir, stream_len)
	for walker in zombies.duplicate():
		if not is_instance_valid(walker) or walker.is_in_group("corpses") or walker.health.is_dead():
			continue
		var hit_pos: Vector3 = walker.global_position + Vector3.UP * 0.95
		var to_enemy := hit_pos - muzzle
		if to_enemy.length() > stream_len + 0.65:
			continue
		var along := to_enemy.dot(stream_dir)
		if along < -0.25:
			continue
		var perp := (to_enemy - stream_dir * along).length()
		var max_radius := 0.72 + clampf(along, 0.0, weapon.range_m) * 0.24
		if perp > max_radius:
			continue
		if not _shot_ray(muzzle, hit_pos, Layers.SOLID | Layers.BARS).is_empty():
			continue
		walker.ignite(6.0, true)
		var last_hit := float(walker.get_meta("_flame_hit_at", -10.0))
		if session_elapsed - last_hit >= 0.32:
			walker.set_meta("_flame_hit_at", session_elapsed)
			var will_die: bool = weapon.damage >= walker.health.current
			hit_feedback = 0.20
			hit_kind = 2 if will_die else 1
			walker.react_to_hit(hit_pos, stream_dir, false, will_die)
			_damage_infected(walker, weapon.damage, hit_pos, stream_dir, false, false)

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
		var direct_headshot := walker.is_headshot(hit.position, collider)
		var random_headshot := false
		if not direct_headshot:
			var w := current_weapon()
			var crit_chance := 0.16 if manning_mg else (0.30 if (w.uses_sniper_model or w.uses_crossbow_model) else 0.22)
			if eli.aiming and not manning_mg:
				crit_chance += 0.08
			random_headshot = randf() < crit_chance
		var headshot := direct_headshot or random_headshot
		var dealt := walker.health.current if headshot else damage
		var will_die := dealt >= walker.health.current
		hit_feedback = 0.28 if (headshot or will_die) else 0.20
		hit_kind = 2 if (headshot or will_die) else 1
		var hit_pos: Vector3 = walker.to_global(walker._head_local_center()) if random_headshot else hit.position
		var bullet_dir: Vector3 = (hit_pos - eli.eyes.global_position).normalized()
		walker.react_to_hit(hit_pos, bullet_dir, headshot, will_die)
		_damage_infected(walker, dealt, hit_pos, bullet_dir, false, headshot, random_headshot)
		if headshot or (will_die and (current_weapon().uses_sniper_model or current_weapon().uses_crossbow_model)):
			_trigger_cinematic_shot(walker, hit_pos, bullet_dir, headshot, will_die)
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

func _damage_infected(walker: Enemy, amount: int, at: Vector3, direction: Vector3, vehicle := false, headshot := false, random_headshot := false) -> void:
	if not walker.is_in_group("wanderers"):
		return
	feedback.blood(at, direction, vehicle, headshot)
	walker.health.damage(amount, at, direction)
	if not walker.health.is_dead():
		return
	infected_downed += 1
	zombies.erase(walker)
	feedback.blood_stain(walker.global_position + walker.global_basis.z * 0.38 + Vector3.UP * 0.22, 1.35 if headshot else 1.1)
	if random_headshot:
		rules.say("Critical headshot!")
	else:
		rules.say("Headshot." if headshot else "Infected down.")

func _trigger_cinematic_shot(walker: Enemy, hit_pos: Vector3, bullet_dir: Vector3, headshot: bool, will_die: bool) -> void:
	var shooter_pos := mg_camera.global_position if manning_mg else eli.eyes.global_position
	var shot_dist := shooter_pos.distance_to(hit_pos)
	if shot_dist < 12.0:
		return
	cine_flash = 0.90 if headshot else 0.45
	feedback.play_cine_impact(headshot)
	eli.add_shot_impulse(0.32 if headshot else 0.20, -3.2 if headshot else -1.8)
	if not will_die or down or driving() or riding_copilot() or blocked():
		return
	if not cine_active and _cine_cooldown <= 0.0 and is_instance_valid(cine_camera):
		var side_ref := bullet_dir.cross(Vector3.UP)
		if side_ref.length_squared() < 0.01:
			side_ref = Vector3.RIGHT
		else:
			side_ref = side_ref.normalized()
		var side_sign := 1.0 if randf() < 0.5 else -1.0
		var chosen_start := Vector3.ZERO
		var chosen_end := Vector3.ZERO
		var space := get_world_3d().direct_space_state
		for s: float in [side_sign, -side_sign]:
			var candidate_start: Vector3 = hit_pos - bullet_dir * 3.15 + side_ref * (1.15 * s) + Vector3.UP * 0.48
			var candidate_end: Vector3 = hit_pos - bullet_dir * 1.55 + side_ref * (0.78 * s) + Vector3.UP * 0.22
			var q := PhysicsRayQueryParameters3D.create(hit_pos, candidate_start, Layers.SOLID, [eli.get_rid()])
			var ray_hit := space.intersect_ray(q)
			if ray_hit.is_empty():
				chosen_start = candidate_start
				chosen_end = candidate_end
				break
			elif hit_pos.distance_to(ray_hit.position) >= 1.8:
				chosen_start = ray_hit.position + (hit_pos - ray_hit.position).normalized() * 0.35
				chosen_end = hit_pos.lerp(chosen_start, 0.55)
				break
		if chosen_start != Vector3.ZERO:
			_cine_return_cam = get_viewport().get_camera_3d()
			_cine_target = walker
			_cine_focus = hit_pos
			_cine_cam_start = chosen_start
			_cine_cam_end = chosen_end
			_cine_duration = 1.25
			_cine_timer = 0.0
			_cine_cooldown = 5.5
			cine_active = true
			cine_camera.global_position = _cine_cam_start
			cine_camera.fov = 48.0
			cine_camera.look_at(_cine_focus, Vector3.UP)
			cine_camera.make_current()
			Engine.time_scale = 0.22
			return
	_slowmo_duration = 0.28
	_slowmo_timer = 0.28
	Engine.time_scale = 0.38

func _step_cinematic(delta: float) -> void:
	var now_usec := Time.get_ticks_usec()
	var real_dt := clampf((now_usec - _last_real_usec) / 1000000.0, 0.0, 0.05) if _last_real_usec > 0 else delta
	_last_real_usec = now_usec
	_cine_cooldown = maxf(0.0, _cine_cooldown - real_dt)
	cine_flash = maxf(0.0, cine_flash - real_dt * 3.0)
	if cine_active:
		_cine_timer += real_dt
		cine_letterbox = move_toward(cine_letterbox, 1.0, real_dt * 7.0)
		var p := clampf(_cine_timer / maxf(_cine_duration, 0.01), 0.0, 1.0)
		if is_instance_valid(_cine_target):
			_cine_focus = _cine_focus.lerp(_cine_target.global_position + Vector3.UP * 1.05, minf(real_dt * 9.0, 1.0))
		cine_camera.global_position = _cine_cam_start.lerp(_cine_cam_end, smoothstep(0.0, 1.0, p))
		cine_camera.fov = lerpf(48.0, 38.0, p)
		cine_camera.look_at(_cine_focus, Vector3.UP)
		Engine.time_scale = lerpf(0.22, 1.0, smoothstep(0.68, 1.0, p))
		if _cine_timer >= _cine_duration or down or blocked():
			_end_cinematic_shot()
	else:
		cine_letterbox = move_toward(cine_letterbox, 0.0, real_dt * 5.5)
		if _slowmo_timer > 0.0:
			_slowmo_timer = maxf(0.0, _slowmo_timer - real_dt)
			var frac := 1.0 - (_slowmo_timer / maxf(_slowmo_duration, 0.01))
			Engine.time_scale = lerpf(0.38, 1.0, smoothstep(0.25, 1.0, frac))
			if _slowmo_timer <= 0.0:
				Engine.time_scale = 1.0
		elif Engine.time_scale != 1.0:
			Engine.time_scale = 1.0

func _end_cinematic_shot() -> void:
	if not cine_active:
		Engine.time_scale = 1.0
		_slowmo_timer = 0.0
		return
	cine_active = false
	_cine_target = null
	_slowmo_timer = 0.0
	Engine.time_scale = 1.0
	if is_instance_valid(_cine_return_cam):
		_cine_return_cam.make_current()
	elif manning_mg and is_instance_valid(mg_camera):
		mg_camera.make_current()
	elif is_instance_valid(eli) and is_instance_valid(eli.camera):
		eli.camera.make_current()
	_cine_return_cam = null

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
	if rules.shelter_step in [SurvivalRules.ShelterStep.INSTALL_FILTER, SurvivalRules.ShelterStep.COMPLETE]:
		points.erase(&"shed")
	var seeking_transit_log: bool = convoy_mission_active() and investigation.convoy_step() == InvestigationManager.ConvoyStep.CHECKPOINT
	var seeking_relay_sample: bool = relay_mission_active() and investigation.relay_step() == InvestigationManager.RelayStep.RECOVER
	if world.is_outdoors(body_pos) and cruiser != null and not cruiser.destroyed:
		points[&"cruiser"] = cruiser.closest_entry_point(from)
	if is_instance_valid(ally) and not driving():
		points[&"human_ally_care"] = ally.global_position + Vector3.UP * 1.1
	if not driving() and not riding_copilot():
		for npc in survivor_neighbors:
			if is_instance_valid(npc) and int(npc.get("state")) != 2:
				points[StringName("neighbor_" + str(npc.get("character_kind")))] = npc.global_position + Vector3.UP * 1.1
		for ncar in neighbor_cruisers:
			if is_instance_valid(ncar) and not ncar.destroyed:
				points[StringName("copilot_" + ncar.name)] = ncar.closest_entry_point(from)
	for station in points:
		var at: Vector3 = points[station]
		var offset := at - from
		var distance := offset.length()
		var flat_off := Vector3(at.x - body_pos.x, 0.0, at.z - body_pos.z)
		var flat_dist := flat_off.length()
		var is_car: bool = station == &"cruiser" or String(station).begins_with("copilot_")
		var max_reach := 3.1 if String(station).begins_with("copilot_") else (2.6 if station == &"cruiser" else interact_range)
		if not is_car and distance > max_reach and flat_dist > max_reach * 0.90:
			continue
		if is_car and flat_dist > max_reach:
			continue
		if absf(at.y - body_pos.y) > 2.5:
			continue
		var dir3 := offset / maxf(distance, 0.001)
		var dir2 := flat_off / maxf(flat_dist, 0.001)
		var aim_dot := maxf(forward.dot(dir3), flat_forward.dot(dir2))
		var touching: bool = flat_dist <= 1.15 or (is_car and flat_dist <= 1.55)
		var very_close: bool = flat_dist <= 1.65 or (is_car and flat_dist <= 2.15)
		var min_dot := -1.0 if touching else (-0.35 if very_close else 0.05)
		if aim_dot < min_dot:
			continue
		var query := PhysicsRayQueryParameters3D.create(from, at, Layers.SOLID)
		var excl: Array[RID] = [eli.get_rid()]
		if cruiser != null:
			excl.append(cruiser.get_rid())
		for ncar in neighbor_cruisers:
			if is_instance_valid(ncar):
				excl.append(ncar.get_rid())
		query.exclude = excl
		var obstruction := get_world_3d().direct_space_state.intersect_ray(query)
		if not obstruction.is_empty() and from.distance_to(obstruction.position) < distance - 0.30:
			continue
		var score := flat_dist - aim_dot * 0.45
		if aim_dot >= 0.55 and ((seeking_transit_log and station == &"clue_checkpoint_log") or (seeking_relay_sample and station == &"clue_relay_sample")):
			score -= 1.25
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
	elif riding_copilot():
		var dname := str(copilot_driver.get("survivor_name")) if is_instance_valid(copilot_driver) else "Driver"
		interact_txt = "V  Passenger View     E  Get out (%s driving)" % dname
	elif manning_mg:
		interact_txt = "LMB  Hold Full-Auto     R  Reload Belt     E  Step Off Gun"
	elif eligible == &"cruiser":
		interact_txt = "E  Drive the cruiser"
	elif String(eligible).begins_with("copilot_"):
		var cname := String(eligible).substr(8)
		var dlabel := "Lara Croft" if cname.find("Lara") != -1 else "Maya"
		interact_txt = "E  Ride as co-passenger (%s's Cruiser)" % dlabel
	elif eligible == &"human_ally_care" and is_instance_valid(ally):
		interact_txt = str(ally.call("action_prompt"))
	elif String(eligible).begins_with("neighbor_"):
		var nkind := String(eligible).substr(9)
		for npc in survivor_neighbors:
			if is_instance_valid(npc) and str(npc.get("character_kind")) == nkind:
				interact_txt = str(npc.call("action_prompt"))
				break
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
		_end_cinematic_shot()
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
	if outdoors_now and shelter_mission_active() and not _shed_patrol_started:
		var shed := world.point(&"shed")
		if eli.global_position.distance_to(shed) < 19.0:
			var spawn := Vector3(-5.6, world.surface_height(-5.6, -24.3) + 0.04, -24.3)
			var scout_enemy := SHED_SHAMBLER.duplicate() as EnemyData
			scout_enemy.speed_range = Vector2(0.72, 0.92)
			scout_enemy.notice_range = Vector2(6.0, 8.0)
			scout_enemy.damage = 4.0
			_shed_patrol = _spawn_enemy(scout_enemy, spawn)
			_shed_patrol_started = true
			rules.say("Infected near the shed. Sneak (C) or throw a decoy (Q).")
	if outdoors_now and not _initial_distant_spawned:
		_initial_distant_spawned = true
		for _i in range(2):
			_spawn_distant_enemy()
	if exposed and not _relay_patrol_started and relay_mission_active() and investigation.relay_step() == InvestigationManager.RelayStep.RECOVER:
		var relay_guard := world.marker(^"RelayGuardStart")
		if relay_guard != null and eli.global_position.distance_to(relay_guard.global_position) < 30.0:
			var at := relay_guard.global_position
			at.y = world.surface_height(at.x, at.z) + 0.04
			_spawn_enemy(SHED_SHAMBLER, at)
			_relay_patrol_started = true
			rules.say("Infected at North Relay. Keep low or draw it away.")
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
		var shed_patrol: bool = walker == _shed_patrol
		var can_pursue := exposed or (shed_patrol and outdoors_now)
		var siege_point: Vector3 = Vector3.INF if can_pursue or shed_patrol else world.fence_approach_point(eli.global_position, walker.bias)
		var landed: bool = walker.step(delta, eli.global_position, can_pursue, noisy, torch_on, sneaking, siege_point, cruiser, sight_mult, is_night, hearing_mult)
		if can_pursue and walker.alert:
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

func _spawn_enemy(kind: EnemyData, spawn: Vector3) -> Enemy:
	var walker := Enemy.new()
	walker.data = kind
	walker.breath_audio = feedback.growl
	walker.breath_bank = feedback.zombie_voices
	walker.floor_height = world.enemy_floor_height
	walker.position = spawn
	walker.died.connect(_on_enemy_died.bind(walker))
	add_child(walker)
	zombies.append(walker)
	return walker

# --- HUD helpers ---------------------------------------------------------------

func shelter_mission_active() -> bool:
	return _in_blackpine_campaign() and rules.shelter_mission_active()

func convoy_mission_active() -> bool:
	return _in_blackpine_campaign() and rules.shelter_step == SurvivalRules.ShelterStep.COMPLETE and investigation.convoy_step() != InvestigationManager.ConvoyStep.COMPLETE

func relay_mission_active() -> bool:
	return _in_blackpine_campaign() and rules.shelter_step == SurvivalRules.ShelterStep.COMPLETE and investigation.convoy_step() == InvestigationManager.ConvoyStep.COMPLETE and investigation.relay_step() != InvestigationManager.RelayStep.COMPLETE

func can_travel_to_observatory() -> bool:
	return not _in_blackpine_campaign() or (rules.shelter_step == SurvivalRules.ShelterStep.COMPLETE and investigation.convoy_step() == InvestigationManager.ConvoyStep.COMPLETE and investigation.relay_step() == InvestigationManager.RelayStep.COMPLETE)

func _in_blackpine_campaign() -> bool:
	return current_world_path == BLACKPINE_PATH and world.survival != null and world.survival.restore_shelter_07

func mission_title() -> String:
	if shelter_mission_active():
		return "Restore Shelter 07"
	if convoy_mission_active():
		return "Follow Convoy 4"
	return "Recover the Sample" if relay_mission_active() else ""

func mission_objective_text() -> String:
	if convoy_mission_active():
		match investigation.convoy_step():
			InvestigationManager.ConvoyStep.TAPE: return "Play the tape in the Radio Room."
			InvestigationManager.ConvoyStep.MANIFEST: return "Use UV (U) to read the Pump Shed manifest."
			InvestigationManager.ConvoyStep.CONNECT: return "Link the tape and manifest in the journal (J)."
			InvestigationManager.ConvoyStep.CHECKPOINT: return "Find the transit log at Checkpoint 07."
	if relay_mission_active():
		match investigation.relay_step():
			InvestigationManager.RelayStep.RECOVER: return "Follow Highway 7 to North Relay and recover the vial."
			InvestigationManager.RelayStep.RETREAT: return "Fall back to the pullout and secure the sample."
			InvestigationManager.RelayStep.CONNECT: return "Link the transit log and sample in the journal (J)."
	match rules.shelter_step:
		SurvivalRules.ShelterStep.INSPECT: return "Inspect the water cistern in the utility room."
		SurvivalRules.ShelterStep.FIND_FILTER: return "Find the spare filter in the Pump Shed."
		SurvivalRules.ShelterStep.INSTALL_FILTER: return "Return to Shelter 07 and install the filter."
		_: return ""

func _save_mission_checkpoint(message: String) -> void:
	rules.say("%s %s" % [message, SAVE_MANAGER.save_game(self, SAVE_MANAGER.AUTOSAVE_PATH)])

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
	if c.requires_uv and not (eli.torch and eli.uv_mode and rules.torch_charge > 0.0):
		rules.say("Use UV (U) to read this clue." if rules.torch_charge > 0.0 else "The torch is empty. Recharge at the shelter dock.")
		return
	var convoy_was_active := convoy_mission_active()
	var found: Dictionary = investigation.discover_clue(cid)
	if not found.is_empty():
		if world.has_method("set_clue_collected"):
			world.set_clue_collected(cid, true)
		if convoy_was_active and not convoy_mission_active():
			_complete_convoy_mission()
		elif convoy_was_active and cid == "radio_tape":
			rules.say("Tape: Convoy 4 stalled on Highway 7. The manifest is in the Pump Shed.")
		elif relay_mission_active() and cid == "relay_sample":
			rules.say("Chrysalis vial recovered. Fall back to the relay pullout.")
		else:
			rules.say("Clue logged: %s (+8 Salvage). Press J for Evidence Board." % found.title)

func link_evidence(clue_a: String, clue_b: String) -> Dictionary:
	var convoy_was_active := convoy_mission_active()
	var relay_was_active := relay_mission_active()
	var result: Dictionary = investigation.try_deduce(clue_a, clue_b)
	if result.ok:
		if convoy_was_active and not convoy_mission_active():
			_complete_convoy_mission()
		elif relay_was_active and not relay_mission_active():
			_complete_relay_mission()
		else:
			rules.say("Deduction solved: %s (+%d Salvage)" % [result.title, int(result.salvage)])
	return result

func _complete_convoy_mission() -> void:
	var message := "Follow Convoy 4 complete. The transit log points to North Relay."
	if relay_mission_active():
		message = "Follow Convoy 4 complete. Recover the Sample started."
	_save_mission_checkpoint(message)

func secure_relay_sample() -> void:
	if not relay_mission_active() or investigation.relay_step() != InvestigationManager.RelayStep.RETREAT:
		return
	investigation.relay_sample_secured = true
	if investigation.relay_step() == InvestigationManager.RelayStep.COMPLETE:
		_complete_relay_mission()
	else:
		rules.say("Vial secured. Link the sample and transit log in the Evidence Board (J).")

func _complete_relay_mission() -> void:
	_save_mission_checkpoint("Sample recovered. The north pass to Mountain Observatory is open.")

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
	if (rules.heard or investigation.has_deduction("convoy_trail")) and has_node("HUD") and $HUD.has_method("open_radio_ally"):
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
	_end_cinematic_shot()
	var packed := load(scene_path) as PackedScene
	if packed == null:
		rules.say("Could not load area: " + scene_path)
		return
	if driving() and is_instance_valid(cruiser):
		_force_exit_destroyed_cruiser()
	if riding_copilot():
		_exit_copilot(true)
	if manning_mg:
		_exit_watchtower_mg()
	weapon_ammo[weapon_slot] = Vector2i(rules.loaded, rules.reserve)
	for z in zombies:
		if is_instance_valid(z):
			z.queue_free()
	zombies.clear()
	_shed_patrol = null
	_shed_patrol_started = false
	_relay_patrol_started = false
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
	_spawn_neighbor_survivors()
	spawned_day = -1
	session_elapsed = 0.0
	creature_spawn_time = 6.0
	_initial_distant_spawned = false
	if world.has_method("set_clue_collected"):
		for cid in investigation.clues:
			world.set_clue_collected(cid, investigation.clues[cid].found)
	if not notice_msg.is_empty():
		rules.say(notice_msg)

func _spawn_neighbor_survivors() -> void:
	for npc in survivor_neighbors:
		if is_instance_valid(npc):
			npc.queue_free()
	survivor_neighbors.clear()
	for ncar in neighbor_cruisers:
		if is_instance_valid(ncar):
			ncar.queue_free()
	neighbor_cruisers.clear()

	if world == null:
		return
	var outposts_val: Variant = world.get("outposts")
	if not (outposts_val is Array) or outposts_val.is_empty():
		return

	for op: Dictionary in outposts_val:
		var owner_name := str(op.get("owner", "Survivor"))
		var is_lara := owner_name.to_lower().begins_with("lara")
		var kind := "lara" if is_lara else "maya"

		var ncar := Cruiser.new()
		ncar.name = "Cruiser_" + kind.capitalize()
		ncar.ai_controlled = true
		ncar.hull_tint = Color(0.76, 0.86, 0.72) if is_lara else Color(0.74, 0.84, 0.98)
		ncar.transform = op.car_spawn
		ncar.position.y = world.surface_height(ncar.position.x, ncar.position.z) + 0.08
		add_child(ncar)
		ncar.struck_infected.connect(_cruiser_hit)
		neighbor_cruisers.append(ncar)

		var route: Array[Vector2] = []
		if is_lara:
			route = [
				Vector2(-78.0, -42.0), Vector2(-72.0, -44.0), Vector2(-58.0, -68.0),
				Vector2(-52.0, -96.0), Vector2(-28.0, -114.0), Vector2(-2.0, -112.0),
				Vector2(24.0, -96.0), Vector2(30.0, -69.0), Vector2(0.0, -68.0),
				Vector2(-46.0, -68.0), Vector2(-58.0, -68.0), Vector2(-72.0, -44.0),
				Vector2(-81.0, -42.0), Vector2(-94.6, -42.0),
			]
		else:
			route = [
				Vector2(78.0, -41.5), Vector2(72.0, -40.0), Vector2(54.0, -69.5),
				Vector2(30.0, -69.0), Vector2(0.0, -68.0), Vector2(-46.0, -68.0),
				Vector2(-52.0, -96.0), Vector2(-28.0, -114.0), Vector2(-2.0, -112.0),
				Vector2(24.0, -96.0), Vector2(30.0, -69.0), Vector2(54.0, -69.5),
				Vector2(72.0, -40.0), Vector2(80.0, -41.5), Vector2(92.6, -41.5),
			]

		var npc := SURVIVOR_NPC_SCRIPT.new()
		npc.name = "Survivor_" + kind.capitalize()
		var patrol_pts: Array = op.get("patrol_points", [])
		npc.position = patrol_pts[0] if not patrol_pts.is_empty() else (ncar.global_position + Vector3(0, 0.1, 2.2))
		npc.cruiser = ncar
		add_child(npc)
		npc.configure({
			"name": owner_name,
			"kind": kind,
			"shelter": str(op.get("name", "Outpost")),
			"status": "West Ridge perimeter is holding. Check my bunker anytime." if is_lara else "East Pine is stocked. I run highway patrols toward Shelter 07.",
			"patrol_points": patrol_pts,
			"drive_route": route,
			"car_pad_pos": ncar.global_position,
			"initial_drive_delay": 6.0 if is_lara else 22.0,
		})
		survivor_neighbors.append(npc)

func _step_neighbor_survivors(delta: float) -> void:
	if survivor_neighbors.is_empty():
		return
	var is_night := rules != null and not rules.daylight()
	for npc in survivor_neighbors:
		if is_instance_valid(npc):
			npc.call("step", delta, eli.global_position, zombies, feedback, world, is_night)

func _interact_neighbor(kind: String) -> void:
	for npc in survivor_neighbors:
		if is_instance_valid(npc) and str(npc.get("character_kind")) == kind:
			rules.say(str(npc.call("interact", self)))
			return

func enter_watchtower_mg() -> void:
	if driving() or manning_mg or world == null:
		return
	manning_mg = true
	eli.set_seated(true)
	if is_instance_valid(eli.actor):
		eli.actor.hide()
	if world.has_method("set_mg_pose"):
		world.call("set_mg_pose", mg_yaw, mg_pitch, 0.0)
	if world.has_method("mg_operator_pos"):
		eli.global_position = world.call("mg_operator_pos")
	if is_instance_valid(mg_camera) and world.has_method("mg_camera_transform"):
		mg_camera.global_transform = world.call("mg_camera_transform")
		mg_camera.make_current()
	rules.say("Heavy Machine Gun manned (%d / %d). Hold Left Click for full-auto." % [mg_loaded, mg_reserve])

func _exit_watchtower_mg() -> void:
	if not manning_mg:
		return
	manning_mg = false
	if world != null and world.has_method("mg_operator_pos"):
		eli.global_position = world.call("mg_operator_pos")
	eli.reset_physics_interpolation()
	eli.set_seated(false)

func _step_watchtower_mg(delta: float, request_fire: bool) -> void:
	mg_cooldown = maxf(0.0, mg_cooldown - delta)
	mg_recoil = maxf(0.0, mg_recoil - delta * 8.5)
	if mg_reloading > 0.0:
		mg_reloading -= delta
		if mg_reloading <= 0.0:
			var take := mini(500 - mg_loaded, mg_reserve)
			mg_loaded += take
			mg_reserve -= take
			rules.say("500-round belt loaded (%d reserve)." % mg_reserve)
	if world != null and world.has_method("set_mg_pose"):
		world.call("set_mg_pose", mg_yaw, mg_pitch, mg_recoil)
	if world != null and world.has_method("mg_operator_pos"):
		eli.global_position = world.call("mg_operator_pos")
	if is_instance_valid(mg_camera) and world != null and world.has_method("mg_camera_transform"):
		mg_camera.global_transform = world.call("mg_camera_transform")
	if is_instance_valid(dog) and not dog.dead:
		dog.follow(delta, eli.global_position)
	_step_neighbor_survivors(delta)
	if Input.is_action_just_pressed("reload") and mg_reloading <= 0.0 and mg_loaded < 500 and mg_reserve > 0:
		mg_reloading = 2.4
		if DisplayServer.get_name() != "headless":
			feedback.reload.play()
		rules.say("Reloading 500-round ammo belt...")
	var fire_held := Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) or request_fire
	if fire_held and mg_cooldown <= 0.0 and mg_reloading <= 0.0:
		_fire_watchtower_mg()
	if Input.is_action_just_pressed("interact"):
		_exit_watchtower_mg()
		return
	_update_patrol(delta)

func _fire_watchtower_mg() -> void:
	if mg_loaded <= 0:
		if mg_reserve > 0:
			mg_reloading = 2.4
			if DisplayServer.get_name() != "headless":
				feedback.reload.play()
			rules.say("Belt empty — reloading 500-round belt...")
		else:
			mg_cooldown = 0.25
			if DisplayServer.get_name() != "headless":
				feedback.dry.play()
			rules.say("Out of MG ammo! Resupply at the watchtower ammo dump.")
		return
	mg_loaded -= 1
	mg_cooldown = 0.085
	mg_recoil = 1.0
	shots_fired += 1
	noise_time = 3.5
	var cam := mg_camera
	var center := cam.get_viewport().get_visible_rect().size * 0.5
	var eye := cam.project_ray_origin(center)
	var forward := cam.project_ray_normal(center)
	var far_point := eye + forward * 145.0
	var animal_check := _animal_ray(eye, far_point)
	if not animal_check.is_empty():
		mg_loaded += 1
		shots_fired -= 1
		rules.say("Friendly fire disabled — animals and survivors are protected.")
		return
	var aim_hit := _shot_ray(eye, far_point, Layers.SHOTS)
	var aim_at: Vector3 = aim_hit.position if not aim_hit.is_empty() else far_point
	var muzzle: Vector3 = world.call("mg_muzzle_position") if world.has_method("mg_muzzle_position") else eye
	if world.has_method("trigger_mg_flash"):
		world.call("trigger_mg_flash")
	world.alert_wildlife(eli.global_position, 44.0)
	feedback.fired(muzzle, aim_at, false, true, false, true)
	if not aim_hit.is_empty():
		_apply_bullet_hit(aim_hit, 2, false)

func _enter_copilot_by_name(car_name: String) -> void:
	for ncar in neighbor_cruisers:
		if is_instance_valid(ncar) and ncar.name == car_name:
			enter_copilot(ncar)
			return

func enter_copilot(ncar: Cruiser) -> void:
	if driving() or riding_copilot() or manning_mg or not is_instance_valid(ncar) or ncar.destroyed:
		return
	copilot_car = ncar
	copilot_driver = null
	for npc in survivor_neighbors:
		if is_instance_valid(npc) and npc.get("cruiser") == ncar:
			copilot_driver = npc
			npc.set("has_player_passenger", true)
			npc.set("player_wants_exit", false)
			break
	copilot_cockpit = false
	_copilot_yaw = ncar.rotation.y
	_copilot_pitch = -0.18
	eli.set_seated(true)
	eli.global_position = ncar.copilot_seat_position()
	eli.rotation.y = ncar.rotation.y
	eli.reset_physics_interpolation()
	eli.actor.passenger_pose(ncar.copilot_frame(), 0.0)
	eli.actor.reset_physics_interpolation()
	if is_instance_valid(dog) and not dog.dead and not dog.waiting:
		dog.ride(ncar.passenger_frame())
		dog.reset_physics_interpolation()
	if is_instance_valid(copilot_camera):
		_sync_copilot_camera()
		copilot_camera.make_current()
	var dname := str(copilot_driver.get("survivor_name")) if is_instance_valid(copilot_driver) else "Driver"
	rules.say("Riding co-passenger with %s. Press V for inside view, E to get out." % dname)

func _exit_copilot(force := false) -> void:
	if not riding_copilot():
		return
	var car := copilot_car
	if not force and absf(car.speed) >= 2.2:
		if is_instance_valid(copilot_driver):
			copilot_driver.set("player_wants_exit", true)
			rules.say("%s is slowing down to let you out..." % str(copilot_driver.get("survivor_name")))
		return
	var exit_pt := car.copilot_exit_position(eli.get_node("Body"), eli.get_rid())
	if exit_pt == Vector3.INF:
		if force:
			exit_pt = car.global_position + car.global_basis.x * 2.1 + Vector3.UP * 0.25
		else:
			rules.say("Passenger door is blocked.")
			return
	if is_instance_valid(copilot_driver):
		copilot_driver.set("has_player_passenger", false)
		copilot_driver.set("player_wants_exit", false)
	copilot_car = null
	copilot_driver = null
	eli.global_position = exit_pt
	eli.rotation.y = car.rotation.y
	eli.reset_physics_interpolation()
	eli.set_seated(false)
	if is_instance_valid(dog) and not dog.dead:
		dog.leave_vehicle(car.to_global(Vector3(1.63, 0.0, 0.55)), exit_pt)
		dog.reset_physics_interpolation()

func _step_copilot(delta: float) -> void:
	if not is_instance_valid(copilot_car) or copilot_car.destroyed:
		_exit_copilot(true)
		return
	eli.global_position = copilot_car.copilot_seat_position()
	eli.rotation.y = copilot_car.rotation.y
	if is_instance_valid(dog) and not dog.dead and not dog.riding:
		dog.follow(delta, eli.global_position)
	if is_instance_valid(ally):
		ally.call("step", delta, eli.global_position, zombies, feedback, true)
	_step_neighbor_survivors(delta)
	_update_patrol(delta)
	if is_instance_valid(copilot_driver) and bool(copilot_driver.get("player_wants_exit")) and absf(copilot_car.speed) < 1.4:
		_exit_copilot(true)
		return
	if Input.is_action_just_pressed("interact"):
		_exit_copilot()

func _sync_copilot_camera() -> void:
	if not is_instance_valid(copilot_camera) or not is_instance_valid(copilot_car):
		return
	if copilot_cockpit:
		var base_xf: Transform3D = copilot_car.copilot_view_transform()
		var look_rel := wrapf(_copilot_yaw - copilot_car.rotation.y, -1.35, 1.35)
		copilot_camera.global_position = base_xf.origin
		copilot_camera.global_basis = (base_xf.basis * Basis.from_euler(Vector3(clampf(_copilot_pitch, -0.52, 0.34), look_rel, 0.0))).orthonormalized()
	else:
		var pivot := copilot_car.get_global_transform_interpolated().origin + Vector3(0.0, 1.95, 0.0)
		var rot := Basis.from_euler(Vector3(_copilot_pitch, _copilot_yaw, 0.0))
		var desired := pivot + rot.z * 5.2
		var q := PhysicsRayQueryParameters3D.create(pivot, desired, Layers.SOLID, [copilot_car.get_rid(), eli.get_rid()])
		var hit := get_world_3d().direct_space_state.intersect_ray(q)
		copilot_camera.global_position = hit.position - rot.z * 0.25 if not hit.is_empty() else desired
		copilot_camera.global_basis = rot.orthonormalized()

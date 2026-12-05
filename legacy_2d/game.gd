extends Node2D

const MAP := preload("res://legacy_2d/shelter.gd")
const LOCKER := Vector2(631, 815)
const HATCH := Vector2(775, 342)
const RANGE := 51.0
const PEAK_START := 700.0
const PEAK_END := 750.0
const DAWN := 360.0
const DUSK := 1090.0
var daylight_solar := false
var ammo_capacity := 6
var reload_seconds := 0.78

@onready var survivor = $Survivor
@onready var hud = $HUD

var day := 14
var minutes := 1300.0
var health := 100.0
var energy := 83.0
var power := 68.0
var water := 32.0
var meals := 7
var torch_charge := 44.0
var dust := 68.0
var hygiene := 65
var fitness := 0
var growth := 0.62
var watered := false
var fed := false
var eggs := 0
var feed := 8
var repaired := false
var filter_found := false
var heard := false
var signal_age := -1.0
var last_raid := -1
var loaded := 0
var reserve := 0
var locker_spare := 6
var cooldown := 0.0
var reloading := 0.0
var attack_lock := 0.0
var nearest := ""
var notice := "The intake has gone quiet. Check the supply locker before heading out."
var notice_time := 10.0
var down := false
var zombies: Array[Dictionary] = []
var tracers: Array[Dictionary] = []

func _ready() -> void:
	_bind_key("walk_left", KEY_A, KEY_LEFT)
	_bind_key("walk_right", KEY_D, KEY_RIGHT)
	_bind_key("walk_up", KEY_W, KEY_UP)
	_bind_key("walk_down", KEY_S, KEY_DOWN)
	_bind_key("interact", KEY_E)
	_bind_key("torch", KEY_F)
	_bind_key("reload", KEY_R)
	_bind_key("wait_sun", KEY_T)
	_bind_key("fire", KEY_SPACE)
	_bind_key("restart", KEY_ENTER)
	var mouse := InputEventMouseButton.new()
	mouse.button_index = MOUSE_BUTTON_LEFT
	if not InputMap.action_has_event("fire", mouse):
		InputMap.action_add_event("fire", mouse)

func _bind_key(action: StringName, primary: Key, alternate: Key = KEY_NONE) -> void:
	if InputMap.has_action(action):
		return
	InputMap.add_action(action)
	for key in [primary, alternate]:
		if key == KEY_NONE:
			continue
		var event := InputEventKey.new()
		event.physical_keycode = key
		InputMap.action_add_event(action, event)

func _physics_process(delta: float) -> void:
	if down:
		if Input.is_action_just_pressed("restart"):
			get_tree().reload_current_scene()
		return
	advance_clock(delta * 2.2)
	notice_time = maxf(0, notice_time - delta)
	cooldown = maxf(0, cooldown - delta)
	attack_lock = maxf(0, attack_lock - delta)
	if reloading > 0.0:
		reloading -= delta
		if reloading <= 0.0:
			_finish_reload()
	if survivor.torch:
		torch_charge = maxf(0, torch_charge - delta * 0.60)
		if torch_charge <= 0:
			survivor.torch = false
			say("The torch is empty. Return to the dock.")
	_update_nearest()
	_update_zombies(delta)
	if down:
		return
	if Input.is_action_just_pressed("interact") and not nearest.is_empty():
		interact(nearest)
	if Input.is_action_just_pressed("torch"):
		if torch_charge > 0:
			survivor.torch = not survivor.torch
		else:
			say("Torch empty. Recharge during the solar window.")
	if Input.is_action_just_pressed("reload"):
		_start_reload()
	if Input.is_action_just_pressed("fire"):
		fire()
	if Input.is_action_just_pressed("wait_sun") and nearest == "charger":
		if peak():
			say("The solar window is already open.")
		else:
			advance_clock(fposmod(PEAK_START - minutes, 1440.0))
			say("The clouds thin. The solar dock is live for 50 game minutes.")
	for tracer in tracers:
		tracer.life -= delta
	while not tracers.is_empty() and tracers[0].life <= 0:
		tracers.pop_front()
	queue_redraw()

func peak() -> bool:
	return minutes >= PEAK_START and minutes < PEAK_END

func daylight() -> bool:
	return minutes >= DAWN and minutes < DUSK

func solar_output() -> int:
	if peak():
		return 86 if dust < 38 else 32
	if daylight_solar and daylight():
		return 24 if dust < 38 else 9
	return 0

func intake() -> bool:
	return repaired or day % 3 != 2

func clock() -> String:
	return "%02d:%02d" % [int(minutes) / 60, int(minutes) % 60]

func say(message: String) -> void:
	notice = message
	notice_time = 5.0

func advance_clock(elapsed: float) -> void:
	if signal_age >= 0.0:
		signal_age += elapsed
	energy = maxf(0.0, energy - elapsed * (0.022 if meals > 0 else 0.065))
	dust = minf(100.0, dust + elapsed * 0.006)
	while elapsed > 0.001:
		var boundary := 1440.0
		for event_minute in [DUSK, PEAK_END, PEAK_START, DAWN]:
			if minutes < event_minute:
				boundary = event_minute
		var step := minf(elapsed, boundary - minutes)
		var rate := -0.025
		if peak():
			rate = 0.46 if dust < 38 else 0.19
		elif daylight_solar and daylight():
			rate = 0.061 if dust < 38 else 0.026
		power = clampf(power + step * rate, 0, 100)
		if intake() and power > 0:
			water = minf(60, water + step * 0.035)
		if watered and power > 0:
			growth = minf(1.0, growth + step * 0.003)
		minutes = boundary if step == boundary - minutes else minutes + step
		elapsed -= step
		if minutes >= 1440.0:
			minutes = 0
			day += 1
			meals = maxi(0, meals - 1)
			water = maxf(0.0, water - 3.0)
			if fed:
				eggs = mini(eggs + 2, 6)
			fed = false
			watered = false
			repaired = false

func _update_nearest() -> void:
	nearest = ""
	var best := RANGE * RANGE
	for id in MAP.STATIONS:
		var d: float = survivor.position.distance_squared_to(MAP.STATIONS[id][1])
		if d < best:
			best = d
			nearest = id

func objective() -> String:
	if not survivor.equipped:
		return "Find the supply locker in the workshop."
	if not filter_found and not repaired and day == 14:
		return "Go through the hatch and search the pump shed."
	if filter_found and not repaired and not intake():
		return "Fit the spare filter at the water cistern."
	if signal_age < 0:
		return "Send a call from the radio room."
	if not heard:
		return "Check the radio for a reply after 30 game minutes."
	return "Contact made. Keep the shelter running."

func prompt() -> String:
	match nearest:
		"arms": return "E  Equip sidearm and take ammo" if not survivor.equipped else "E  Check spare ammunition"
		"shed": return "E  Search the pump shed"
		"array": return "E  Wipe dust from the panels"
		"water": return "E  Check the intake"
		"charger": return "E  Dock torch     T  Wait for daylight" if daylight_solar else "E  Dock torch     T  Wait for peak sun"
		"radio": return "E  Transmit" if signal_age < 0 else "E  Listen on shortwave"
		"meal": return "E  Cook and eat"
		"bed": return "E  Sleep for three game hours"
		"wash": return "E  Wash at the basin"
		"exercise": return "E  Exercise"
		"garden": return "E  Harvest greens" if growth >= 1 else "E  Tend the beds"
		"coop": return "E  Collect eggs" if eggs > 0 else "E  Feed the hens"
		_: return ""

func interact(id: String) -> void:
	match id:
		"arms":
			if not survivor.equipped:
				survivor.equipped = true
				loaded = ammo_capacity
				reserve = 12
				say("Sidearm equipped. Click to fire. R reloads.")
			elif locker_spare > 0:
				reserve += locker_spare
				locker_spare = 0
				say("You took the last six spare rounds from the locker.")
			else:
				say("The supply locker is empty.")
		"shed":
			if filter_found or repaired:
				say("The shelves are empty.")
			elif not survivor.torch and not peak():
				say("Too dark to search. Press F to switch on the torch.")
			else:
				filter_found = true
				reserve += 4
				say("Spare filter and four rounds found. Return through the hatch.")
		"array":
			dust = 8.0
			say("Panels cleaned. The battery bank gains more power at noon.")
		"water":
			if intake():
				say("Intake flowing. Stored water %d L." % int(water))
			elif not filter_found:
				say("The intake is dry. Look for a spare filter at the pump shed.")
			elif power < 6:
				say("The pump needs 6% bunker power to prime.")
			else:
				repaired = true
				filter_found = false
				power -= 6
				water = minf(water + 8, 60)
				say("The intake caught. Eight liters recovered and the tank is refilling.")
		"charger":
			var can_charge := peak() or (daylight_solar and daylight())
			if not can_charge:
				say("Solar is offline until dawn. Press T at the dock to wait.")
			elif torch_charge >= 99.0:
				say("The torch is already charged.")
			elif (minutes + 20 > DUSK if daylight_solar else minutes + 20 > PEAK_END):
				say("Fewer than 20 game minutes of usable light remain.")
			else:
				survivor.torch = false
				var gain := 48.0 if dust < 38 else 18.0
				torch_charge = minf(100, torch_charge + gain * (1.0 if peak() else 0.37))
				advance_clock(20)
				say("Torch charged to %d%%." % int(torch_charge))
		"radio":
			if heard:
				say("The last reply is recorded. Keep the radio on standby.")
			elif signal_age < 0 and power >= 8:
				power -= 8
				signal_age = 0
				say("“Shelter Seven, Blackpine Ridge. Is anyone receiving?”")
			elif signal_age >= 30 and power >= 3:
				power -= 3
				heard = true
				say("“Shelter Seven, we hear you. Keep your light down.”")
			elif signal_age >= 0 and signal_age < 30:
				say("Only static. Give it at least 30 game minutes.")
			else:
				say("Insufficient battery power for the radio.")
		"meal":
			if meals > 0 and water >= 2:
				meals -= 1
				water -= 2
				energy = minf(100, energy + 27)
				health = minf(100, health + 12)
				say("You ate a hot meal and recovered energy.")
			else:
				say("Cooking takes one meal and two liters of water.")
		"bed":
			advance_clock(180)
			energy = minf(100, energy + 33 + fitness)
			say("Three hours of sleep restored your energy.")
		"wash":
			if hygiene >= 90:
				say("You're already clean.")
			elif water >= 3:
				water -= 3
				hygiene = mini(100, hygiene + 32)
				say("Basin wash complete. Hygiene %d%%." % hygiene)
			else:
				say("Washing takes three liters of water.")
		"exercise":
			if energy >= 18:
				energy -= 12
				hygiene = maxi(0, hygiene - 8)
				fitness = mini(20, fitness + 3)
				say("Workout complete. Fitness improves sleep recovery.")
			else:
				say("You're too tired to train. Eat or get some sleep.")
		"garden":
			if growth >= 1:
				meals += 3
				growth = 0.18
				say("Three meals of greens harvested.")
			elif watered:
				say("The beds are moist. Growth %d%%." % int(growth * 100))
			elif water >= 4:
				water -= 4
				watered = true
				say("Beds watered. The lamps will finish the job.")
			else:
				say("The beds need four liters of water.")
		"coop":
			if eggs > 0:
				meals += eggs
				eggs = 0
				say("Eggs collected and added to your food reserve.")
			elif fed:
				say("The hens have feed. Check for eggs after midnight.")
			elif feed > 0 and water >= 2:
				feed -= 1
				water -= 2
				fed = true
				say("The hens are fed. Eggs should be ready after midnight.")
			else:
				say("Feeding the hens takes one scoop and two liters.")

func _update_zombies(delta: float) -> void:
	var exposed: bool = survivor.position.y < 317
	if exposed and last_raid != day:
		last_raid = day
		var spawn_points := [Vector2(555, 131), Vector2(960, 104), Vector2(1380, 159)]
		for index in range(3 - zombies.size()):
			var at: Vector2 = spawn_points[index]
			zombies.append({"position": at, "direction": Vector2.DOWN, "health": 2, "flash": 0.0, "stride": 0.0})
		say("Movement on the ridge. Keep a clear route back to the hatch.")
	for index in range(zombies.size()):
		var zombie := zombies[index]
		zombie.flash = maxf(0, zombie.flash - delta)
		var at: Vector2 = zombie.position
		var target: Vector2 = survivor.position if exposed else Vector2(clampf(at.x, 240, 1360), 255)
		var distance := at.distance_to(target)
		if distance > (15.0 if exposed else 8.0):
			var direction := at.direction_to(target)
			var separation := Vector2.ZERO
			for other_index in range(zombies.size()):
				if index == other_index:
					continue
				var away: Vector2 = at - zombies[other_index].position
				if away.length_squared() < 25.0 * 25.0:
					separation += away.normalized() * 0.65
			zombie.direction = direction
			zombie.position += (direction + separation).normalized() * (65 if exposed else 25) * delta
			zombie.position.y = clampf(zombie.position.y, 27, 327)
			zombie.stride += delta * 8.0
		if exposed and distance < 24 and attack_lock <= 0:
			attack_lock = 0.85
			health = maxf(0, health - 20)
			survivor.hurt = 0.35
			if health <= 0:
				down = true
				queue_redraw()
			else:
				say("You were hit. Break away and make for the hatch.")

func _start_reload() -> void:
	if not survivor.equipped or reloading > 0 or loaded >= ammo_capacity:
		return
	if reserve <= 0:
		say("No spare ammunition.")
		return
	reloading = reload_seconds
	say("Reloading…")

func _finish_reload() -> void:
	var rounds := mini(maxi(0, ammo_capacity - loaded), reserve)
	reserve -= rounds
	loaded += rounds
	say("Reloaded.")

func fire() -> void:
	if not survivor.equipped:
		say("The sidearm is in the workshop supply locker.")
		return
	if cooldown > 0 or reloading > 0:
		return
	cooldown = 0.28
	if loaded <= 0:
		say("Empty. Press R to reload." if reserve > 0 else "No ammunition left.")
		return
	loaded -= 1
	var start: Vector2 = survivor.position
	var direction: Vector2 = survivor.direction
	var limit := 405.0
	var query := PhysicsRayQueryParameters2D.create(start, start + direction * limit, 1)
	var hit := get_world_2d().direct_space_state.intersect_ray(query)
	if not hit.is_empty():
		limit = start.distance_to(hit.position)
	var target := -1
	for i in range(zombies.size()):
		var offset: Vector2 = zombies[i].position - start
		var projection := offset.dot(direction)
		if projection > 0 and projection < limit and absf(offset.cross(direction)) < 13.0:
			limit = projection
			target = i
	if target >= 0:
		zombies[target].health -= 1
		zombies[target].flash = 0.17
		if zombies[target].health <= 0:
			zombies.remove_at(target)
	tracers.append({"from": start + direction * 13.0, "to": start + direction * maxf(13, limit), "life": 0.11})

func _draw() -> void:
	if not is_instance_valid(survivor):
		return
	var font := ThemeDB.fallback_font
	if peak():
		draw_rect(Rect2(20, 20, 1560, 330), Color(0.54, 0.57, 0.41, 0.09))
	draw_string(font, Vector2(716, 305), "BLACKPINE RIDGE", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color("#d3c4a0"))
	for id in MAP.STATIONS:
		var station: Array = MAP.STATIONS[id]
		var at: Vector2 = station[1]
		var color: Color = station[2]
		var active: bool = nearest == id
		draw_circle(at, 12 if active else 8, Color(0.06, 0.07, 0.055, 0.8))
		draw_arc(at, 11 if active else 7, 0, TAU, 22, color, 2 if active else 1, true)
		draw_circle(at, 2.4 if active else 1.5, color, true, -1, true)
		var label: String = station[0]
		var width := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
		draw_rect(Rect2(at + Vector2(-width * 0.5 - 5, 15), Vector2(width + 10, 18)), Color(0.07, 0.08, 0.06, 0.83))
		draw_string(font, at + Vector2(-width * 0.5, 29), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, color)
	var goal := _goal_position()
	if goal != Vector2.ZERO:
		var glow := 0.42 + sin(Time.get_ticks_msec() * 0.004) * 0.16
		draw_arc(goal, 17, 0, TAU, 30, Color(0.98, 0.73, 0.37, glow), 2, true)
	for zombie in zombies:
		var at: Vector2 = zombie.position
		var dir: Vector2 = zombie.direction
		var side := dir.orthogonal()
		draw_circle(at + Vector2(4, 4), 14, Color(0.02, 0.025, 0.02, 0.64))
		var clothing := Color("#aa6b56") if zombie.flash > 0 else Color("#697665")
		draw_line(at - side * 7, at + side * 8, clothing, 10, true)
		draw_circle(at + dir * 3, 5, Color("#aaa58b"), true, -1, true)
		var sway := sin(zombie.stride) * 4.0
		draw_line(at + side * 7, at + side * 8 + dir * (9 + sway), Color("#868974"), 3, true)
		draw_line(at - side * 5, at - side * 7 + dir * (10 - sway), Color("#868974"), 3, true)
	for tracer in tracers:
		draw_line(tracer.from, tracer.to, Color(1, 0.8, 0.45, tracer.life * 7.0), 1.8, true)
		draw_circle(tracer.from, 7.0 * tracer.life / 0.11, Color("#ffe1a2"), true, -1, true)

func _goal_position() -> Vector2:
	if not survivor.equipped:
		return LOCKER
	if not filter_found and not repaired and day == 14:
		return HATCH if survivor.position.y > 351 else MAP.STATIONS.shed[1]
	if filter_found and not repaired and not intake():
		return HATCH if survivor.position.y < 351 else MAP.STATIONS.water[1]
	if not heard:
		return MAP.STATIONS.radio[1]
	return Vector2.ZERO

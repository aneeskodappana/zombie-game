class_name SurvivalRules
extends RefCounted
## Survival state and the rules for using bunker stations (food, water, power,
## torch, radio...). Pure logic: no nodes, no physics. Numbers come from a
## SurvivalConfig resource so each world can tune them.
## Station ids ("arms", "shed", "water"...) match Interactable.id in the world scene.

enum ShelterStep { INACTIVE, INSPECT, FIND_FILTER, INSTALL_FILTER, COMPLETE }

var config: SurvivalConfig
var shelter_step := ShelterStep.INACTIVE
var survivor  ## Needs `equipped` and `torch` properties (the player).
var medic_bonus := 1.0
var daylight_solar := true
var ammo_capacity := 24
var reload_seconds := 3.2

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
var loaded := 0
var reserve := 0
var locker_spare := 36
var cooldown := 0.0
var reloading := 0.0
var nearest := ""
var notice := ""
var notice_time := 8.0

func _init(settings: SurvivalConfig) -> void:
	config = settings
	if config.restore_shelter_07:
		shelter_step = ShelterStep.INSPECT
	daylight_solar = settings.daylight_solar
	day = settings.start_day
	minutes = settings.start_minutes
	health = settings.health
	energy = settings.energy
	power = settings.power
	water = settings.water
	meals = settings.meals
	torch_charge = settings.torch_charge
	dust = settings.dust
	hygiene = settings.hygiene
	feed = settings.feed
	locker_spare = settings.locker_spare
	notice = "The shelter's water intake has stopped." if config.restore_shelter_07 else settings.opening_notice

func shelter_mission_active() -> bool:
	return shelter_step in [ShelterStep.INSPECT, ShelterStep.FIND_FILTER, ShelterStep.INSTALL_FILTER]

## Game minutes that pass per real second right now.
func clock_rate() -> float:
	if peak():
		return config.peak_rate
	return config.day_rate if daylight() else config.night_rate

func peak() -> bool:
	return minutes >= config.peak_start and minutes < config.peak_end

func daylight() -> bool:
	return minutes >= config.dawn and minutes < config.dusk

func solar_output() -> int:
	if peak():
		return 86 if dust < 38 else 32
	if daylight_solar and daylight():
		return 24 if dust < 38 else 9
	return 0

func intake() -> bool:
	if shelter_step != ShelterStep.INACTIVE:
		return shelter_step == ShelterStep.COMPLETE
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
		for event_minute in [config.dusk, config.peak_end, config.peak_start, config.dawn]:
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


func prompt() -> String:
	match nearest:
		"arms": return "E  Equip sidearm and take ammo" if not survivor.equipped else "E  Check spare ammunition"
		"shed": return "E  Take the spare filter" if shelter_step in [ShelterStep.INSPECT, ShelterStep.FIND_FILTER] else "E  Search the pump shed"
		"array": return "E  Wipe dust from the panels"
		"water": return "E  Install the spare filter" if shelter_step == ShelterStep.INSTALL_FILTER else "E  Check the intake"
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
				reserve = 96
				say("Sidearm equipped. Click to fire. R reloads.")
			elif locker_spare > 0:
				reserve += locker_spare
				locker_spare = 0
				say("You took thirty-six spare rounds from the locker.")
			else:
				say("The supply locker is empty.")
		"shed":
			if shelter_step in [ShelterStep.INSPECT, ShelterStep.FIND_FILTER]:
				filter_found = true
				shelter_step = ShelterStep.INSTALL_FILTER
				say("Spare filter found. Return to the cistern in Shelter 07.")
			elif filter_found or repaired or shelter_step == ShelterStep.COMPLETE:
				say("The shelves are empty.")
			elif not survivor.torch and not peak():
				say("Too dark to search. Press F to switch on the torch.")
			else:
				filter_found = true
				reserve += 18
				say("Spare filter and eighteen rounds found. Return through the hatch.")
		"array":
			dust = 8.0
			say("Panels cleaned. The battery bank gains more power at noon.")
		"water":
			if shelter_step == ShelterStep.INSPECT:
				shelter_step = ShelterStep.FIND_FILTER
				say("The filter is clogged. There's a spare in the Pump Shed.")
			elif shelter_step == ShelterStep.FIND_FILTER:
				say("Find the spare filter at the Pump Shed.")
			elif shelter_step == ShelterStep.INSTALL_FILTER:
				filter_found = false
				shelter_step = ShelterStep.COMPLETE
				water = minf(water + 8, 60)
				say("Shelter 07 restored. The intake is flowing again.")
			elif intake():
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
			elif (minutes + 20 > config.dusk if daylight_solar else minutes + 20 > config.peak_end):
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
				energy = minf(100, energy + 27 * medic_bonus)
				health = minf(100, health + 12 * medic_bonus)
				say("You ate a hot meal and recovered energy.")
			else:
				say("Cooking takes one meal and two liters of water.")
		"bed":
			advance_clock(180)
			energy = minf(100, energy + (33 + fitness) * medic_bonus)
			health = minf(100, health + 8 * medic_bonus)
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

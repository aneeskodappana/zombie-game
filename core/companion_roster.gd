class_name CompanionRoster
extends RefCounted
## Tracks rescued animal companions, their care/bonding stats (trust, hunger,
## happiness, energy), sanctuary state, and passive/active companion abilities.
## Also stores the chosen human radio ally (Level 3 teammate preview).

const COMPANION_ORDER := ["dog", "fox", "deer", "owl", "shepherd", "tiger"]

var animals: Dictionary = {}
var owl_scout_timer := 0.0
var scent_trail_timer := 0.0
var scent_target_pos := Vector3.INF
var scent_target_label := ""

## Human teammate radio contact (Level 3 preview / passive perk)
var ally_contacted := false
var ally_name := "Maya"
var ally_gender := "Girl"
var ally_role := "Navigator"

func _init() -> void:
	animals = {
		"dog": {
			"id": "dog",
			"name": "Scout",
			"species": "Guardian Dog",
			"rescued": true,
			"trust": 68.0,
			"hunger": 80.0,
			"happiness": 76.0,
			"energy": 90.0,
			"ability": "Scent Track & Threat Sense",
			"desc": "Warns of nearby infected and sniffs out scent trails to clues or trapped animals (Press B).",
			"location": "With you",
		},
		"fox": {
			"id": "fox",
			"name": "Pip",
			"species": "Forest Fox",
			"rescued": false,
			"trust": 25.0,
			"hunger": 42.0,
			"happiness": 35.0,
			"energy": 55.0,
			"ability": "Forager Instinct",
			"desc": "Highlights nearby roadside supply crates and hidden caches on your minimap.",
			"location": "West pine hollow",
		},
		"deer": {
			"id": "deer",
			"name": "Willow",
			"species": "Woodland Deer",
			"rescued": false,
			"trust": 20.0,
			"hunger": 50.0,
			"happiness": 38.0,
			"energy": 60.0,
			"ability": "Quiet Forest Paths",
			"desc": "Teaches silent footing outdoors: reduces infected sight detection range by 22%.",
			"location": "Logging trail clearing",
		},
		"owl": {
			"id": "owl",
			"name": "Barnaby",
			"species": "Barn Owl",
			"rescued": false,
			"trust": 30.0,
			"hunger": 48.0,
			"happiness": 40.0,
			"energy": 70.0,
			"ability": "Aerial Recon",
			"desc": "Scouts from above when called (Press B), revealing clues, rescues, and threats on the minimap.",
			"location": "East ridge boulders",
		},
		"shepherd": {
			"id": "shepherd",
			"name": "Max",
			"species": "Stray Shepherd",
			"rescued": false,
			"trust": 28.0,
			"hunger": 38.0,
			"happiness": 34.0,
			"energy": 52.0,
			"ability": "Watchful Guardian",
			"desc": "Extends threat warning range by +8m and steadies Scout in tense encounters.",
			"location": "Checkpoint ridge",
		},
		"tiger": {
			"id": "tiger",
			"name": "Raja",
			"species": "Forest Tiger",
			"rescued": false,
			"trust": 24.0,
			"hunger": 40.0,
			"happiness": 32.0,
			"energy": 64.0,
			"ability": "Apex Presence",
			"desc": "Intimidates nearby infected (-20% hearing radius) and boosts Scout's warning range by +6m.",
			"location": "North trapper ridge",
		},
	}

func step(real_delta: float, game_minutes_elapsed: float) -> void:
	owl_scout_timer = maxf(0.0, owl_scout_timer - real_delta)
	scent_trail_timer = maxf(0.0, scent_trail_timer - real_delta)
	if scent_trail_timer <= 0.0:
		scent_target_pos = Vector3.INF
		scent_target_label = ""
	for id in animals:
		var a: Dictionary = animals[id]
		if not a.rescued:
			continue
		a.hunger = maxf(10.0, float(a.hunger) - game_minutes_elapsed * 0.018)
		a.happiness = maxf(18.0, float(a.happiness) - game_minutes_elapsed * 0.011)
		a.energy = minf(100.0, float(a.energy) + game_minutes_elapsed * 0.015)

func rescue(id: String) -> Dictionary:
	var a: Dictionary = animals.get(id, {})
	if a.is_empty():
		return {}
	a.rescued = true
	a.trust = maxf(float(a.trust), 62.0)
	a.hunger = maxf(float(a.hunger), 74.0)
	a.happiness = maxf(float(a.happiness), 78.0)
	a.energy = 85.0
	a.location = "Shelter Sanctuary"
	return a

func comfort(id: String) -> String:
	var a: Dictionary = animals.get(id, {})
	if a.is_empty() or not a.rescued:
		return ""
	a.happiness = minf(100.0, float(a.happiness) + 18.0)
	a.trust = minf(100.0, float(a.trust) + 6.0)
	return "%s leans in happily. Trust %d%%, Happiness %d%%." % [a.name, int(a.trust), int(a.happiness)]

func feed(id: String) -> String:
	var a: Dictionary = animals.get(id, {})
	if a.is_empty() or not a.rescued:
		return ""
	a.hunger = minf(100.0, float(a.hunger) + 32.0)
	a.happiness = minf(100.0, float(a.happiness) + 12.0)
	a.trust = minf(100.0, float(a.trust) + 8.0)
	a.energy = minf(100.0, float(a.energy) + 15.0)
	return "Fed %s. Hunger %d%%, Trust %d%%." % [a.name, int(a.hunger), int(a.trust)]

func feed_sanctuary() -> int:
	var count := 0
	for id in animals:
		var a: Dictionary = animals[id]
		if a.rescued:
			a.hunger = minf(100.0, float(a.hunger) + 28.0)
			a.happiness = minf(100.0, float(a.happiness) + 14.0)
			a.trust = minf(100.0, float(a.trust) + 5.0)
			count += 1
	return count

func rescued_count() -> int:
	var n := 0
	for id in animals:
		if animals[id].rescued:
			n += 1
	return n

func total_count() -> int:
	return animals.size()

func is_rescued(id: String) -> bool:
	return bool(animals.get(id, {}).get("rescued", false))

func stealth_sight_multiplier() -> float:
	var mult := 1.0
	if is_rescued("deer"):
		mult *= 0.78
	if ally_contacted and ally_role == "Navigator":
		mult *= 0.90
	return mult

func threat_sense_bonus() -> float:
	var bonus := 0.0
	if is_rescued("shepherd"):
		bonus += 8.0
	if is_rescued("tiger"):
		bonus += 6.0
	var dog_trust := float(animals.get("dog", {}).get("trust", 60.0))
	bonus += (dog_trust - 50.0) * 0.12
	return maxf(0.0, bonus)

func hearing_deterrent_multiplier() -> float:
	return 0.80 if is_rescued("tiger") else 1.0

func forager_active() -> bool:
	return is_rescued("fox")

func set_radio_ally(p_name: String, p_gender: String, p_role: String) -> void:
	ally_contacted = true
	ally_name = p_name
	ally_gender = p_gender
	ally_role = p_role

func ally_perk_summary() -> String:
	if not ally_contacted:
		return "No long-range ally linked yet."
	match ally_role:
		"Medic":
			return "Medic (+25% meal & sleep recovery)"
		"Navigator":
			return "Navigator (+20% owl/scent recon & stealth)"
		"Crafter":
			return "Crafter (+1 bonus decoy/bolt per craft)"
		"Mechanic":
			return "Mechanic (Cruiser hull auto-patches near Shelter)"
		_:
			return ally_role

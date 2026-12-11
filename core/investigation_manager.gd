class_name InvestigationManager
extends RefCounted
## Manages the detective mystery thread: clues, UV evidence, field photos,
## evidence board deductions, active leads, and research salvage.

enum ConvoyStep { TAPE, MANIFEST, CONNECT, CHECKPOINT, COMPLETE }
enum RelayStep { RECOVER, RETREAT, CONNECT, COMPLETE }

const CLUE_ORDER := [
	"radio_tape",
	"uv_manifest",
	"checkpoint_log",
	"relay_sample",
	"campfire_notes",
	"west_recording",
]

var clues: Dictionary = {}
var deductions: Array[Dictionary] = []
var photos: Array[Dictionary] = []
var salvage := 15
var sample_analyzed := false
var relay_sample_secured := false

func _init() -> void:
	clues = {
		"radio_tape": {
			"id": "radio_tape",
			"title": "Fragmented Shortwave Tape",
			"location": "Shelter 07 Radio Room",
			"tag": "AUDIO",
			"requires_uv": false,
			"found": false,
			"summary": "\"...Convoy 4 stalled on Hwy 7. Dr. Elena Vance hid the cargo manifest inside the Pump Shed before dark.\"",
			"hint": "Inspect the shortwave console in the Radio Room.",
		},
		"uv_manifest": {
			"id": "uv_manifest",
			"title": "UV-Marked Cargo Manifest",
			"location": "Pump Shed Yard",
			"tag": "UV TRACE",
			"requires_uv": true,
			"found": false,
			"summary": "UV cipher Δ-07: \"Bio-samples rerouted via Checkpoint 07 to North Relay. Acoustic sensitivity rising.\"",
			"hint": "Shine UV Light (U) near the Pump Shed shelves to spot hidden markings.",
		},
		"checkpoint_log": {
			"id": "checkpoint_log",
			"title": "Checkpoint 07 Transit Log",
			"location": "Checkpoint 07",
			"tag": "DOCUMENT",
			"requires_uv": false,
			"found": false,
			"summary": "02:14 — Lab van bound for North Relay with Cryo Case B. Guards warned that gunfire draws infected from 24m.",
			"hint": "Search the Checkpoint 07 guardhouse north of the gate.",
		},
		"relay_sample": {
			"id": "relay_sample",
			"title": "Project Chrysalis Sample Vial",
			"location": "North Relay Outpost",
			"tag": "SAMPLE",
			"requires_uv": false,
			"found": false,
			"summary": "Sealed containment vial labeled CHRYSALIS STRAIN-04. Cold slows spore spread; water carries traces.",
			"hint": "Reach the North Relay outpost along Highway 7.",
		},
		"campfire_notes": {
			"id": "campfire_notes",
			"title": "Dr. Vance's Field Journal",
			"location": "Distant Campfire",
			"tag": "JOURNAL",
			"requires_uv": true,
			"found": false,
			"summary": "UV margin note: \"If Blackpine falls, survivors should climb to the Mountain Observatory or reach the Flooded Lab.\"",
			"hint": "Check the embers at the distant campfire northeast of the highway.",
		},
		"west_recording": {
			"id": "west_recording",
			"title": "Survivor Frequency Log",
			"location": "West Outpost / East Lookout",
			"tag": "SIGNAL",
			"requires_uv": false,
			"found": false,
			"summary": "Handwritten note: \"Safe Haven valley beacon active on 142.8 MHz. Friendly survivor monitoring shortwave.\"",
			"hint": "Explore the West Outpost or East Lookout.",
		},
	}

	deductions = [
		{
			"id": "convoy_trail",
			"pair": ["radio_tape", "uv_manifest"],
			"title": "Convoy 4 Route Confirmed",
			"outcome": "Dr. Vance diverted Project Chrysalis samples through Checkpoint 07 toward North Relay. Shortwave ally contact unlocked.",
			"reward_salvage": 20,
			"solved": false,
		},
		{
			"id": "chrysalis_origin",
			"pair": ["checkpoint_log", "relay_sample"],
			"title": "Project Chrysalis: Strain 04",
			"outcome": "The outbreak began with a containment breach of Strain 04, producing hearing-sensitive infected along the highway.",
			"reward_salvage": 25,
			"solved": false,
		},
		{
			"id": "wild_escape",
			"pair": ["campfire_notes", "west_recording"],
			"title": "The Wild Escape Route",
			"outcome": "Dr. Vance's trail points beyond Blackpine Ridge toward the Frozen Mountains Observatory and a hidden Sanctuary valley.",
			"reward_salvage": 30,
			"solved": false,
		},
	]

func discover_clue(id: String) -> Dictionary:
	var c: Dictionary = clues.get(id, {})
	if c.is_empty() or c.found:
		return {}
	c.found = true
	salvage += 8
	return c

func found_count() -> int:
	var n := 0
	for id in clues:
		if clues[id].found:
			n += 1
	return n

func solved_count() -> int:
	var n := 0
	for d in deductions:
		if d.solved:
			n += 1
	return n

func has_deduction(id: String) -> bool:
	for deduction in deductions:
		if deduction.id == id:
			return deduction.solved
	return false

func convoy_step() -> ConvoyStep:
	if not clues["radio_tape"].found:
		return ConvoyStep.TAPE
	if not clues["uv_manifest"].found:
		return ConvoyStep.MANIFEST
	if not has_deduction("convoy_trail"):
		return ConvoyStep.CONNECT
	if not clues["checkpoint_log"].found:
		return ConvoyStep.CHECKPOINT
	return ConvoyStep.COMPLETE

func relay_step() -> RelayStep:
	if not clues["relay_sample"].found:
		return RelayStep.RECOVER
	if not relay_sample_secured:
		return RelayStep.RETREAT
	return RelayStep.COMPLETE if has_deduction("chrysalis_origin") else RelayStep.CONNECT

func try_deduce(clue_a: String, clue_b: String) -> Dictionary:
	if clue_a == clue_b or clue_a.is_empty() or clue_b.is_empty():
		return {"ok": false, "msg": "Select two different clues to connect on the board."}
	if not bool(clues.get(clue_a, {}).get("found", false)) or not bool(clues.get(clue_b, {}).get("found", false)):
		return {"ok": false, "msg": "Discover both clues in the field before connecting them."}
	for d in deductions:
		var pair: Array = d.pair
		if (pair[0] == clue_a and pair[1] == clue_b) or (pair[0] == clue_b and pair[1] == clue_a):
			if d.solved:
				return {"ok": false, "msg": "Already deduced: %s." % d.title}
			d.solved = true
			salvage += int(d.reward_salvage)
			return {"ok": true, "title": d.title, "outcome": d.outcome, "salvage": d.reward_salvage}
	return {"ok": false, "msg": "No direct link yet — compare locations, timestamps, and tags."}

func add_photo(subject_id: String, title: String, note: String, day: int, clock_str: String) -> bool:
	for p in photos:
		if p.id == subject_id:
			return false
	photos.append({
		"id": subject_id,
		"title": title,
		"note": note,
		"time": "Day %02d  %s" % [day, clock_str],
	})
	salvage += 5
	return true

func active_lead_text() -> String:
	if not clues["radio_tape"].found:
		return "Check the Radio Room tape or Pump Shed with UV Light (U)"
	if not clues["uv_manifest"].found:
		return "Search the Pump Shed yard using UV Light (U) for hidden markings"
	if not has_deduction("convoy_trail"):
		return "Open Evidence Board (J) to connect Shortwave Tape + UV Manifest"
	if not clues["checkpoint_log"].found:
		return "Follow Hwy 7 north to investigate Checkpoint 07"
	if not clues["relay_sample"].found:
		return "Collect the Chrysalis sample vial at North Relay"
	if not has_deduction("chrysalis_origin"):
		return "Connect Transit Log + Chrysalis Sample on the Evidence Board (J)"
	if not clues["campfire_notes"].found or not clues["west_recording"].found:
		return "Investigate the Distant Campfire & West Outpost for Dr. Vance's trail"
	if not has_deduction("wild_escape"):
		return "Connect Field Journal + Frequency Log on the Evidence Board (J)"
	return "Chapter 1 Mystery Solved — Care for your Sanctuary & explore freely!"

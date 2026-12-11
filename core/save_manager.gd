class_name SaveManager
extends RefCounted
## JSON save/load persistence for The Last Girl: Wild Escape.
## Stores survival stats, inventory/ammo, investigation clues/deductions/photos,
## companion rescues, human ally, active world scene, and world state.

const SAVE_PATH := "user://savegame.json"
const AUTOSAVE_PATH := "user://shelter_autosave.json"

static func has_save(path := SAVE_PATH) -> bool:
	return FileAccess.file_exists(path)

static func quick_load_path() -> String:
	return SAVE_PATH if has_save() else AUTOSAVE_PATH

static func save_game(session, path := SAVE_PATH) -> String:
	if session == null or session.rules == null or session.world == null:
		return "Nothing ready to save yet."
	session.weapon_ammo[session.weapon_slot] = Vector2i(session.rules.loaded, session.rules.reserve)
	var ammo_list: Array = []
	for wa: Vector2i in session.weapon_ammo:
		ammo_list.append([wa.x, wa.y])

	var r = session.rules
	var inv = session.investigation
	var ros = session.roster

	var clues_found := {}
	if inv != null:
		for cid: String in inv.clues:
			clues_found[cid] = bool(inv.clues[cid].get("found", false))
	var solved_ids: Array = []
	if inv != null:
		for d: Dictionary in inv.deductions:
			if bool(d.get("solved", false)):
				solved_ids.append(str(d.get("id", "")))

	var animals_save := {}
	if ros != null:
		for aid: String in ros.animals:
			var a: Dictionary = ros.animals[aid]
			animals_save[aid] = {
				"rescued": bool(a.get("rescued", false)),
				"trust": float(a.get("trust", 50.0)),
				"hunger": float(a.get("hunger", 50.0)),
				"happiness": float(a.get("happiness", 50.0)),
				"energy": float(a.get("energy", 50.0)),
				"location": str(a.get("location", "")),
			}

	var world_state := {}
	var w = session.world
	if w.get("gate_open") != null:
		world_state["gate_open"] = bool(w.get("gate_open"))
	if w.get("ammo_collected") != null:
		world_state["ammo_collected"] = bool(w.get("ammo_collected"))
	if w.get("tower_ammo_collected") != null:
		world_state["tower_ammo_collected"] = bool(w.get("tower_ammo_collected"))
	if w.get("tower_ammo_north_collected") != null:
		world_state["tower_ammo_north_collected"] = bool(w.get("tower_ammo_north_collected"))
	if w.get("tower_ammo_mid_collected") != null:
		world_state["tower_ammo_mid_collected"] = bool(w.get("tower_ammo_mid_collected"))
	if w.get("_cache_collected") is Dictionary:
		var cc := {}
		for k in w.get("_cache_collected"):
			cc[str(k)] = bool(w.get("_cache_collected")[k])
		world_state["collected_caches"] = cc
	if w.get("_beacon_activated") != null:
		world_state["beacon_activated"] = bool(w.get("_beacon_activated"))

	var data := {
		"version": 2,
		"world_path": str(session.current_world_path),
		"rules": {
			"day": int(r.day),
			"minutes": float(r.minutes),
			"health": float(r.health),
			"energy": float(r.energy),
			"power": float(r.power),
			"water": float(r.water),
			"meals": int(r.meals),
			"torch_charge": float(r.torch_charge),
			"dust": float(r.dust),
			"hygiene": int(r.hygiene),
			"fitness": int(r.fitness),
			"growth": float(r.growth),
			"watered": bool(r.watered),
			"fed": bool(r.fed),
			"eggs": int(r.eggs),
			"feed": int(r.feed),
			"repaired": bool(r.repaired),
			"filter_found": bool(r.filter_found),
			"shelter_step": int(r.shelter_step),
			"heard": bool(r.heard),
			"signal_age": float(r.signal_age),
			"locker_spare": int(r.locker_spare),
		},
		"session": {
			"decoys": int(session.decoys),
			"solar_upgraded": bool(session.solar_upgraded),
			"sanctuary_upgraded": bool(session.sanctuary_upgraded),
			"weapon_slot": int(session.weapon_slot),
			"weapon_ammo": ammo_list,
			"infected_downed": int(session.infected_downed),
			"shots_fired": int(session.shots_fired),
			"practice_hits": int(session.practice_hits),
			"eli_equipped": bool(session.eli.equipped),
			"eli_torch": bool(session.eli.torch),
			"eli_pos": [session.eli.global_position.x, session.eli.global_position.y, session.eli.global_position.z],
			"eli_yaw": float(session.eli.rotation.y),
			"cruiser_pos": [session.cruiser.global_position.x, session.cruiser.global_position.y, session.cruiser.global_position.z] if is_instance_valid(session.cruiser) else [],
			"cruiser_yaw": float(session.cruiser.rotation.y) if is_instance_valid(session.cruiser) else 0.0,
			"cruiser_hull": float(session.cruiser.hull_health) if is_instance_valid(session.cruiser) else 100.0,
		},
		"investigation": {
			"salvage": int(inv.salvage) if inv != null else 15,
			"sample_analyzed": bool(inv.sample_analyzed) if inv != null else false,
			"relay_sample_secured": bool(inv.relay_sample_secured) if inv != null else false,
			"clues_found": clues_found,
			"solved_deductions": solved_ids,
			"photos": inv.photos.duplicate(true) if inv != null else [],
		},
		"roster": {
			"animals": animals_save,
			"ally_contacted": bool(ros.ally_contacted) if ros != null else false,
			"ally_name": str(ros.ally_name) if ros != null else "Maya",
			"ally_gender": str(ros.ally_gender) if ros != null else "Girl",
			"ally_role": str(ros.ally_role) if ros != null else "Navigator",
		},
		"world_state": world_state,
	}

	var temp_path := path + ".tmp"
	var f := FileAccess.open(temp_path, FileAccess.WRITE)
	if f == null:
		return "Failed to open save file for writing."
	f.store_string(JSON.stringify(data, "\t"))
	f.flush()
	var write_error := f.get_error()
	f.close()
	if write_error != OK or DirAccess.rename_absolute(temp_path, path) != OK:
		DirAccess.remove_absolute(temp_path)
		return "Could not save the game."
	if path == AUTOSAVE_PATH:
		return "Checkpoint autosaved."
	return "Game saved (Day %02d · %s)." % [r.day, r.clock()]

static func load_game(session, path := SAVE_PATH) -> String:
	if not has_save(path):
		return "No saved game found."
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return "Failed to open save file."
	var raw := f.get_as_text()
	f.close()
	var parsed: Variant = JSON.parse_string(raw)
	if not (parsed is Dictionary):
		return "Save file is corrupted."
	var data: Dictionary = parsed

	var target_world: String = str(data.get("world_path", "res://worlds/blackpine/blackpine.tscn"))
	if target_world != session.current_world_path:
		session.switch_world(target_world, "")

	var r_data: Dictionary = data.get("rules", {})
	var r = session.rules
	for key in r_data:
		r.set(key, r_data[key])
	if not r_data.has("shelter_step"):
		r.shelter_step = SurvivalRules.ShelterStep.INACTIVE
		if r.config.restore_shelter_07:
			if r.repaired:
				r.shelter_step = SurvivalRules.ShelterStep.COMPLETE
			elif r.filter_found:
				r.shelter_step = SurvivalRules.ShelterStep.INSTALL_FILTER
			else:
				r.shelter_step = SurvivalRules.ShelterStep.INSPECT

	var inv_data: Dictionary = data.get("investigation", {})
	var inv = session.investigation
	if inv != null:
		inv.salvage = int(inv_data.get("salvage", 15))
		inv.sample_analyzed = bool(inv_data.get("sample_analyzed", false))
		var cf: Dictionary = inv_data.get("clues_found", {})
		for cid: String in inv.clues:
			var is_f := bool(cf.get(cid, false))
			inv.clues[cid]["found"] = is_f
			if session.world.has_method("set_clue_collected"):
				session.world.set_clue_collected(cid, is_f)
		var sd: Array = inv_data.get("solved_deductions", [])
		for d: Dictionary in inv.deductions:
			d["solved"] = str(d.get("id", "")) in sd
		inv.relay_sample_secured = bool(inv_data.get("relay_sample_secured", inv.has_deduction("chrysalis_origin")))
		inv.photos.clear()
		for ph in inv_data.get("photos", []):
			if ph is Dictionary:
				inv.photos.append(ph)

	var ros_data: Dictionary = data.get("roster", {})
	var ros = session.roster
	if ros != null:
		var a_map: Dictionary = ros_data.get("animals", {})
		for aid: String in ros.animals:
			if a_map.has(aid) and a_map[aid] is Dictionary:
				var src: Dictionary = a_map[aid]
				var dst: Dictionary = ros.animals[aid]
				for k in ["rescued", "trust", "hunger", "happiness", "energy", "location"]:
					if src.has(k):
						dst[k] = src[k]
		ros.ally_contacted = bool(ros_data.get("ally_contacted", false))
		ros.ally_name = str(ros_data.get("ally_name", "Maya"))
		ros.ally_gender = str(ros_data.get("ally_gender", "Girl"))
		ros.ally_role = str(ros_data.get("ally_role", "Navigator"))
		for rescue_node in session.get_tree().get_nodes_in_group("rescue_animals"):
			var aid := str(rescue_node.get("animal_id"))
			if ros.is_rescued(aid):
				rescue_node.call("complete_rescue")
				rescue_node.call("relocate_to_sanctuary")

	var s_data: Dictionary = data.get("session", {})
	session.decoys = int(s_data.get("decoys", 4))
	session.solar_upgraded = bool(s_data.get("solar_upgraded", false))
	session.sanctuary_upgraded = bool(s_data.get("sanctuary_upgraded", false))
	session.infected_downed = int(s_data.get("infected_downed", 0))
	session.shots_fired = int(s_data.get("shots_fired", 0))
	session.practice_hits = int(s_data.get("practice_hits", 0))
	var ammo_arr: Array = s_data.get("weapon_ammo", [])
	for i in range(mini(ammo_arr.size(), session.weapon_ammo.size())):
		var pair = ammo_arr[i]
		if pair is Array and pair.size() >= 2:
			session.weapon_ammo[i] = Vector2i(int(pair[0]), int(pair[1]))
	session._equip_slot(clampi(int(s_data.get("weapon_slot", 0)), 0, session.weapons.size() - 1))
	session.eli.equipped = bool(s_data.get("eli_equipped", true))
	session.eli.torch = bool(s_data.get("eli_torch", false))
	var epos: Array = s_data.get("eli_pos", [])
	if epos.size() >= 3:
		session.eli.global_position = Vector3(float(epos[0]), float(epos[1]), float(epos[2]))
		session.eli.rotation.y = float(s_data.get("eli_yaw", 0.0))
		session.eli.reset_physics_interpolation()
	var cpos: Array = s_data.get("cruiser_pos", [])
	if is_instance_valid(session.cruiser) and cpos.size() >= 3:
		session.cruiser.global_position = Vector3(float(cpos[0]), float(cpos[1]), float(cpos[2]))
		session.cruiser.rotation.y = float(s_data.get("cruiser_yaw", 0.0))
		session.cruiser.hull_health = float(s_data.get("cruiser_hull", 100.0))
		session.cruiser.reset_physics_interpolation()
	if is_instance_valid(session.dog):
		session.dog.last_leader = session.eli.global_position
		session.dog.respawn()

	var ws: Dictionary = data.get("world_state", {})
	var w = session.world
	if ws.has("gate_open") and w.get("gate_open") != null and bool(ws.gate_open) != bool(w.get("gate_open")) and w.has_method("toggle_gate"):
		w.toggle_gate()
	if ws.has("ammo_collected") and bool(ws.ammo_collected) and w.get("ammo_display") != null:
		w.set("ammo_collected", true)
		w.get("ammo_display").hide()
	if ws.has("tower_ammo_collected") and bool(ws.tower_ammo_collected) and w.get("tower_ammo_display") != null:
		w.set("tower_ammo_collected", true)
		w.get("tower_ammo_display").hide()
	if ws.has("tower_ammo_north_collected") and bool(ws.tower_ammo_north_collected) and w.get("tower_ammo_north_display") != null:
		w.set("tower_ammo_north_collected", true)
		w.get("tower_ammo_north_display").hide()
	if ws.has("tower_ammo_mid_collected") and bool(ws.tower_ammo_mid_collected) and w.get("tower_ammo_mid_display") != null:
		w.set("tower_ammo_mid_collected", true)
		w.get("tower_ammo_mid_display").hide()
	if ws.has("collected_caches") and ws.collected_caches is Dictionary and w.get("_cache_collected") is Dictionary:
		var cc: Dictionary = w.get("_cache_collected")
		var disp: Dictionary = w.get("_cache_displays")
		for k in ws.collected_caches:
			if bool(ws.collected_caches[k]):
				cc[StringName(k)] = true
				if disp != null and disp.has(StringName(k)) and is_instance_valid(disp[StringName(k)]):
					disp[StringName(k)].hide()
	if ws.has("beacon_activated") and w.get("_beacon_activated") != null:
		w.set("_beacon_activated", bool(ws.beacon_activated))

	session.sync_human_ally()
	session.down = false
	session.rules.say("Loaded save (Day %02d · %s)." % [r.day, r.clock()])
	return "Loaded save."

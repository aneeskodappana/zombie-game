extends CanvasLayer

const JOURNAL_OVERLAY := preload("res://ui/journal_overlay.gd")
const WORKBENCH_OVERLAY := preload("res://ui/workbench_overlay.gd")
const SAVE_MANAGER := preload("res://core/save_manager.gd")

const MINIMAP_RADII := [68.0, 180.0, 420.0]
var minimap_zoom_idx := 0
var minimap_wide := false:
	set(v):
		minimap_wide = v
		minimap_zoom_idx = 1 if v else 0
var _minimap: MinimapView
var journal_overlay: Control
var workbench_overlay: Control
var _travel_btn: Button
var _load_btn: Button
var _autosave_btn: Button
var _face_btn: Button

func _ready() -> void:
	var display := Overlay.new()
	display.session = get_parent()
	display.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(display)
	display.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	move_child(display, 0)

	_minimap = MinimapView.new()
	_minimap.session = get_parent()
	_minimap.interface = self
	_minimap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_minimap.clip_contents = true
	add_child(_minimap)
	move_child(_minimap, 1)

	journal_overlay = JOURNAL_OVERLAY.new()
	journal_overlay.closed.connect(close_modals)
	add_child(journal_overlay)

	workbench_overlay = WORKBENCH_OVERLAY.new()
	workbench_overlay.closed.connect(close_modals)
	add_child(workbench_overlay)

	var journal_btn := Button.new()
	journal_btn.text = "Journal [J]"
	journal_btn.custom_minimum_size = Vector2(110, 40)
	journal_btn.pressed.connect(toggle_journal)
	$PauseActions.add_child(journal_btn)
	$PauseActions.move_child(journal_btn, 0)

	var save_btn := Button.new()
	save_btn.text = "Save [F5]"
	save_btn.custom_minimum_size = Vector2(104, 40)
	save_btn.pressed.connect(func() -> void:
		var s = get_parent()
		s.rules.say(SAVE_MANAGER.save_game(s))
		close_modals()
	)
	$PauseActions.add_child(save_btn)
	$PauseActions.move_child(save_btn, 1)

	_load_btn = Button.new()
	_load_btn.text = "Load [F9]"
	_load_btn.custom_minimum_size = Vector2(104, 40)
	_load_btn.pressed.connect(func() -> void:
		var s = get_parent()
		s.rules.say(SAVE_MANAGER.load_game(s, SAVE_MANAGER.quick_load_path()))
		close_modals()
	)
	$PauseActions.add_child(_load_btn)
	$PauseActions.move_child(_load_btn, 2)

	_travel_btn = Button.new()
	_travel_btn.text = "Observatory"
	_travel_btn.custom_minimum_size = Vector2(120, 40)
	_travel_btn.pressed.connect(func() -> void:
		var s = get_parent()
		var to_obs: bool = str(s.current_world_path).find("observatory") == -1
		if to_obs:
			if not s.can_travel_to_observatory():
				return
			s.switch_world("res://worlds/observatory/observatory.tscn", "Fast-traveled to Mountain Observatory.")
		else:
			s.switch_world("res://worlds/blackpine/blackpine.tscn", "Fast-traveled to Blackpine Ridge.")
		close_modals()
	)
	$PauseActions.add_child(_travel_btn)
	$PauseActions.move_child(_travel_btn, 3)

	_face_btn = Button.new()
	_face_btn.text = "Face [F12]"
	_face_btn.custom_minimum_size = Vector2(104, 40)
	_face_btn.pressed.connect(func() -> void:
		var s = get_parent()
		if not s.driving() and not s.down and not s.guide:
			s.eli.set_face_view(true)
			s.mouse_released = false
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
			s.fire_pending = false
	)
	$PauseActions.add_child(_face_btn)
	$PauseActions.move_child(_face_btn, 4)

	_autosave_btn = Button.new()
	_autosave_btn.text = "Load autosave"
	_autosave_btn.custom_minimum_size = Vector2(112, 40)
	_autosave_btn.pressed.connect(func() -> void:
		var s = get_parent()
		s.rules.say(SAVE_MANAGER.load_game(s, SAVE_MANAGER.AUTOSAVE_PATH))
		close_modals()
	)
	$PauseActions.add_child(_autosave_btn)
	$PauseActions.move_child(_autosave_btn, 3)

	$PauseActions.offset_left = -430.0
	$PauseActions.offset_right = 430.0
	$PauseActions/Restart.pressed.connect(func(): get_tree().reload_current_scene.call_deferred())
	$PauseActions/Exit.pressed.connect(func(): get_tree().quit())

func attach_overlays(session) -> void:
	if journal_overlay != null:
		journal_overlay.session = session
	if workbench_overlay != null:
		workbench_overlay.session = session

func is_modal_open() -> bool:
	return (journal_overlay != null and journal_overlay.visible) or (workbench_overlay != null and workbench_overlay.visible)

func toggle_journal() -> void:
	if journal_overlay == null:
		return
	var session = get_parent()
	if journal_overlay.visible:
		close_modals()
	else:
		if workbench_overlay != null:
			workbench_overlay.visible = false
		journal_overlay.open_board()
		session.mouse_released = true
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func open_workbench() -> void:
	if workbench_overlay == null:
		return
	var session = get_parent()
	if journal_overlay != null:
		journal_overlay.visible = false
	workbench_overlay.open_workbench()
	session.mouse_released = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func open_radio_ally() -> void:
	if workbench_overlay == null:
		return
	var session = get_parent()
	if journal_overlay != null:
		journal_overlay.visible = false
	workbench_overlay.open_radio_ally()
	session.mouse_released = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func close_modals() -> void:
	var session = get_parent()
	if journal_overlay != null:
		journal_overlay.visible = false
	if workbench_overlay != null:
		workbench_overlay.visible = false
	session.mouse_released = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		var focus_ctrl := get_viewport().gui_get_focus_owner()
		if focus_ctrl is LineEdit or focus_ctrl is TextEdit:
			return
		var session = get_parent()
		if event.physical_keycode == KEY_M:
			var bus := AudioServer.get_bus_index(&"Master")
			if bus >= 0:
				var muted := not AudioServer.is_bus_mute(bus)
				AudioServer.set_bus_mute(bus, muted)
				if session != null and session.rules != null:
					session.rules.say("Sound muted. Press M to unmute." if muted else "Sound unmuted.")
			get_viewport().set_input_as_handled()
		elif event.physical_keycode == KEY_N:
			if not session.down and not session.guide and not is_modal_open():
				minimap_zoom_idx = (minimap_zoom_idx + 1) % MINIMAP_RADII.size()
				minimap_wide = minimap_zoom_idx > 0
				get_viewport().set_input_as_handled()

func _process(_delta: float) -> void:
	var session = get_parent()
	var modal := is_modal_open()
	$PauseActions.visible = session.mouse_released and not modal and not session.guide and not session.down and not session.eli.face_camera.current
	if $PauseActions.visible:
		if _load_btn != null:
			_load_btn.disabled = not SAVE_MANAGER.has_save(SAVE_MANAGER.quick_load_path())
		_autosave_btn.visible = SAVE_MANAGER.has_save() and SAVE_MANAGER.has_save(SAVE_MANAGER.AUTOSAVE_PATH)
		if _travel_btn != null:
			_travel_btn.text = "Observatory" if str(session.current_world_path).find("observatory") == -1 else "Blackpine"
			_travel_btn.disabled = not session.can_travel_to_observatory()
			_travel_btn.tooltip_text = "Complete Recover the Sample to open the north pass." if _travel_btn.disabled else ""
		if _face_btn != null:
			_face_btn.disabled = session.driving()
	var view_size := get_viewport().get_visible_rect().size
	_minimap.visible = not modal and not session.guide and not session.down and not session.eli.face_camera.current and view_size.x >= 520.0
	if _minimap.visible:
		_minimap.position = Vector2(view_size.x - 187.0, 19.0)
		_minimap.size = Vector2(168.0, 168.0)
		_minimap.queue_redraw()

class Overlay extends Control:
	const INK := Color("#ede7d7")
	const MUTED := Color("#bcbaa7")
	const AMBER := Color("#e9b677")
	const TEAL := Color("#7dd1c4")
	const GREEN := Color("#83c987")
	const UV_COL := Color("#b388ff")
	const BORDER := Color("#5c5140")
	const PANEL := Color(0.063, 0.068, 0.051, 0.89)
	var session  ## The GameSession.

	func _process(_delta: float) -> void:
		queue_redraw()

	func _draw() -> void:
		var w := size.x
		var h := size.y
		if w < 300 or not is_instance_valid(session.eli):
			return
		if session.eli.face_camera.current:
			var cname: String = str(session.eli.character_name).to_upper()
			_center_panel(h - 46, "FACE VIEW (%s) · Move mouse to orbit · Scroll to zoom · X Switch character · F12 / Esc Exit" % cname, 30, INK)
			return
		if session.eli.hurt > 0.0:
			draw_rect(Rect2(Vector2.ZERO, size), Color(0.62, 0.10, 0.063, session.eli.hurt * 0.68))
		if session.photo_flash > 0.0:
			draw_rect(Rect2(Vector2.ZERO, size), Color(0.95, 0.96, 1.0, session.photo_flash * 0.42))
		if session.cine_flash > 0.0:
			draw_rect(Rect2(Vector2.ZERO, size), Color(0.92, 0.24, 0.14, session.cine_flash * 0.18))
		if session.cine_letterbox > 0.01:
			var bar_h: float = h * 0.11 * float(session.cine_letterbox)
			draw_rect(Rect2(0.0, 0.0, w, bar_h), Color(0.02, 0.02, 0.02, 0.96))
			draw_rect(Rect2(0.0, h - bar_h, w, bar_h), Color(0.02, 0.02, 0.02, 0.96))
		if session.guide:
			_draw_cutaway(w, h)
			return
		if session.ui_modal_open():
			return

		var center := size * 0.5
		var recoil_gap: float = (session.mg_recoil * 6.0 if session.manning_mg else session.eli.kick * 8.0)
		if not session.driving() and not session.riding_copilot() and not session.cine_active:
			var scope_alpha: float = 0.0 if session.manning_mg else session.eli.scope_blend
			if scope_alpha > 0.02:
				_draw_scope(w, h, center, scope_alpha)
			var cross_alpha := 0.70 * (1.0 - scope_alpha * 0.75)
			var cross_col := Color(0.92, 0.89, 0.8, cross_alpha)
			for direction in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
				draw_line(center + direction * (4.0 + recoil_gap), center + direction * (10.0 + recoil_gap), cross_col, 1.55, true)
		if session.hit_feedback > 0:
			var crit: bool = session.hit_kind >= 2
			var mark_color := Color("#ff5b4a") if crit else Color("#ffd694")
			var outer := 14.0 if crit else 11.0
			var thick := 2.5 if crit else 2.0
			for direction in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
				draw_line(center + direction * 5.0, center + direction * outer, mark_color, thick, true)

		if not session.down and w >= 520.0:
			_draw_survival_hud(w, h)
			var master_bus := AudioServer.get_bus_index(&"Master")
			if master_bus >= 0 and AudioServer.is_bus_mute(master_bus):
				var mute_rect := Rect2(w - 187, 193, 78, 24)
				_panel(mute_rect)
				_write(Vector2(mute_rect.position.x + 12, mute_rect.position.y + 16), "MUTED", 11, Color("#ff6b57"))
			var fps_rect := Rect2(w - 101, 193, 82, 24)
			_panel(fps_rect)
			_write(Vector2(fps_rect.position.x + 9, fps_rect.position.y + 16), "FPS", 11, MUTED)
			draw_string(ThemeDB.fallback_font, Vector2(fps_rect.position.x + 9, fps_rect.position.y + 16), "%d" % int(round(Engine.get_frames_per_second())), HORIZONTAL_ALIGNMENT_RIGHT, fps_rect.size.x - 18, 12, INK)
		if session.down:
			draw_rect(Rect2(Vector2.ZERO, size), Color(0.02, 0.02, 0.015, 0.85))
			_center_banner(h * 0.5 - 38, "SHE DIDN'T MAKE IT BACK", 22, Color("#e89078"))
			var retry := "F9 Load saved game   ·   Enter Restart" if SAVE_MANAGER.has_save(SAVE_MANAGER.quick_load_path()) else "Enter Restart"
			_center_banner(h * 0.5 + 8, retry, 15, INK)

	func _draw_survival_hud(w: float, h: float) -> void:
		var rules = session.rules
		var left_w := minf(w - 220.0, 640.0)
		_panel(Rect2(16, 16, left_w, 60))
		_write(Vector2(28, 36), "THE LAST GIRL: WILD ESCAPE", 15, AMBER)
		var wx_label: String = session.weather_label() if session.has_method("weather_label") else "CLEAR"
		_write(Vector2(28, 56), "DAY %02d  %s  ·  %s  ·  %s" % [rules.day, rules.clock(), session.phase_countdown(), wx_label], 11, MUTED)

		var stat_x := 258.0
		var gap := maxf(68.0, (left_w - 258.0) / 5.0)
		_stat(stat_x, "HEALTH", "%d%%" % int(rules.health), rules.health / 100.0, Color("#c96b5c"), gap)
		_stat(stat_x + gap, "ENERGY", "%d%%" % int(rules.energy), rules.energy / 100.0, Color("#9bb87b"), gap)
		_stat(stat_x + gap * 2.0, "POWER", "%d%%" % int(rules.power), rules.power / 100.0, AMBER, gap)
		_stat(stat_x + gap * 3.0, "WATER", "%d L" % int(rules.water), rules.water / 60.0, TEAL, gap)
		var torch_label := "UV" if session.eli.uv_mode else "TORCH"
		var torch_col := UV_COL if session.eli.uv_mode else AMBER
		_stat(stat_x + gap * 4.0, torch_label, "%d%%" % int(rules.torch_charge), rules.torch_charge / 100.0, torch_col, gap)

		# Lead, Investigation & Sanctuary Strip
		var inv = session.investigation
		var roster = session.roster
		var lead_w := minf(left_w, 510.0)
		_panel(Rect2(16, 84, lead_w, 58))
		var obj_txt: String = session.destination_name()
		var lead_txt: String = inv.active_lead_text() if inv != null else ""
		var mission_title: String = session.mission_title()
		if not mission_title.is_empty():
			_write(Vector2(28, 102), mission_title.to_upper(), 12, AMBER)
			_write(Vector2(28, 120), session.mission_objective_text(), 12, INK)
			_write(Vector2(28, 136), obj_txt, 10, MUTED)
		else:
			_write(Vector2(28, 102), "LEAD: %s" % lead_txt, 12, TEAL)
		var stealth_col := GREEN if session.stealth_state in ["HIDDEN", "SHELTER"] else (Color("#ff6b57") if session.stealth_state == "LOUD" else AMBER)
		var dog_info: Dictionary = roster.animals.get("dog", {}) if roster != null else {}
		if mission_title.is_empty():
			_write(Vector2(28, 122), "STEALTH: %s   ·   CLUES %d/%d   ·   RESCUED %d/%d   ·   SCOUT TRUST %d%%" % [
				session.stealth_state,
				inv.found_count() if inv != null else 0,
				inv.clues.size() if inv != null else 6,
				roster.rescued_count() if roster != null else 1,
				roster.total_count() if roster != null else 5,
				int(dog_info.get("trust", 65.0))
			], 11, stealth_col)
			if not obj_txt.is_empty() and obj_txt != "Shelter online":
				_write(Vector2(28, 136), "SHELTER TASK: " + obj_txt, 10, MUTED)

		# Bottom-right Weapon & Tool Card
		var card_w := 284.0
		var card_rect := Rect2(w - card_w - 18, h - 108, card_w, 60)
		_panel(card_rect)
		var w_title: String = "HEAVY MACHINE GUN" if session.manning_mg else (str(session.weapon_name()) if session.eli.equipped else "UNARMED")
		var ammo_str := ""
		if session.manning_mg:
			ammo_str = "RELOADING..." if session.mg_reloading > 0.0 else ("%d / %d" % [session.mg_loaded, session.mg_reserve])
		else:
			ammo_str = "RELOADING..." if rules.reloading > 0 else ("%d / %d" % [rules.loaded, rules.reserve] if session.eli.equipped else "Locker")
		var view_tag := "MOUNTED MG" if session.manning_mg else ("CO-PASSENGER" if session.riding_copilot() else ("COCKPIT" if (session.driving() and session.cruiser.cockpit_camera.current) else ("1ST PERSON" if session.eli.first_person else "3RD PERSON")))
		var slot_tag := "MG" if session.manning_mg else str(session.weapon_slot + 1)
		_write(Vector2(card_rect.position.x + 12, card_rect.position.y + 20), "[%s] %s   ·   %s" % [slot_tag, w_title, view_tag], 12, AMBER)
		var is_flame: bool = not session.manning_mg and session.eli.equipped and session.current_weapon().uses_flamethrower_model
		var ammo_lbl := "FUEL" if is_flame else "AMMO"
		_write(Vector2(card_rect.position.x + 12, card_rect.position.y + 39), "%s %s   ·   DECOYS %d [Q]" % [ammo_lbl, ammo_str, session.decoys], 12, INK)
		_write(Vector2(card_rect.position.x + 12, card_rect.position.y + 53), "MEALS %d   ·   FEED %d   ·   SALVAGE %d" % [rules.meals, rules.feed, inv.salvage if inv != null else 0], 10, MUTED)

		# Prompts & Story Notices
		var prompt_txt: String = session.prompt()
		if not prompt_txt.is_empty():
			_center_panel(h - 118, prompt_txt, 34, AMBER)
		if rules.notice_time > 0.0 and not rules.notice.is_empty():
			_center_panel(h - 160 if not prompt_txt.is_empty() else h - 118, rules.notice, 34, INK)

		# Compact PC Control Legend
		_panel(Rect2(16, h - 40, w - 32, 26))
		_write(Vector2(28, h - 23), "WASD Move · C Sneak · 1-5 Weapons · Q Decoy · F Torch · U UV · P Photo · B Ally · M Mute · F5/F9 Save/Load · J Journal · F12 Face · Esc Menu", 11, MUTED)

	func _stat(x: float, title: String, value: String, ratio: float, color: Color, gap: float) -> void:
		_write(Vector2(x, 34), title, 10, MUTED)
		_write(Vector2(x, 51), value, 13, INK)
		var bar_w := minf(66.0, gap - 12.0)
		draw_rect(Rect2(x, 57, bar_w, 3), BORDER)
		draw_rect(Rect2(x, 57, bar_w * clampf(ratio, 0.0, 1.0), 3), color)

	func _center_panel(top: float, value: String, height: float, color: Color) -> void:
		var width := ThemeDB.fallback_font.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x + 32.0
		var x := (size.x - width) * 0.5
		_panel(Rect2(x, top, width, height))
		_write(Vector2(x + 16, top + height * 0.5 + 5), value, 14, color)

	func _center_banner(top: float, value: String, px: int, color: Color) -> void:
		var width := ThemeDB.fallback_font.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x + 36.0
		var x := (size.x - width) * 0.5
		_panel(Rect2(x, top, width, float(px) + 18.0))
		_write(Vector2(x + 18, top + float(px) + 5.0), value, px, color)

	func _draw_cutaway(w: float, h: float) -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.054, 0.058, 0.047, 0.99))
		var image_width := minf(w - 62, (h - 130) * 1.5)
		var image_height := image_width * 2.0 / 3.0
		var rect := Rect2(Vector2((w - image_width) * 0.5, (h - image_height) * 0.5), Vector2(image_width, image_height))
		_panel(rect.grow(2.0))
		if session.world.cutaway != null:
			draw_texture_rect(session.world.cutaway, rect, false)

	func _draw_scope(w: float, h: float, center: Vector2, alpha: float) -> void:
		var r := minf(w, h) * 0.41
		var outer_r := maxf(w, h)
		var shade := Color(0.02, 0.025, 0.02, 0.78 * alpha)
		var segs := 56
		for i in range(segs):
			var a0 := TAU * float(i) / float(segs)
			var a1 := TAU * float(i + 1) / float(segs)
			var d0 := Vector2(cos(a0), sin(a0))
			var d1 := Vector2(cos(a1), sin(a1))
			draw_colored_polygon(PackedVector2Array([center + d0 * r, center + d0 * outer_r, center + d1 * outer_r, center + d1 * r]), shade)
		draw_arc(center, r, 0.0, TAU, segs, Color(0.04, 0.045, 0.035, 0.94 * alpha), 5.0, true)
		draw_arc(center, r - 2.5, 0.0, TAU, segs, Color(0.91, 0.71, 0.47, 0.28 * alpha), 1.2, true)
		var hair := Color(0.92, 0.89, 0.8, 0.55 * alpha)
		var post := Color(0.05, 0.05, 0.04, 0.88 * alpha)
		for d in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
			draw_line(center + d * 10.0, center + d * r, hair, 1.1, true)
			draw_line(center + d * (r * 0.48), center + d * (r - 2.0), post, 3.2, true)
		for tick in range(1, 5):
			var off := float(tick) * (r * 0.105)
			var len_t := 5.0 if tick % 2 == 0 else 3.0
			draw_line(center + Vector2(off, -len_t), center + Vector2(off, len_t), hair, 1.0, true)
			draw_line(center + Vector2(-off, -len_t), center + Vector2(-off, len_t), hair, 1.0, true)
			draw_line(center + Vector2(-len_t, off), center + Vector2(len_t, off), hair, 1.0, true)
			draw_line(center + Vector2(-len_t, -off), center + Vector2(len_t, -off), hair, 1.0, true)
		draw_circle(center, 2.0, Color(0.96, 0.35, 0.28, 0.85 * alpha))

	func _write(at: Vector2, text: String, px: int, color: Color) -> void:
		draw_string(ThemeDB.fallback_font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, color)

	func _panel(rect: Rect2) -> void:
		draw_rect(rect, PANEL)
		draw_rect(rect, BORDER, false, 1)

class MinimapView extends Control:
	const INK := Color("#ede7d7")
	const MUTED := Color("#bcbaa7")
	const AMBER := Color("#e9b677")
	const BORDER := Color("#5c5140")
	const PANEL := Color(0.063, 0.068, 0.051, 0.89)
	const BASE_POS := Vector3(0.0, 2.5, -12.85)
	var session
	var interface
	var _base_path: PackedVector2Array = PackedVector2Array()
	var _path_timer := 0.0
	var _last_path_pos := Vector3(1e9, 0.0, 1e9)

	func _process(delta: float) -> void:
		_path_timer -= delta

	func _to_map(world_xz: Vector2, origin_xz: Vector2, scale_px: float, right: Vector2, fwd: Vector2) -> Vector2:
		var d := world_xz - origin_xz
		return size * 0.5 + Vector2(d.dot(right), -d.dot(fwd)) * scale_px

	func _update_base_path(eli_pos: Vector3) -> void:
		if not is_instance_valid(session) or session.world == null:
			_base_path = PackedVector2Array()
			return
		var outdoors: bool = session.world.is_outdoors(eli_pos) if session.world.has_method("is_outdoors") else true
		if not outdoors or eli_pos.distance_to(BASE_POS) < 3.5:
			_base_path = PackedVector2Array()
			return
		if _path_timer > 0.0 and eli_pos.distance_squared_to(_last_path_pos) < 1.0:
			return
		var nav_map: RID = session.world.get_world_3d().navigation_map
		if not nav_map.is_valid() or NavigationServer3D.map_get_iteration_id(nav_map) == 0:
			return
		_path_timer = 0.12
		_last_path_pos = eli_pos
		var start_pt := NavigationServer3D.map_get_closest_point(nav_map, eli_pos)
		var end_pt := NavigationServer3D.map_get_closest_point(nav_map, BASE_POS)
		var pts3d: PackedVector3Array = NavigationServer3D.map_get_path(nav_map, start_pt, end_pt, true)
		var out := PackedVector2Array()
		if pts3d.is_empty():
			out.append(Vector2(eli_pos.x, eli_pos.z))
			out.append(Vector2(BASE_POS.x, BASE_POS.z))
		else:
			if Vector2(eli_pos.x - pts3d[0].x, eli_pos.z - pts3d[0].z).length() > 1.5:
				out.append(Vector2(eli_pos.x, eli_pos.z))
			for p3: Vector3 in pts3d:
				out.append(Vector2(p3.x, p3.z))
			var base_xz := Vector2(BASE_POS.x, BASE_POS.z)
			if out[out.size() - 1].distance_to(base_xz) > 1.0:
				out.append(base_xz)
		_base_path = out

	func _draw() -> void:
		if not is_instance_valid(session) or not is_instance_valid(session.eli) or session.world == null:
			return
		var rect := Rect2(Vector2.ZERO, size)
		draw_rect(rect, PANEL)
		var zoom_idx: int = interface.minimap_zoom_idx if interface != null else 0
		var view_radius: float = MINIMAP_RADII[clampi(zoom_idx, 0, MINIMAP_RADII.size() - 1)]
		var scale_px := (size.x * 0.5) / view_radius
		var eli_pos: Vector3 = session.eli.global_position
		var origin_xz := Vector2(eli_pos.x, eli_pos.z)
		var fwd_3d: Vector3 = -session.eli.global_basis.z
		var fwd := Vector2(fwd_3d.x, fwd_3d.z).normalized()
		if fwd.length_squared() < 0.01:
			fwd = Vector2(0, -1)
		var right := Vector2(-fwd.y, fwd.x)

		# Range ring
		draw_arc(size * 0.5, size.x * 0.30, 0.0, TAU, 40, Color(0.36, 0.32, 0.25, 0.45), 1.0, true)

		var data: Dictionary = session.world.get_minimap_data() if session.world.has_method("get_minimap_data") else {}
		if not data.is_empty():
			# Soil / dirt roads
			for road in data.get("soil_roads", []):
				for i in range(road.size() - 1):
					draw_line(_to_map(road[i], origin_xz, scale_px, right, fwd), _to_map(road[i + 1], origin_xz, scale_px, right, fwd), Color("#6f5a43"), 2.4, true)
			# Paved roads + shoulder
			for road in data.get("paved_roads", []):
				for i in range(road.size() - 1):
					var p0 := _to_map(road[i], origin_xz, scale_px, right, fwd)
					var p1 := _to_map(road[i + 1], origin_xz, scale_px, right, fwd)
					draw_line(p0, p1, Color("#55585c"), 5.0, true)
					draw_line(p0, p1, Color("#24282e"), 3.2, true)
			var hw: float = data.get("fence_half_w", 0.0)
			if hw > 0.0:
				var b_poly := PackedVector2Array([
					_to_map(Vector2(-14.0, -6.5), origin_xz, scale_px, right, fwd),
					_to_map(Vector2(14.0, -6.5), origin_xz, scale_px, right, fwd),
					_to_map(Vector2(14.0, 5.5), origin_xz, scale_px, right, fwd),
					_to_map(Vector2(-14.0, 5.5), origin_xz, scale_px, right, fwd),
				])
				draw_colored_polygon(b_poly, Color(0.28, 0.30, 0.27, 0.72))
				var fz: float = data.get("fence_line", -28.1)
				var gw: float = data.get("gate_width", 5.5) * 0.5
				var fence_col := Color("#9ca7a0")
				draw_line(_to_map(Vector2(-hw, fz), origin_xz, scale_px, right, fwd), _to_map(Vector2(-gw, fz), origin_xz, scale_px, right, fwd), fence_col, 1.5)
				draw_line(_to_map(Vector2(gw, fz), origin_xz, scale_px, right, fwd), _to_map(Vector2(hw, fz), origin_xz, scale_px, right, fwd), fence_col, 1.5)
				draw_line(_to_map(Vector2(-hw, fz), origin_xz, scale_px, right, fwd), _to_map(Vector2(-hw, -7.8), origin_xz, scale_px, right, fwd), fence_col, 1.5)
				draw_line(_to_map(Vector2(hw, fz), origin_xz, scale_px, right, fwd), _to_map(Vector2(hw, -7.8), origin_xz, scale_px, right, fwd), fence_col, 1.5)
				var gate_col := Color("#83c987") if data.get("gate_open", false) else AMBER
				draw_line(_to_map(Vector2(-gw, fz), origin_xz, scale_px, right, fwd), _to_map(Vector2(gw, fz), origin_xz, scale_px, right, fwd), gate_col, 2.0)

			# Neighbor survivor compounds
			for op in data.get("outposts", []):
				var oc: Vector2 = op.center
				var ohw: float = float(op.half_w)
				var ohd: float = float(op.half_d)
				var op_poly := PackedVector2Array([
					_to_map(oc + Vector2(-ohw, -ohd), origin_xz, scale_px, right, fwd),
					_to_map(oc + Vector2(ohw, -ohd), origin_xz, scale_px, right, fwd),
					_to_map(oc + Vector2(ohw, ohd), origin_xz, scale_px, right, fwd),
					_to_map(oc + Vector2(-ohw, ohd), origin_xz, scale_px, right, fwd),
				])
				draw_colored_polygon(op_poly, Color(0.24, 0.28, 0.24, 0.55))
				draw_polyline(PackedVector2Array([op_poly[0], op_poly[1], op_poly[2], op_poly[3], op_poly[0]]), Color("#9ca7a0"), 1.2)
				var og := _to_map(op.gate_world, origin_xz, scale_px, right, fwd)
				draw_circle(og, 2.2, AMBER)

			# Watchtower & campfire
			var tw := _to_map(data.get("watchtower", Vector2.ZERO), origin_xz, scale_px, right, fwd)
			draw_rect(Rect2(tw - Vector2(3, 3), Vector2(6, 6)), AMBER)
			var fire := _to_map(data.get("fire", Vector2.ZERO), origin_xz, scale_px, right, fwd)
			draw_circle(fire, 3.0, Color("#ff842b"))

			# Uncollected roadside caches
			var collected: Dictionary = data.get("collected", {})
			var caches: Dictionary = data.get("caches", {})
			var forager: bool = session.roster != null and session.roster.forager_active()
			for cid in caches:
				if not collected.get(cid, false):
					var node = caches[cid]
					if is_instance_valid(node):
						var cp := _to_map(Vector2(node.global_position.x, node.global_position.z), origin_xz, scale_px, right, fwd)
						if forager:
							draw_arc(cp, 4.5, 0.0, TAU, 14, Color("#7dd1c4"), 1.2, true)
						draw_circle(cp, 2.8 if forager else 2.4, Color("#7dd1c4"))

			# Nearby wild animals
			for wpt: Vector2 in data.get("wildlife", []):
				draw_circle(_to_map(wpt, origin_xz, scale_px, right, fwd), 1.8, Color("#c7ac73"))

			# Rescuable animals & Detective clues (highlighted by Owl recon or close proximity)
			var owl_recon: bool = session.roster != null and session.roster.owl_scout_timer > 0.0
			for rinfo in data.get("rescues", []):
				var rpos: Vector2 = rinfo.pos
				var rp := _to_map(rpos, origin_xz, scale_px, right, fwd)
				if rinfo.rescued:
					draw_circle(rp, 2.4, Color("#83c987"))
				elif owl_recon or rpos.distance_to(origin_xz) < 75.0:
					draw_arc(rp, 4.2, 0.0, TAU, 16, AMBER, 1.5, true)
					draw_circle(rp, 1.8, AMBER)
			if session.investigation != null:
				for cinfo in data.get("clues", []):
					var cid: String = str(cinfo.id)
					if not bool(session.investigation.clues.get(cid, {}).get("found", false)):
						var cpos: Vector2 = cinfo.pos
						if owl_recon or cpos.distance_to(origin_xz) < 42.0:
							var cp := _to_map(cpos, origin_xz, scale_px, right, fwd)
							draw_colored_polygon(PackedVector2Array([cp + Vector2(0, -3.5), cp + Vector2(3.5, 0), cp + Vector2(0, 3.5), cp + Vector2(-3.5, 0)]), Color("#b388ff"))

			# Electric poles: yellow dot for working, red-orange x for broken
			for pole in data.get("poles", []):
				var pp := _to_map(pole.pos, origin_xz, scale_px, right, fwd)
				if pole.broken:
					draw_line(pp + Vector2(-2.2, -2.2), pp + Vector2(2.2, 2.2), Color("#e65c4a"), 1.3)
					draw_line(pp + Vector2(2.2, -2.2), pp + Vector2(-2.2, 2.2), Color("#e65c4a"), 1.3)
				else:
					draw_circle(pp, 2.0, Color("#ffd978"))

			# Roadblocks
			for blk: Vector2 in data.get("blockades", []):
				var bp := _to_map(blk, origin_xz, scale_px, right, fwd)
				draw_rect(Rect2(bp - Vector2(3.5, 3.5), Vector2(7, 7)), Color(0.12, 0.04, 0.04, 0.85))
				draw_line(bp + Vector2(-3.0, -3.0), bp + Vector2(3.0, 3.0), Color("#ff5b4a"), 1.8)
				draw_line(bp + Vector2(3.0, -3.0), bp + Vector2(-3.0, 3.0), Color("#ff5b4a"), 1.8)

		# Active navigation path leading back to base (Shelter 07 Hatch)
		var mission_active: bool = not session.mission_title().is_empty()
		if not mission_active:
			_update_base_path(eli_pos)
		if not mission_active and _base_path.size() >= 2:
			var mapped := PackedVector2Array()
			for pt in _base_path:
				mapped.append(_to_map(pt, origin_xz, scale_px, right, fwd))
			draw_polyline(mapped, Color(0.04, 0.09, 0.07, 0.85), 3.6, true)
			draw_polyline(mapped, Color("#6fe3b5"), 1.9, true)
			var base_pt := mapped[mapped.size() - 1]
			draw_circle(base_pt, 3.8, Color("#6fe3b5"))
			draw_circle(base_pt, 1.8, INK)

		# Vehicle & neighbor vehicles
		if is_instance_valid(session.cruiser):
			var vp := _to_map(Vector2(session.cruiser.global_position.x, session.cruiser.global_position.z), origin_xz, scale_px, right, fwd)
			draw_rect(Rect2(vp - Vector2(2.8, 2.8), Vector2(5.6, 5.6)), Color("#70c7e0"))
		var ncars: Variant = session.get("neighbor_cruisers")
		if ncars is Array:
			for ncar in ncars:
				if is_instance_valid(ncar):
					var nvp := _to_map(Vector2(ncar.global_position.x, ncar.global_position.z), origin_xz, scale_px, right, fwd)
					draw_rect(Rect2(nvp - Vector2(2.5, 2.5), Vector2(5.0, 5.0)), Color("#e0b868"))
		# Companion dog, active human ally & neighbor survivors
		if is_instance_valid(session.dog) and not session.dog.dead:
			var dp := _to_map(Vector2(session.dog.global_position.x, session.dog.global_position.z), origin_xz, scale_px, right, fwd)
			draw_circle(dp, 2.3, Color("#9cd47d"))
		if is_instance_valid(session.get("ally")):
			var ally_node: Node3D = session.get("ally") as Node3D
			var ap := _to_map(Vector2(ally_node.global_position.x, ally_node.global_position.z), origin_xz, scale_px, right, fwd)
			draw_circle(ap, 2.6, Color("#66d9ff"))
		var neighbors: Variant = session.get("survivor_neighbors")
		if neighbors is Array:
			for npc in neighbors:
				if is_instance_valid(npc):
					var np_pos := _to_map(Vector2(npc.global_position.x, npc.global_position.z), origin_xz, scale_px, right, fwd)
					var ncol := Color("#f5d76e") if str(npc.get("character_kind")) == "lara" else Color("#7ee8fa")
					draw_circle(np_pos, 2.8, ncol)
		# Nearby zombies
		for z in session.zombies:
			if is_instance_valid(z):
				var zp := _to_map(Vector2(z.global_position.x, z.global_position.z), origin_xz, scale_px, right, fwd)
				draw_circle(zp, 2.0, Color("#e34e44"))

		# Player directional arrow at center (always facing up as minimap rotates)
		var c := size * 0.5
		draw_colored_polygon(PackedVector2Array([c + Vector2(0, -6.0), c + Vector2(4.0, 4.0), c + Vector2(0, 2.2), c + Vector2(-4.0, 4.0)]), INK)
		var target: Vector3 = session.destination() if mission_active else Vector3.INF
		if target.is_finite():
			var pin := _to_map(Vector2(target.x, target.z), origin_xz, scale_px, right, fwd)
			pin = c + (pin - c).limit_length(size.x * 0.5 - 12.0)
			var diamond := PackedVector2Array([pin + Vector2(0, -7), pin + Vector2(7, 0), pin + Vector2(0, 7), pin + Vector2(-7, 0), pin + Vector2(0, -7)])
			draw_polyline(diamond, Color(0.07, 0.10, 0.08, 0.95), 4.0, true)
			draw_polyline(diamond, AMBER, 2.0, true)

		# North indicator tick on range ring (text-free)
		var north_dir := Vector2(Vector2(0, -1).dot(right), -Vector2(0, -1).dot(fwd))
		var np := c + north_dir * (size.x * 0.30)
		var nr := Vector2(-north_dir.y, north_dir.x)
		draw_colored_polygon(PackedVector2Array([np + north_dir * 4.5, np - north_dir * 2.5 + nr * 3.0, np - north_dir * 2.5 - nr * 3.0]), AMBER)

		draw_rect(rect, BORDER, false, 1.0)

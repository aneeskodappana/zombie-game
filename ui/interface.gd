extends CanvasLayer

var minimap_wide := false
var _minimap: MinimapView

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

	$PauseActions/Restart.pressed.connect(func(): get_tree().reload_current_scene.call_deferred())
	$PauseActions/Exit.pressed.connect(func(): get_tree().quit())

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_M:
		var session = get_parent()
		if not session.down and not session.guide:
			minimap_wide = not minimap_wide
			get_viewport().set_input_as_handled()

func _process(_delta: float) -> void:
	var session = get_parent()
	$PauseActions.visible = session.mouse_released and not session.guide and not session.down and not session.eli.face_camera.current
	var view_size := get_viewport().get_visible_rect().size
	_minimap.visible = not session.guide and not session.down and not session.eli.face_camera.current and view_size.x >= 520.0
	if _minimap.visible:
		_minimap.position = Vector2(view_size.x - 187.0, 112.0)
		_minimap.size = Vector2(168.0, 168.0)
		_minimap.queue_redraw()

class Overlay extends Control:
	const INK := Color("#ede7d7")
	const MUTED := Color("#bcbaa7")
	const AMBER := Color("#e9b677")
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
			_center_box(h - 80, "%s    ·    Mouse to orbit    ·    V  Back" % session.eli.character_name, INK, 16)
			return
		var rules = session.rules
		if session.eli.hurt > 0.0:
			draw_rect(Rect2(Vector2.ZERO, size), Color(0.62, 0.10, 0.063, session.eli.hurt * 0.68))
		if session.guide:
			_draw_cutaway(w, h)
			return
		_panel(Rect2(19, 17, 274, 112))
		_write(Vector2(32, 40), "THE LONG NIGHT", 18, AMBER)
		_write(Vector2(32, 61), ("%s  /  %s" % [session.world.display_name, session.world.subtitle]).to_upper(), 12, MUTED)
		_write(Vector2(32, 84), "DAY %03d   %s   SOLAR %d%%" % [rules.day, rules.clock(), rules.solar_output()], 14, INK)
		_write(Vector2(32, 109), session.phase_countdown(), 14, AMBER)
		_panel(Rect2(w - 325, 17, 306, 82))
		var goal: String = session.destination_name()
		_write(Vector2(w - 312, 39), "CURRENT OBJECTIVE", 11, AMBER)
		_write(Vector2(w - 312, 61), goal, 18, INK)
		_write(Vector2(w - 312, 82), _bearing(), 13, MUTED)

		var center := size * 0.5
		var prompt: String = session.prompt()
		var recoil_gap: float = session.eli.kick * 8.0
		if not session.driving():
			var scope_alpha: float = session.eli.scope_blend
			if scope_alpha > 0.02:
				_draw_scope(w, h, center, scope_alpha, session.eli.scope_magnification())
			var cross_alpha := 0.70 * (1.0 - scope_alpha * 0.75)
			var cross_col := AMBER if not prompt.is_empty() else Color(0.92, 0.89, 0.8, cross_alpha)
			for direction in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
				draw_line(center + direction * (4.0 + recoil_gap), center + direction * (10.0 + recoil_gap), cross_col, 1.55, true)
		if session.hit_feedback > 0:
			var crit: bool = session.hit_kind >= 2
			var mark_color := Color("#ff5b4a") if crit else Color("#ffd694")
			var outer := 14.0 if crit else 11.0
			var thick := 2.5 if crit else 2.0
			for direction in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
				draw_line(center + direction * 5.0, center + direction * outer, mark_color, thick, true)
		if not prompt.is_empty():
			_center_box(h * 0.5 + 28, prompt, AMBER, 15)
		if rules.notice_time > 0:
			_center_box(h - 141, rules.notice, INK, 16)
		if session.threat_distance < 8.0:
			var danger := "INFECTED CLOSE" if session.driving() else "INFECTED CLOSE  ·  HOLD SHIFT TO RUN"
			_center_box(h * 0.28, danger, Color("#e29a81"), 15)

		_panel(Rect2(19, h - 91, 512, 72))
		_meter(Vector2(31, h - 71), "HEALTH", "%d%%" % int(ceil(rules.health)), rules.health / 100.0, Color("#d1927d"))
		_meter(Vector2(131, h - 71), "ENERGY", "%d%%" % int(ceil(rules.energy)), rules.energy / 100.0, Color("#acb385"))
		_meter(Vector2(231, h - 71), "POWER", "%d%%" % int(ceil(rules.power)), rules.power / 100.0, AMBER)
		_meter(Vector2(331, h - 71), "WATER", "%d L" % int(ceil(rules.water)), rules.water / 60.0, Color("#89b4be"))
		_meter(Vector2(431, h - 71), "TORCH", "%d%%" % int(ceil(rules.torch_charge)), rules.torch_charge / 100.0, AMBER)
		_panel(Rect2(w - 303, h - 91, 284, 72))
		_write(Vector2(w - 290, h - 69), "%s  /  %d MEALS" % [session.weapon_name(), rules.meals], 12, AMBER)
		var ammo: String = "%02d / %02d" % [rules.loaded, rules.reserve] if session.eli.equipped else "Sidearm in workshop"
		_write(Vector2(w - 290, h - 42), "Reloading %.1f s" % rules.reloading if rules.reloading > 0 else ammo, 19, INK)
		var dog_control := "" if not is_instance_valid(session.dog) or session.dog.dead else ("H CALL DOG" if session.dog.waiting else "H DOG WAIT")
		var controls := "WASD MOVE   SPACE JUMP   C SNEAK   SHIFT RUN   E INTERACT   G GATE   CLICK FIRE   TAB CUTAWAY   " + dog_control + "   V FACE VIEW   ESC OPTIONS"
		if session.driving():
			controls = "WASD DRIVE   MOUSE LOOK   V CHANGE VIEW   SPACE BRAKE   E EXIT   G GATE"
			_write(Vector2(w - 290, h - 26), "%d km/h" % int(round(absf(session.cruiser.speed) * 3.6)), 11, MUTED)
		elif session.eli.equipped:
			_write(Vector2(w - 290, h - 26), _weapon_keys(), 11, MUTED)
		_write(Vector2(21, 151), controls, 12, MUTED)
		if session.down:
			draw_rect(Rect2(Vector2.ZERO, size), Color(0.02, 0.02, 0.015, 0.83))
			_center_box(h * 0.46, "%s DIDN’T MAKE IT BACK" % session.eli.character_name.to_upper(), Color("#e6a084"), 22)
			_center_box(h * 0.55, "Press Enter to restart the night", INK, 16)
		elif session.blocked():
			_center_box(h * 0.38, "Click outside the buttons to resume", AMBER, 21)
			_center_box(h * 0.38 + 49, "%s   ·   X  Change character    ·    V  Face view" % session.eli.character_name, INK, 15)

	func _weapon_keys() -> String:
		var keys := ""
		for slot in range(session.weapons.size()):
			keys += "%d %s  " % [slot + 1, session.weapons[slot].display_name]
		return keys + "R RELOAD"

	func _bearing() -> String:
		var target: Vector3 = session.destination()
		if target == Vector3.INF:
			return "First contact recorded"
		var forward: Vector3 = -session.eli.global_basis.z
		var offset: Vector3 = target - session.eli.global_position
		offset.y = 0
		var distance := offset.length()
		if distance < 1.1:
			return "Nearby"
		var dir := offset.normalized()
		if forward.dot(dir) < -0.38:
			return "%d m  ·  BEHIND" % int(round(distance))
		var side: float = session.eli.global_basis.x.dot(dir)
		var heading := "AHEAD" if absf(side) < 0.35 else ("RIGHT" if side > 0 else "LEFT")
		return "%d m  ·  %s" % [int(round(distance)), heading]

	func _draw_cutaway(w: float, h: float) -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.054, 0.058, 0.047, 0.99))
		_write(Vector2(31, 36), ("%s  /  CUTAWAY" % session.world.subtitle).to_upper(), 21, AMBER)
		_write(Vector2(32, 61), "WASD Move    Space Jump    Mouse Look    E Interact    F Torch    Right Click Aim    Left Click Fire    R Reload    C Sneak    Shift Run", 15, INK)
		var image_width := minf(w - 62, (h - 130) * 1.5)
		var image_height := image_width * 2.0 / 3.0
		var rect := Rect2(Vector2((w - image_width) * 0.5, 77), Vector2(image_width, image_height))
		_panel(rect.grow(2.0))
		if session.world.cutaway != null:
			draw_texture_rect(session.world.cutaway, rect, false)
		_write(Vector2(32, h - 22), "TAB  Back to game     ·     Surface ridge above the living quarters. Cistern and workshop below.", 14, MUTED)

	func _draw_scope(w: float, h: float, center: Vector2, alpha: float, mag: float) -> void:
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
		var label := "%.1fx  ·  SCROLL / Z" % mag
		_write(Vector2(center.x + 22.0, center.y + r * 0.55), label, 13, Color(AMBER.r, AMBER.g, AMBER.b, 0.92 * alpha))

	func _write(at: Vector2, text: String, px: int, color: Color) -> void:
		draw_string(ThemeDB.fallback_font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, color)

	func _panel(rect: Rect2) -> void:
		draw_rect(rect, PANEL)
		draw_rect(rect, BORDER, false, 1)

	func _center_box(top: float, text: String, color: Color, px: int) -> void:
		var width := ThemeDB.fallback_font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x + 34
		var left := (size.x - width) * 0.5
		_panel(Rect2(left, top, width, px + 22))
		_write(Vector2(left + 17, top + px + 3), text, px, color)

	func _meter(at: Vector2, label: String, value: String, ratio: float, color: Color) -> void:
		_write(at, label, 11, MUTED)
		_write(at + Vector2(0, 21), value, 17, INK)
		draw_rect(Rect2(at + Vector2(0, 28), Vector2(80, 3)), BORDER)
		draw_rect(Rect2(at + Vector2(0, 28), Vector2(80 * clampf(ratio, 0, 1), 3)), color)

class MinimapView extends Control:
	const INK := Color("#ede7d7")
	const MUTED := Color("#bcbaa7")
	const AMBER := Color("#e9b677")
	const BORDER := Color("#5c5140")
	const PANEL := Color(0.063, 0.068, 0.051, 0.89)
	var session
	var interface

	func _to_map(world_xz: Vector2, origin_xz: Vector2, scale_px: float) -> Vector2:
		return size * 0.5 + (world_xz - origin_xz) * scale_px

	func _draw() -> void:
		if not is_instance_valid(session) or not is_instance_valid(session.eli) or session.world == null:
			return
		var rect := Rect2(Vector2.ZERO, size)
		draw_rect(rect, PANEL)
		var wide: bool = interface != null and interface.minimap_wide
		var view_radius := 136.0 if wide else 68.0
		var scale_px := (size.x * 0.5) / view_radius
		var eli_pos: Vector3 = session.eli.global_position
		var origin_xz := Vector2(eli_pos.x, eli_pos.z)

		# Range ring
		draw_arc(size * 0.5, size.x * 0.30, 0.0, TAU, 40, Color(0.36, 0.32, 0.25, 0.45), 1.0, true)

		var data: Dictionary = session.world.get_minimap_data() if session.world.has_method("get_minimap_data") else {}
		if not data.is_empty():
			# Soil / dirt roads
			for road in data.get("soil_roads", []):
				for i in range(road.size() - 1):
					draw_line(_to_map(road[i], origin_xz, scale_px), _to_map(road[i + 1], origin_xz, scale_px), Color("#6f5a43"), 2.4, true)
			# Paved roads + shoulder
			for road in data.get("paved_roads", []):
				for i in range(road.size() - 1):
					var p0 := _to_map(road[i], origin_xz, scale_px)
					var p1 := _to_map(road[i + 1], origin_xz, scale_px)
					draw_line(p0, p1, Color("#55585c"), 5.0, true)
					draw_line(p0, p1, Color("#24282e"), 3.2, true)
			# Bunker footprint & perimeter fence
			var b_tl := _to_map(Vector2(-14.0, -6.5), origin_xz, scale_px)
			var b_br := _to_map(Vector2(14.0, 5.5), origin_xz, scale_px)
			draw_rect(Rect2(b_tl, b_br - b_tl), Color(0.28, 0.30, 0.27, 0.72))
			var hw: float = data.get("fence_half_w", 16.65)
			var fz: float = data.get("fence_line", -28.1)
			var gw: float = data.get("gate_width", 5.5) * 0.5
			var fence_col := Color("#9ca7a0")
			draw_line(_to_map(Vector2(-hw, fz), origin_xz, scale_px), _to_map(Vector2(-gw, fz), origin_xz, scale_px), fence_col, 1.5)
			draw_line(_to_map(Vector2(gw, fz), origin_xz, scale_px), _to_map(Vector2(hw, fz), origin_xz, scale_px), fence_col, 1.5)
			draw_line(_to_map(Vector2(-hw, fz), origin_xz, scale_px), _to_map(Vector2(-hw, -7.8), origin_xz, scale_px), fence_col, 1.5)
			draw_line(_to_map(Vector2(hw, fz), origin_xz, scale_px), _to_map(Vector2(hw, -7.8), origin_xz, scale_px), fence_col, 1.5)
			var gate_col := Color("#83c987") if data.get("gate_open", false) else AMBER
			draw_line(_to_map(Vector2(-gw, fz), origin_xz, scale_px), _to_map(Vector2(gw, fz), origin_xz, scale_px), gate_col, 2.0)

			# Watchtower & campfire
			var tw := _to_map(data.get("watchtower", Vector2.ZERO), origin_xz, scale_px)
			draw_rect(Rect2(tw - Vector2(3, 3), Vector2(6, 6)), AMBER)
			var fire := _to_map(data.get("fire", Vector2.ZERO), origin_xz, scale_px)
			draw_circle(fire, 3.0, Color("#ff842b"))

			# Uncollected roadside caches
			var collected: Dictionary = data.get("collected", {})
			var caches: Dictionary = data.get("caches", {})
			for cid in caches:
				if not collected.get(cid, false):
					var node = caches[cid]
					if is_instance_valid(node):
						var cp := _to_map(Vector2(node.global_position.x, node.global_position.z), origin_xz, scale_px)
						draw_circle(cp, 2.5, Color("#7dd1c4"))

			# Nearby wild animals
			for wpt: Vector2 in data.get("wildlife", []):
				draw_circle(_to_map(wpt, origin_xz, scale_px), 1.8, Color("#c7ac73"))

			# Electric poles: yellow dot for working, red-orange x for broken
			for pole in data.get("poles", []):
				var pp := _to_map(pole.pos, origin_xz, scale_px)
				if pole.broken:
					draw_line(pp + Vector2(-2.2, -2.2), pp + Vector2(2.2, 2.2), Color("#e65c4a"), 1.3)
					draw_line(pp + Vector2(2.2, -2.2), pp + Vector2(-2.2, 2.2), Color("#e65c4a"), 1.3)
				else:
					draw_circle(pp, 2.0, Color("#ffd978"))

			# Roadblocks
			for blk: Vector2 in data.get("blockades", []):
				var bp := _to_map(blk, origin_xz, scale_px)
				draw_rect(Rect2(bp - Vector2(3.5, 3.5), Vector2(7, 7)), Color(0.12, 0.04, 0.04, 0.85))
				draw_line(bp + Vector2(-3.0, -3.0), bp + Vector2(3.0, 3.0), Color("#ff5b4a"), 1.8)
				draw_line(bp + Vector2(3.0, -3.0), bp + Vector2(-3.0, 3.0), Color("#ff5b4a"), 1.8)

		# Vehicle
		if is_instance_valid(session.cruiser):
			var vp := _to_map(Vector2(session.cruiser.global_position.x, session.cruiser.global_position.z), origin_xz, scale_px)
			draw_rect(Rect2(vp - Vector2(2.8, 2.8), Vector2(5.6, 5.6)), Color("#70c7e0"))
		# Companion dog
		if is_instance_valid(session.dog) and not session.dog.dead:
			var dp := _to_map(Vector2(session.dog.global_position.x, session.dog.global_position.z), origin_xz, scale_px)
			draw_circle(dp, 2.3, Color("#9cd47d"))
		# Nearby zombies
		for z in session.zombies:
			if is_instance_valid(z):
				var zp := _to_map(Vector2(z.global_position.x, z.global_position.z), origin_xz, scale_px)
				draw_circle(zp, 2.0, Color("#e34e44"))

		# Player directional arrow at center
		var fwd_3d: Vector3 = -session.eli.global_basis.z
		var fwd := Vector2(fwd_3d.x, fwd_3d.z).normalized()
		if fwd.length_squared() < 0.01:
			fwd = Vector2(0, -1)
		var right := Vector2(-fwd.y, fwd.x)
		var c := size * 0.5
		draw_colored_polygon(PackedVector2Array([c + fwd * 6.0, c - fwd * 4.0 + right * 4.0, c - fwd * 2.2, c - fwd * 4.0 - right * 4.0]), INK)

		draw_rect(rect, BORDER, false, 1.0)
		draw_string(ThemeDB.fallback_font, Vector2(size.x * 0.5 - 3.5, 12.0), "N", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, AMBER)
		draw_string(ThemeDB.fallback_font, Vector2(6.0, size.y - 6.0), "MAP · M  %dm" % int(view_radius), HORIZONTAL_ALIGNMENT_LEFT, -1, 10, MUTED)

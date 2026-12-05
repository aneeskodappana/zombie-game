extends CanvasLayer

func _ready() -> void:
	var display := Display.new()
	display.game = get_parent()
	add_child(display)
	display.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	display.mouse_filter = Control.MOUSE_FILTER_IGNORE

class Display extends Control:
	const DARK := Color("#161914")
	const LINE := Color("#494739")
	const WHITE := Color("#eee8d8")
	const MUTED := Color("#b3ad97")
	const GOLD := Color("#e4b06c")
	var game: Node2D

	func _process(_delta: float) -> void:
		queue_redraw()

	func _draw() -> void:
		var w := size.x
		var h := size.y
		if w < 300 or not is_instance_valid(game.survivor):
			return
		_panel(Rect2(16, 15, w - 32, 64))
		_text(Vector2(29, 39), "THE LONG NIGHT", 17, GOLD)
		_text(Vector2(29, 62), "SHELTER 07  /  BLACKPINE RIDGE", 12, MUTED)
		var x := 257.0
		var gap := (w - 415.0) / 5.0
		_stat(x, "HEALTH", "%d%%" % int(game.health), game.health / 100, Color("#c27e6e"), gap)
		_stat(x + gap, "ENERGY", "%d%%" % int(game.energy), game.energy / 100, Color("#acb785"), gap)
		_stat(x + gap * 2, "POWER", "%d%%" % int(game.power), game.power / 100, GOLD, gap)
		_stat(x + gap * 3, "WATER", "%d L" % int(game.water), game.water / 60, Color("#91b4bb"), gap)
		_stat(x + gap * 4, "TORCH", "%d%%" % int(game.torch_charge), game.torch_charge / 100, GOLD, gap)
		_text(Vector2(w - 142, 40), "DAY %03d  %s" % [game.day, game.clock()], 15, WHITE)
		_text(Vector2(w - 142, 61), "PEAK SUN" if game.peak() else "SOLAR OFFLINE", 12, MUTED)
		_panel(Rect2(16, 90, 444, 53))
		_text(Vector2(29, 111), "CURRENT OBJECTIVE", 11, GOLD)
		_text(Vector2(29, 132), game.objective(), 15, WHITE)
		_panel(Rect2(w - 211, 90, 195, 53))
		var weapon: String = "%d  /  %d rounds" % [game.loaded, game.reserve] if game.survivor.equipped else "Sidearm in locker"
		_text(Vector2(w - 198, 111), "AMMUNITION  ·  MEALS %d" % game.meals, 11, GOLD)
		_text(Vector2(w - 198, 132), "RELOADING" if game.reloading > 0 else weapon, 15, WHITE)
		var prompt: String = game.prompt()
		if not prompt.is_empty():
			_center_panel(h - 110, prompt, 40, GOLD)
		if game.notice_time > 0:
			_center_panel(h - 156 if not prompt.is_empty() else h - 110, game.notice, 40, WHITE)
		_panel(Rect2(16, h - 53, w - 32, 37))
		_text(Vector2(29, h - 29), "WASD / Arrows  Move     Mouse  Aim     Click / Space  Fire     R  Reload     E  Interact     F  Torch", 14, MUTED)
		if game.down:
			draw_rect(Rect2(Vector2.ZERO, size), Color(0.03, 0.03, 0.02, 0.8))
			_center_panel(h * 0.5 - 46, "ELI DIDN'T MAKE IT BACK", 53, Color("#e89078"))
			_center_panel(h * 0.5 + 17, "Press Enter to restart the night", 45, WHITE)

	func _panel(rect: Rect2) -> void:
		draw_rect(rect, DARK)
		draw_rect(rect, LINE, false, 1)

	func _text(at: Vector2, value: String, font_size: int, color: Color) -> void:
		draw_string(ThemeDB.fallback_font, at, value, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)

	func _stat(x: float, title: String, value: String, ratio: float, color: Color, gap: float) -> void:
		_text(Vector2(x, 37), title, 11, MUTED)
		_text(Vector2(x, 57), value, 15, WHITE)
		var width := minf(84, gap - 12)
		draw_rect(Rect2(x, 65, width, 3), LINE)
		draw_rect(Rect2(x, 65, width * clampf(ratio, 0, 1), 3), color)

	func _center_panel(top: float, value: String, height: float, color: Color) -> void:
		var width := ThemeDB.fallback_font.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x + 34
		var x := (size.x - width) * 0.5
		_panel(Rect2(x, top, width, height))
		_text(Vector2(x + 17, top + height * 0.5 + 6), value, 16, color)

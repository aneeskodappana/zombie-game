@tool
extends Node2D

const SIZE := Vector2(1600, 1040)
const CONCRETE := preload("res://art/concrete.png")
const METAL := preload("res://art/metal.png")
const SOIL := preload("res://art/soil.png")
const WOOD := preload("res://art/wood.png")

const ROOMS := [
	[Rect2(140, 365, 246, 171), "GROW ROOM", Color("#344132")],
	[Rect2(398, 365, 282, 171), "CHICKEN COOP", Color("#564735")],
	[Rect2(692, 365, 162, 171), "HATCH", Color("#3d4137")],
	[Rect2(866, 365, 276, 171), "LIVING QUARTERS", Color("#514533")],
	[Rect2(1154, 365, 306, 171), "RADIO ROOM", Color("#3c4640")],
	[Rect2(140, 548, 1320, 148), "", Color("#393932")],
	[Rect2(140, 708, 326, 241), "WATER ROOM", Color("#364843")],
	[Rect2(478, 708, 433, 241), "WORKSHOP", Color("#514433")],
	[Rect2(923, 708, 537, 241), "STORES", Color("#454033")]
]
const WALLS := [
	Rect2(0, 0, 1600, 20), Rect2(0, 1020, 1600, 20),
	Rect2(0, 0, 20, 1040), Rect2(1580, 0, 20, 1040),
	Rect2(126, 351, 610, 14), Rect2(814, 351, 660, 14),
	Rect2(126, 351, 14, 612), Rect2(1460, 351, 14, 612), Rect2(126, 949, 1348, 14),
	Rect2(386, 365, 12, 171), Rect2(680, 365, 12, 171), Rect2(854, 365, 12, 171), Rect2(1142, 365, 12, 171),
	Rect2(140, 536, 96, 12), Rect2(299, 536, 192, 12), Rect2(555, 536, 181, 12),
	Rect2(814, 536, 173, 12), Rect2(1057, 536, 233, 12), Rect2(1360, 536, 100, 12),
	Rect2(466, 708, 12, 241), Rect2(911, 708, 12, 241),
	Rect2(140, 696, 135, 12), Rect2(342, 696, 316, 12), Rect2(728, 696, 457, 12), Rect2(1261, 696, 199, 12)
]
const STATIONS := {
	"shed": ["Pump shed", Vector2(344, 167), Color("#dbbd86")],
	"array": ["Solar array", Vector2(1200, 185), Color("#a7c5d0")],
	"garden": ["Plant beds", Vector2(267, 469), Color("#b7c283")],
	"coop": ["Hens", Vector2(525, 474), Color("#d4aa7b")],
	"meal": ["Stove", Vector2(1068, 475), Color("#edb572")],
	"bed": ["Bunk", Vector2(953, 454), Color("#d1b595")],
	"radio": ["Shortwave", Vector2(1324, 462), Color("#9dc8a4")],
	"water": ["Cistern", Vector2(292, 792), Color("#a1c6c9")],
	"wash": ["Basin", Vector2(387, 856), Color("#a1c6c9")],
	"arms": ["Supply locker", Vector2(631, 815), Color("#efb074")],
	"charger": ["Torch dock", Vector2(785, 849), Color("#efb074")],
	"exercise": ["Weights", Vector2(1238, 804), Color("#c5a995")]
}
const PROPS := [
	[Rect2(161, 435, 75, 24), "beds"], [Rect2(160, 474, 78, 28), "beds"], [Rect2(303, 435, 64, 42), "beds"],
	[Rect2(423, 406, 50, 76), "shelf"], [Rect2(561, 425, 100, 40), "coop"],
	[Rect2(904, 405, 79, 34), "bed"], [Rect2(1086, 420, 38, 36), "bench"],
	[Rect2(1262, 401, 144, 42), "radio"], [Rect2(1177, 433, 57, 55), "shelf"],
	[Rect2(165, 754, 92, 84), "tank"], [Rect2(398, 784, 42, 47), "bench"],
	[Rect2(548, 755, 126, 34), "shelf"], [Rect2(752, 775, 130, 45), "bench"],
	[Rect2(954, 760, 134, 49), "shelf"], [Rect2(1330, 777, 97, 81), "shelf"]
]

func _ready() -> void:
	texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	if Engine.is_editor_hint():
		return
	for rect in WALLS:
		_add_obstacle(rect)
	for prop in PROPS:
		_add_obstacle(prop[0])
	_add_obstacle(Rect2(218, 76, 188, 76))
	for x in [1068, 1157, 1246]:
		_add_obstacle(Rect2(x, 99, 77, 61))

func _add_obstacle(rect: Rect2) -> void:
	var wall := StaticBody2D.new()
	wall.position = rect.get_center()
	var shape := RectangleShape2D.new()
	shape.size = rect.size
	var collider := CollisionShape2D.new()
	collider.shape = shape
	wall.add_child(collider)
	add_child(wall)

func _draw() -> void:
	draw_texture_rect(SOIL, Rect2(Vector2.ZERO, SIZE), true, Color("#666a62"))
	draw_rect(Rect2(Vector2.ZERO, SIZE), Color(0.02, 0.067, 0.078, 0.44))
	var random := RandomNumberGenerator.new()
	random.seed = 731
	for i in range(170):
		var point := Vector2(random.randf_range(24, 1565), random.randf_range(25, 1010))
		if point.y > 305 and point.x > 90 and point.x < 1510:
			continue
		if Rect2(216, 59, 226, 153).has_point(point) or Rect2(1052, 76, 336, 148).has_point(point) or absf(point.x - 775) < 80:
			continue
		if i % 2 == 0:
			_tree(point, random.randf_range(9, 27))
		else:
			draw_circle(point, random.randf_range(2, 5), Color("#4b5048"))
	draw_line(Vector2(775, 358), Vector2(775, 236), Color("#6f6551"), 55)
	draw_line(Vector2(775, 237), Vector2(341, 168), Color("#4d4d3d"), 29, true)
	draw_line(Vector2(775, 237), Vector2(1200, 181), Color("#4d4d3d"), 26, true)
	_surface_structures()
	draw_rect(Rect2(113, 339, 1371, 634), Color("#11140f"))
	for room in ROOMS:
		var rect: Rect2 = room[0]
		var tint: Color = room[2]
		draw_rect(rect, tint)
		draw_texture_rect(CONCRETE, rect, true, Color(0.66, 0.59, 0.48, 0.20))
		for x in range(int(rect.position.x) + 38, int(rect.end.x), 39):
			draw_line(Vector2(x, rect.position.y), Vector2(x, rect.end.y), Color(0.04, 0.04, 0.02, 0.18))
		if room[1] != "":
			draw_string(ThemeDB.fallback_font, rect.position + Vector2(10, 20), room[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color("#bfad8a"))
	for wall in WALLS:
		if wall.position.x == 0 or wall.position.y > 1000 or wall.position.x > 1570:
			continue
		draw_rect(Rect2(wall.position + Vector2(3, 4), wall.size), Color("#18201a"))
		draw_texture_rect(CONCRETE, wall, true, Color("#999384"))
		draw_rect(wall, Color("#242720"), false, 1)
	for prop in PROPS:
		_draw_prop(prop[0], prop[1])
	draw_string(ThemeDB.fallback_font, Vector2(154, 575), "SHELTER 07  /  SERVICE CORRIDOR", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color("#c0b08f"))
	for x in [264, 525, 776, 1020, 1324]:
		draw_circle(Vector2(x, 598), 46, Color(1, .76, .35, .025))
		draw_circle(Vector2(x, 598), 25, Color(1, .76, .35, .06))
		draw_circle(Vector2(x, 598), 3, Color("#d9b982"))
	for x in range(742, 811, 13):
		draw_line(Vector2(x, 345), Vector2(x - 9, 367), Color("#bea465"), 2)

func _tree(at: Vector2, radius: float) -> void:
	draw_circle(at + Vector2(6, 9), radius * 1.15, Color(0.02, 0.035, 0.027, 0.62))
	draw_circle(at, radius, Color("#222e28"))
	draw_circle(at - Vector2(4, 3), radius * 0.76, Color("#2e3b32"))
	draw_circle(at - Vector2(7, 5), radius * 0.42, Color("#36443a"))

func _surface_structures() -> void:
	var shed := Rect2(218, 76, 188, 76)
	draw_rect(shed.grow(6), Color("#1c1c18"))
	draw_texture_rect(WOOD, shed, true, Color("#878272"))
	draw_rect(Rect2(322, 143, 42, 13), Color("#a88253"))
	for index in range(3):
		var panel := Rect2(1068 + index * 89, 99, 77, 61)
		draw_rect(panel.grow(3), Color("#131d24"))
		draw_rect(panel, Color("#324d63"))
		for x in [19, 38, 57]:
			draw_line(panel.position + Vector2(x, 0), panel.position + Vector2(x, 61), Color("#728d95"))
		for y in [15, 30, 45]:
			draw_line(panel.position + Vector2(0, y), panel.position + Vector2(77, y), Color("#728d95"))

func _draw_prop(rect: Rect2, kind: String) -> void:
	draw_rect(Rect2(rect.position + Vector2(3, 4), rect.size), Color(0.05, 0.05, 0.04, 0.72))
	match kind:
		"beds":
			draw_texture_rect(SOIL, rect, true, Color("#746843"))
			draw_rect(rect, Color("#8e7651"), false, 2)
			for x in range(int(rect.position.x) + 8, int(rect.end.x) - 4, 12):
				for y in range(int(rect.position.y) + 8, int(rect.end.y) - 3, 10):
					draw_circle(Vector2(x, y), 4, Color("#8a9e63"))
					draw_circle(Vector2(x + 2, y - 2), 2, Color("#bcc682"))
		"tank":
			draw_circle(rect.get_center(), 41, Color("#486d6d"))
			draw_arc(rect.get_center(), 34, 0, TAU, 36, Color("#7e9c92"), 4, true)
			draw_circle(rect.get_center(), 8, Color("#a6aaa0"))
		"bed":
			draw_texture_rect(WOOD, rect, true, Color("#5d4b3f"))
			draw_rect(Rect2(rect.position + Vector2(3, 3), Vector2(16, 28)), Color("#c5b8a0"))
			draw_rect(Rect2(rect.position + Vector2(23, 3), Vector2(53, 28)), Color("#8f5e48"))
		"coop":
			draw_texture_rect(WOOD, rect, true, Color("#a28562"))
			for i in range(3):
				var at := rect.position + Vector2(19 + 27 * i, 18 + (i % 2) * 8)
				draw_circle(at, 7, Color("#d3b28b"))
				draw_circle(at + Vector2(4, -5), 3, Color("#e0c9a3"))
		"radio":
			draw_texture_rect(WOOD, rect, true, Color("#8b7251"))
			draw_rect(Rect2(rect.position + Vector2(10, 7), Vector2(42, 27)), Color("#23352f"))
			draw_rect(Rect2(rect.position + Vector2(14, 12), Vector2(33, 5)), Color("#95b391"))
			draw_rect(Rect2(rect.position + Vector2(62, 10), Vector2(65, 20)), Color("#444b43"))
		_:
			draw_texture_rect(METAL if kind == "bench" else WOOD, rect, true, Color("#988469"))
			draw_rect(rect, Color("#817052"), false, 3)
			for x in range(int(rect.position.x) + 10, int(rect.end.x) - 7, 15):
				draw_rect(Rect2(x, rect.position.y + 7, 7, rect.size.y * 0.42), Color("#ad9a78"))

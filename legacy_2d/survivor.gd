extends CharacterBody2D

var direction := Vector2.RIGHT
var walking := false
var stride := 0.0
var equipped := false
var torch := false
var hurt := 0.0

func _ready() -> void:
	collision_layer = 2
	collision_mask = 1
	var radius := CircleShape2D.new()
	radius.radius = 11
	var body := CollisionShape2D.new()
	body.shape = radius
	add_child(body)
	z_index = 5

func _physics_process(delta: float) -> void:
	var movement := Input.get_vector("walk_left", "walk_right", "walk_up", "walk_down")
	walking = movement.length_squared() > 0.01
	if not get_parent().down:
		var pointer := get_global_mouse_position() - global_position
		if pointer.length_squared() > 9:
			direction = pointer.normalized()
		var tired: bool = get_parent().energy < 18.0
		velocity = movement * (142.0 if tired else 202.0)
		move_and_slide()
		stride += delta * 13.0 if walking else 0.0
	hurt = maxf(hurt - delta, 0)
	queue_redraw()

func _draw() -> void:
	if torch:
		for i in range(7):
			var angle := 0.24 + i * 0.037
			var length := 182.0 - i * 7.0
			draw_colored_polygon(PackedVector2Array([
				Vector2.ZERO, direction.rotated(-angle) * length,
				direction.rotated(-angle * 0.5) * length * 1.12,
				direction.rotated(angle * 0.5) * length * 1.12,
				direction.rotated(angle) * length
			]), Color(1.0, 0.81, 0.36, 0.026))
	var side := direction.orthogonal()
	var offset := sin(stride) * 4.0 if walking else 0.0
	draw_circle(Vector2(3, 4), 15, Color(0.025, 0.025, 0.017, 0.65))
	draw_line(side * 6 - direction * (8 + offset), side * 6 - direction * (4 + offset), Color("#242524"), 5, true)
	draw_line(-side * 6 - direction * (8 - offset), -side * 6 - direction * (4 - offset), Color("#242524"), 5, true)
	draw_line(-side * 9 - direction * 2, side * 9 - direction * 2, Color("#252b20"), 13, true)
	draw_line(-side * 8, side * 8, Color("#79805b") if hurt <= 0 else Color("#e28069"), 10, true)
	draw_line(-side * 5 - direction * 8, side * 5 - direction * 8, Color("#483c2b"), 6, true)
	draw_circle(direction * 3, 6, Color("#bb9673"), true, -1, true)
	draw_arc(direction * 2, 5.3, direction.angle() + 0.9, direction.angle() + 5.1, 10, Color("#4a3c30"), 2.5, true)
	if equipped:
		var grip := side * 8 + direction * 3
		draw_line(grip, grip + direction * 10, Color("#363c39"), 5, true)
		draw_line(grip + direction * 2, grip + direction * 10, Color("#a6a399"), 2, true)

class_name Health
extends Node
## Reusable hit points. Add as a child named "Health" to anything that can be hurt,
## then call damage() from weapons, vehicles or hazards instead of editing numbers directly.

signal damaged(amount: int, at: Vector3, direction: Vector3)
signal died

@export var max_health := 2
var current := 2

func _ready() -> void:
	current = max_health

func reset(value: int) -> void:
	max_health = value
	current = value

func is_dead() -> bool:
	return current <= 0

func damage(amount: int, at := Vector3.ZERO, direction := Vector3.ZERO) -> void:
	if current <= 0:
		return
	current = maxi(0, current - amount)
	damaged.emit(amount, at, direction)
	if current == 0:
		died.emit()

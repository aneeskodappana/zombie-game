@tool
class_name Interactable
extends Marker3D
## A point the player can look at and press E on. Place these in a world scene
## instead of listing coordinates in code. The game finds them through the
## "interactables" group; `id` is what the survival rules and world script react to.

@export var id: StringName
@export var display_name := ""

func _enter_tree() -> void:
	add_to_group(&"interactables")

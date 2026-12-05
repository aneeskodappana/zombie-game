class_name KillZone
extends Area3D
## Catches anything that falls out of the level and sends it back.
## Bodies with a respawn() method handle it themselves; others are moved to `fallback`.

@export var fallback: Node3D

func _ready() -> void:
	collision_layer = Layers.HAZARD
	collision_mask = Layers.PLAYER | Layers.ENEMY | Layers.VEHICLE
	monitorable = false
	body_entered.connect(_on_body_entered)

func _on_body_entered(body: Node3D) -> void:
	if body.has_method(&"respawn"):
		body.respawn.call_deferred()
	elif fallback != null and body is CharacterBody3D:
		body.set_deferred(&"global_position", fallback.global_position)

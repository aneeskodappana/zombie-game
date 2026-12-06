class_name EnemyData
extends Resource
## One enemy type. Make a new .tres from this to add an enemy; no code changes needed.

@export var display_name := "Infected"
@export var model: PackedScene
## Humanoid models animate through human_motion.gd. Creatures use creature_gait.gd.
@export var is_creature := false
## For creatures: which procedural gait to use (0 beast, 1 crawler, 2 wraith).
@export var gait_style := 0
## Humanoids only: true when the model faces +Z.
@export var faces_positive_z := true
@export var tint := Color.WHITE

@export_group("Body")
@export var scale_range := Vector2(0.9, 1.05)
@export var collision_radius := 0.3
@export var body_height := 1.69

@export_group("Behaviour")
@export var health := 2
@export var speed_range := Vector2(1.0, 1.6)
@export var notice_range := Vector2(11.2, 15.5)
@export var hearing_sensitivity := 1.0
@export var reach := 1.45
@export var damage := 8.0

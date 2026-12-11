class_name WeaponData
extends Resource
## One firearm. Duplicate a .tres to add a weapon.

@export var display_name := "SIDEARM"
@export var pickup_message := "Sidearm drawn."
## Shows the revolver model instead of the pistol on the character.
@export var uses_revolver_model := false
@export var uses_sniper_model := false
@export var uses_crossbow_model := false
@export var uses_flamethrower_model := false
@export var quiet := false
@export var zoom_fov := 0.0
@export var zoom_levels: PackedFloat32Array = PackedFloat32Array()
@export var magazine := 24
@export var starting_reserve := 12
@export var reload_seconds := 4.5
@export var cooldown := 0.30
@export var damage := 1
@export var range_m := 38.0
## How long infected can hear the shot, in seconds.
@export var noise_seconds := 2.8

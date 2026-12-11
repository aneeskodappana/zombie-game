class_name SurvivalConfig
extends Resource
## Tunable survival numbers for a world. Each world can point at its own .tres.

@export var restore_shelter_07 := false

@export_group("Clock (minutes of the day)")
@export var dawn := 360.0
@export var dusk := 1090.0
@export var peak_start := 700.0
@export var peak_end := 750.0
@export var start_day := 14
@export var start_minutes := 1300.0
## Game minutes per real second.
@export var night_rate := 3.0
@export var day_rate := 2.4
@export var peak_rate := 1.25
@export var daylight_solar := true

@export_group("Starting supplies")
@export var health := 100.0
@export var energy := 83.0
@export var power := 68.0
@export var water := 32.0
@export var meals := 7
@export var torch_charge := 44.0
@export var dust := 68.0
@export var hygiene := 65
@export var feed := 8
@export var locker_spare := 6
@export var opening_notice := "Sidearm ready. Click to fire. Try the steel target in the workshop."

@export_group("Body")
@export var tired_energy := 18.0
@export var sprint_min_energy := 8.0
@export var sprint_energy_cost := 0.77
@export var torch_drain := 0.55
@export var hit_protection_seconds := 1.2

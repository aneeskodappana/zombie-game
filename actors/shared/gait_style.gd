class_name GaitStyle
extends Resource
## How a character carries itself while walking and running. Applied by human_motion.gd
## as a procedural layer on top of the walk/run clips, so one set of clips can read as
## different people. All angles are in degrees, distances in metres.

@export_group("Walk")
## Pulls each foot toward the centre line, so steps land closer to one line.
@export_range(0.0, 0.08, 0.005) var step_narrowing := 0.0
## Pelvis drops on the swinging leg's side (hip sway seen from the front).
@export_range(0.0, 14.0, 0.5) var hip_sway := 0.0
## Pelvis turns toward the leading leg (hip swing seen from above).
@export_range(0.0, 14.0, 0.5) var hip_twist := 0.0
## Share of the pelvis motion the spine cancels, keeping the shoulders level.
@export_range(0.0, 1.0, 0.05) var torso_counter := 0.6
## Arm swing relative to the clip (1 = unchanged).
@export_range(0.0, 1.5, 0.05) var arm_swing := 1.0
## Draws the elbows in toward the body.
@export_range(0.0, 0.12, 0.005) var arm_carry_inward := 0.0
## Extra elbow bend.
@export_range(0.0, 40.0, 1.0) var elbow_bend := 0.0
## Fastest the walk clip may play before steps get longer instead.
@export_range(1.0, 1.8, 0.05) var max_walk_rate := 1.35

@export_group("Run")
## Fastest the run clip may play; above that the stride lengthens so feet don't skate.
@export_range(1.0, 1.8, 0.05) var max_run_rate := 1.3
## Longest the stride may be stretched to keep the feet planted.
@export_range(1.0, 1.8, 0.05) var max_stride_scale := 1.6
## Share of the walk's hip sway and twist kept while running.
@export_range(0.0, 1.0, 0.05) var run_sway_share := 0.4
## Forward lean of the upper body at full run.
@export_range(0.0, 14.0, 0.5) var run_lean := 4.0
## Arm swing while running, relative to the clip.
@export_range(0.0, 1.6, 0.05) var run_arm_pump := 1.0

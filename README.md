# The Long Night: godot_v2 layout

Restructured copy of `../godot`. The original folder is untouched.

```
core/        layers.gd (named physics layers), survival_rules.gd, survival_config.gd
components/  health.gd, interactable.gd, kill_zone.gd   (reusable nodes)
actors/      player/, enemies/ (+ data/*.tres), companion/, vehicles/, shared/
items/       weapon_data.gd + data/*.tres
worlds/      world.gd (base class) + blackpine/ (first world)
game/        game.tscn (main scene), session.gd, combat_feedback.gd
ui/          interface.gd (HUD)
legacy_2d/   the old 2D prototype, unchanged
```

## Physics
- Jolt Physics engine, gravity from Project Settings (actors have a `gravity_scale`).
- Named collision layers (Project Settings > Layer Names > 3D Physics) used through `Layers.*`.
- Enemies and the dog path-find on a navigation mesh baked at load from the world's static colliders.
- The car is a `VehicleBody3D` with four `VehicleWheel3D` (real suspension and grip).
- A `KillZone` under every world catches anything that falls out and respawns it.

## Add a new world
1. Make `worlds/<name>/<name>.tscn` with a root `Node3D` whose script `extends World`.
2. Add `PlayerStart`, optional `VehicleStart`, `CompanionStart` (Marker3D) and a `WaveSites` node with Marker3D children.
3. Add `Interactable` nodes for stations (their `id` must match a case in `survival_rules.gd`, or handle it in your world's `try_interact`).
4. Fill the Inspector: survival config, wave and roaming enemies (pick `.tres` from `actors/enemies/data`).
5. Set `world_scene` on the `Game` node in `game/game.tscn` (or change it from a menu later).

## Add an enemy or weapon
Duplicate a `.tres` in `actors/enemies/data/` or `items/data/` and change the values. No code needed.

## Not yet tested in Godot
Built without running Godot. First things to check on open: car tuning (if it drives backwards, flip `engine_sign`
on the Cruiser), navigation mesh bake time, and that enemies and the dog follow paths.

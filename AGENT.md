# AGENT.md — The Last Girl: Wild Escape (`godot_v2`)

Instructions for coding agents working in this Godot 4.7 project.

## Model Rigging & Animation Standard (AFK AI Godot Plugin)

**Use the installed AFK AI plugin (`res://addons/afk_ai`, from <https://afk.ai/plugins/godot>) as the primary rigging pipeline for all new static 3D models** (humans, zombies, quadrupeds, birds, and creatures).

- **Plugin location:** `addons/afk_ai/` (`plugin.cfg`, `plugin.gd`, `dock.gd`, `afk_client.gd`, `icon.svg`)
- **Enabled in:** `project.godot` under `[editor_plugins]` (`"res://addons/afk_ai/plugin.cfg"`)

### Supported Inputs & Limits
- **Formats:** `.glb`, embedded `.gltf` (no external `.bin`/image URI files), or `.fbx`
- **Max size:** `50 MB` (`MAX_UPLOAD_BYTES` in `addons/afk_ai/afk_client.gd`)
- **Body types (`Client.BODY_TYPES`):** `human`, `fox`, `horse`, `bird`, `dragon`, `kaiju`, `spider`, `insect`, `snake`, `fish`, `kangaroo`, `frog`, `turtle`, `ghost`, `object`
- **Facing options (`Client.FACINGS`):** `auto`, `0`, `90`, `180`, `270`

### Editor Workflow (Godot IDE)
1. Open the project in Godot (`4.2+`, currently `4.7.2`).
2. In the **FileSystem** dock, select the static `.glb`, embedded `.gltf`, or `.fbx` asset (for example under `res://art/characters/` or `res://art/animals/`).
3. In the **AFK AI** dock (right upper slot):
   - Sign in with Google (`Sign in` button, or paste the sign-in code). Credentials are stored per-user in the Godot editor config directory (`afk_ai.json`), never inside `res://`.
   - Select **Body type**, **Animations** (`All animations` or `Rig only`), and **Facing** (`Auto` or degree offset).
   - Click **Rig**.
4. AFK AI uploads the model, generates the `Skeleton3D`, skin weights, and looping `AnimationPlayer` clips, and saves `<model>_rigged.glb` + `<model>_rigged.glb.import` (with linear loop presets on cycle clips) right next to the source asset.

### Headless / Scripted Workflow (`afk_client.gd`)
- `addons/afk_ai/afk_client.gd` uses no editor-only APIs and can be instantiated in headless scripts (`godot --headless --script ...`) when an authenticated session exists in `store_path`:
  - `check_model(path)` validates format, size (`<= 50 MB`), and embedded `.gltf` buffers/images.
  - `await client.rig_file(path, {"type": "human", "animations": "all", "facing": "auto"})` returns `{"ok": true, "glb": PackedByteArray, "job": Dictionary}`.
  - `client.save_result(r.glb, source_path)` writes `<name>_rigged.glb` and configures loop import settings via `write_loop_import_settings(...)`.
- Never commit `afk_ai.json` or auth tokens into `res://`.

### Post-Rigging Integration Checklist
- **Player characters (`actors/player/player.gd`, `actors/player/character_model.gd`):**
  - `HumanMotion` (`actors/shared/human_motion.gd`) expects `walk` / `run` (and optionally `standing`, `sneak_walk`) plus standard humanoid bone names (`Hips`/`hips`, `Spine`/`spine`, `Spine02`/`Spine2`/`Chest`, `Neck`, `Head`, `LeftShoulder`/`clavicle.L`, `LeftArm`/`upper_arm.L`, `LeftForeArm`/`forearm.L`, `LeftHand`/`hand.L`, `LeftUpLeg`/`thigh.L`, `LeftLeg`/`shin.L`, `LeftFoot`/`foot.L`, and `.R` counterparts).
  - Register new player characters in `CHARACTER_OPTIONS` and `CHARACTER_GAITS` in `actors/player/player.gd`.
- **Humanoid enemies (`actors/enemies/`):**
  - `HumanMotion.stagger()` / `fall()` expect `infected_idle`, `shamble`, `chase`, `strike`, and `death` animations.
  - Configure enemy `.tres` files in `actors/enemies/data/` with `faces_positive_z` matching the rigged model's forward axis.
- **Wildlife & birds (`actors/wildlife/wild_animal.gd`, `actors/wildlife/crow.gd`, `actors/wildlife/rescue_animal.gd`):**
  - Update the species entry's `"model"`, `"idle_clips"`, `"walk_clip"` / `"run_clip"` (or `"fly"` / `"takeoff"`), and `"facing_yaw"` to point to the `<model>_rigged.glb` output.
  - Keep `MESH_OPT` poly-count simplification (`15k–22k` triangles) active when instantiating high-poly source meshes.

## Project Conventions
- **Physics:** Jolt Physics (`3d/physics_engine="Jolt Physics"`). Always reference collision layers via `Layers.*` (`core/layers.gd`), never raw bitmasks.
- **Worlds:** World scenes extend `World` (`worlds/world.gd`) and provide `PlayerStart`, `VehicleStart`, `CompanionStart`, and `WaveSites`.
- **Verification:** Always verify changes with `/Applications/Godot.app/Contents/MacOS/Godot --headless --path ...` before finishing.

class_name World
extends Node3D
## Base class for every playable world (level). A new world is a scene whose root
## uses a script that extends World. Put these optional child nodes in the scene:
##   PlayerStart, VehicleStart, CompanionStart  (Marker3D)  where things begin
##   WaveSites      (Node3D with Marker3D children)          daily enemy spawn spots
##   Interactable nodes anywhere                              stations the player can use
## Everything else (terrain, buildings, props) is ordinary scene content, or can be
## generated in build() like Blackpine does. Navigation for enemies and the dog is
## baked automatically from the world's static colliders.

signal navigation_ready

@export var display_name := "Unnamed world"
@export var subtitle := ""
## Shown full screen when the player presses Tab. Optional.
@export var cutaway: Texture2D
@export var survival: SurvivalConfig

@export_group("Enemies")
## Spawned once per in-game day, one per WaveSites marker, when the player is exposed.
@export var wave_enemies: Array[EnemyData] = []
## Spawned one at a time near the player while exposed. Only one of each type alive.
@export var roaming_enemies: Array[EnemyData] = []
@export var roaming_interval := Vector2(10.0, 20.0)
@export var roaming_distance := Vector2(14.0, 22.0)
## Enemies below this height are sent back to where they spawned.
@export var enemy_floor_height := -1000.0
@export var wave_message := ""

@export_group("Navigation")
@export var bake_navigation := true
## Area the navigation mesh covers. Leave size zero to cover everything.
@export var navigation_bounds := AABB()
@export var agent_radius := 0.35
@export var agent_max_climb := 0.35
@export var agent_max_slope := 46.0

@export_group("Safety")
## Anything that falls below this height is caught by a KillZone and respawned.
@export var kill_height := -30.0

const HINGED_DOOR := preload("res://worlds/hinged_door.gd")

var navigation_region: NavigationRegion3D
var interactables: Dictionary = {}
var doors: Array = []
var _door_by_id: Dictionary = {}

func _ready() -> void:
	if Engine.is_editor_hint():
		return
	build()
	_add_kill_zone()
	for node in get_tree().get_nodes_in_group(&"interactables"):
		if is_ancestor_of(node):
			interactables[StringName(node.id)] = node
	if bake_navigation:
		_bake_navigation.call_deferred()

# --- Override these in a world script --------------------------------------

## Build generated content (optional). Called before navigation is baked.
func build() -> void:
	pass

## Height of the walkable ground at (x, z). Default: a ray down through WORLD.
func surface_height(x: float, z: float) -> float:
	var ray := PhysicsRayQueryParameters3D.create(Vector3(x, 500.0, z), Vector3(x, -500.0, z), Layers.WORLD)
	var hit := get_world_3d().direct_space_state.intersect_ray(ray)
	return hit.position.y if not hit.is_empty() else 0.0

## True when the player is outside (outdoor footsteps, vehicle access).
func is_outdoors(_at: Vector3) -> bool:
	return true

## True when enemies can reach the player at this position.
func is_exposed(at: Vector3) -> bool:
	return is_outdoors(at)

## True where roaming enemies may appear.
func can_spawn_enemy_at(at: Vector3, _ground: Object) -> bool:
	return is_exposed(at)

func distant_spawn_candidate(_player_pos: Vector3) -> Vector3:
	return Vector3.INF

func fence_approach_point(player_pos: Vector3, _bias: float) -> Vector3:
	return player_pos

func is_gate_open() -> bool:
	return false

func on_watchtower(_at: Vector3) -> bool:
	return false

func get_minimap_data() -> Dictionary:
	return {}

func alert_wildlife(_source: Vector3, _radius := 36.0) -> void:
	pass

func set_time_of_day(_minutes: float) -> void:
	pass

func step(delta: float) -> void:
	step_doors(delta)

## World-specific actions (a gate, a lift...). Return a message to show, or "".
func handle_action(_session, _player_position: Vector3) -> String:
	return ""

## Extra prompt text shown before station prompts, e.g. "G  Open gate".
func action_prompt(_player_position: Vector3) -> String:
	return ""

## Extra interaction points that come and go (pickups). id -> world position.
func dynamic_points(session) -> Dictionary:
	return door_points(session)

## Handle an interaction the survival rules don't know about. Return true if handled.
func try_interact(id: StringName, session) -> bool:
	return try_door_interact(id, session)

func prompt_for(id: StringName, _session) -> String:
	return door_prompt_for(id)

## Where the objective marker points; Vector3.INF when there is nothing to do.
func objective_target(_session) -> Vector3:
	return Vector3.INF

func objective_name(_session) -> String:
	return ""

func nearest_discovery_target(_from: Vector3, _session) -> Dictionary:
	return {}

func is_in_cover(_at: Vector3) -> bool:
	return false

func flood_depth_at(_at: Vector3) -> float:
	return 0.0

# --- Helpers -----------------------------------------------------------------

func marker(path: NodePath) -> Node3D:
	return get_node_or_null(path) as Node3D

func point(id: StringName) -> Vector3:
	var node: Node3D = interactables.get(id)
	return node.global_position if node != null else Vector3.INF

func point_name(id: StringName) -> String:
	var node = interactables.get(id)
	return node.display_name if node != null else ""

func interaction_points() -> Dictionary:
	var result := {}
	for id in interactables:
		result[id] = interactables[id].global_position
	return result

func register_door(door: Node3D) -> Node3D:
	if door != null and not door.get("door_id").is_empty():
		doors.append(door)
		_door_by_id[door.get("door_id")] = door
	return door

func step_doors(delta: float) -> void:
	for door in doors:
		if is_instance_valid(door):
			door.step_door(delta)

func door_points(session) -> Dictionary:
	var result := {}
	if doors.is_empty():
		return result
	var from := Vector3.ZERO
	var forward := Vector3.ZERO
	if session != null and is_instance_valid(session.get("eli")):
		var eli: Node3D = session.get("eli")
		var eyes := eli.get("eyes") as Node3D
		from = eyes.global_position if is_instance_valid(eyes) else eli.global_position + Vector3.UP * 1.48
		var cam := eli.get("camera") as Camera3D
		if is_instance_valid(cam):
			forward = -cam.global_basis.z
	for door in doors:
		if is_instance_valid(door):
			result[door.get("door_id")] = door.get_interact_point(from, forward)
	return result

func try_door_interact(id: StringName, session) -> bool:
	var door: Node3D = _door_by_id.get(id)
	if not is_instance_valid(door):
		return false
	if door.toggle():
		return true
	if session != null and session.get("rules") != null:
		session.rules.say("Step clear of %s to close it." % str(door.get("door_label")))
	return true

func door_prompt_for(id: StringName) -> String:
	var door: Node3D = _door_by_id.get(id)
	if is_instance_valid(door):
		return door.interact_prompt()
	return ""

func wave_sites() -> Array[Vector3]:
	var sites: Array[Vector3] = []
	var holder := get_node_or_null(^"WaveSites")
	if holder != null:
		for child in holder.get_children():
			if child is Node3D:
				sites.append(child.global_position)
	return sites

func _add_kill_zone() -> void:
	var zone := KillZone.new()
	zone.name = "KillZone"
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(2000.0, 10.0, 2000.0)
	shape.shape = box
	zone.add_child(shape)
	zone.position.y = kill_height - 5.0
	zone.fallback = marker(^"PlayerStart")
	add_child(zone)

func _bake_navigation() -> void:
	var mesh := NavigationMesh.new()
	mesh.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	mesh.geometry_collision_mask = Layers.WORLD | Layers.FENCE | Layers.SMALL_TREE
	mesh.geometry_source_geometry_mode = NavigationMesh.SOURCE_GEOMETRY_GROUPS_WITH_CHILDREN
	mesh.geometry_source_group_name = &"navigation_source"
	mesh.cell_size = 0.25
	mesh.cell_height = 0.25
	mesh.agent_radius = agent_radius
	mesh.agent_height = 1.7
	mesh.agent_max_climb = agent_max_climb
	mesh.agent_max_slope = agent_max_slope
	if navigation_bounds.size != Vector3.ZERO:
		mesh.filter_baking_aabb = navigation_bounds
	add_to_group(&"navigation_source")
	navigation_region = NavigationRegion3D.new()
	navigation_region.name = "Navigation"
	navigation_region.navigation_mesh = mesh
	add_child(navigation_region)
	navigation_region.bake_finished.connect(func() -> void: navigation_ready.emit())
	navigation_region.bake_navigation_mesh(true)

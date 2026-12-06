class_name DecoyProjectile
extends Node3D
## Thrown distraction flare/chime. Arcs along ballistic trajectory and emits
## a sound pulse on impact that draws hearing-sensitive infected away from the player.

signal impacted(at: Vector3)

var velocity := Vector3.ZERO
var _landed := false
var _life := 7.0
var _pulse_timer := 0.0
var _ring_mesh: MeshInstance3D
var _ring_mat: StandardMaterial3D
var _light: OmniLight3D
var _chime_audio: AudioStreamPlayer3D

func launch(start_pos: Vector3, throw_dir: Vector3) -> void:
	global_position = start_pos
	velocity = throw_dir.normalized() * 13.8 + Vector3.UP * 3.8

func _ready() -> void:
	var body_mesh := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.045
	cyl.bottom_radius = 0.045
	cyl.height = 0.16
	body_mesh.mesh = cyl
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("#f0a442")
	mat.emission_enabled = true
	mat.emission = Color("#ff922e")
	mat.emission_energy_multiplier = 2.6
	body_mesh.material_override = mat
	body_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(body_mesh)

	var ring := TorusMesh.new()
	ring.inner_radius = 0.42
	ring.outer_radius = 0.50
	ring.rings = 20
	ring.ring_segments = 6
	_ring_mat = StandardMaterial3D.new()
	_ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ring_mat.albedo_color = Color(1.0, 0.72, 0.30, 0.0)
	_ring_mesh = MeshInstance3D.new()
	_ring_mesh.mesh = ring
	_ring_mesh.material_override = _ring_mat
	_ring_mesh.visible = false
	_ring_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_ring_mesh)

	_light = OmniLight3D.new()
	_light.light_color = Color("#ffa447")
	_light.light_energy = 1.8
	_light.omni_range = 6.0
	add_child(_light)

	if DisplayServer.get_name() != "headless":
		_chime_audio = AudioStreamPlayer3D.new()
		_chime_audio.stream = _make_chime_sample()
		_chime_audio.max_distance = 55.0
		_chime_audio.volume_db = -6.0
		add_child(_chime_audio)

func _physics_process(delta: float) -> void:
	_life -= delta
	if _life <= 0.0:
		queue_free()
		return
	if _pulse_timer > 0.0 and _ring_mesh != null:
		_pulse_timer = maxf(0.0, _pulse_timer - delta)
		var t := 1.0 - (_pulse_timer / 0.9)
		_ring_mesh.scale = Vector3(1.0 + t * 8.0, 1.0, 1.0 + t * 8.0)
		_ring_mat.albedo_color.a = (1.0 - t) * 0.75
		if _pulse_timer <= 0.0:
			_ring_mesh.visible = false
	if _landed:
		if _light != null:
			_light.light_energy = lerpf(0.0, 2.2, clampf(_life / 4.0, 0.0, 1.0)) * (0.75 + 0.25 * sin(_life * 16.0))
		return

	rotation.x += delta * 9.0
	rotation.z += delta * 6.0
	var next_vel := velocity + Vector3.DOWN * 18.0 * delta
	var next_pos := global_position + next_vel * delta
	var ray := PhysicsRayQueryParameters3D.create(global_position, next_pos, Layers.BLOCKING)
	var hit := get_world_3d().direct_space_state.intersect_ray(ray)
	if not hit.is_empty():
		global_position = hit.position + hit.normal * 0.06
		velocity = Vector3.ZERO
		_landed = true
		_life = minf(_life, 5.2)
		_pulse_timer = 0.9
		if _ring_mesh != null:
			_ring_mesh.visible = true
			_ring_mesh.scale = Vector3.ONE
		if DisplayServer.get_name() != "headless" and _chime_audio != null:
			_chime_audio.play()
		impacted.emit(global_position)
	else:
		global_position = next_pos
		velocity = next_vel

static func _make_chime_sample() -> AudioStreamWAV:
	const SR := 16000
	const DUR := 0.45
	var count := int(SR * DUR)
	var bytes := PackedByteArray()
	bytes.resize(count * 2)
	for i in range(count):
		var t := float(i) / float(SR)
		var env := exp(-t * 8.5)
		var clang := (sin(TAU * 1140.0 * t) * 0.45 + sin(TAU * 1790.0 * t) * 0.35 + sin(TAU * 2680.0 * t) * 0.20) * env
		bytes.encode_s16(i * 2, int(clampf(clang, -1.0, 1.0) * 26000.0))
	var s := AudioStreamWAV.new()
	s.format = AudioStreamWAV.FORMAT_16_BITS
	s.mix_rate = SR
	s.data = bytes
	return s

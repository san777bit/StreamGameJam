extends Node3D
## Shark animation previews -> _previews/shark_anim_*.png (needs a window, not --headless):
## godot --path . tools/shark_shots.tscn

var _cam: Camera3D
var _shark: Shark


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	var root3d := Node3D.new()
	add_child(root3d)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.03, 0.035, 0.045)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.35, 0.38, 0.42)
	env.ambient_light_energy = 0.5
	var we := WorldEnvironment.new()
	we.environment = env
	root3d.add_child(we)
	var key := SpotLight3D.new()  # like the flashlight
	key.light_energy = 6.0
	key.spot_range = 20.0
	key.spot_angle = 35.0
	root3d.add_child(key)
	_cam = Camera3D.new()
	root3d.add_child(_cam)
	_cam.current = true
	_shark = Shark.new()
	root3d.add_child(_shark)
	_shark.visible = true
	_shark.set_process(false)
	_shark.set_physics_process(false)
	_shark.global_position = Vector3.ZERO
	_shark.look_at(Vector3(-1, 0, 0), Vector3.UP)  # head toward -X
	await _frames(3)

	_view(Vector3(0, 0.2, 5.5), key)  # side
	_pose(0.0, 0.025, 0.0, 0.03)
	await _shot("side_rest")
	_pose(0.0, 0.025, 0.0, 0.6)
	await _shot("side_jaw_open")
	_view(Vector3(-4.0, 0.3, 2.2), key)  # 3/4 front
	await _shot("front_jaw_open")
	_view(Vector3(0, 6.0, 0.01), key)  # top
	for i in 4:
		_pose(TAU * i / 4.0, 0.09, 0.0, 0.0)
		await _shot("top_wave_%d" % i)
	_pose(0.0, 0.03, 0.08, 0.0)
	await _shot("top_bend")
	get_tree().quit()


func _view(pos: Vector3, key: SpotLight3D) -> void:
	_cam.global_position = pos
	_cam.look_at(Vector3.ZERO, Vector3.UP if absf(pos.normalized().y) < 0.95 else Vector3.FORWARD)
	key.global_position = pos + Vector3(0.6, 0.5, 0.0)
	key.look_at(Vector3.ZERO, Vector3.UP if absf(pos.normalized().y) < 0.95 else Vector3.FORWARD)


func _pose(phase: float, amp: float, bend: float, jaw: float) -> void:
	for m in _shark._mats:
		m.set_shader_parameter("wave_phase", phase)
		m.set_shader_parameter("wave_amp", amp)
		m.set_shader_parameter("bend", bend)
		m.set_shader_parameter("jaw_open", jaw)


func _shot(name: String) -> void:
	await _frames(4)
	var img := get_viewport().get_texture().get_image()
	img.save_png(ProjectSettings.globalize_path("res://_previews/shark_anim_%s.png" % name))


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame

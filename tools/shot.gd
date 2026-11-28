extends SceneTree
# Debug: side-view renders of the flashlight viewmodel, open and mid-squeeze.
func _init() -> void:
	var win := root
	win.size = Vector2i(640, 480)
	var model := (load("res://assets/props/flashlight_dynamo.glb") as PackedScene).instantiate() as Node3D
	root.add_child(model)
	(model.find_child("flashlight_body", true, false) as MeshInstance3D).material_override = _m(Color(0.3, 0.45, 0.25))
	(model.find_child("flashlight_lever", true, false) as MeshInstance3D).material_override = _m(Color(0.9, 0.2, 0.2))
	(model.find_child("flashlight_lens", true, false) as MeshInstance3D).material_override = _m(Color(1, 0.9, 0.3))
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.1, 0.1, 0.12)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color.WHITE
	env.environment.ambient_light_energy = 0.6
	root.add_child(env)
	var l := DirectionalLight3D.new()
	l.rotation_degrees = Vector3(-40, 30, 0)
	root.add_child(l)
	var cam := Camera3D.new()
	root.add_child(cam)
	cam.look_at_from_position(Vector3(0.3, 0.0, 0.0), Vector3.ZERO)
	var ap := model.find_child("AnimationPlayer", true, false) as AnimationPlayer
	for i in 4: await process_frame
	root.get_texture().get_image().save_png("res://assets/props/viewmodel_side_open.png")
	ap.play("squeeze")
	ap.seek(0.1667, true)
	ap.pause()
	for i in 4: await process_frame
	root.get_texture().get_image().save_png("res://assets/props/viewmodel_side_pressed.png")
	quit()
func _m(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	return m

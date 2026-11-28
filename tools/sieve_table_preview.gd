extends Node
## Windowed run: godot --path . tools/sieve_table_preview.tscn  [-- 1920x1080]
## Builds a tiny lit scene (table box + player camera), opens the 3D sieve mini-game and
## writes _previews/sieve3d_1_silt.png, _2_washed.png, _3_found.png.

var table: SieveTable
var result := "none"
var player_cam: Camera3D


func _ready() -> void:
	var size := Vector2i(1280, 720)
	for a in OS.get_cmdline_user_args():
		var p := a.split("x")
		if p.size() == 2:
			size = Vector2i(int(p[0]), int(p[1]))
	get_window().size = size
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://_previews"))
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.02, 0.03, 0.06)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.12, 0.15, 0.25)
	env.ambient_light_energy = 0.5
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var tb := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(1.4, 0.06, 0.9)
	tb.mesh = bm
	var wm := StandardMaterial3D.new()
	wm.albedo_color = Color(0.4, 0.28, 0.17)
	tb.material_override = wm
	tb.position = Vector3(0, 0.87, 0)  # top at y = 0.9
	add_child(tb)
	player_cam = Camera3D.new()
	add_child(player_cam)
	player_cam.position = Vector3(0, 1.65, 1.6)
	player_cam.look_at(Vector3(0, 0.9, 0))
	player_cam.make_current()
	table = SieveTable.new()
	add_child(table)
	table.finished.connect(func(f: bool) -> void: result = "finished(%s)" % f)
	table.open(42, Transform3D(Basis.IDENTITY, Vector3(0, 0.9, 0)))
	_run()


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	var suffix := "" if get_window().size == Vector2i(1280, 720) else "_%dx%d" % [get_window().size.x, get_window().size.y]
	img.save_png(ProjectSettings.globalize_path("res://_previews/%s%s.png" % [name, suffix]))


func _wait(sec: float) -> void:
	await get_tree().create_timer(sec).timeout


func _run() -> void:
	await _wait(0.8)
	await _shot("sieve3d_1_silt")
	# simulate shaking strokes with LMB held, mouse circling over the sieve
	table._fake_mouse = true
	table._lmb = true
	var vp := get_viewport().get_visible_rect().size
	var c := vp * 0.5
	var shot_mid := false
	var t := 0.0
	while table._wash < 0.8 and t < 40.0:
		t += 0.016
		table._mouse = c + Vector2(cos(t * 9.0) * 140.0, sin(t * 7.0) * 60.0)
		await get_tree().process_frame
		if not shot_mid and table._wash > 0.4:
			shot_mid = true
			await _shot("sieve3d_1b_washing")
	print("wash ", table._wash, " t ", t)
	table._lmb = false
	table._mouse = Vector2(20, 20)
	await _wait(0.6)
	await _shot("sieve3d_2_washed")
	var pebble: SieveTable.Item = null
	for it in table._items:
		if it.kind == SieveTable.K_PEBBLE:
			pebble = it
	table._mouse = table._cam.unproject_position(pebble.node.global_position)
	await _wait(0.2)
	await _shot("sieve3d_2b_hover")
	table._try_pick(table._mouse)
	await _wait(0.1)
	print("note: ", table._caption.text)
	table._mouse = table._cam.unproject_position(table._tooth.node.global_position)
	table._try_pick(table._mouse)
	await _wait(0.5)
	await _shot("sieve3d_3_found")
	await _wait(1.4)
	print("result: ", result, " open=", table.is_open(), " cam_is_player=", get_viewport().get_camera_3d() == player_cam)
	get_tree().quit()

extends Node
## Renders the tool viewmodels (radar, sieve) next to the flashlight. Windowed run:
##   godot --path . tools/tool_shots.tscn
## Writes _previews/tool_*.png (16:9 and 4:3).

var player: Player


func _setup_world() -> void:
	get_window().size = Vector2i(1280, 720)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.04, 0.04, 0.05)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.35, 0.35, 0.4)
	add_child(env)
	var floor_mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(40, 40)
	floor_mi.mesh = pm
	var fm := StandardMaterial3D.new()
	fm.albedo_color = Color(0.3, 0.27, 0.24)
	floor_mi.material_override = fm
	floor_mi.position = Vector3(0, -1.7, 0)
	add_child(floor_mi)
	var wall := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(30, 8, 0.5)
	wall.mesh = bm
	wall.material_override = fm
	wall.position = Vector3(0, 2, -8)
	add_child(wall)


func _ready_player() -> void:
	player = (load("res://scenes/player.tscn") as PackedScene).instantiate() as Player
	add_child(player)
	GameState.phase = GameState.Phase.PLAYING
	GameState.in_cave = true
	GameState.equipped.assign(["radar", "sieve"])
	GameState.equipment_changed.emit(GameState.equipped)
	player.set_physics_process(false)
	var spot := DigSpot.new()
	add_child(spot)
	spot.setup("shot_spot", "floor", "x")
	spot.position = Vector3(0, -1.7, -6)


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _shot(name: String) -> void:
	await _frames(3)
	get_viewport().get_texture().get_image().save_png("res://_previews/tool_%s.png" % name)
	print("saved ", name)


func _run_all(suffix: String) -> void:
	var t: ToolViewmodel = player.tools
	t.selected = "radar"
	await _frames(25)
	await _shot("radar_idle" + suffix)
	player.radar_beeped.emit()
	t._ring_t = 0.12
	await _frames(1)
	await _shot("radar_beep" + suffix)
	await _frames(30)
	player.is_digging = true
	player.dig_tool = "radar"
	await _frames(30)
	await _shot("radar_dig" + suffix)
	player.is_digging = false
	player.dig_tool = ""
	t.selected = "sieve"
	await _frames(40)
	await _shot("sieve_idle" + suffix)
	player.is_digging = true
	player.dig_tool = "sieve"
	player.dig_progress = 0.5
	await _frames(25)
	await _shot("sieve_dig" + suffix)
	player.is_digging = false
	player.dig_tool = ""
	player.tooth_extracted.emit()
	t._extract_t = 0.2
	await _frames(1)
	await _shot("sieve_extract" + suffix)


func _ready() -> void:
	_setup_world()
	_ready_player()
	await _frames(5)
	await _run_all("")
	get_window().size = Vector2i(960, 720)
	await _frames(5)
	GameState.equipped.assign(["radar", "sieve"])
	GameState.equipment_changed.emit(GameState.equipped)
	await _frames(40)
	await _run_all("_43")
	get_tree().quit()

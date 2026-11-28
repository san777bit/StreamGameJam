extends Node
## Windowed cave screenshots: godot --path . tools/cave_shots.tscn
## Saves assets/screens/cave_*.png from inside the cave with the flashlight on.

var main: Node3D


func _ready() -> void:
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate() as Node3D
	add_child(main)
	_run()


func _frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func _shot(name: String, pos: Vector3, look_at_pos: Vector3, pitch: float = 0.0) -> void:
	var player: Player = main.player
	var d := look_at_pos - pos
	d.y = 0.0
	var yaw := atan2(-d.x, -d.z)
	player.teleport_to(pos + Vector3(0.0, 0.3, 0.0), yaw)
	player.head.rotation.x = pitch
	await _frames(40)
	player.head.rotation.x = pitch
	await get_tree().process_frame
	await get_tree().process_frame
	var img := get_viewport().get_texture().get_image()
	img.save_png("res://assets/screens/cave_%s.png" % name)
	print("saved ", name, " fps=", Engine.get_frames_per_second(), " tris=", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME), " draws=", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))


func _run() -> void:
	await _frames(30)
	var gs := get_node("/root/GameState")
	gs.set_phase(1)
	gs.set_in_cave(true)
	var cave: CaveBuilder = main.cave
	await _frames(10)
	var ent := cave.chamber_floor("entrance")
	print("cave build ms: ", cave.load_ms)
	if OS.get_cmdline_user_args().has("--nodecor"):
		cave.get_node("Decor").queue_free()
	if OS.get_cmdline_user_args().has("--nodust"):
		cave.set_process(false)
		cave._dust.visible = false
	await _shot("entrance", ent + Vector3(-1.0, 0.0, -0.5), ent + Vector3(0.0, 0.0, -10.0))
	var cam: Camera3D = main.player.camera
	var q := PhysicsRayQueryParameters3D.create(cam.global_position, cam.global_position - cam.global_transform.basis.z * 30.0)
	var hit := cave.get_world_3d().direct_space_state.intersect_ray(q)
	print("ray hit: ", hit.get("position"), " collider ", hit.get("collider"), " cam ", cam.global_position)
	await _shot("entrance_b", ent + Vector3(0.0, 0.0, -1.0), ent + Vector3(0.0, 0.0, 10.0), 0.15)
	for n in main.find_children("*", "CPUParticles3D", true, false):
		print("particles: ", n.get_path(), " vis=", (n as Node3D).is_visible_in_tree(), " ", (n as Node3D).global_position, " amt=", (n as CPUParticles3D).amount)
	for n in main.find_children("*", "GeometryInstance3D", true, false):
		var g := n as GeometryInstance3D
		if g.is_visible_in_tree() and g.global_position.distance_to(ent) < 14.0 and not g.name.begins_with("Rock_"):
			print("near: ", g.get_path(), " ", g.get_class(), " ", g.global_position)
	await _shot("entrance_c", ent + Vector3(0.0, 0.0, 0.0), ent + Vector3(10.0, 0.0, 3.0), 0.2)
	var tp := cave.tunnel_points("brilliant", "scandinavian")
	var mid := tp.size() / 2
	print("tunnel pts ", tp.size())
	await _shot("tunnel", tp[mid - 2], tp[mid + 2])
	var lake := cave.chamber_floor("atlantis")
	await _shot("lake", lake + Vector3(-5.0, 0.0, 3.0), lake, -0.2)
	var big := cave.chamber_floor("giant")
	await _shot("big", big + Vector3(4.0, 0.0, 3.0), big + Vector3(-3.0, 3.0, -2.0), 0.1)
	await _shot("big2", big + Vector3(0.0, 0.0, 3.0), big + Vector3(0.0, 4.0, -5.0), 0.35)
	get_tree().quit()

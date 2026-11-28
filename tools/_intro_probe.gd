extends SceneTree


func _initialize() -> void:
	var main := (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	for i in 5:
		await process_frame
	var lobby = main.get("lobby")
	print("bounds ", lobby._bounds)
	print("fire ", lobby.fire_position, " spawn ", lobby.spawn_pos, " yaw ", lobby.spawn_yaw)
	print("cave ", lobby.cave_enter_area.global_position)
	print("jaw ", lobby.jaw_xf.origin)
	print("equip ", lobby.equip_xf.origin)
	for t in lobby.tent_doors:
		print("tent door ", t.origin)
	var u := lobby.find_child("Camp_uaz", true, false) as Node3D
	print("uaz ", u.global_transform)
	for c in u.get_children():
		print("  child ", c.name, " ", c.get_class(), " ", c.transform)
	var m := (load("res://assets/models/camp/uaz.glb") as PackedScene).instantiate() as Node3D
	print("uaz raw bounds ", ModelLib.bounds(m))
	var ex := u.global_position
	for x in range(int(ex.x), int(lobby._bounds.end.x) + 30, 4):
		print("x ", x, " y ", lobby._outer_y(x, ex.z))
	quit()

extends SceneTree
## Prints hips/foot heights of the sitting clip for each character (model origin = 0).
## godot --headless --path . -s tools/measure_sit.gd

func _initialize() -> void:
	await process_frame
	var items := [
		["res://assets/characters/professor/professor_idle_sit.glb", "Chair_Sit_Idle_M"],
		["res://assets/characters/dina/dina_idle_sit.glb", "Chair_Sit_Idle_F"],
		["res://assets/characters/gena/gena_idle_sit.glb", "Chair_Sit_Idle_M"],
	]
	for it in items:
		var root := (load(it[0]) as PackedScene).instantiate() as Node3D
		get_root().add_child(root)
		await process_frame
		var ap := root.find_child("AnimationPlayer", true, false) as AnimationPlayer
		var sk := root.find_child("*", true, false)
		for n in root.find_children("*", "Skeleton3D", true, false):
			sk = n
		ap.play(it[1])
		ap.seek(0.5, true)
		ap.advance(0.0)
		var s := sk as Skeleton3D
		var out := []
		for name in ["Hips", "LeftUpLeg", "LeftLeg", "LeftFoot", "Head"]:
			var bi := s.find_bone(name)
			if bi >= 0:
				var g := s.global_transform * s.get_bone_global_pose(bi)
				out.append("%s y=%.2f z=%.2f" % [name, g.origin.y, g.origin.z])
		if out.is_empty():
			for i in mini(s.get_bone_count(), 12):
				out.append(s.get_bone_name(i))
		print(it[0].get_file(), " anims=", ap.get_animation_list(), " | ", ", ".join(out))
		root.queue_free()
	quit()

extends SceneTree
## Prints bounds and mesh nodes of glb models: godot --headless --path . -s tools/print_model.gd -- name1 name2
func _init() -> void:
	for nm in OS.get_cmdline_user_args():
		var m := ModelLib.instance(nm)
		if m == null:
			print(nm, ": missing")
			continue
		root.add_child(m)
		var b := ModelLib.bounds(m)
		print("%s bounds pos=%s size=%s" % [nm, b.position, b.size])
		for c in m.find_children("*", "MeshInstance3D", true, false):
			var mi := c as MeshInstance3D
			print("  ", mi.name, " aabb=", mi.get_aabb(), " xf=", ModelLib.rel_xf(m, mi).origin)
	quit()

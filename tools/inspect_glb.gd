extends SceneTree
## Prints the mesh nodes of a glb: transform, AABB, vertex count, and a side profile of the
## front 40% (y histogram per z slice) to place the jaw hinge for the shark shader.
## godot --headless --path . -s tools/inspect_glb.gd -- res://path/model.glb

func _init() -> void:
	var path := "res://assets/models/camp/ghost_shark.glb"
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		path = args[0]
	var root := (load(path) as PackedScene).instantiate() as Node3D
	for mi in root.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		var all := PackedVector3Array()
		for si in m.mesh.get_surface_count():
			all.append_array(m.mesh.surface_get_arrays(si)[Mesh.ARRAY_VERTEX] as PackedVector3Array)
		var aabb := m.mesh.get_aabb()
		print("%s  xform=%s  aabb=%s  surfaces=%d  verts=%d  skin=%s" % [m.name, m.transform, aabb, m.mesh.get_surface_count(), all.size(), m.skin != null])
		var z1 := aabb.end.z
		var y0 := aabb.position.y
		var ys := aabb.size.y
		for i in 12:
			var za := z1 - 0.035 * (i + 1)
			var zb := z1 - 0.035 * i
			var hist := PackedInt32Array()
			hist.resize(16)
			var lo := INF
			var hi := -INF
			for v in all:
				if v.z >= za and v.z < zb and absf(v.x) < 0.05:
					var b := clampi(int((v.y - y0) / ys * 16.0), 0, 15)
					hist[b] += 1
					lo = minf(lo, v.y)
					hi = maxf(hi, v.y)
			var row := ""
			for h in hist:
				row += "." if h == 0 else ("#" if h > 4 else "+")
			print("z %.3f..%.3f  y %.3f..%.3f  |%s|" % [za, zb, lo, hi, row])
	root.free()
	quit()

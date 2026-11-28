extends SceneTree
func _init() -> void:
	var f := (load("res://assets/models/jaw_frame.glb") as PackedScene).instantiate() as Node3D
	root.add_child(f)
	for i in 24:
		var s := ModelLib.find(f, "Socket_%02d" % i)
		var x := ModelLib.rel_xf(f, s)
		print("%02d pos=(%.2f, %.2f, %.2f) y=(%.2f, %.2f, %.2f) z=(%.2f, %.2f, %.2f) size=%s" % [i, x.origin.x, x.origin.y, x.origin.z, x.basis.y.x, x.basis.y.y, x.basis.y.z, x.basis.z.x, x.basis.z.y, x.basis.z.z, str(s.get_meta("extras", {}).get("size", "-"))])
	quit()

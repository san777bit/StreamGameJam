class_name CaveDecor
extends Node3D
## Stalactites, stalagmites, boulders, fossil shark teeth and puddles placed on the baked cave
## surface from data/cave_decor.json. Positions are cave-local (y relative to the floor level).

var _rock_mat: ShaderMaterial


func build(decor: Dictionary, rock_mat: ShaderMaterial, water_mat: ShaderMaterial) -> void:
	_rock_mat = rock_mat
	var body := StaticBody3D.new()
	body.name = "DecorBody"
	add_child(body)
	_stalactites(decor.get("stalactites", []))
	_stalagmites(decor.get("stalagmites", []), body)
	_rocks(decor.get("rocks", []), body)
	_teeth(decor.get("teeth", []))
	_puddles(decor.get("puddles", []), water_mat)


func _tinted(tint: Color) -> ShaderMaterial:
	var m := _rock_mat.duplicate() as ShaderMaterial
	m.set_shader_parameter("tint", Vector3(tint.r, tint.g, tint.b))
	return m


func _multi(mesh: Mesh, mat: Material, xforms: Array[Transform3D], nm: String) -> void:
	if xforms.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = xforms.size()
	for i in xforms.size():
		mm.set_instance_transform(i, xforms[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.name = nm
	mmi.multimesh = mm
	mmi.material_override = mat
	add_child(mmi)


## Lumpy cone, base radius 1 at y=0, apex at y=dir (dir = +1 up, -1 down).
func _cone(dir: float, seed_v: int) -> ArrayMesh:
	var sides := 9
	var rings := 5
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	var phase := rng.randf() * TAU
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var ring_pts: Array[PackedVector3Array] = []
	for r in rings + 1:
		var f := float(r) / float(rings)
		var rad := pow(1.0 - f, 0.85) if r < rings else 0.0
		var pts := PackedVector3Array()
		for s in sides:
			var a := TAU * float(s) / float(sides)
			var wob := 1.0 + 0.2 * sin(a * 3.0 + f * 4.0 + phase) + 0.08 * sin(a * 7.0 - f * 9.0)
			pts.append(Vector3(cos(a) * rad * wob, f * dir, sin(a) * rad * wob))
		ring_pts.append(pts)
	for r in rings:
		for s in sides:
			var s2 := (s + 1) % sides
			var a := ring_pts[r][s]
			var b := ring_pts[r][s2]
			var c := ring_pts[r + 1][s2]
			var d := ring_pts[r + 1][s]
			var quad: Array[Vector3] = [a, b, c, a, c, d]
			if dir > 0.0:
				quad = [a, c, b, a, d, c]
			for v in quad:
				st.add_vertex(v)
	st.generate_normals()
	return st.commit()


func _stalactites(list: Array) -> void:
	var mesh := _cone(-1.0, 7)
	var xf: Array[Transform3D] = []
	for e: Array in list:
		var len := float(e[3])
		var rad := float(e[4])
		var b := Basis(Vector3.UP, deg_to_rad(float(e[5]))).scaled(Vector3(rad, len, rad))
		xf.append(Transform3D(b, Vector3(e[0], float(e[1]) + 0.15, e[2])))
	_multi(mesh, _tinted(Color(1.05, 1.0, 0.9)), xf, "Stalactites")


func _stalagmites(list: Array, body: StaticBody3D) -> void:
	var mesh := _cone(1.0, 11)
	var xf: Array[Transform3D] = []
	for e: Array in list:
		var len := float(e[3])
		var rad := float(e[4])
		var pos := Vector3(e[0], float(e[1]) - 0.1, e[2])
		var b := Basis(Vector3.UP, deg_to_rad(float(e[5]))).scaled(Vector3(rad, len, rad))
		xf.append(Transform3D(b, pos))
		var cs := CollisionShape3D.new()
		var sh := CylinderShape3D.new()
		sh.radius = rad * 0.55
		sh.height = len * 0.8
		cs.shape = sh
		cs.position = pos + Vector3(0.0, len * 0.4, 0.0)
		body.add_child(cs)
	_multi(mesh, _tinted(Color(0.95, 0.9, 0.8)), xf, "Stalagmites")


func _rocks(list: Array, body: StaticBody3D) -> void:
	var sm := SphereMesh.new()
	sm.radial_segments = 9
	sm.rings = 5
	var arr := sm.get_mesh_arrays()
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var noise := FastNoiseLite.new()
	noise.frequency = 1.3
	for i in verts.size():
		var v := verts[i]
		verts[i] = v * (1.0 + 0.45 * noise.get_noise_3dv(v * 2.0))
	arr[Mesh.ARRAY_VERTEX] = verts
	var st := SurfaceTool.new()
	st.create_from_arrays(arr)
	st.generate_normals()
	st.index()
	var mesh := st.commit()
	var xf: Array[Transform3D] = []
	for e: Array in list:
		var r := float(e[3])
		var yaw := deg_to_rad(float(e[4]))
		var tilt := float(int(e[5]) % 100) / 100.0 * 0.5
		var b := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, tilt)
		b = b.scaled(Vector3(r * 1.05, r * 0.65, r * 0.9))
		var pos := Vector3(e[0], float(e[1]) + r * 0.1, e[2])
		xf.append(Transform3D(b, pos))
		if r >= 0.4:
			var cs := CollisionShape3D.new()
			var sh := SphereShape3D.new()
			sh.radius = r * 0.7
			cs.shape = sh
			cs.position = pos + Vector3(0.0, r * 0.15, 0.0)
			body.add_child(cs)
	_multi(mesh, _tinted(Color(0.85, 0.8, 0.72)), xf, "Rocks")


func _teeth(list: Array) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	# Flat-ish triangular fossil tooth: base width 1 (x), height 1.15 (y), thickness along z.
	var bl := Vector3(-0.5, 0.0, -0.09)
	var br := Vector3(0.5, 0.0, -0.09)
	var fl := Vector3(-0.5, 0.0, 0.09)
	var fr := Vector3(0.5, 0.0, 0.09)
	var tip := Vector3(0.08, 1.15, 0.02)
	var tri_list: Array[Vector3] = [
		fl, fr, tip,  # front
		br, bl, tip,  # back
		fr, br, tip,  # right
		bl, fl, tip,  # left
		bl, br, fr, bl, fr, fl,  # base
	]
	for k in range(0, tri_list.size(), 3):
		st.add_vertex(tri_list[k])
		st.add_vertex(tri_list[k + 2])
		st.add_vertex(tri_list[k + 1])
	st.generate_normals()
	var mesh := st.commit()
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.82, 0.76, 0.62)
	mat.roughness = 0.55
	for e: Array in list:
		var n := Vector3(e[3], e[4], e[5]).normalized()
		var s := float(e[6])
		var ref := Vector3.UP if absf(n.y) < 0.9 else Vector3.RIGHT
		var rot := (hash("%s%s" % [e[0], e[2]]) % 360) * 0.017453
		var y_ax := ref - n * ref.dot(n)
		y_ax = y_ax.normalized().rotated(n, rot)
		var x_ax := y_ax.cross(n).normalized()
		var basis := Basis(x_ax * s, y_ax * s, n * s)
		var xf := Transform3D(basis, Vector3(e[0], e[1], e[2]) - n * 0.03 * s)
		var variants: Array[String] = ["tooth_a", "tooth_b", "tooth_c", "tooth_d"]
		var model := ModelLib.instance(variants[absi(hash(str(e[0]) + str(e[2]))) % variants.size()])
		if model != null:
			model.transform = xf * Transform3D(Basis.from_scale(Vector3.ONE * 1.8), Vector3.ZERO)
			model.name = "FossilTooth"
			add_child(model)
			continue
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.material_override = mat
		mi.transform = xf
		mi.name = "FossilTooth"
		add_child(mi)


func _puddles(list: Array, water_mat: ShaderMaterial) -> void:
	var disc := CylinderMesh.new()
	disc.top_radius = 1.0
	disc.bottom_radius = 1.0
	disc.height = 0.01
	disc.radial_segments = 14
	disc.rings = 1
	var xf: Array[Transform3D] = []
	for e: Array in list:
		var r := float(e[3])
		xf.append(Transform3D(Basis.from_scale(Vector3(r, 1.0, r * 0.7)), Vector3(e[0], float(e[1]) + 0.025, e[2])))
	_multi(disc, water_mat, xf, "Puddles")

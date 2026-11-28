extends SceneTree
## Seats the jaw teeth on the real bone of jaw_frame.glb and writes data/jaw_teeth.json.
## The glb sockets lie almost in one plane, but the bone arch sweeps back diagonally, so
## side teeth floated in the air. Here, for every socket, the bone (triangles whose baked
## texture is cream, not wood) is cut by a half-plane from the mouth centre at the socket's
## angle; the cut point nearest the centre is the inner edge where the tooth sits.
## Run: godot --headless --path . -s tools/bake_jaw_teeth.gd

const OUT := "res://data/jaw_teeth.json"
const TEX := "res://assets/models/jaw_frame_jaw_frame_albedo.png"
const MOUTH_C := Vector2(0.0, 0.8)  # mouth centre in the frame's XY (front) plane
const SINK := 0.22  # part of the tooth height sunk into the bone
const STEP := 0.04  # radians, for the ridge tangent
const PLANK_DEPTH := 0.12  # part of the bone section (from its inner end) used for the slant


func _init() -> void:
	var frame := ModelLib.instance("jaw_frame")
	root.add_child(frame)
	var mi := frame.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
	var mxf := ModelLib.rel_xf(frame, mi)
	var arr := mi.mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var uvs: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV]
	var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	var img := Image.load_from_file(ProjectSettings.globalize_path(TEX))
	if img == null or img.is_empty():
		push_error("no texture " + TEX)
		quit(1)
		return
	var bone: Array[PackedVector3Array] = [PackedVector3Array(), PackedVector3Array()]  # lower, upper
	var n_bone := 0
	var n_tri := idx.size() / 3
	for t in n_tri:
		var a := idx[t * 3]
		var b := idx[t * 3 + 1]
		var c := idx[t * 3 + 2]
		var uv := (uvs[a] + uvs[b] + uvs[c]) / 3.0
		var col := img.get_pixel(clampi(int(uv.x * img.get_width()), 0, img.get_width() - 1), clampi(int(uv.y * img.get_height()), 0, img.get_height() - 1))
		var lum := col.r * 0.299 + col.g * 0.587 + col.b * 0.114
		var sat := maxf(col.r, maxf(col.g, col.b)) - minf(col.r, minf(col.g, col.b))
		if lum < 0.55 or sat > 0.3:
			continue  # wood / dark parts of the stand
		var pa := mxf * verts[a]
		var pb := mxf * verts[b]
		var pc := mxf * verts[c]
		var cy := (pa.y + pb.y + pc.y) / 3.0
		var k := 0 if cy < MOUTH_C.y else 1
		bone[k].append(pa)
		bone[k].append(pb)
		bone[k].append(pc)
		n_bone += 1
	print("bone triangles: %d of %d (lower %d, upper %d)" % [n_bone, n_tri, bone[0].size() / 3, bone[1].size() / 3])

	var out: Array = []
	var ridge: Array[Vector3] = []
	for i in 24:
		var s := ModelLib.find(frame, "Socket_%02d" % i)
		var sx := ModelLib.rel_xf(frame, s)
		var jaw := 0 if i < 12 else 1
		var ang := _angle(sx.origin)
		var p := _inner_point(bone[jaw], ang)
		ridge.append(p)
		var extras: Variant = s.get_meta("extras", {})
		var size := 0.16
		if extras is Dictionary and (extras as Dictionary).has("size"):
			size = float((extras as Dictionary)["size"])
		out.append({"i": i, "jaw": jaw, "angle": ang, "ridge": p, "socket": sx.origin, "size": size,
			"p_minus": _inner_point(bone[jaw], ang - STEP), "p_plus": _inner_point(bone[jaw], ang + STEP)})
	var data: Array = []
	for e in out:
		var p: Vector3 = e["ridge"]
		if p == Vector3.INF:
			print("socket %d: no bone found" % int(e["i"]))
			continue
		# Grow toward the mouth centre in the front plane. The face turns with the ridge: at the
		# sides the arch runs back in depth (diagonal), so the face normal is perpendicular to the
		# 3D ridge tangent, not just +Z.
		var g := Vector3(MOUTH_C.x - p.x, MOUTH_C.y - p.y, 0.0).normalized()
		# Tangent from the neighbouring ridge points of the same jaw (smooth; per-cut tangents
		# jitter on the low-poly facets).
		var ii := int(e["i"])
		var base := 0 if ii < 12 else 12
		var ia := maxi(ii - 1, base)
		var ib := mini(ii + 1, base + 11)
		var t: Vector3 = ridge[ib] - ridge[ia]
		if t.length() < 0.001:
			t = Vector3.RIGHT
		var n := t.cross(g).normalized()
		if n.z < 0.0:
			n = -n
		var x := g.cross(n).normalized()
		n = x.cross(g).normalized()
		var opp := int(e["i"]) + 12 if int(e["i"]) < 12 else int(e["i"]) - 12
		var gap: float = p.distance_to(out[opp]["ridge"]) if out[opp]["ridge"] != Vector3.INF else 1.0
		data.append({
			"i": e["i"],
			"pos": [p.x, p.y, p.z],
			"x": [x.x, x.y, x.z], "y": [g.x, g.y, g.z], "z": [n.x, n.y, n.z],
			"size": e["size"],
			"gap": gap,
		})
		print("%02d ridge=%s face=%s turn=%.0f deg gap=%.2f" % [int(e["i"]), p, n, rad_to_deg(atan2(n.x, n.z)), gap])
	var f := FileAccess.open(OUT, FileAccess.WRITE)
	f.store_string(JSON.stringify({"sink": SINK, "teeth": data}, "\t"))
	f.close()
	print("wrote ", OUT)
	quit()


var debug_cut := false


func _angle(p: Vector3) -> float:
	return atan2(p.y - MOUTH_C.y, p.x - MOUTH_C.x)


## All points where the bone crosses the half-plane at `ang`: [points, radii].
func _section(tris: PackedVector3Array, ang: float) -> Array:
	var d := Vector2(cos(ang), sin(ang))
	var nrm := Vector2(-d.y, d.x)
	var pts: Array = []
	var rs: Array = []
	for t in tris.size() / 3:
		for e in 3:
			var a := tris[t * 3 + e]
			var b := tris[t * 3 + (e + 1) % 3]
			var sa := Vector2(a.x - MOUTH_C.x, a.y - MOUTH_C.y).dot(nrm)
			var sb := Vector2(b.x - MOUTH_C.x, b.y - MOUTH_C.y).dot(nrm)
			if (sa > 0.0) == (sb > 0.0) or absf(sa - sb) < 1e-9:
				continue
			var q := a.lerp(b, sa / (sa - sb))
			var r := Vector2(q.x - MOUTH_C.x, q.y - MOUTH_C.y).dot(d)
			if r > 0.0:
				pts.append(q)
				rs.append(r)
	return [pts, rs]


## Nearest-to-centre point where the bone crosses the half-plane at `ang` (contains the Z axis
## through the mouth centre). Edges of every bone triangle are intersected with the plane.
func _inner_point(tris: PackedVector3Array, ang: float) -> Vector3:
	var d := Vector2(cos(ang), sin(ang))
	var nrm := Vector2(-d.y, d.x)  # plane normal in XY
	var best := INF
	var pts: Array[Vector3] = []
	var dists: Array[float] = []
	for t in tris.size() / 3:
		for e in 3:
			var a := tris[t * 3 + e]
			var b := tris[t * 3 + (e + 1) % 3]
			var sa := Vector2(a.x - MOUTH_C.x, a.y - MOUTH_C.y).dot(nrm)
			var sb := Vector2(b.x - MOUTH_C.x, b.y - MOUTH_C.y).dot(nrm)
			if (sa > 0.0) == (sb > 0.0) or absf(sa - sb) < 1e-9:
				continue
			var q := a.lerp(b, sa / (sa - sb))
			var r := Vector2(q.x - MOUTH_C.x, q.y - MOUTH_C.y).dot(d)
			if r <= 0.0:
				continue  # other half of the plane
			pts.append(q)
			dists.append(r)
			best = minf(best, r)
	if pts.is_empty():
		return Vector3.INF
	if debug_cut:
		var zs: Array = []
		for k in pts.size():
			zs.append("r=%.2f y=%.2f z=%.2f" % [dists[k], pts[k].y, pts[k].z])
		zs.sort()
		print("   cut ang=%.2f: %s" % [ang, ", ".join(zs.slice(0, 14))])
	# Average the cut points on the inner edge (within 1.5 cm of the nearest) for a stable centre in Z.
	var acc := Vector3.ZERO
	var n := 0
	for k in pts.size():
		if dists[k] < best + 0.015:
			acc += pts[k]
			n += 1
	return acc / float(n)

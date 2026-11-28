extends SceneTree
## Offline cave baker: a pool of procedural caves. Run:
##   godot --headless --path . -s tools/bake_cave.gd            (all variants)
##   godot --headless --path . -s tools/bake_cave.gd -- --only=2  (one variant)
## For each entry of VARIANTS: CaveGen.generate -> SDF volume (scripts/cave_sdf.gd) -> surface nets ->
##   assets/level/caves/vN/chunk_NN.res  (render meshes, vertex colour R = ambient occlusion;
##                                        collision is built from them at runtime)
##   assets/level/caves/vN/graph.json    (layout, same format as data/cave_graph.json)
##   assets/level/caves/vN/decor.json    (stalactites etc. + wall / floor anchors per block)
## plus the shared assets/level/cave_noise.res. The game picks variants at runtime (CaveBuilder).

const OUT_ROOT := "res://assets/level/caves"
const CHUNK_M := 24.0
const FLOOR_Y := -60.0
## seed, chambers, lakes, loops. Tiers by stage: CaveBuilder.STAGE_POOLS.
const VARIANTS: Array = [
	[1001, 12, 1, 4], [1003, 12, 1, 4],  # S: stage 0
	[1002, 13, 1, 5], [1005, 14, 2, 6],  # M: stages 1 and 2
	[1004, 16, 2, 7], [1006, 16, 2, 7],  # L: stage 3
]

const CORNERS: Array[Vector3i] = [
	Vector3i(0, 0, 0), Vector3i(1, 0, 0), Vector3i(0, 1, 0), Vector3i(1, 1, 0),
	Vector3i(0, 0, 1), Vector3i(1, 0, 1), Vector3i(0, 1, 1), Vector3i(1, 1, 1),
]
const EDGES: Array[Vector2i] = [
	Vector2i(0, 1), Vector2i(2, 3), Vector2i(4, 5), Vector2i(6, 7),
	Vector2i(0, 2), Vector2i(1, 3), Vector2i(4, 6), Vector2i(5, 7),
	Vector2i(0, 4), Vector2i(1, 5), Vector2i(2, 6), Vector2i(3, 7),
]

var sdf: CaveSdf
var verts := PackedVector3Array()
var norms := PackedVector3Array()
var aos := PackedFloat32Array()
var tris := PackedInt32Array()
var vcell := PackedInt32Array()
var chunk_count: int = 0
var _skipped: int = 0
var out_dir: String = ""


func _init() -> void:
	var t_all := Time.get_ticks_msec()
	var only := -1
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--only="):
			only = int(a.get_slice("=", 1))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_ROOT))
	_save_noise()
	for vi in VARIANTS.size():
		if only >= 0 and vi != only:
			continue
		var spec: Array = VARIANTS[vi]
		var data := CaveGen.generate(int(spec[0]), int(spec[1]), int(spec[2]), int(spec[3]))
		out_dir = "%s/v%d" % [OUT_ROOT, vi]
		print("=== variant %d: seed %d, %d chambers, %d tunnels" % [vi, spec[0], data["chambers"].size(), data["tunnels"].size()])
		_bake(data)
	print("BAKE DONE in %.1f s" % ((Time.get_ticks_msec() - t_all) / 1000.0))
	quit(0)


func _bake(data: Dictionary) -> void:
	verts = PackedVector3Array()
	norms = PackedVector3Array()
	aos = PackedFloat32Array()
	tris = PackedInt32Array()
	vcell = PackedInt32Array()
	sdf = CaveSdf.new()
	sdf.setup(data)
	print("grid %d x %d x %d = %d nodes" % [sdf.nx, sdf.ny, sdf.nz, sdf.nx * sdf.ny * sdf.nz])
	var t := Time.get_ticks_msec()
	sdf.rasterize_2d()
	sdf.build_volume()
	print("volume: %d ms" % (Time.get_ticks_msec() - t))
	t = Time.get_ticks_msec()
	_surface_nets()
	print("surface nets: %d ms, %d verts, %d tris (skipped quads %d)" % [Time.get_ticks_msec() - t, verts.size(), tris.size() / 3, _skipped])
	t = Time.get_ticks_msec()
	_normals_and_ao()
	print("normals+AO: %d ms" % (Time.get_ticks_msec() - t))
	_save_chunks()
	var f := FileAccess.open(out_dir + "/graph.json", FileAccess.WRITE)
	f.store_string(JSON.stringify(data, "  "))
	f.close()
	_save_decor(data)


func _idx(x: int, y: int, z: int) -> int:
	return y * sdf.ncol + z * sdf.nx + x


func _surface_nets() -> void:
	var nx := sdf.nx
	var ny := sdf.ny
	var nz := sdf.nz
	var ncol := sdf.ncol
	var V := sdf.V
	var cs := CaveSdf.CELL
	var vidx := PackedInt32Array()
	vidx.resize(ncol * ny)
	vidx.fill(-1)
	var offs: Array[int] = []
	for k in 8:
		var c := CORNERS[k]
		offs.append(c.y * ncol + c.z * nx + c.x)
	var vals := PackedFloat32Array()
	vals.resize(8)
	for cz in range(1, nz - 2):
		for cx in range(1, nx - 2):
			var c := cz * nx + cx
			if sdf.ACT[c] == 0 and sdf.ACT[c + 1] == 0 and sdf.ACT[c + nx] == 0 and sdf.ACT[c + nx + 1] == 0:
				continue
			for cy in range(1, ny - 2):
				var base := cy * ncol + c
				var mask := 0
				for k in 8:
					var v := V[base + offs[k]]
					vals[k] = v
					if v > 0.0:
						mask |= 1 << k
				if mask == 0 or mask == 255:
					continue
				var sum := Vector3.ZERO
				var cnt := 0
				for e in EDGES:
					var va := vals[e.x]
					var vb := vals[e.y]
					if (va > 0.0) != (vb > 0.0):
						var f := va / (va - vb)
						var ca := Vector3(CORNERS[e.x])
						var cb := Vector3(CORNERS[e.y])
						sum += ca + (cb - ca) * f
						cnt += 1
				var p := sum / float(cnt)
				vidx[base] = verts.size()
				vcell.append(base)
				verts.append(Vector3(sdf.x0 + (cx + p.x) * cs, CaveSdf.Y_MIN + (cy + p.y) * cs, sdf.z0 + (cz + p.z) * cs))

	# Quads: one per sign-changing grid edge, joining the 4 cells around it.
	var skipped := 0
	var step: Array[int] = [1, ncol, nx]  # +x, +y, +z node offsets
	for cz in range(1, nz - 2):
		for cx in range(1, nx - 2):
			var c := cz * nx + cx
			if sdf.ACT[c] == 0 and sdf.ACT[c + 1] == 0 and sdf.ACT[c + nx] == 0 and sdf.ACT[c + nx + 1] == 0 \
					and sdf.ACT[c - 1] == 0 and sdf.ACT[c - nx] == 0 and sdf.ACT[c - nx - 1] == 0:
				continue
			for cy in range(1, ny - 2):
				var base := cy * ncol + c
				var v0 := V[base]
				for axis in 3:
					var v1 := V[base + step[axis]]
					if (v0 > 0.0) == (v1 > 0.0):
						continue
					var q: Array[int]
					if axis == 0:
						q = [base - ncol - nx, base - nx, base, base - ncol]
					elif axis == 1:
						q = [base - 1 - nx, base - nx, base, base - 1]
					else:
						q = [base - 1 - ncol, base - ncol, base, base - 1]
					var i0 := vidx[q[0]]
					var i1 := vidx[q[1]]
					var i2 := vidx[q[2]]
					var i3 := vidx[q[3]]
					if i0 < 0 or i1 < 0 or i2 < 0 or i3 < 0:
						skipped += 1
						continue
					# Air direction along the edge axis.
					var air := Vector3.ZERO
					var sgn := -1.0 if v0 > 0.0 else 1.0
					air[axis] = sgn
					var n := (verts[i1] - verts[i0]).cross(verts[i2] - verts[i0])
					if n.dot(air) > 0.0:
						var tmp := i1
						i1 = i3
						i3 = tmp
					# Split along the shorter diagonal.
					if verts[i0].distance_squared_to(verts[i2]) <= verts[i1].distance_squared_to(verts[i3]):
						tris.append_array([i0, i1, i2, i0, i2, i3])
					else:
						tris.append_array([i1, i2, i3, i1, i3, i0])
	_skipped = skipped


func _solid(p: Vector3) -> bool:
	var ix := int(roundf((p.x - sdf.x0) / CaveSdf.CELL))
	var iy := int(roundf((p.y - CaveSdf.Y_MIN) / CaveSdf.CELL))
	var iz := int(roundf((p.z - sdf.z0) / CaveSdf.CELL))
	if ix < 0 or iy < 0 or iz < 0 or ix >= sdf.nx or iy >= sdf.ny or iz >= sdf.nz:
		return true
	return sdf.V[iy * sdf.ncol + iz * sdf.nx + ix] <= 0.0


func _sample(p: Vector3) -> float:
	var fx := (p.x - sdf.x0) / CaveSdf.CELL
	var fy := (p.y - CaveSdf.Y_MIN) / CaveSdf.CELL
	var fz := (p.z - sdf.z0) / CaveSdf.CELL
	var ix := clampi(int(floorf(fx)), 0, sdf.nx - 2)
	var iy := clampi(int(floorf(fy)), 0, sdf.ny - 2)
	var iz := clampi(int(floorf(fz)), 0, sdf.nz - 2)
	var tx := fx - ix
	var ty := fy - iy
	var tz := fz - iz
	var b := iy * sdf.ncol + iz * sdf.nx + ix
	var V := sdf.V
	var c00 := lerpf(V[b], V[b + 1], tx)
	var c10 := lerpf(V[b + sdf.nx], V[b + sdf.nx + 1], tx)
	var c01 := lerpf(V[b + sdf.ncol], V[b + sdf.ncol + 1], tx)
	var c11 := lerpf(V[b + sdf.ncol + sdf.nx], V[b + sdf.ncol + sdf.nx + 1], tx)
	return lerpf(lerpf(c00, c10, tz), lerpf(c01, c11, tz), ty)


func _normals_and_ao() -> void:
	norms.resize(verts.size())
	aos.resize(verts.size())
	var dists: Array[float] = [0.6, 1.4, 2.4]
	var weights: Array[float] = [0.45, 0.35, 0.2]
	for i in verts.size():
		var pv := verts[i]
		var h := CaveSdf.CELL
		var n := Vector3(
			_sample(pv + Vector3(h, 0, 0)) - _sample(pv - Vector3(h, 0, 0)),
			_sample(pv + Vector3(0, h, 0)) - _sample(pv - Vector3(0, h, 0)),
			_sample(pv + Vector3(0, 0, h)) - _sample(pv - Vector3(0, 0, h)))
		n = n.normalized() if n.length() > 0.0001 else Vector3.UP
		norms[i] = n
		var t1 := n.cross(Vector3.UP if absf(n.y) < 0.9 else Vector3.RIGHT).normalized()
		var t2 := n.cross(t1)
		var occ := 0.0
		for di in 3:
			var d := dists[di]
			var hits := 0
			var dirs: Array[Vector3] = [n, (n + t1).normalized(), (n - t1).normalized(), (n + t2).normalized(), (n - t2).normalized()]
			for dir in dirs:
				if _solid(verts[i] + dir * d):
					hits += 1
			occ += weights[di] * float(hits) / 5.0
		aos[i] = 1.0 - occ
	# Fix winding per triangle against the smooth normals (Godot front faces are clockwise).
	var flipped := 0
	for ti in tris.size() / 3:
		var i0 := tris[ti * 3]
		var i1 := tris[ti * 3 + 1]
		var i2 := tris[ti * 3 + 2]
		var gn := (verts[i1] - verts[i0]).cross(verts[i2] - verts[i0])
		if gn.dot(norms[i0] + norms[i1] + norms[i2]) > 0.0:
			tris[ti * 3 + 1] = i2
			tris[ti * 3 + 2] = i1
			flipped += 1
	print("flipped triangles: ", flipped)


func _save_chunks() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out_dir))
	for f in DirAccess.get_files_at(out_dir):
		if f.begins_with("chunk_"):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(out_dir + "/" + f))
	var chunk_tris: Dictionary = {}  # key -> PackedInt32Array
	var tri_count := tris.size() / 3
	for ti in tri_count:
		var a := verts[tris[ti * 3]]
		var b := verts[tris[ti * 3 + 1]]
		var c := verts[tris[ti * 3 + 2]]
		var ctr := (a + b + c) / 3.0
		var key := Vector2i(int((ctr.x - sdf.x0) / CHUNK_M), int((ctr.z - sdf.z0) / CHUNK_M))
		if not chunk_tris.has(key):
			chunk_tris[key] = PackedInt32Array()
		var arr: PackedInt32Array = chunk_tris[key]
		arr.append(tris[ti * 3])
		arr.append(tris[ti * 3 + 1])
		arr.append(tris[ti * 3 + 2])
		chunk_tris[key] = arr
	var keys := chunk_tris.keys()
	keys.sort()
	var total_bytes := 0
	var n_chunks := 0
	for key in keys:
		var src: PackedInt32Array = chunk_tris[key]
		var remap: Dictionary = {}
		var cv := PackedVector3Array()
		var cn := PackedVector3Array()
		var cc := PackedColorArray()
		var ci := PackedInt32Array()
		for vi in src:
			if not remap.has(vi):
				remap[vi] = cv.size()
				cv.append(verts[vi])
				cn.append(norms[vi])
				cc.append(Color(aos[vi], 0.0, 0.0, 1.0))
			ci.append(remap[vi])
		var arrays: Array = []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = cv
		arrays[Mesh.ARRAY_NORMAL] = cn
		arrays[Mesh.ARRAY_COLOR] = cc
		arrays[Mesh.ARRAY_INDEX] = ci
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		var path := "%s/chunk_%02d.res" % [out_dir, n_chunks]
		ResourceSaver.save(mesh, path, ResourceSaver.FLAG_COMPRESS)
		total_bytes += FileAccess.get_file_as_bytes(path).size()
		n_chunks += 1
	chunk_count = n_chunks
	print("chunks: %d files, %.2f MB" % [n_chunks, total_bytes / 1048576.0])


func _save_noise() -> void:
	var imgs: Array[Image] = []
	for s in 3:
		var n := FastNoiseLite.new()
		n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		n.seed = 100 + s * 17
		n.frequency = 0.02 + 0.012 * s
		n.fractal_type = FastNoiseLite.FRACTAL_FBM
		n.fractal_octaves = 4
		imgs.append(n.get_seamless_image(256, 256, false, false, 0.1, true))
	var img := Image.create(256, 256, true, Image.FORMAT_RGB8)
	for y in 256:
		for x in 256:
			img.set_pixel(x, y, Color(imgs[0].get_pixel(x, y).r, imgs[1].get_pixel(x, y).r, imgs[2].get_pixel(x, y).r))
	img.generate_mipmaps()
	var tex := ImageTexture.create_from_image(img)
	ResourceSaver.save(tex, "res://assets/level/cave_noise.res")


## Block index of a cave-local x/z point: chambers first (by ellipse), then the nearest tunnel.
func _block_of(p: Vector2) -> int:
	var best := -1
	var best_e := 1.3
	for i in sdf.chambers.size():
		var ch: Dictionary = sdf.chambers[i]
		var q: Vector2 = (p - (ch["c"] as Vector2)).rotated(-float(ch["ang"]))
		var e := Vector2(q.x / float(ch["ax"]), q.y / float(ch["ay"])).length()
		if e < best_e:
			best_e = e
			best = i
	if best >= 0:
		return best
	var best_d := INF
	for ti in sdf.tunnels.size():
		var pts: PackedVector2Array = sdf.tunnels[ti]["pts"]
		for k in pts.size() - 1:
			var d := CaveGen._seg_point(pts[k], pts[k + 1], p)
			if d < best_d:
				best_d = d
				best = sdf.chambers.size() + ti
	return best


func _save_decor(data: Dictionary) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(data.get("seed", 424242))
	var centers: Array[Vector2] = []
	for ch in sdf.chambers:
		centers.append(ch["c"])
	var blocks: Array = []
	for ch in sdf.chambers:
		blocks.append({"kind": "chamber", "id": ch["id"]})
	for tn in sdf.tunnels:
		blocks.append({"kind": "tunnel", "id": tn["key"]})

	var ceil_c: Array[int] = []
	var floor_c: Array[int] = []
	var walls: Array = []
	var floors: Array = []
	var wall_seen: Dictionary = {}
	var floor_seen: Dictionary = {}
	for i in verts.size():
		var v := verts[i]
		var n := norms[i]
		var col := sdf.col_at(v.x, v.z)
		var above := v.y - sdf.FL[col]
		var t := -sdf.S[col]
		var hl := sdf.HL[col]
		var away_ctr := true
		for cc in centers:
			if cc.distance_to(Vector2(v.x, v.z)) < 1.8:
				away_ctr = false
		if n.y < -0.6 and above > 3.9 and hl > 4.4:
			ceil_c.append(i)
		elif n.y > 0.85 and above < 0.5 and t > 0.7 and t < 3.2 and sdf.TS[col] > 2.2 and away_ctr and sdf.DEP[col] < 0.05:
			floor_c.append(i)
		# Wall anchors (teeth, signs, moss): near-vertical rock 0.5-2.2 m above the floor with open
		# air in front of it, one per 1.1 m cell.
		if absf(n.y) < 0.4 and above > 0.5 and above < 2.2 and sdf.DEP[col] < 0.05:
			var front := v + Vector3(n.x, 0.0, n.z).normalized() * 1.4
			if _solid(front) or _solid(front + Vector3(0.0, 0.5, 0.0)):
				continue
			var key := Vector3i(floori(v.x / 1.1), floori(v.y / 1.1), floori(v.z / 1.1))
			if wall_seen.has(key):
				continue
			wall_seen[key] = true
			var fy := sdf.FL[sdf.col_at(front.x, front.z)]
			walls.append([snappedf(v.x, 0.01), snappedf(v.y, 0.01), snappedf(v.z, 0.01), snappedf(n.x, 0.01), snappedf(n.y, 0.01), snappedf(n.z, 0.01), _block_of(Vector2(v.x, v.z)), snappedf(fy, 0.01)])
		# Floor anchors (props): flat floor, t = depth inside the footprint (small = near the wall).
		if n.y > 0.85 and above < 0.4 and t > 0.3 and sdf.DEP[col] < 0.05:
			var fk := Vector2i(floori(v.x / 1.0), floori(v.z / 1.0))
			if floor_seen.has(fk):
				continue
			floor_seen[fk] = true
			floors.append([snappedf(v.x, 0.01), snappedf(v.y, 0.01), snappedf(v.z, 0.01), snappedf(t, 0.01), _block_of(Vector2(v.x, v.z))])

	var stalactites: Array = []
	for k in 160:
		if ceil_c.is_empty():
			break
		var vi := ceil_c[rng.randi() % ceil_c.size()]
		var v := verts[vi]
		var above := v.y - sdf.FL[sdf.col_at(v.x, v.z)]
		var length := minf(rng.randf_range(0.5, 2.3), above - 2.7)
		if length < 0.4:
			continue
		stalactites.append([snappedf(v.x, 0.01), snappedf(v.y, 0.01), snappedf(v.z, 0.01), snappedf(length, 0.01), snappedf(rng.randf_range(0.14, 0.38), 0.01), rng.randi() % 360])
	var stalagmites: Array = []
	var rocks: Array = []
	for k in 320:
		if floor_c.is_empty():
			break
		var vi := floor_c[rng.randi() % floor_c.size()]
		var v := verts[vi]
		if rng.randf() < 0.55 and stalagmites.size() < 110:
			var near: Array[int] = []
			for q in floor_c:
				if verts[q].distance_to(v) < 1.8:
					near.append(q)
			var count := 2 + rng.randi() % 3
			for m in count:
				var q := near[rng.randi() % near.size()]
				stalagmites.append([snappedf(verts[q].x, 0.01), snappedf(verts[q].y, 0.01), snappedf(verts[q].z, 0.01), snappedf(rng.randf_range(0.35, 1.7), 0.01), snappedf(rng.randf_range(0.14, 0.4), 0.01), rng.randi() % 360])
		else:
			rocks.append([snappedf(v.x, 0.01), snappedf(v.y, 0.01), snappedf(v.z, 0.01), snappedf(rng.randf_range(0.25, 0.75), 0.01), rng.randi() % 360, rng.randi() % 1000])
		if stalagmites.size() >= 110 and rocks.size() >= 80:
			break
	var puddles: Array = []
	var ptries := 0
	while puddles.size() < 16 and ptries < 3000 and not floor_c.is_empty():
		ptries += 1
		var vi := floor_c[rng.randi() % floor_c.size()]
		if norms[vi].y < 0.97:
			continue
		var v := verts[vi]
		puddles.append([snappedf(v.x, 0.01), snappedf(v.y, 0.01), snappedf(v.z, 0.01), snappedf(rng.randf_range(0.35, 1.1), 0.01)])
	var out := {
		"stalactites": stalactites, "stalagmites": stalagmites, "rocks": rocks, "puddles": puddles,
		"water_level": CaveSdf.WATER_LEVEL, "chunks": chunk_count,
		"blocks": blocks, "walls": walls, "floors": floors,
	}
	var f := FileAccess.open(out_dir + "/decor.json", FileAccess.WRITE)
	f.store_string(JSON.stringify(out))
	f.close()
	print("decor: %d stalactites, %d stalagmites, %d rocks, %d wall anchors, %d floor anchors, %d blocks" % [stalactites.size(), stalagmites.size(), rocks.size(), walls.size(), floors.size(), blocks.size()])

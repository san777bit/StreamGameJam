class_name CaveLandmarks
extends Node3D
## One main landmark per cave block (design/PROC_CAVE.md 3): a big prop / geology / wall painting in
## every chamber (entrance: timber arch) and a small painted sign (+ sometimes a floor item) in every
## tunnel. Everything is deterministic from seed_v. Node budget: props are merged into one mesh each,
## wall paintings into one mesh per block, all collision lives on one StaticBody3D.
## The node sits at the world origin, children use world coordinates.

const ENTRANCE_KIND := "timber_arch"
const CHAMBER_KINDS: Array[String] = [
	"crates_rope", "crate_barrel", "theodolite", "abandoned_camp", "tool_rack", "radio_bags",
	"table_book", "cairn", "helmet_hooks", "hanging_rope", "fish_bones", "ladder", "minecart",
	"crystals", "stalagmite_forest", "white_column", "firepit", "ochre_hands", "moss",
	"petroglyph", "big_letter", "shaft_number",
]
const GEOLOGY: Array[String] = ["cairn", "fish_bones", "crystals", "stalagmite_forest", "white_column"]
const PAINTING: Array[String] = ["ochre_hands", "moss", "petroglyph", "big_letter", "shaft_number"]
const LETTERS := "АБВГДЕКМНРТШ"
const SYMBOLS: Array[String] = ["sym_circle_dot", "sym_triangle", "sym_cross", "sym_arrow", "sym_wave", "sym_two_bars"]
const MAX_NODES := 120

## Emitted once the wall paintings are fitted to the rock (two physics frames after build()).
signal fitted

const WOOD := Color(0.42, 0.29, 0.17)
const WOOD_DARK := Color(0.27, 0.18, 0.11)
const STONE := Color(0.46, 0.45, 0.42)
const STONE_DARK := Color(0.33, 0.32, 0.31)
const BONE := Color(0.86, 0.83, 0.72)
const METAL := Color(0.32, 0.34, 0.36)
const ROPE := Color(0.66, 0.55, 0.36)
const HELMET := Color(0.5, 0.52, 0.53)
const PAINT_WHITE := Color(0.94, 0.94, 0.9, 0.96)

## Footprint per floor kind: [depth from the wall (m), lateral half width (m)].
const SPEC := {
	"crates_rope": [0.8, 0.9], "crate_barrel": [0.8, 1.1], "theodolite": [0.7, 0.7],
	"abandoned_camp": [1.1, 1.3], "tool_rack": [0.6, 1.2], "radio_bags": [0.8, 1.3],
	"table_book": [1.0, 1.1], "cairn": [0.8, 0.8], "helmet_hooks": [0.5, 1.2],
	"hanging_rope": [0.8, 0.8], "fish_bones": [0.8, 1.7], "ladder": [0.6, 0.6],
	"minecart": [0.9, 1.6], "crystals": [0.9, 0.9], "stalagmite_forest": [1.2, 1.2],
	"white_column": [0.8, 0.8], "firepit": [1.6, 1.6],
}

## Stroke fonts in a unit box (x right, y down): polylines as flat [x, y, x, y, ...] lists.
const GLYPHS := {
	"0": [[0.2, 0.0, 0.8, 0.0, 0.92, 0.15, 0.92, 0.85, 0.8, 1.0, 0.2, 1.0, 0.08, 0.85, 0.08, 0.15, 0.2, 0.0]],
	"1": [[0.25, 0.22, 0.55, 0.0, 0.55, 1.0], [0.25, 1.0, 0.85, 1.0]],
	"2": [[0.1, 0.15, 0.25, 0.0, 0.75, 0.0, 0.9, 0.15, 0.9, 0.35, 0.1, 1.0, 0.92, 1.0]],
	"3": [[0.1, 0.0, 0.88, 0.0, 0.5, 0.45, 0.8, 0.5, 0.92, 0.7, 0.92, 0.85, 0.78, 1.0, 0.1, 1.0]],
	"4": [[0.72, 1.0, 0.72, 0.0, 0.05, 0.7, 0.95, 0.7]],
	"5": [[0.88, 0.0, 0.15, 0.0, 0.1, 0.45, 0.7, 0.4, 0.92, 0.6, 0.92, 0.85, 0.7, 1.0, 0.1, 0.95]],
	"6": [[0.82, 0.0, 0.3, 0.2, 0.1, 0.6, 0.15, 0.9, 0.4, 1.0, 0.8, 0.95, 0.92, 0.7, 0.7, 0.5, 0.3, 0.55, 0.1, 0.7]],
	"7": [[0.1, 0.0, 0.92, 0.0, 0.4, 1.0]],
	"8": [[0.5, 0.5, 0.15, 0.35, 0.2, 0.08, 0.5, 0.0, 0.8, 0.08, 0.85, 0.35, 0.5, 0.5, 0.1, 0.7, 0.15, 0.92, 0.5, 1.0, 0.85, 0.92, 0.9, 0.7, 0.5, 0.5]],
	"А": [[0.05, 1.0, 0.5, 0.0, 0.95, 1.0], [0.25, 0.64, 0.75, 0.64]],
	"Б": [[0.88, 0.0, 0.15, 0.0, 0.15, 1.0, 0.7, 1.0, 0.9, 0.85, 0.9, 0.62, 0.7, 0.48, 0.15, 0.48]],
	"В": [[0.15, 0.0, 0.15, 1.0, 0.7, 1.0, 0.9, 0.85, 0.9, 0.62, 0.7, 0.5, 0.15, 0.5], [0.15, 0.0, 0.7, 0.0, 0.88, 0.14, 0.88, 0.36, 0.7, 0.5]],
	"Г": [[0.88, 0.0, 0.15, 0.0, 0.15, 1.0]],
	"Д": [[0.08, 1.0, 0.08, 0.84, 0.2, 0.84, 0.3, 0.0, 0.82, 0.0, 0.88, 0.84, 0.95, 0.84, 0.95, 1.0, 0.08, 1.0]],
	"Е": [[0.88, 0.0, 0.15, 0.0, 0.15, 1.0, 0.88, 1.0], [0.15, 0.5, 0.72, 0.5]],
	"К": [[0.15, 0.0, 0.15, 1.0], [0.88, 0.0, 0.15, 0.56], [0.35, 0.4, 0.92, 1.0]],
	"М": [[0.08, 1.0, 0.08, 0.0, 0.5, 0.62, 0.92, 0.0, 0.92, 1.0]],
	"Н": [[0.15, 0.0, 0.15, 1.0], [0.85, 0.0, 0.85, 1.0], [0.15, 0.5, 0.85, 0.5]],
	"Р": [[0.15, 1.0, 0.15, 0.0, 0.7, 0.0, 0.9, 0.15, 0.9, 0.4, 0.7, 0.56, 0.15, 0.56]],
	"Т": [[0.05, 0.0, 0.95, 0.0], [0.5, 0.0, 0.5, 1.0]],
	"Ш": [[0.1, 0.0, 0.1, 1.0, 0.9, 1.0, 0.9, 0.0], [0.5, 0.0, 0.5, 1.0]],
}

var _cave: CaveBuilder
var _rng := RandomNumberGenerator.new()
var _walls_by_block: Dictionary = {}
var _floors_by_block: Dictionary = {}
var _wall_grid: Dictionary = {}
var _floor_grid: Dictionary = {}
var _stalac: Array = []
var _mats: Dictionary = {}
var _specs: Array = []
var _quads: Dictionary = {}  # block -> {key: {"mat": Material, "v": PackedVector3Array, "n": ..., "uv": ...}}
var _tex_cache: Dictionary = {}
var _body: StaticBody3D


static func category(kind: String) -> String:
	if GEOLOGY.has(kind):
		return "geology"
	if PAINTING.has(kind):
		return "painting"
	if kind.begins_with("sign:"):
		return "sign"
	return "props"


## Strokes of one glyph (a digit, a Cyrillic letter or a "sym_*" symbol) in the unit box.
static func glyph_strokes(token: String) -> Array:
	var out: Array = []
	if token == "9":
		for s: PackedVector2Array in glyph_strokes("6"):
			var f := PackedVector2Array()
			for p in s:
				f.append(Vector2(1.0 - p.x, 1.0 - p.y))
			out.append(f)
		return out
	if GLYPHS.has(token):
		for flat: Array in GLYPHS[token]:
			var pl := PackedVector2Array()
			for i in range(0, flat.size(), 2):
				pl.append(Vector2(float(flat[i]), float(flat[i + 1])))
			out.append(pl)
		return out
	match token:
		"sym_circle_dot":
			var c := PackedVector2Array()
			for i in 17:
				var a := TAU * float(i) / 16.0
				c.append(Vector2(0.5 + cos(a) * 0.46, 0.5 + sin(a) * 0.46))
			var d := PackedVector2Array()
			for i in 7:
				var a := TAU * float(i) / 6.0
				d.append(Vector2(0.5 + cos(a) * 0.07, 0.5 + sin(a) * 0.07))
			out = [c, d]
		"sym_triangle":
			out = [PackedVector2Array([Vector2(0.5, 0.04), Vector2(0.96, 0.92), Vector2(0.04, 0.92), Vector2(0.5, 0.04)])]
		"sym_cross":
			out = [PackedVector2Array([Vector2(0.5, 0.04), Vector2(0.5, 0.96)]), PackedVector2Array([Vector2(0.04, 0.5), Vector2(0.96, 0.5)])]
		"sym_arrow":
			out = [PackedVector2Array([Vector2(0.04, 0.5), Vector2(0.96, 0.5)]), PackedVector2Array([Vector2(0.6, 0.15), Vector2(0.96, 0.5), Vector2(0.6, 0.85)])]
		"sym_wave":
			var w := PackedVector2Array()
			for i in 17:
				w.append(Vector2(float(i) / 16.0, 0.5 + 0.28 * sin(float(i) / 16.0 * TAU * 2.0)))
			out = [w]
		"sym_two_bars":
			out = [PackedVector2Array([Vector2(0.04, 0.3), Vector2(0.96, 0.3)]), PackedVector2Array([Vector2(0.04, 0.7), Vector2(0.96, 0.7)])]
	return out


# ------------------------------------------------------------------ geometry accumulator

class Acc extends RefCounted:
	var _surf: Dictionary = {}
	var _mats: Dictionary
	var lo := Vector3(INF, INF, INF)
	var hi := Vector3(-INF, -INF, -INF)
	var boxes: Array = []  # explicit collision boxes [centre, size]
	var no_col := false
	var col_shrink := 0.85

	func _init(mats: Dictionary) -> void:
		_mats = mats

	func _mat(col: Color, emit: float) -> StandardMaterial3D:
		var k := "%s_%.2f" % [col.to_html(), emit]
		if not _mats.has(k):
			var m := StandardMaterial3D.new()
			m.albedo_color = col
			m.roughness = 0.92
			if emit > 0.0:
				m.emission_enabled = true
				m.emission = col
				m.emission_energy_multiplier = emit
			_mats[k] = m
		return _mats[k]

	func add(mesh: Mesh, si: int, xf: Transform3D, mat: Material, key: String) -> void:
		if not _surf.has(key):
			var st := SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			_surf[key] = [st, mat]
		var tool: SurfaceTool = _surf[key][0]
		tool.append_from(mesh, si, xf)
		var bb := xf * mesh.get_aabb()
		lo = lo.min(bb.position)
		hi = hi.max(bb.end)

	func _prim(mesh: Mesh, c: Vector3, b: Basis, col: Color, emit: float) -> void:
		add(mesh, 0, Transform3D(b, c), _mat(col, emit), "%s_%.2f" % [col.to_html(), emit])

	func box(c: Vector3, size: Vector3, col: Color, b: Basis = Basis.IDENTITY) -> void:
		var m := BoxMesh.new()
		m.size = size
		_prim(m, c, b, col, 0.0)

	func cyl(c: Vector3, rt: float, rb: float, h: float, col: Color, b: Basis = Basis.IDENTITY, seg: int = 8, emit: float = 0.0) -> void:
		var m := CylinderMesh.new()
		m.top_radius = rt
		m.bottom_radius = rb
		m.height = h
		m.radial_segments = seg
		m.rings = 1
		_prim(m, c, b, col, emit)

	func sph(c: Vector3, r: float, col: Color, sc: Vector3 = Vector3.ONE, b: Basis = Basis.IDENTITY, seg: int = 8) -> void:
		var m := SphereMesh.new()
		m.radius = r
		m.height = r * 2.0
		m.radial_segments = seg
		m.rings = maxi(seg / 2, 3)
		_prim(m, c, b * Basis.from_scale(sc), col, 0.0)

	func hemi(c: Vector3, r: float, col: Color, b: Basis = Basis.IDENTITY) -> void:
		var m := SphereMesh.new()
		m.radius = r
		m.height = r
		m.is_hemisphere = true
		m.radial_segments = 10
		m.rings = 4
		_prim(m, c, b, col, 0.0)

	func tor(c: Vector3, ring_r: float, tube: float, col: Color, b: Basis = Basis.IDENTITY, seg: int = 12) -> void:
		var m := TorusMesh.new()
		m.inner_radius = maxf(ring_r - tube, 0.01)
		m.outer_radius = ring_r + tube
		m.rings = seg
		m.ring_segments = 5
		_prim(m, c, b, col, 0.0)

	## Cylinder from a to z.
	func rod(a: Vector3, z: Vector3, r: float, col: Color, seg: int = 6) -> void:
		var d := z - a
		if d.length() < 0.001:
			return
		cyl((a + z) * 0.5, r, r, d.length(), col, Basis(Quaternion(Vector3.UP, d.normalized())), seg)

	## Square-section beam from a to z.
	func beam(a: Vector3, z: Vector3, w: float, t: float, col: Color) -> void:
		var d := z - a
		if d.length() < 0.001:
			return
		box((a + z) * 0.5, Vector3(w, d.length(), t), col, Basis(Quaternion(Vector3.UP, d.normalized())))

	## Model fitted by height, centred on x/z with its bottom at y=0 (false when missing).
	func model(model_name: String, h: float, xf: Transform3D, cut: AABB = AABB()) -> bool:
		if not ModelLib.has(model_name):
			return false
		var parts := ModelLib.mesh_parts(model_name)
		if parts.is_empty():
			return false
		var bb := AABB()
		var first := true
		for p in parts:
			var a: AABB = (p[1] as Transform3D) * (p[0] as Mesh).get_aabb()
			bb = a if first else bb.merge(a)
			first = false
		if bb.size.y <= 0.001:
			return false
		var s := h / bb.size.y
		var base := Vector3(bb.position.x + bb.size.x * 0.5, bb.position.y, bb.position.z + bb.size.z * 0.5)
		var fit := Transform3D(Basis.from_scale(Vector3(s, s, s)), Vector3.ZERO) * Transform3D(Basis.IDENTITY, -base)
		for p in parts:
			var mesh: Mesh = p[0]
			var pxf: Transform3D = xf * fit * (p[1] as Transform3D)
			for si in mesh.get_surface_count():
				var mat := mesh.surface_get_material(si)
				if mat != null and mat.resource_name.begins_with(ModelLib.GLOW_MAT):
					continue
				var key := "m%d" % (mat.get_instance_id() if mat != null else 0)
				if cut.has_volume():
					add(_cut(mesh, si, cut), 0, pxf, mat, key)
				else:
					add(mesh, si, pxf, mat, key)
		return true

	static func _cut(mesh: Mesh, si: int, cut: AABB) -> ArrayMesh:
		var arrays := mesh.surface_get_arrays(si)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var idx := PackedInt32Array()
		if arrays[Mesh.ARRAY_INDEX] != null:
			idx = arrays[Mesh.ARRAY_INDEX]
		else:
			for i in verts.size():
				idx.append(i)
		var keep := PackedInt32Array()
		for t in range(0, idx.size() - 2, 3):
			var cen := (verts[idx[t]] + verts[idx[t + 1]] + verts[idx[t + 2]]) / 3.0
			if not cut.has_point(cen):
				keep.append(idx[t])
				keep.append(idx[t + 1])
				keep.append(idx[t + 2])
		arrays[Mesh.ARRAY_INDEX] = keep
		var am := ArrayMesh.new()
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		return am

	func commit() -> ArrayMesh:
		var am := ArrayMesh.new()
		for k in _surf:
			var st: SurfaceTool = _surf[k][0]
			st.set_material(_surf[k][1])
			st.commit(am)
		return am

	func col_boxes() -> Array:
		if no_col or lo.x > hi.x:
			return []
		if not boxes.is_empty():
			return boxes
		var size := (hi - lo) * col_shrink
		size.y = (hi.y - lo.y)
		return [[(lo + hi) * 0.5, size]]


# ------------------------------------------------------------------ build

func build(cave: CaveBuilder, seed_v: int) -> void:
	_cave = cave
	_rng.seed = hash("megadig_landmarks_%d" % seed_v)
	_index()
	_body = StaticBody3D.new()
	_body.name = "LandmarkBody"
	_body.collision_layer = 1
	_body.collision_mask = 0
	add_child(_body)
	var kinds := _assign_chambers()
	var order: Array = kinds.keys()
	order.sort()
	for bi: int in order:
		var kind: String = kinds[bi]
		_cave.blocks[bi]["landmark"] = kind
		_place_chamber(bi, kind)
	_do_tunnels()
	_fit_and_flush.call_deferred()


func _cell(x: float, z: float) -> Vector2i:
	return Vector2i(floori(x / 2.0), floori(z / 2.0))


func _index() -> void:
	for i in _cave.walls.size():
		var w: Array = _cave.walls[i]
		var bi := int(w[6])
		if not _walls_by_block.has(bi):
			_walls_by_block[bi] = []
		(_walls_by_block[bi] as Array).append(i)
		var k := _cell(float(w[0]), float(w[2]))
		if not _wall_grid.has(k):
			_wall_grid[k] = []
		(_wall_grid[k] as Array).append(i)
	for i in _cave.floors.size():
		var f: Array = _cave.floors[i]
		var bi := int(f[4])
		if not _floors_by_block.has(bi):
			_floors_by_block[bi] = []
		(_floors_by_block[bi] as Array).append(i)
		var k := _cell(float(f[0]), float(f[2]))
		if not _floor_grid.has(k):
			_floor_grid[k] = []
		(_floor_grid[k] as Array).append(i)
	var dec: Variant = _cave.get("_decor")
	if dec is Dictionary:
		_stalac = (dec as Dictionary).get("stalactites", [])


func _near(grid: Dictionary, x: float, z: float, rad: float) -> Array:
	var out: Array = []
	var c0 := _cell(x - rad, z - rad)
	var c1 := _cell(x + rad, z + rad)
	for cx in range(c0.x, c1.x + 1):
		for cz in range(c0.y, c1.y + 1):
			var k := Vector2i(cx, cz)
			if grid.has(k):
				out.append_array(grid[k])
	return out


func _floor_at(x: float, z: float) -> float:
	var best := INF
	var y := 0.0
	for fi: int in _near(_floor_grid, x, z, 1.6):
		var f: Array = _cave.floors[fi]
		var d := Vector2(float(f[0]) - x, float(f[2]) - z).length()
		if d < best:
			best = d
			y = float(f[1])
	return y


## Ceiling height above the given local floor y (from the nearest stalactite roots).
func _ceil_above(x: float, z: float, floor_y: float) -> float:
	var top := INF
	for s: Array in _stalac:
		if absf(float(s[0]) - x) < 3.5 and absf(float(s[2]) - z) < 3.5:
			top = minf(top, float(s[1]))
	if top == INF:
		return 5.0
	return clampf(top - floor_y, 3.0, 7.5)


# ------------------------------------------------------------------ chamber assignment

func _assign_chambers() -> Dictionary:
	var chs: Array[int] = []
	for bi in _cave.blocks.size():
		if _cave.blocks[bi]["kind"] == "chamber":
			chs.append(bi)
	var ent: int = _cave.chambers["entrance"]["block"]
	var nb: Dictionary = {}
	for a in chs:
		var lst: Array[int] = []
		for t: int in _cave.blocks[a]["adj"]:
			for o: int in _cave.blocks[t]["adj"]:
				if o != a and not lst.has(o):
					lst.append(o)
		nb[a] = lst
	var order: Array[int] = [ent]
	var qi := 0
	while qi < order.size():
		var cur := order[qi]
		qi += 1
		var nl: Array = (nb[cur] as Array).duplicate()
		CaveBuilder._shuffle(nl, _rng)
		for o: int in nl:
			if not order.has(o):
				order.append(o)
	for a in chs:
		if not order.has(a):
			order.append(a)
	var cap := {"props": 12, "geology": GEOLOGY.size(), "painting": PAINTING.size()}
	var counts := {"props": 0, "geology": 0, "painting": 0}
	var assign := {ent: "props"}
	var steps: Array[int] = [0]
	if not _color(1, order, nb, cap, assign, counts, steps):
		# Constraint unsatisfiable: fill the rest by capacity only.
		for i in range(1, order.size()):
			var a := order[i]
			if assign.has(a):
				continue
			for c: String in ["props", "geology", "painting"]:
				if int(counts[c]) < int(cap[c]):
					assign[a] = c
					counts[c] = int(counts[c]) + 1
					break
	var decks := {"props": [], "geology": GEOLOGY.duplicate(), "painting": PAINTING.duplicate()}
	for k in CHAMBER_KINDS:
		if category(k) == "props":
			(decks["props"] as Array).append(k)
	for c: String in decks:
		CaveBuilder._shuffle(decks[c], _rng)
	var out := {}
	for a in chs:
		if a == ent:
			out[a] = ENTRANCE_KIND
		else:
			var c: String = assign.get(a, "props")
			var deck: Array = decks[c]
			if deck.is_empty():
				for c2: String in decks:
					if not (decks[c2] as Array).is_empty():
						deck = decks[c2]
						break
			out[a] = deck.pop_back()
	return out


func _color(i: int, order: Array[int], nb: Dictionary, cap: Dictionary, assign: Dictionary, counts: Dictionary, steps: Array[int]) -> bool:
	if i >= order.size():
		return true
	steps[0] += 1
	if steps[0] > 4000:
		return false
	var a := order[i]
	var opts: Array = ["props", "geology", "painting"]
	CaveBuilder._shuffle(opts, _rng)
	for c: String in opts:
		if int(counts[c]) >= int(cap[c]):
			continue
		var ok := true
		for o: int in nb[a]:
			if assign.get(o, "") == c:
				ok = false
				break
		if not ok:
			continue
		assign[a] = c
		counts[c] = int(counts[c]) + 1
		if _color(i + 1, order, nb, cap, assign, counts, steps):
			return true
		counts[c] = int(counts[c]) - 1
		assign.erase(a)
	return false


# ------------------------------------------------------------------ chambers

func _tunnel_from(t: int, bi: int) -> PackedVector2Array:
	var key: String = _cave.blocks[t]["id"]
	var pts: PackedVector2Array = _cave.tunnel_paths[key]
	if key.split("|")[0] == str(_cave.blocks[bi]["id"]):
		return pts
	var rev := PackedVector2Array()
	for k in range(pts.size() - 1, -1, -1):
		rev.append(pts[k])
	return rev


static func _mouth_index(pts: PackedVector2Array, c: Vector2, r: float) -> int:
	for k in pts.size():
		if pts[k].distance_to(c) >= r:
			return k
	return pts.size() - 1


func _corridor_ok(p: Vector2, c: Vector2, mouths: Array[Vector2], clear: float) -> bool:
	for m in mouths:
		var q := Geometry2D.get_closest_point_to_segment(p, c, m)
		if q.distance_to(p) < clear:
			return false
	return true


func _place_chamber(bi: int, kind: String) -> void:
	var b: Dictionary = _cave.blocks[bi]
	var c3: Vector3 = b["center"]
	var ch: Dictionary = _cave.chambers[b["id"]]
	var r := float(ch["radius"])
	var c := Vector2(c3.x, c3.z)
	var mouths: Array[Vector2] = []
	var best_d := INF
	var in_dir := Vector2(0.0, 1.0)
	var in_pts := PackedVector2Array()
	for t: int in b["adj"]:
		var pts := _tunnel_from(t, bi)
		var m := pts[_mouth_index(pts, c, r)]
		mouths.append(m)
		if float(_cave.blocks[t]["dist"]) < best_d:
			best_d = float(_cave.blocks[t]["dist"])
			in_dir = (m - c).normalized()
			in_pts = pts
	if kind == ENTRANCE_KIND:
		_place_arch(bi, c, r, in_pts)
		return
	var opp := -in_dir
	if PAINTING.has(kind):
		_place_painting(bi, kind, c, r, mouths, opp)
		return
	var spec: Array = SPEC[kind]
	var rd := float(spec[0])
	var rl := float(spec[1])
	var cands: Array = []
	for fi: int in _floors_by_block.get(bi, []):
		var f: Array = _cave.floors[fi]
		var t := float(f[3])
		if t < 0.6 or t > 3.2:
			continue
		var v := Vector2(float(f[0]), float(f[2])) - c
		var l := v.length()
		if l < r * 0.3:
			continue
		var sc := (v / l).dot(opp) * 2.0 - t * 0.25 + _rng.randf() * 0.15
		cands.append([sc, fi])
	cands.sort_custom(func(x: Array, y: Array) -> bool: return float(x[0]) > float(y[0]))
	var pick := -1
	var pass_i := 0
	while pick < 0 and pass_i < 3:
		var clear: float = [0.6 + rl, 0.6 + rl * 0.5, 0.0][pass_i]
		var tmin: float = [rd + 0.1, rd * 0.7, 0.6][pass_i]
		for cd: Array in cands:
			var f: Array = _cave.floors[int(cd[1])]
			if float(f[3]) < tmin:
				continue
			if clear > 0.0 and not _corridor_ok(Vector2(float(f[0]), float(f[2])), c, mouths, clear):
				continue
			pick = int(cd[1])
			break
		pass_i += 1
	var pos := Vector3(c3.x, 0.0, c3.z)
	var face := Vector2(c3.x, c3.z)
	if pick >= 0:
		var f: Array = _cave.floors[pick]
		pos = Vector3(float(f[0]), float(f[1]), float(f[2]))
		# Face away from the nearest wall and slide back against it.
		var bestw := INF
		var nrm := (Vector2(pos.x, pos.z) - c).normalized()
		for wi: int in _near(_wall_grid, pos.x, pos.z, 4.0):
			var w: Array = _cave.walls[wi]
			var d := Vector2(float(w[0]) - pos.x, float(w[2]) - pos.z).length()
			if d < bestw and Vector2(float(w[3]), float(w[5])).length() > 0.3:
				bestw = d
				nrm = Vector2(float(w[3]), float(w[5])).normalized()
		face = nrm
		if bestw < INF:
			var slide := clampf(bestw - rd - 0.12, 0.0, 1.5)
			pos.x -= nrm.x * slide
			pos.z -= nrm.y * slide
		pos.y = _floor_at(pos.x, pos.z)
	else:
		face = (c - Vector2(pos.x, pos.z)).normalized()
	var yaw := atan2(face.x, face.y)
	var ceil_h := _ceil_above(pos.x, pos.z, pos.y)
	var acc := Acc.new(_mats)
	_build_kind(kind, acc, ceil_h)
	var origin := Vector3(pos.x, pos.y + CaveBuilder.FLOOR_Y, pos.z)
	_commit_prop(kind, acc, Transform3D(Basis(Vector3.UP, yaw), origin))
	_cave.blocks[bi]["landmark_pos"] = origin + Basis(Vector3.UP, yaw) * Vector3(0.0, 1.0, 0.5)


func _commit_prop(kind: String, acc: Acc, xf: Transform3D) -> void:
	var mi := MeshInstance3D.new()
	mi.name = "LM_" + kind
	mi.mesh = acc.commit()
	mi.transform = xf
	add_child(mi)
	for bx: Array in acc.col_boxes():
		var cs := CollisionShape3D.new()
		var sh := BoxShape3D.new()
		sh.size = bx[1]
		cs.shape = sh
		cs.transform = xf * Transform3D(Basis.IDENTITY, bx[0])
		_body.add_child(cs)


func _place_arch(bi: int, c: Vector2, r: float, pts: PackedVector2Array) -> void:
	var pos2 := c + Vector2(0.0, -r)
	var dir := Vector2(0.0, -1.0)
	if pts.size() > 2:
		var k := _mouth_index(pts, c, r)
		pos2 = pts[k]
		var k2 := mini(k + 2, pts.size() - 1)
		var k0 := maxi(k - 2, 0)
		if pts[k2].distance_to(pts[k0]) > 0.01:
			dir = (pts[k2] - pts[k0]).normalized()
	var y := _floor_at(pos2.x, pos2.y)
	var half := _cave.tunnel_width * 0.5 - 0.2
	var acc := Acc.new(_mats)
	var h := minf(_cave.tunnel_height - 0.35, 2.7)
	for sx in [-1.0, 1.0]:
		acc.box(Vector3(sx * half, h * 0.5 - 0.1, 0.0), Vector3(0.3, h + 0.2, 0.3), WOOD)
		acc.beam(Vector3(sx * half, h - 0.7, 0.0), Vector3(sx * (half - 0.7), h, 0.0), 0.14, 0.14, WOOD_DARK)
	acc.box(Vector3(0.0, h - 0.05, 0.0), Vector3(half * 2.0 + 0.5, 0.26, 0.3), WOOD_DARK)
	acc.box(Vector3(0.0, h - 0.35, 0.0), Vector3(half * 2.0 - 0.3, 0.1, 0.2), WOOD)
	acc.boxes = [
		[Vector3(-half, h * 0.5, 0.0), Vector3(0.3, h, 0.3)],
		[Vector3(half, h * 0.5, 0.0), Vector3(0.3, h, 0.3)],
	]
	var yaw := atan2(dir.x, dir.y)  # local +Z along the tunnel
	var origin := Vector3(pos2.x, y + CaveBuilder.FLOOR_Y, pos2.y)
	_commit_prop(ENTRANCE_KIND, acc, Transform3D(Basis(Vector3.UP, yaw), origin))
	_cave.blocks[bi]["landmark_pos"] = origin + Vector3(0.0, 1.2, 0.0)


func _build_kind(kind: String, a: Acc, ceil_h: float) -> void:
	var rng := _rng
	match kind:
		"crates_rope":
			if not a.model("crate_lantern_b", 2.4, Transform3D.IDENTITY, AABB(Vector3(-1, 1.36, -1), Vector3(2, 1, 2))):
				a.box(Vector3(0, 0.45, 0), Vector3(1.0, 0.9, 1.0), WOOD)
				a.box(Vector3(0.05, 1.2, 0), Vector3(0.7, 0.6, 0.7), WOOD_DARK, Basis(Vector3.UP, 0.5))
				a.tor(Vector3(0.7, 0.06, 0.5), 0.25, 0.05, ROPE)
		"crate_barrel":
			if not a.model("crate_lantern_c", 1.9, Transform3D.IDENTITY, AABB(Vector3(-0.4, 0.71, -0.5), Vector3(0.75, 0.6, 1.0))):
				a.box(Vector3(-0.4, 0.4, 0), Vector3(0.9, 0.8, 0.9), WOOD)
				a.cyl(Vector3(0.6, 0.5, 0), 0.4, 0.4, 1.0, WOOD_DARK)
		"theodolite":
			if not a.model("camp/theodolite", 1.7, Transform3D.IDENTITY):
				for k in 3:
					var an := TAU * float(k) / 3.0
					a.rod(Vector3(cos(an) * 0.5, 0.0, sin(an) * 0.5), Vector3(0, 1.4, 0), 0.03, WOOD)
				a.box(Vector3(0, 1.5, 0), Vector3(0.3, 0.25, 0.3), METAL)
		"abandoned_camp":
			if not a.model("cot_c", 1.0, Transform3D(Basis.IDENTITY, Vector3(0, 0, -0.45))):
				a.box(Vector3(0, 0.3, -0.45), Vector3(2.0, 0.5, 0.74), Color(0.3, 0.4, 0.25))
			if not a.model("camp/stool", 0.55, Transform3D(Basis(Vector3.UP, 0.6), Vector3(-0.7, 0, 0.8))):
				a.cyl(Vector3(-0.7, 0.25, 0.8), 0.25, 0.25, 0.5, WOOD)
			if not a.model("camp/kettle", 0.4, Transform3D(Basis(Vector3.UP, 0.3), Vector3(0.85, 0, 0.75))):
				a.cyl(Vector3(0.85, 0.15, 0.75), 0.15, 0.2, 0.3, METAL)
			a.sph(Vector3(0.85, 0.04, 0.75), 0.4, STONE_DARK, Vector3(1, 0.12, 1))
		"tool_rack":
			if not a.model("camp/tool_rack", 2.0, Transform3D.IDENTITY):
				a.box(Vector3(0, 0.1, 0), Vector3(2.0, 0.1, 0.5), WOOD)
				for k in 4:
					a.rod(Vector3(-0.8 + 0.5 * k, 0.1, 0), Vector3(-0.7 + 0.5 * k, 1.9, -0.2), 0.03, WOOD)
		"radio_bags":
			if not a.model("camp/radio_crate", 1.2, Transform3D(Basis.IDENTITY, Vector3(-0.55, 0, -0.1))):
				a.box(Vector3(-0.55, 0.5, -0.1), Vector3(1.1, 1.0, 0.7), Color(0.3, 0.35, 0.3))
			if not a.model("camp/bags", 1.0, Transform3D(Basis(Vector3.UP, -0.3), Vector3(0.7, 0, 0.15))):
				a.sph(Vector3(0.7, 0.3, 0.15), 0.5, Color(0.5, 0.45, 0.3), Vector3(1.3, 0.6, 1.0))
			a.rod(Vector3(-0.95, 1.1, -0.3), Vector3(-0.85, 2.7, -0.3), 0.012, METAL)
			a.rod(Vector3(-1.1, 2.5, -0.3), Vector3(-0.6, 2.5, -0.3), 0.01, METAL)
		"table_book":
			if not a.model("camp_table", 0.95, Transform3D(Basis.IDENTITY, Vector3(0, 0, -0.1))):
				a.box(Vector3(0, 0.85, -0.1), Vector3(1.1, 0.1, 0.8), WOOD)
			if not a.model("camp_chair", 1.1, Transform3D(Basis(Vector3.UP, PI + 0.25), Vector3(0.2, 0, 0.95))):
				a.box(Vector3(0.2, 0.3, 0.95), Vector3(0.5, 0.6, 0.5), WOOD_DARK)
			a.model("book", 0.05, Transform3D(Basis(Vector3.UP, 0.4), Vector3(0.1, 0.95, -0.1)))
			a.box(Vector3(-0.75, 0.04, 0.5), Vector3(0.5, 0.08, 0.3), Color(0.8, 0.78, 0.65), Basis(Vector3.UP, 0.3))
			a.boxes = [[Vector3(0, 0.5, -0.1), Vector3(1.1, 1.0, 0.8)]]
		"cairn":
			var y := 0.0
			var rad := 0.72
			for k in 7:
				var jx := rng.randf_range(-0.07, 0.07)
				var jz := rng.randf_range(-0.07, 0.07)
				var g := rng.randf_range(0.0, 0.08)
				a.sph(Vector3(jx, y + rad * 0.45, jz), rad, Color(STONE.r + g, STONE.g + g, STONE.b + g), Vector3(1.0, 0.65, 0.9), Basis(Vector3.UP, rng.randf() * TAU), 7)
				y += rad * 0.8
				rad *= 0.82
			for k in 3:
				a.sph(Vector3(rng.randf_range(-0.9, 0.9), 0.1, rng.randf_range(0.2, 0.8)), 0.16, STONE_DARK, Vector3(1, 0.7, 1), Basis.IDENTITY, 6)
			a.boxes = [[Vector3(0, 1.1, 0), Vector3(1.0, 2.2, 1.0)]]
		"helmet_hooks":
			for sx in [-1.0, 1.0]:
				a.box(Vector3(sx * 1.05, 1.1, -0.1), Vector3(0.12, 2.2, 0.12), WOOD)
			a.box(Vector3(0, 1.45, -0.12), Vector3(2.2, 1.5, 0.06), WOOD_DARK)
			a.box(Vector3(0, 2.25, -0.1), Vector3(2.3, 0.1, 0.14), WOOD)
			var pts: Array[Vector3] = [Vector3(-0.65, 1.95, 0), Vector3(0.0, 1.95, 0), Vector3(0.65, 1.95, 0), Vector3(-0.35, 1.25, 0), Vector3(0.4, 1.25, 0)]
			for p in pts:
				a.rod(p + Vector3(0, 0, -0.1), p + Vector3(0, 0, 0.14), 0.02, METAL)
				var tilt := rng.randf_range(-0.2, 0.25)
				var hb := Basis(Vector3.RIGHT, tilt)
				var hc := p + Vector3(0, -0.2, 0.2)
				a.hemi(hc, 0.24, HELMET, hb)
				a.cyl(hc + hb * Vector3(0, -0.01, 0.03), 0.3, 0.3, 0.03, Color(0.38, 0.4, 0.41), hb, 12)
				a.box(hc + hb * Vector3(0, 0.0, 0.3), Vector3(0.22, 0.03, 0.14), Color(0.38, 0.4, 0.41), hb)
				a.box(hc + hb * Vector3(0, 0.2, 0.0), Vector3(0.04, 0.05, 0.4), Color(0.32, 0.34, 0.35), hb)
			a.boxes = [[Vector3(0, 1.1, -0.1), Vector3(2.3, 2.2, 0.3)]]
		"hanging_rope":
			var top := ceil_h + 0.3
			a.rod(Vector3(0, 0.45, 0), Vector3(0.04, top, 0.0), 0.035, ROPE)
			for k in 4:
				a.tor(Vector3(0.35, 0.05 + k * 0.08, 0.55), 0.4 - k * 0.04, 0.045, ROPE, Basis.IDENTITY, 14)
			a.rod(Vector3(0, 0.45, 0), Vector3(0.0, 0.1, 0.25), 0.035, ROPE)
			a.rod(Vector3(0.0, 0.1, 0.25), Vector3(0.0, 0.15, 0.6), 0.035, ROPE)
			a.no_col = true
		"fish_bones":
			var n := 14
			for k in n:
				var x := -1.5 + 2.6 * float(k) / float(n - 1)
				var z := 0.12 * sin(float(k) * 0.7)
				a.sph(Vector3(x, 0.08, z), 0.065, BONE, Vector3(1.0, 0.8, 1.0), Basis.IDENTITY, 6)
				if k >= 2 and k < n - 2:
					var rr := 0.62 - absf(float(k) - 7.0) * 0.045
					a.tor(Vector3(x, 0.05, z), rr, 0.022, BONE, Basis(Vector3.FORWARD, PI * 0.5), 10)
			a.sph(Vector3(1.4, 0.2, 0.1), 0.3, BONE, Vector3(1.2, 0.7, 0.8), Basis.IDENTITY, 8)
			a.cyl(Vector3(1.75, 0.12, 0.1), 0.0, 0.17, 0.4, BONE, Basis(Vector3.FORWARD, -PI * 0.5), 6)
			for sz in [-1.0, 1.0]:
				a.beam(Vector3(-1.5, 0.06, 0.0), Vector3(-1.95, 0.06, sz * 0.4), 0.05, 0.03, BONE)
			a.sph(Vector3(1.5, 0.3, 0.2), 0.05, Color(0.1, 0.1, 0.1))
			a.no_col = true
		"ladder":
			var bot := Vector3(0, 0, 0.55)
			var topv := Vector3(0, 3.1, -0.25)
			for sx in [-0.34, 0.34]:
				a.beam(bot + Vector3(sx, 0, 0), topv + Vector3(sx, 0, 0), 0.07, 0.05, WOOD)
			for k in 10:
				var f := (float(k) + 0.6) / 10.5
				var p := bot.lerp(topv, f)
				a.rod(p + Vector3(-0.34, 0, 0), p + Vector3(0.34, 0, 0), 0.025, WOOD_DARK)
			a.boxes = [[Vector3(0, 1.5, 0.15), Vector3(0.8, 3.0, 0.5)]]
		"minecart":
			var rust := Color(0.45, 0.28, 0.2)
			a.box(Vector3(0, 0.38, 0), Vector3(1.4, 0.06, 0.8), rust)
			for sz in [-0.4, 0.4]:
				a.box(Vector3(0, 0.6, sz), Vector3(1.4, 0.42, 0.05), rust)
			for sx in [-0.7, 0.7]:
				a.box(Vector3(sx, 0.6, 0), Vector3(0.05, 0.42, 0.8), rust)
			for wx in [-0.45, 0.45]:
				for wz in [-0.42, 0.42]:
					a.cyl(Vector3(wx, 0.19, wz), 0.19, 0.19, 0.05, METAL, Basis(Vector3.RIGHT, PI * 0.5), 10)
			for k in 5:
				a.sph(Vector3(rng.randf_range(-0.45, 0.45), 0.85, rng.randf_range(-0.2, 0.2)), 0.2, Color(0.2, 0.2, 0.22), Vector3(1, 0.8, 1), Basis.IDENTITY, 5)
			for sz in [-0.42, 0.42]:
				a.box(Vector3(0, 0.025, sz), Vector3(3.2, 0.05, 0.06), METAL)
			for k in 7:
				a.box(Vector3(-1.5 + 0.5 * k, 0.01, 0), Vector3(0.12, 0.03, 1.0), WOOD_DARK)
			a.boxes = [[Vector3(0, 0.5, 0), Vector3(1.5, 1.0, 0.9)]]
		"crystals":
			a.sph(Vector3(0, 0.12, 0), 0.8, STONE_DARK, Vector3(1.0, 0.25, 0.8), Basis.IDENTITY, 7)
			for k in 9:
				var an := rng.randf() * TAU
				var rd := rng.randf_range(0.0, 0.5)
				var ln := rng.randf_range(0.6, 1.9) * (1.0 - rd * 0.5)
				var lean := Basis(Vector3.UP, an) * Basis(Vector3.FORWARD, rng.randf_range(-0.35, 0.35)) * Basis(Vector3.RIGHT, rng.randf_range(-0.35, 0.35))
				var col := Color(0.55, 0.85, 0.95) if rng.randf() < 0.65 else Color(0.72, 0.58, 0.95)
				var rr := rng.randf_range(0.07, 0.14)
				var base := Vector3(cos(an) * rd, 0.1, sin(an) * rd * 0.7)
				a.cyl(base + lean * Vector3(0, ln * 0.35, 0), rr, rr * 1.15, ln * 0.7, col, lean, 6, 0.5)
				a.cyl(base + lean * Vector3(0, ln * 0.7 + ln * 0.15, 0), 0.0, rr, ln * 0.3, col, lean, 6, 0.5)
		"stalagmite_forest":
			for k in 12:
				var an := rng.randf() * TAU
				var rd := sqrt(rng.randf()) * 1.1
				var hh := rng.randf_range(0.5, 1.9)
				var rr := rng.randf_range(0.1, 0.32)
				var g := rng.randf_range(0.0, 0.1)
				a.cyl(Vector3(cos(an) * rd, hh * 0.5, sin(an) * rd * 0.8), 0.0, rr, hh, Color(0.3 + g, 0.27 + g, 0.24 + g), Basis.IDENTITY, 7)
			a.boxes = [[Vector3(0, 0.8, 0), Vector3(1.4, 1.6, 1.2)]]
		"white_column":
			var tall := ceil_h + 0.3
			var pale := Color(0.88, 0.87, 0.82)
			a.cyl(Vector3(0, 0.35, 0), 0.5, 0.85, 0.7, pale, Basis.IDENTITY, 10)
			a.cyl(Vector3(0, tall * 0.5, 0), 0.45, 0.5, tall - 1.0, pale, Basis.IDENTITY, 10)
			a.cyl(Vector3(0, tall - 0.4, 0), 0.8, 0.45, 0.8, pale, Basis.IDENTITY, 10)
			a.boxes = [[Vector3(0, 1.5, 0), Vector3(1.0, 3.0, 1.0)]]
		"firepit":
			a.cyl(Vector3(0, 0.015, 0), 0.62, 0.62, 0.03, Color(0.09, 0.08, 0.08), Basis.IDENTITY, 12)
			for k in 11:
				var an := TAU * float(k) / 11.0
				var g := rng.randf_range(0.0, 0.1)
				a.sph(Vector3(cos(an) * 0.75, 0.1, sin(an) * 0.75), 0.2, Color(STONE.r + g, STONE.g + g, STONE.b + g), Vector3(1, 0.65, 1), Basis(Vector3.UP, an), 6)
			for k in 6:
				var an := TAU * float(k) / 6.0 + 0.3
				a.rod(Vector3(cos(an) * 0.45, 0.05, sin(an) * 0.45), Vector3(-cos(an) * 0.1, 0.32, -sin(an) * 0.1), 0.035, Color(0.07, 0.05, 0.04))
			if not a.model("log_seat_a", 0.24, Transform3D(Basis.IDENTITY, Vector3(0, 0, 1.35))):
				a.cyl(Vector3(0, 0.12, 1.35), 0.12, 0.12, 1.3, WOOD, Basis(Vector3.FORWARD, PI * 0.5))
			if not a.model("log_seat_b", 0.24, Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(-1.4, 0, 0.1))):
				a.cyl(Vector3(-1.4, 0.12, 0.1), 0.12, 0.12, 1.2, WOOD, Basis(Vector3.RIGHT, PI * 0.5))
			a.boxes = [[Vector3(0, 0.15, 1.35), Vector3(1.4, 0.3, 0.45)], [Vector3(-1.4, 0.15, 0.1), Vector3(0.45, 0.3, 1.1)]]


# ------------------------------------------------------------------ wall paintings

## [min, max] distance of nearby rock anchors from the plane (p, n); max > 0 means rock bulges out.
func _protrusion(p: Vector3, n: Vector3, rad: float) -> Vector2:
	var lo := 0.0
	var hi := 0.0
	for wi: int in _near(_wall_grid, p.x, p.z, rad):
		var o: Array = _cave.walls[wi]
		var op := Vector3(float(o[0]), float(o[1]) + CaveBuilder.FLOOR_Y, float(o[2]))
		if op.distance_to(p) > rad:
			continue
		if Vector3(float(o[3]), float(o[4]), float(o[5])).dot(n) < 0.4:
			continue
		var d := (op - p).dot(n)
		lo = minf(lo, d)
		hi = maxf(hi, d)
	return Vector2(lo, hi)


func _paint_offset(p: Vector3, n: Vector3, rad: float) -> float:
	return clampf(_protrusion(p, n, rad).y + 0.07, 0.04, 0.45)


func _place_painting(bi: int, kind: String, c: Vector2, r: float, mouths: Array[Vector2], opp: Vector2) -> void:
	var big := kind == "big_letter" or kind == "shaft_number"
	var hlo := 1.2 if big else 0.9
	var hhi := 1.8 if big else 1.9
	var cands: Array = []
	for wi: int in _walls_by_block.get(bi, []):
		var w: Array = _cave.walls[wi]
		var h := float(w[1]) - float(w[7])
		if h < hlo or h > hhi or absf(float(w[4])) > 0.3:
			continue
		var v := Vector2(float(w[0]), float(w[2])) - c
		var l := v.length()
		if l < 0.5:
			continue
		var sc := (v / l).dot(opp) * 2.0 + _rng.randf() * 0.2
		cands.append([sc, wi])
	cands.sort_custom(func(x: Array, y: Array) -> bool: return float(x[0]) > float(y[0]))
	var best := -1
	var best_bad := INF
	var tested := 0
	for cd: Array in cands:
		var w: Array = _cave.walls[int(cd[1])]
		if not _corridor_ok(Vector2(float(w[0]), float(w[2])), c, mouths, 2.2):
			continue
		var wp := Vector3(float(w[0]), float(w[1]) + CaveBuilder.FLOOR_Y, float(w[2]))
		var pr := _protrusion(wp, Vector3(float(w[3]), float(w[4]), float(w[5])).normalized(), 1.5 if big else 1.0)
		var bad := (pr.y - pr.x) - 0.08 * float(cd[0])
		if bad < best_bad:
			best_bad = bad
			best = int(cd[1])
		tested += 1
		if tested > 60:
			break
	if best < 0 and not cands.is_empty():
		best = int((cands[0] as Array)[1])
	if best < 0:
		return  # no wall to paint on: landmark stays at the chamber centre
	var w: Array = _cave.walls[best]
	var p := Vector3(float(w[0]), float(w[1]) + CaveBuilder.FLOOR_Y, float(w[2]))
	var n := Vector3(float(w[3]), float(w[4]), float(w[5])).normalized()
	var rad := 1.5 if big else 1.0
	var off := _paint_offset(p, n, rad)
	_cave.blocks[bi]["landmark_pos"] = p + n * 0.5
	match kind:
		"ochre_hands":
			_add_quad(bi, "ochre", _paint_mat("ochre", func() -> Texture2D: return _tex_ochre()), p + n * off, n, 2.4, 1.5, 0.0)
		"petroglyph":
			_add_quad(bi, "petro", _paint_mat("petro", func() -> Texture2D: return _tex_petro()), p + n * off, n, 1.9, 1.3, 0.0)
		"big_letter":
			var ch := LETTERS[_rng.randi() % LETTERS.length()]
			_add_quad(bi, "letter" + ch, _paint_mat("letter" + ch, func() -> Texture2D: return _tex_big(ch, Color(0.78, 0.2, 0.1, 0.96))), p + n * off, n, 1.9, 2.5, 0.0)
		"shaft_number":
			var num := str(_rng.randi_range(1, 12))
			var wq := 1.35 * num.length() + 0.2
			_add_quad(bi, "num" + num, _paint_mat("num" + num, func() -> Texture2D: return _tex_big(num, Color(0.95, 0.78, 0.15, 0.96))), p + n * off, n, wq, 2.5, 0.0)
		"moss":
			var want := _rng.randi_range(3, 5)
			var used: Array[Vector3] = []
			var mat := _paint_mat("moss", func() -> Texture2D: return _tex_moss())
			var pool: Array = (_walls_by_block.get(bi, []) as Array).duplicate()
			CaveBuilder._shuffle(pool, _rng)
			for wi: int in pool:
				if used.size() >= want:
					break
				var o: Array = _cave.walls[wi]
				var op := Vector3(float(o[0]), float(o[1]) + CaveBuilder.FLOOR_Y, float(o[2]))
				var on := Vector3(float(o[3]), float(o[4]), float(o[5])).normalized()
				var oh := float(o[1]) - float(o[7])
				if op.distance_to(p) > 3.0 or on.dot(n) < 0.8 or oh < 0.6 or oh > 2.0:
					continue
				var far := true
				for u in used:
					if u.distance_to(op) < 1.0:
						far = false
						break
				if not far:
					continue
				used.append(op)
				_add_quad(bi, "moss", mat, op + on * (_paint_offset(op, on, 0.8) + 0.01 * used.size()), on, _rng.randf_range(0.9, 1.5), _rng.randf_range(0.8, 1.3), _rng.randf() * TAU)


func _paint_mat(key: String, maker: Callable) -> Material:
	if not _tex_cache.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_texture = maker.call()
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		m.roughness = 1.0
		m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		_tex_cache[key] = m
	return _tex_cache[key]


## Quad facing n at c (world), width w, height h; roll turns it around n. The real mesh is made in
## _fit_and_flush(): a grid whose vertices hug the rock surface (raycast), so paint never sinks in.
func _add_quad(bi: int, key: String, mat: Material, c: Vector3, n: Vector3, w: float, h: float, roll: float) -> void:
	_specs.append({"bi": bi, "key": key, "mat": mat, "c": c, "n": n, "w": w, "h": h, "roll": roll})


func _fit_and_flush() -> void:
	await get_tree().physics_frame
	await get_tree().physics_frame
	if not is_inside_tree():
		return
	var space := get_world_3d().direct_space_state
	for sp: Dictionary in _specs:
		_emit_quad(space, sp)
	_specs.clear()
	_flush_quads()
	fitted.emit()


func _emit_quad(space: PhysicsDirectSpaceState3D, sp: Dictionary) -> void:
	var bi: int = sp["bi"]
	var key: String = sp["key"]
	if not _quads.has(bi):
		_quads[bi] = {}
	var d: Dictionary = _quads[bi]
	if not d.has(key):
		d[key] = {"mat": sp["mat"], "v": PackedVector3Array(), "n": PackedVector3Array(), "uv": PackedVector2Array()}
	var e: Dictionary = d[key]
	var n: Vector3 = sp["n"]
	var c: Vector3 = sp["c"]
	var w: float = sp["w"]
	var h: float = sp["h"]
	var up := Vector3.UP
	if absf(n.dot(up)) > 0.95:
		up = Vector3.FORWARD
	var rt := up.cross(n).normalized()
	var u := n.cross(rt).normalized()
	var roll: float = sp["roll"]
	if roll != 0.0:
		var rb := Basis(n, roll)
		rt = rb * rt
		u = rb * u
	var cells := 10 if maxf(w, h) > 1.5 else (6 if maxf(w, h) > 1.0 else 4)
	var grid: Array[Vector3] = []
	for iy in cells + 1:
		for ix in cells + 1:
			var pos := c + rt * ((float(ix) / cells - 0.5) * w) + u * ((0.5 - float(iy) / cells) * h)
			var q := PhysicsRayQueryParameters3D.create(pos + n * 0.6, pos - n * 0.4, CaveBuilder.FLOOR_RAY_MASK)
			var hit := space.intersect_ray(q)
			if hit.is_empty():
				grid.append(pos)
			else:
				grid.append((hit["position"] as Vector3) + n * 0.025)
	var v: PackedVector3Array = e["v"]
	var nn: PackedVector3Array = e["n"]
	var uv: PackedVector2Array = e["uv"]
	var stride := cells + 1
	for iy in cells:
		for ix in cells:
			var tl := iy * stride + ix
			var tr := tl + 1
			var bl := tl + stride
			var br := bl + 1
			for idx in [tl, tr, br, tl, br, bl]:
				var gx: int = idx % stride
				var gy: int = idx / stride
				v.append(grid[idx])
				nn.append(n)
				uv.append(Vector2(float(gx) / cells, float(gy) / cells))
	e["v"] = v
	e["n"] = nn
	e["uv"] = uv


func _flush_quads() -> void:
	var blocks_k: Array = _quads.keys()
	blocks_k.sort()
	for bi: int in blocks_k:
		var am := ArrayMesh.new()
		var d: Dictionary = _quads[bi]
		var keys: Array = d.keys()
		keys.sort()
		for k in keys:
			var e: Dictionary = d[k]
			var arr := []
			arr.resize(Mesh.ARRAY_MAX)
			arr[Mesh.ARRAY_VERTEX] = e["v"]
			arr[Mesh.ARRAY_NORMAL] = e["n"]
			arr[Mesh.ARRAY_TEX_UV] = e["uv"]
			am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
			am.surface_set_material(am.get_surface_count() - 1, e["mat"])
		var mi := MeshInstance3D.new()
		mi.name = "Paint_%d" % bi
		mi.mesh = am
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)


# ------------------------------------------------------------------ tunnels

func _pos_at(pts: PackedVector2Array, s: float) -> Vector2:
	var acc := 0.0
	for k in pts.size() - 1:
		var seg := pts[k].distance_to(pts[k + 1])
		if acc + seg >= s or k == pts.size() - 2:
			return pts[k].lerp(pts[k + 1], clampf((s - acc) / maxf(seg, 0.001), 0.0, 1.0))
		acc += seg
	return pts[0]


func _dist_path(pts: PackedVector2Array, p: Vector2) -> float:
	var best := INF
	for k in pts.size() - 1:
		best = minf(best, Geometry2D.get_closest_point_to_segment(p, pts[k], pts[k + 1]).distance_to(p))
	return best


func _do_tunnels() -> void:
	var deck: Array[String] = []
	for i in range(1, 13):
		deck.append(str(i))
	for k in LETTERS.length():
		deck.append(LETTERS[k])
	deck.append_array(SYMBOLS)
	CaveBuilder._shuffle(deck, _rng)
	var tids: Array[int] = []
	for bi in _cave.blocks.size():
		if _cave.blocks[bi]["kind"] == "tunnel":
			tids.append(bi)
	var with_item: Array[int] = tids.duplicate()
	CaveBuilder._shuffle(with_item, _rng)
	with_item = with_item.slice(0, (tids.size() + 1) / 2)
	for t in tids:
		var token: String = deck.pop_back()
		_cave.blocks[t]["landmark"] = "sign:" + token
		_place_signs(t, token)
	for t in tids:
		if with_item.has(t):
			_place_item(t)


func _place_signs(t: int, token: String) -> void:
	var key: String = _cave.blocks[t]["id"]
	var ids := key.split("|")
	var pts: PackedVector2Array = _cave.tunnel_paths[key]
	var rev := PackedVector2Array()
	for k in range(pts.size() - 1, -1, -1):
		rev.append(pts[k])
	var total := 0.0
	for k in pts.size() - 1:
		total += pts[k].distance_to(pts[k + 1])
	var tex_key := "sign" + token
	var info := _sign_info(token)
	var mat := _paint_mat(tex_key, func() -> Texture2D: return _tex_sign(token))
	var first := true
	for e in 2:
		var path := pts if e == 0 else rev
		var ch: Dictionary = _cave.chambers[ids[e]]
		var cc: Vector2 = ch["local"]
		var k_m := _mouth_index(path, cc, float(ch["radius"]))
		var arc := 0.0
		for k in k_m:
			arc += path[k].distance_to(path[k + 1])
		var s := minf(arc + 2.0, total * 0.45)
		var pos := _pos_at(path, s)
		var tan := (_pos_at(path, s + 0.9) - _pos_at(path, maxf(s - 0.9, 0.0))).normalized()
		if tan.length() < 0.1:
			tan = Vector2(0.0, 1.0)
		var right := Vector2(-tan.y, tan.x)
		var tgt := pos + right * (_cave.tunnel_width * 0.5)
		var best := -1
		var best_sc := INF
		for wi: int in _near(_wall_grid, tgt.x, tgt.y, 3.0):
			var w: Array = _cave.walls[wi]
			var nh := Vector2(float(w[3]), float(w[5]))
			var face := nh.dot(-right)
			var h := float(w[1]) - float(w[7])
			if face < 0.45 or h < 0.9 or h > 2.1:
				continue
			var wp := Vector2(float(w[0]), float(w[2]))
			var sc := wp.distance_to(tgt) + absf(h - 1.6) * 0.8 + (1.0 - face) * 1.5 + absf((wp - pos).dot(tan)) * 0.6
			if sc < best_sc:
				best_sc = sc
				best = wi
		if best < 0:
			if first:
				_cave.blocks[t]["landmark_pos"] = Vector3(pos.x, _floor_at(pos.x, pos.y) + CaveBuilder.FLOOR_Y, pos.y)
				first = false
			continue
		var w: Array = _cave.walls[best]
		var p := Vector3(float(w[0]), float(w[1]) + CaveBuilder.FLOOR_Y, float(w[2]))
		var n := Vector3(float(w[3]), float(w[4]), float(w[5])).normalized()
		_add_quad(t, tex_key, mat, p + n * _paint_offset(p, n, 0.7), n, float(info[0]), float(info[1]), 0.0)
		if first:
			_cave.blocks[t]["landmark_pos"] = p + n * 0.4
			first = false


func _sign_glyphs(token: String) -> Array[String]:
	var out: Array[String] = []
	if token.begins_with("sym_") or token.length() == 1:
		out.append(token)
	else:
		for k in token.length():
			out.append(token[k])
	return out


## [quad width, quad height] in metres.
func _sign_info(token: String) -> Array:
	return [0.66 * _sign_glyphs(token).size() + 0.14, 0.82]


func _place_item(t: int) -> void:
	var key: String = _cave.blocks[t]["id"]
	var pts: PackedVector2Array = _cave.tunnel_paths[key]
	var mid: Vector3 = _cave.blocks[t]["center"]
	var cands: Array[int] = []
	for fi: int in _floors_by_block.get(t, []):
		var f: Array = _cave.floors[fi]
		var tt := float(f[3])
		if tt < 0.5 or tt > 1.3:
			continue
		var p := Vector2(float(f[0]), float(f[2]))
		if p.distance_to(Vector2(mid.x, mid.z)) > 5.0 or _dist_path(pts, p) < 0.9:
			continue
		cands.append(fi)
	if cands.is_empty():
		return
	var f: Array = _cave.floors[cands[_rng.randi() % cands.size()]]
	var a := Acc.new(_mats)
	var which := _rng.randi() % 4
	match which:
		0:
			for k in 3:
				a.tor(Vector3(0, 0.04 + k * 0.07, 0), 0.26 - k * 0.03, 0.04, ROPE, Basis.IDENTITY, 12)
			a.rod(Vector3(0.2, 0.05, 0.1), Vector3(0.55, 0.03, 0.3), 0.035, ROPE)
		1:
			a.rod(Vector3(-0.4, 0.03, 0), Vector3(0.4, 0.04, 0.05), 0.025, WOOD)
			a.box(Vector3(-0.4, 0.05, 0), Vector3(0.05, 0.05, 0.4), METAL)
			a.rod(Vector3(-0.4, 0.05, -0.2), Vector3(-0.4, 0.05, 0.22), 0.03, METAL)
		2:
			a.rod(Vector3(-0.3, 0.04, 0), Vector3(0.3, 0.04, 0.05), 0.04, BONE)
			for sx in [-0.3, 0.3]:
				a.sph(Vector3(sx, 0.05, sx * 0.17 + 0.0), 0.07, BONE, Vector3.ONE, Basis.IDENTITY, 6)
				a.sph(Vector3(sx, 0.05, sx * 0.17 + 0.07), 0.06, BONE, Vector3.ONE, Basis.IDENTITY, 6)
		3:
			a.cyl(Vector3(0, 0.38, 0), 0.28, 0.28, 0.76, WOOD_DARK, Basis.IDENTITY, 10)
			a.cyl(Vector3(0, 0.25, 0), 0.3, 0.3, 0.05, METAL, Basis.IDENTITY, 10)
			a.cyl(Vector3(0, 0.55, 0), 0.3, 0.3, 0.05, METAL, Basis.IDENTITY, 10)
			a.cyl(Vector3(0, 0.755, 0), 0.22, 0.22, 0.02, Color(0.06, 0.05, 0.04), Basis.IDENTITY, 10)
	var origin := Vector3(float(f[0]), float(f[1]) + CaveBuilder.FLOOR_Y, float(f[2]))
	var mi := MeshInstance3D.new()
	mi.name = "Item_%d" % t
	mi.mesh = a.commit()
	mi.transform = Transform3D(Basis(Vector3.UP, _rng.randf() * TAU), origin)
	add_child(mi)


# ------------------------------------------------------------------ textures

func _blank(w: int, h: int, col: Color) -> Image:
	var img := Image.create_empty(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(col.r, col.g, col.b, 0.0))
	return img


func _stamp(img: Image, p: Vector2, b: int, col: Color) -> void:
	var x := int(p.x)
	var y := int(p.y)
	img.fill_rect(Rect2i(x - b, y - int(b * 0.6), b * 2 + 1, int(b * 1.2) + 1), col)
	img.fill_rect(Rect2i(x - int(b * 0.6), y - b, int(b * 1.2) + 1, b * 2 + 1), col)


func _paint(img: Image, strokes: Array, rect: Rect2, brush: int, col: Color, jitter: float) -> void:
	for s: PackedVector2Array in strokes:
		for k in s.size() - 1:
			var a := rect.position + s[k] * rect.size
			var b := rect.position + s[k + 1] * rect.size
			var steps := maxi(1, ceili(a.distance_to(b) / maxf(1.0, brush * 0.5)))
			for i in steps + 1:
				var p := a.lerp(b, float(i) / float(steps))
				if jitter > 0.0:
					p += Vector2(_rng.randf_range(-jitter, jitter), _rng.randf_range(-jitter, jitter))
				_stamp(img, p, brush, col)


func _erode(img: Image, n: int, maxsz: int, col: Color) -> void:
	var clear := Color(col.r, col.g, col.b, 0.0)
	for i in n:
		var sz := _rng.randi_range(1, maxsz)
		img.fill_rect(Rect2i(_rng.randi() % img.get_width(), _rng.randi() % img.get_height(), sz, sz), clear)


func _to_tex(img: Image) -> Texture2D:
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


func _tex_sign(token: String) -> Texture2D:
	var gl := _sign_glyphs(token)
	var n := gl.size()
	var img := _blank(96 * n + 16, 112, PAINT_WHITE)
	for i in n:
		_paint(img, glyph_strokes(gl[i]), Rect2(14.0 + 96.0 * i, 14.0, 74.0, 84.0), 5, PAINT_WHITE, 0.8)
	_erode(img, 40, 4, PAINT_WHITE)
	return _to_tex(img)


func _tex_big(token: String, col: Color) -> Texture2D:
	var gl := _sign_glyphs(token)
	var n := gl.size()
	var img := _blank(192 * n + 24, 256, col)
	for i in n:
		_paint(img, glyph_strokes(gl[i]), Rect2(30.0 + 192.0 * i, 26.0, 132.0, 204.0), 12, col, 2.0)
	_erode(img, 90, 8, col)
	return _to_tex(img)


func _hand(img: Image, c: Vector2, s: float, rot: float, mirror: bool, col: Color) -> void:
	var mx := -1.0 if mirror else 1.0
	var b := maxi(2, int(3.5 * s))
	for ix in range(-16, 17, 3):
		for iy in range(-18, 19, 3):
			if pow(float(ix) / 16.0, 2.0) + pow(float(iy) / 18.0, 2.0) <= 1.0:
				_stamp(img, c + Vector2(ix * mx * s, iy * s).rotated(rot), b, col)
	var bases := [-11.0, -4.0, 3.0, 10.0]
	var lens := [36.0, 46.0, 44.0, 34.0]
	for k in 4:
		var a := Vector2(float(bases[k]) * mx * s, -14.0 * s)
		var z := a + Vector2((float(bases[k]) * 0.35) * mx * s, -float(lens[k]) * s)
		_paint(img, [PackedVector2Array([c + a.rotated(rot), c + z.rotated(rot)])], Rect2(0, 0, 1, 1), maxi(2, int(2.6 * s)), col, 0.0)
	var ta := Vector2(-14.0 * mx * s, 0.0)
	var tz := Vector2(-36.0 * mx * s, -20.0 * s)
	_paint(img, [PackedVector2Array([c + ta.rotated(rot), c + tz.rotated(rot)])], Rect2(0, 0, 1, 1), maxi(2, int(3.0 * s)), col, 0.0)


func _tex_ochre() -> Texture2D:
	var col := Color(0.62, 0.17, 0.08, 0.95)
	var img := _blank(256, 160, col)
	var spots := [[Vector2(52, 84), 1.0, -0.2, false], [Vector2(118, 66), 0.9, 0.15, true], [Vector2(182, 92), 1.05, 0.1, false], [Vector2(88, 130), 0.7, -0.4, true], [Vector2(214, 44), 0.65, 0.4, true]]
	for sp: Array in spots:
		_hand(img, sp[0], float(sp[1]), float(sp[2]), bool(sp[3]), col)
	for k in 7:
		_stamp(img, Vector2(20 + k * 14, 150.0 + _rng.randf_range(-3, 3)), 3, col)
	_erode(img, 120, 5, col)
	return _to_tex(img)


func _tex_petro() -> Texture2D:
	var col := Color(0.86, 0.8, 0.66, 0.95)
	var img := _blank(192, 128, col)
	var body := PackedVector2Array()
	for i in 25:
		var a := TAU * float(i) / 24.0
		body.append(Vector2(0.34 + cos(a) * 0.27, 0.42 + sin(a) * 0.17))
	var tail := PackedVector2Array([Vector2(0.58, 0.42), Vector2(0.72, 0.24), Vector2(0.72, 0.6), Vector2(0.58, 0.42)])
	var fin := PackedVector2Array([Vector2(0.28, 0.26), Vector2(0.4, 0.1), Vector2(0.46, 0.27)])
	var eye := PackedVector2Array([Vector2(0.14, 0.38), Vector2(0.15, 0.4)])
	var tooth := PackedVector2Array([Vector2(0.78, 0.58), Vector2(0.9, 0.58), Vector2(0.84, 0.92), Vector2(0.78, 0.58)])
	var root := PackedVector2Array([Vector2(0.8, 0.72), Vector2(0.82, 0.68), Vector2(0.86, 0.72), Vector2(0.88, 0.68)])
	var ribs: Array = []
	for k in 4:
		var x := 0.26 + 0.07 * k
		ribs.append(PackedVector2Array([Vector2(x, 0.3), Vector2(x + 0.02, 0.54)]))
	_paint(img, [body, tail, fin, eye, tooth, root] + ribs, Rect2(0, 0, 192, 128), 2, col, 0.5)
	_erode(img, 60, 3, col)
	return _to_tex(img)


func _tex_moss() -> Texture2D:
	var noise := FastNoiseLite.new()
	noise.seed = _rng.randi()
	noise.frequency = 0.07
	var img := Image.create_empty(64, 64, false, Image.FORMAT_RGBA8)
	for y in 64:
		for x in 64:
			var u := float(x) / 31.5 - 1.0
			var v := float(y) / 31.5 - 1.0
			var nz := noise.get_noise_2d(x, y) * 0.5 + 0.5
			var a := clampf((1.0 - (u * u + v * v)) * 1.7 + (nz - 0.5) * 1.5, 0.0, 1.0)
			a = smoothstep(0.2, 0.65, a)
			img.set_pixel(x, y, Color(0.11 + 0.12 * nz, 0.24 + 0.2 * nz, 0.07, a * 0.9))
	return _to_tex(img)

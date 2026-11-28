class_name CaveSdf
extends RefCounted
## Procedural cave volume built from data/cave_graph.json. Used by tools/bake_cave.gd (offline)
## and, for the static helpers, at runtime (tunnel paths, dig spot positions).
## Coordinates: x/z in cave-local metres, y relative to the cave floor level (CaveBuilder.FLOOR_Y).
## Field convention: v > 0 is air, v < 0 is rock.

const CELL := 0.4
const Y_MIN := -2.0
const Y_MAX := 9.0
const SMIN_K := 1.6
const LAKE_DEPTH := 0.7
const WATER_LEVEL := -0.2
const WALL_W_MAX := 3.2
const COL_ACTIVE_S := 3.5

var tunnel_width: float = 3.0
var tunnel_height: float = 3.0
var chambers: Array[Dictionary] = []  # {id, c: Vector2, ax, ay, ang, h, lake, r}
var tunnels: Array[Dictionary] = []  # {key, a: int, b: int, pts: PackedVector2Array}

# Grid.
var x0: float = 0.0
var z0: float = 0.0
var nx: int = 0
var ny: int = 0
var nz: int = 0
var ncol: int = 0

# 2D node fields (size ncol).
var S: PackedFloat32Array  # union footprint signed distance, < 0 inside
var HL: PackedFloat32Array  # local ceiling height
var DEP: PackedFloat32Array  # lake depression depth
var TS: PackedFloat32Array  # tunnel-only footprint signed distance
var FL: PackedFloat32Array  # floor height
var ACT: PackedByteArray  # column has air potential
# 3D field (size ncol * ny), index = y * ncol + z * nx + x.
var V: PackedFloat32Array

var _nA := FastNoiseLite.new()
var _nB := FastNoiseLite.new()
var _nC := FastNoiseLite.new()
var _w1 := FastNoiseLite.new()
var _w2 := FastNoiseLite.new()
var _b1 := FastNoiseLite.new()
var _b2 := FastNoiseLite.new()
var _tn := FastNoiseLite.new()


static func tunnel_path(pa: Vector2, pb: Vector2, key: String) -> PackedVector2Array:
	var d := pb - pa
	var length := d.length()
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("megadig_tunnel_" + key)
	var perp := Vector2(-d.y, d.x).normalized()
	var c1 := pa + d * 0.33 + perp * length * rng.randf_range(-0.1, 0.1)
	var c2 := pa + d * 0.66 + perp * length * rng.randf_range(-0.1, 0.1)
	var n := maxi(4, int(length / 1.5))
	var pts := PackedVector2Array()
	for i in n + 1:
		var t := float(i) / float(n)
		var u := 1.0 - t
		pts.append(pa * (u * u * u) + c1 * (3.0 * u * u * t) + c2 * (3.0 * u * t * t) + pb * (t * t * t))
	return pts


static func spot_xz(index: int, chamber_id: String, center: Vector2, radius: float) -> Vector2:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("megadig_spot_%d_%s" % [index, chamber_id])
	var r := radius * rng.randf_range(0.25, 0.6)
	var a := rng.randf() * TAU
	return center + Vector2(cos(a), sin(a)) * r


func setup(data: Dictionary) -> void:
	var mpp := float(data["meters_per_px"])
	var origin: Array = data["origin_px"]
	tunnel_width = float(data.get("tunnel_width_m", 3.0))
	tunnel_height = float(data.get("tunnel_height_m", 3.0))
	_setup_noise(_nA, 11, 1.0)
	_setup_noise(_nB, 12, 1.0)
	_setup_noise(_nC, 13, 1.0)
	_setup_noise(_w1, 21, 1.0)
	_setup_noise(_w2, 22, 1.0)
	_setup_noise(_b1, 31, 1.0)
	_setup_noise(_b2, 32, 1.0)
	_setup_noise(_tn, 41, 1.0)

	var minp := Vector2(INF, INF)
	var maxp := Vector2(-INF, -INF)
	var index: Dictionary = {}
	for cd: Dictionary in data["chambers"]:
		var px: Array = cd["px"]
		var local := Vector2((float(px[0]) - float(origin[0])) * mpp, (float(px[1]) - float(origin[1])) * mpp)
		var r := float(cd["radius_m"])
		var id := str(cd["id"])
		var rng := RandomNumberGenerator.new()
		rng.seed = hash("megadig_chamber_" + id)
		var ch := {
			"id": id, "c": local, "r": r, "lake": bool(cd["lake"]),
			"ax": r * rng.randf_range(1.05, 1.3), "ay": r * rng.randf_range(0.95, 1.1),
			"ang": rng.randf_range(0.0, PI),
			"h": clampf(3.8 + r * 0.45 + rng.randf_range(-0.3, 0.9), 4.3, 7.0),
		}
		index[id] = chambers.size()
		chambers.append(ch)
		minp = minp.min(local - Vector2(r, r) * 1.5)
		maxp = maxp.max(local + Vector2(r, r) * 1.5)
	for t: Array in data["tunnels"]:
		var ia: int = index[str(t[0])]
		var ib: int = index[str(t[1])]
		var key := "%s|%s" % [str(t[0]), str(t[1])]
		tunnels.append({
			"key": key, "a": ia, "b": ib,
			"pts": CaveSdf.tunnel_path(chambers[ia]["c"], chambers[ib]["c"], key),
		})
	var margin := 7.0
	x0 = floorf((minp.x - margin) / CELL) * CELL
	z0 = floorf((minp.y - margin) / CELL) * CELL
	nx = int(ceilf((maxp.x + margin - x0) / CELL)) + 1
	nz = int(ceilf((maxp.y + margin - z0) / CELL)) + 1
	ny = int(roundf((Y_MAX - Y_MIN) / CELL)) + 1
	ncol = nx * nz


func _setup_noise(n: FastNoiseLite, seed_v: int, freq: float) -> void:
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.seed = seed_v
	n.frequency = freq


func node_pos(cx: int, cz: int) -> Vector2:
	return Vector2(x0 + cx * CELL, z0 + cz * CELL)


func col_at(x: float, z: float) -> int:
	var cx := clampi(int(roundf((x - x0) / CELL)), 0, nx - 1)
	var cz := clampi(int(roundf((z - z0) / CELL)), 0, nz - 1)
	return cz * nx + cx


## Tunnel radius / height profile at fraction u along tunnel key.
func _tunnel_r(u: float, length: float, seed_off: float) -> float:
	return tunnel_width * 0.5 * (1.0 + 0.3 * clampf(_tn.get_noise_2d(u * length * 0.14, seed_off) * 1.6, -1.0, 1.0))


func _tunnel_h(u: float, length: float, seed_off: float) -> float:
	return tunnel_height * 1.15 + 0.5 * clampf(_tn.get_noise_2d(u * length * 0.1 + 50.0, seed_off) * 1.6, -1.0, 1.0)


func _merge(i: int, sp: float, hp: float) -> void:
	var s := S[i]
	if s > 50.0:
		S[i] = sp
		HL[i] = hp
		return
	var h := clampf(0.5 + 0.5 * (s - sp) / SMIN_K, 0.0, 1.0)
	S[i] = lerpf(s, sp, h) - SMIN_K * h * (1.0 - h)
	HL[i] = lerpf(HL[i], hp, h)


func rasterize_2d() -> void:
	S = PackedFloat32Array()
	S.resize(ncol)
	S.fill(99.0)
	HL = PackedFloat32Array()
	HL.resize(ncol)
	HL.fill(3.0)
	DEP = PackedFloat32Array()
	DEP.resize(ncol)
	TS = PackedFloat32Array()
	TS.resize(ncol)
	TS.fill(99.0)

	for ch in chambers:
		var c: Vector2 = ch["c"]
		var ax: float = ch["ax"]
		var ay: float = ch["ay"]
		var r: float = ch["r"]
		var ang: float = ch["ang"]
		var ext := maxf(ax, ay) + SMIN_K + 3.0
		var i0 := clampi(int((c.x - ext - x0) / CELL), 0, nx - 1)
		var i1 := clampi(int((c.x + ext - x0) / CELL) + 1, 0, nx - 1)
		var j0 := clampi(int((c.y - ext - z0) / CELL), 0, nz - 1)
		var j1 := clampi(int((c.y + ext - z0) / CELL) + 1, 0, nz - 1)
		var mn := minf(ax, ay)
		for j in range(j0, j1 + 1):
			for i in range(i0, i1 + 1):
				var p := node_pos(i, j) - c
				var q := p.rotated(-ang)
				var e := Vector2(q.x / ax, q.y / ay)
				var sp := (e.length() - 1.0) * mn
				var idx := j * nx + i
				_merge(idx, sp, float(ch["h"]))
				if bool(ch["lake"]):
					var dist := p.length()
					var dep := LAKE_DEPTH * (1.0 - smoothstep(0.3 * r, 0.85 * r, dist))
					DEP[idx] = maxf(DEP[idx], dep)

	var tmp_s := PackedFloat32Array()
	tmp_s.resize(ncol)
	var tmp_h := PackedFloat32Array()
	tmp_h.resize(ncol)
	var tun_i := 0
	for tn in tunnels:
		tun_i += 1
		var pts: PackedVector2Array = tn["pts"]
		var length := 0.0
		for k in pts.size() - 1:
			length += pts[k].distance_to(pts[k + 1])
		var seed_off := float(tun_i) * 7.3
		var mn := Vector2(INF, INF)
		var mx := Vector2(-INF, -INF)
		for p in pts:
			mn = mn.min(p)
			mx = mx.max(p)
		var ext := tunnel_width + SMIN_K + 3.0
		var i0 := clampi(int((mn.x - ext - x0) / CELL), 0, nx - 1)
		var i1 := clampi(int((mx.x + ext - x0) / CELL) + 1, 0, nx - 1)
		var j0 := clampi(int((mn.y - ext - z0) / CELL), 0, nz - 1)
		var j1 := clampi(int((mx.y + ext - z0) / CELL) + 1, 0, nz - 1)
		for j in range(j0, j1 + 1):
			for i in range(i0, i1 + 1):
				tmp_s[j * nx + i] = 99.0
		var seg_n := pts.size() - 1
		for k in seg_n:
			var a := pts[k]
			var b := pts[k + 1]
			var u0 := float(k) / float(seg_n)
			var u1 := float(k + 1) / float(seg_n)
			var ra := _tunnel_r(u0, length, seed_off)
			var rb := _tunnel_r(u1, length, seed_off)
			var ha := _tunnel_h(u0, length, seed_off)
			var hb := _tunnel_h(u1, length, seed_off)
			var e2 := maxf(ra, rb) + 1.0
			var si0 := clampi(int((minf(a.x, b.x) - e2 - x0) / CELL), 0, nx - 1)
			var si1 := clampi(int((maxf(a.x, b.x) + e2 - x0) / CELL) + 1, 0, nx - 1)
			var sj0 := clampi(int((minf(a.y, b.y) - e2 - z0) / CELL), 0, nz - 1)
			var sj1 := clampi(int((maxf(a.y, b.y) + e2 - z0) / CELL) + 1, 0, nz - 1)
			var ab := b - a
			var ab2 := ab.length_squared()
			for j in range(sj0, sj1 + 1):
				for i in range(si0, si1 + 1):
					var p := node_pos(i, j)
					var h := clampf((p - a).dot(ab) / ab2, 0.0, 1.0)
					var d := p.distance_to(a + ab * h)
					var sp := d - lerpf(ra, rb, h)
					var idx := j * nx + i
					if sp < tmp_s[idx]:
						tmp_s[idx] = sp
						tmp_h[idx] = lerpf(ha, hb, h)
		for j in range(j0, j1 + 1):
			for i in range(i0, i1 + 1):
				var idx := j * nx + i
				if tmp_s[idx] < 50.0:
					TS[idx] = minf(TS[idx], tmp_s[idx])
					_merge(idx, tmp_s[idx], tmp_h[idx])

	# Wall outline noise and the derived floor.
	FL = PackedFloat32Array()
	FL.resize(ncol)
	ACT = PackedByteArray()
	ACT.resize(ncol)
	for j in nz:
		for i in nx:
			var idx := j * nx + i
			if S[idx] > 8.0:
				continue
			var p := node_pos(i, j)
			S[idx] += 0.45 * _w1.get_noise_2d(p.x * 0.2, p.y * 0.2) + 0.2 * _w2.get_noise_2d(p.x * 0.55, p.y * 0.55)
			if S[idx] > COL_ACTIVE_S:
				continue
			ACT[idx] = 1
			var t := -S[idx]
			var lift := 0.7 * pow(1.0 - clampf(t / 1.6, 0.0, 1.0), 2.0)
			var bump := 0.1 * _b1.get_noise_2d(p.x * 0.9, p.y * 0.9) + 0.2 * _b2.get_noise_2d(p.x * 0.22, p.y * 0.22)
			FL[idx] = bump + lift - DEP[idx]


static func wall_w(h: float) -> float:
	return minf(0.55 * h, WALL_W_MAX)


## Ceiling height above the origin for footprint depth t (negative = outside).
static func profile(t: float, h: float) -> float:
	if t <= 0.0:
		return t * 1.5
	var w := wall_w(h)
	var u := minf(t / w, 1.0)
	var p := pow(1.0 - (1.0 - u) * (1.0 - u), 0.45)
	return h * p + 0.9 * smoothstep(w, w + 3.5, t)


func build_volume() -> void:
	V = PackedFloat32Array()
	V.resize(ncol * ny)
	V.fill(-1.0)
	for cz in nz:
		for cx in nx:
			var c := cz * nx + cx
			if ACT[c] == 0:
				continue
			var t := -S[c]
			var hl := HL[c]
			var fl := FL[c]
			var wx := x0 + cx * CELL
			var wz := z0 + cz * CELL
			for cy in ny:
				var y := Y_MIN + cy * CELL
				var v: float
				if y < fl - 1.2:
					v = y - fl
				else:
					var wgt := clampf((y - fl - 0.4) / 1.2, 0.0, 1.0)
					var t2 := t
					var cadd := 0.0
					if wgt > 0.0:
						var p := Vector3(wx, y, wz)
						t2 += wgt * (0.65 * _nA.get_noise_3dv(p * 0.2) + 0.3 * _nB.get_noise_3dv(p * 0.55))
						cadd = wgt * 0.4 * _nC.get_noise_3dv(p * 0.3)
					var ch := CaveSdf.profile(t2, hl) + cadd
					v = minf(y - fl, ch - y)
				V[cy * ncol + c] = v

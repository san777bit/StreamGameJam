class_name CaveGen
extends RefCounted
## Seeded cave layout generator: a tree of chambers grown from the entrance (0, 0) mostly to the
## north (-Z), plus a few loop tunnels. Output has the same shape as data/cave_graph.json with
## meters_per_px = 1 and origin (0, 0), so CaveSdf / CaveBuilder read it unchanged.
## Used offline by tools/bake_cave.gd (the rock mesh is too slow to build in the browser).

const ENTRANCE_R := 4.0
const TUNNEL_MIN := 7.0  # wall-to-wall tunnel length
const TUNNEL_MAX := 15.0
const CHAMBER_GAP := 6.0  # rock between two chambers
const TUNNEL_CLEAR := 5.0  # centreline to a foreign chamber wall / other tunnel
const MAX_DEG := 4  # tunnels per chamber


static func generate(seed_v: int, n_chambers: int, n_lakes: int, n_loops: int) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	var pos: Array[Vector2] = [Vector2.ZERO]
	var rad: Array[float] = [ENTRANCE_R]
	var deg: Array[int] = [0]
	var edges: Array[Vector2i] = []
	# Growth: each new chamber is the most central of ~30 valid random candidates, so the cave
	# grows as a compact cluster (a web with many near neighbours) instead of long branches.
	var tries := 0
	while pos.size() < n_chambers and tries < 400:
		tries += 1
		var centre := Vector2(0.0, -22.0)
		if pos.size() > 1:
			centre = Vector2.ZERO
			for i in range(1, pos.size()):
				centre += pos[i]
			centre /= float(pos.size() - 1)
		var best: Array = []
		var best_score := INF
		for c in 30:
			var pi := 0 if pos.size() == 1 else 1 + rng.randi() % (pos.size() - 1)
			if (pi == 0 and deg[0] >= 1) or deg[pi] >= MAX_DEG:
				continue
			var r := float([4.0, 4.5, 5.0, 5.0, 6.0, 7.0][rng.randi() % 6])
			var ang := rng.randf_range(-PI, PI)
			if pi == 0:
				ang = -PI * 0.5 + rng.randf_range(-0.3, 0.3)
			var dist := rad[pi] + r + rng.randf_range(TUNNEL_MIN, TUNNEL_MAX)
			var p := pos[pi] + Vector2(cos(ang), sin(ang)) * dist
			if p.y > -6.0 and pos.size() > 1:
				continue  # nothing beside or south of the mouth (camp side)
			if not _chamber_fits(p, r, pos, rad, edges):
				continue
			if not _tunnel_fits(pi, -1, pos[pi], p, pos, rad, edges, r):
				continue
			var score := p.distance_to(centre) + rng.randf() * 6.0
			if score < best_score:
				best_score = score
				best = [pi, p, r]
		if best.is_empty():
			continue
		var bpi: int = best[0]
		pos.append(best[1])
		rad.append(float(best[2]))
		deg.append(1)
		deg[bpi] += 1
		edges.append(Vector2i(bpi, pos.size() - 1))
	# Loops: tunnels between nearby chambers that are far apart in the tree.
	var added := 0
	var pairs: Array[Vector2i] = []
	for a in range(1, pos.size()):
		for b in range(a + 1, pos.size()):
			pairs.append(Vector2i(a, b))
	pairs.sort_custom(func(u: Vector2i, v: Vector2i) -> bool:
		return hash(seed_v * 31 + u.x * 997 + u.y) < hash(seed_v * 31 + v.x * 997 + v.y))
	for pr in pairs:
		if added >= n_loops:
			break
		var a := pr.x
		var b := pr.y
		if deg[a] >= MAX_DEG or deg[b] >= MAX_DEG:
			continue
		var gap := pos[a].distance_to(pos[b]) - rad[a] - rad[b]
		if gap < TUNNEL_MIN * 0.8 or gap > TUNNEL_MAX + 8.0:
			continue
		if _graph_dist(edges, pos.size(), a, b) < 3:
			continue
		if not _tunnel_fits(a, b, pos[a], pos[b], pos, rad, edges, 0.0):
			continue
		edges.append(Vector2i(a, b))
		deg[a] += 1
		deg[b] += 1
		added += 1
	# Lakes: chambers of radius >= 5 that are not on the entrance tunnel, far ones first.
	var lake_set: Dictionary = {}
	var cand: Array[int] = []
	for i in range(2, pos.size()):
		if rad[i] >= 5.0:
			cand.append(i)
	cand.sort_custom(func(u: int, v: int) -> bool: return pos[u].length() > pos[v].length())
	for i in cand:
		if lake_set.size() >= n_lakes:
			break
		lake_set[i] = true
	var chambers: Array = []
	for i in pos.size():
		chambers.append({
			"id": "entrance" if i == 0 else "c%02d" % i,
			"name": "Вход" if i == 0 else "",
			"px": [snappedf(pos[i].x, 0.01), snappedf(pos[i].y, 0.01)],
			"radius_m": rad[i],
			"lake": lake_set.has(i),
		})
	var tunnels: Array = []
	for e in edges:
		tunnels.append([chambers[e.x]["id"], chambers[e.y]["id"]])
	return {
		"seed": seed_v,
		"meters_per_px": 1.0,
		"origin_px": [0, 0],
		"tunnel_width_m": 3.0,
		"tunnel_height_m": 3.0,
		"chambers": chambers,
		"tunnels": tunnels,
	}


static func _chamber_fits(p: Vector2, r: float, pos: Array[Vector2], rad: Array[float], edges: Array[Vector2i]) -> bool:
	for i in pos.size():
		if p.distance_to(pos[i]) < r + rad[i] + CHAMBER_GAP:
			return false
	for e in edges:
		if _seg_point(pos[e.x], pos[e.y], p) < r + TUNNEL_CLEAR:
			return false
	return true


## Tunnel from chamber ia to chamber ib (ib = -1: the new chamber at b with radius rb).
static func _tunnel_fits(ia: int, ib: int, a: Vector2, b: Vector2, pos: Array[Vector2], rad: Array[float], edges: Array[Vector2i], rb: float) -> bool:
	for i in pos.size():
		if i == ia or i == ib:
			continue
		if _seg_point(a, b, pos[i]) < rad[i] + TUNNEL_CLEAR:
			return false
	var dir := (b - a).normalized()
	for e in edges:
		var shares := e.x == ia or e.y == ia or (ib >= 0 and (e.x == ib or e.y == ib))
		if shares:
			# Tunnels leaving the same chamber must leave at clearly different angles.
			var hub := ia if (e.x == ia or e.y == ia) else ib
			var other := e.y if e.x == hub else e.x
			var d_new := dir if hub == ia else -dir
			var d_old := (pos[other] - pos[hub]).normalized()
			if absf(d_new.angle_to(d_old)) < deg_to_rad(40.0):
				return false
			continue
		if _seg_seg(a, b, pos[e.x], pos[e.y]) < TUNNEL_CLEAR + 1.0:
			return false
	return true


static func _seg_point(a: Vector2, b: Vector2, p: Vector2) -> float:
	var ab := b - a
	var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 0.0001), 0.0, 1.0)
	return p.distance_to(a + ab * t)


static func _seg_seg(a: Vector2, b: Vector2, c: Vector2, d: Vector2) -> float:
	if Geometry2D.segment_intersects_segment(a, b, c, d) != null:
		return 0.0
	return minf(minf(_seg_point(a, b, c), _seg_point(a, b, d)), minf(_seg_point(c, d, a), _seg_point(c, d, b)))


static func _graph_dist(edges: Array[Vector2i], n: int, a: int, b: int) -> int:
	var adj: Array = []
	adj.resize(n)
	for i in n:
		adj[i] = []
	for e in edges:
		(adj[e.x] as Array).append(e.y)
		(adj[e.y] as Array).append(e.x)
	var dist: Dictionary = {a: 0}
	var q: Array[int] = [a]
	while not q.is_empty():
		var c: int = q.pop_front()
		if c == b:
			return dist[c]
		for nb: int in adj[c]:
			if not dist.has(nb):
				dist[nb] = int(dist[c]) + 1
				q.append(nb)
	return 999

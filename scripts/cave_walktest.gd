class_name CaveWalkTest
extends RefCounted
## Scripted walk with the real Player along tunnel centerlines (debug / autotest only).
## Steers the player toward successive waypoints with the normal input actions, so collision,
## slopes and tunnel widths are exercised exactly as in play.

const REACH := 0.9
const STUCK_TIME := 3.0
const MAX_STEP_PER_TICK := 0.12  # 7 m/s of vertical motion at 60 Hz would be a cliff; steps > ~0.3 m show here


## BFS over the tunnel graph; returns chamber ids from `from_id` to `to_id` (empty if unreachable).
static func chamber_path(cave: CaveBuilder, from_id: String, to_id: String) -> Array[String]:
	var adj: Dictionary = {}
	for t: Array in cave.tunnels:
		var a := str(t[0])
		var b := str(t[1])
		if not adj.has(a):
			adj[a] = []
		if not adj.has(b):
			adj[b] = []
		(adj[a] as Array).append(b)
		(adj[b] as Array).append(a)
	var prev: Dictionary = {from_id: ""}
	var queue: Array[String] = [from_id]
	while not queue.is_empty():
		var cur: String = queue.pop_front()
		if cur == to_id:
			break
		for nb: String in adj.get(cur, []):
			if not prev.has(nb):
				prev[nb] = cur
				queue.append(nb)
	var out: Array[String] = []
	if not prev.has(to_id):
		return out
	var c := to_id
	while c != "":
		out.push_front(c)
		c = prev[c]
	return out


static func waypoints(cave: CaveBuilder, ids: Array[String]) -> Array[Vector3]:
	var pts: Array[Vector3] = []
	for k in ids.size() - 1:
		var seg := cave.tunnel_points(ids[k], ids[k + 1])
		for i in seg.size():
			if k > 0 and i == 0:
				continue
			pts.append(seg[i])
	return pts


## Walks from the entrance to chamber `to_id`. Returns {ok, reason, length, time, max_step, at}.
func walk_to(tree: SceneTree, player: Player, cave: CaveBuilder, to_id: String) -> Dictionary:
	var ids := CaveWalkTest.chamber_path(cave, "entrance", to_id)
	var pts := CaveWalkTest.waypoints(cave, ids)
	var res := {"ok": false, "reason": "", "length": 0.0, "time": 0.0, "max_step": 0.0, "at": Vector3.ZERO, "chambers": ids.size()}
	if pts.is_empty():
		res["reason"] = "no path"
		return res
	for i in pts.size() - 1:
		res["length"] = float(res["length"]) + pts[i].distance_to(pts[i + 1])
	player.teleport_to(cave.arrival_pos, 0.0)
	for i in 30:
		await tree.physics_frame
	Input.action_press("move_forward")
	Input.action_press("sprint")
	var wi := 0
	var best := INF
	var stuck := 0.0
	var prev_y := player.global_position.y
	var max_step := 0.0
	var t := 0.0
	while wi < pts.size():
		await tree.physics_frame
		t += Engine.time_scale / 60.0
		var p := player.global_position
		if p.y < CaveBuilder.FLOOR_Y - 3.0:
			res["reason"] = "fell through the floor"
			res["at"] = p
			break
		if player.is_on_floor():
			max_step = maxf(max_step, absf(p.y - prev_y) / Engine.time_scale)
		prev_y = p.y
		var d := Vector2(pts[wi].x - p.x, pts[wi].z - p.z)
		var dist := d.length()
		if dist < REACH:
			wi += 1
			best = INF
			stuck = 0.0
			continue
		player.rotation.y = atan2(-d.x, -d.y)
		if dist < best - 0.15:
			best = dist
			stuck = 0.0
		else:
			stuck += Engine.time_scale / 60.0
			if stuck > STUCK_TIME:
				res["reason"] = "stuck at waypoint %d/%d" % [wi, pts.size()]
				res["at"] = p
				break
		if t > 240.0:
			res["reason"] = "timeout"
			break
	Input.action_release("move_forward")
	Input.action_release("sprint")
	res["time"] = t
	res["max_step"] = max_step
	if wi >= pts.size():
		res["ok"] = true
	return res

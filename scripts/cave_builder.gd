class_name CaveBuilder
extends Node3D
## The underground cave (design/PROC_CAVE.md). A pool of procedural caves is baked offline by
## tools/bake_cave.gd into assets/level/caves/vN (render chunks + graph.json + decor.json); this
## class loads the variant for the current stage, builds collision from the chunks, water,
## decorations, landmarks (CaveLandmarks), wall teeth and helmets, and the entrance exit pad.
## Stage = friends gone (0..3); main calls rebuild() under the black sleep screen when it grows.
## Every block (chamber or tunnel) has an index: chambers first (graph order), then tunnels.

const FLOOR_Y := -60.0
const CAVES_ROOT := "res://assets/level/caves/v%d"
## Variants per stage: S, M, M, L (stages 1 and 2 never use the same M in one run).
const STAGE_POOLS: Array = [[0, 1], [2, 3], [2, 3], [4, 5]]
const NOISE_PATH := "res://assets/level/cave_noise.res"
const ROCK_SHADER := "res://assets/shaders/cave_rock.gdshader"
const WATER_SHADER := "res://assets/shaders/cave_water.gdshader"
const TERRAIN_LAYER := 3  # bit 1 (player collides) + bit 2 (floor raycasts)
const FLOOR_RAY_MASK := 2
const PAD_OFFSET_Z := 1.9
const TEETH_RESERVE := 2
const DEEP_SHARE := 0.4
const TOOTH_MIN_SEP := 20.0  # straight-line distance between two teeth (path is longer)
const RADAR_HOPS := 2  # radar hears teeth in its own block and up to 2 graph steps away

var chambers: Dictionary = {}  # id -> {id, name, local: Vector2, pos: Vector3, radius, lake, block}
var tunnels: Array = []  # [[id_a, id_b], ...]
var tunnel_paths: Dictionary = {}  # "a|b" -> PackedVector2Array (cave-local x/z polyline)
## Blocks: {kind: "chamber"|"tunnel", id, center: Vector3, adj: Array[int], dist: float (path m
## from the entrance), depth: 0..1, dead_end: bool, landmark: String, landmark_pos: Vector3}
var blocks: Array[Dictionary] = []
var walls: Array = []  # decor wall anchors [x, y, z, nx, ny, nz, block, floor_y] (cave-local y)
var floors: Array = []  # decor floor anchors [x, y, z, t, block]
var dig_spots: Array[DigSpot] = []
var arrival_pos: Vector3 = Vector3.ZERO
var exit_area: Area3D
var tunnel_width: float = 3.0
var tunnel_height: float = 3.0
var load_ms: int = 0
var variant: int = -1
var stage: int = 0
var run_seed: int = 0
var max_dist: float = 1.0
## Friend index -> true once the player walked up to that helmet (survives rebuilds).
var helmet_found: Dictionary = {}
## teeth_wanted() used for the current layout (saved, so a loaded cave gets the same teeth).
var teeth_count: Vector2i = Vector2i.ZERO
## Set before rebuild() when loading a save; used once.
var teeth_override: Vector2i = Vector2i.ZERO

var _rock_mat: ShaderMaterial
var _water_mat: ShaderMaterial
var _dust: CPUParticles3D
var _exit_parts: Array[Node3D] = []
var _decor: Dictionary = {}
var _content: Node3D  # everything that belongs to the current variant
var _block_hops: Array = []  # block -> Dictionary of blocks within RADAR_HOPS


static func pick_variant(p_stage: int, p_seed: int) -> int:
	var pool: Array = STAGE_POOLS[clampi(p_stage, 0, STAGE_POOLS.size() - 1)]
	var k := absi(p_seed) % pool.size()
	if p_stage == 2:
		k = 1 - k  # the other M than stage 1
	return int(pool[k])


## First build (main._ready). Later stages go through rebuild().
func build(p_stage: int, p_seed: int) -> void:
	add_to_group("cave")
	_make_materials()
	_build_dust()
	rebuild(p_stage, p_seed)


## Loads the stage's variant and lays out teeth, landmarks and helmets. Call only while the
## player cannot see the cave (start, black sleep screen).
func rebuild(p_stage: int, p_seed: int) -> void:
	var t0 := Time.get_ticks_msec()
	stage = p_stage
	run_seed = p_seed
	variant = CaveBuilder.pick_variant(stage, run_seed)
	if _content != null:
		remove_child(_content)
		_content.queue_free()
	_content = Node3D.new()
	_content.name = "Variant%d" % variant
	add_child(_content)
	chambers.clear()
	tunnels.clear()
	tunnel_paths.clear()
	blocks.clear()
	dig_spots.clear()
	_exit_parts.clear()
	var dir := CAVES_ROOT % variant
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(dir + "/graph.json"))
	_decor = JSON.parse_string(FileAccess.get_file_as_string(dir + "/decor.json"))
	_read_graph(data)
	_read_blocks()
	_load_geometry(dir)
	_build_water()
	var decor := CaveDecor.new()
	decor.name = "Decor"
	_content.add_child(decor)
	decor.position = Vector3(0.0, FLOOR_Y, 0.0)
	decor.build(_decor, _rock_mat, _water_mat)
	_build_entrance()
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("megadig_layout_%d_%d" % [run_seed, stage])
	var lm := CaveLandmarks.new()
	lm.name = "Landmarks"
	_content.add_child(lm)
	lm.build(self, rng.randi())
	_place_teeth(rng)
	for idx in GameState.friends_vanished:
		if not helmet_found.get(idx, false):
			spawn_helmet(idx, Lobby.FRIEND_COLORS[idx])
	load_ms = Time.get_ticks_msec() - t0
	print("[cave] seed %d stage %d variant %d: %d chambers, %d tunnels, %d teeth, %d ms" % [run_seed, stage, variant, chambers.size(), tunnels.size(), dig_spots.size(), load_ms])
	_snap_to_floor.call_deferred()


func _read_graph(data: Dictionary) -> void:
	var mpp := float(data["meters_per_px"])
	var origin: Array = data["origin_px"]
	tunnel_width = float(data.get("tunnel_width_m", 3.0))
	tunnel_height = float(data.get("tunnel_height_m", 3.0))
	var i := 0
	for c in data["chambers"]:
		var cd: Dictionary = c
		var px: Array = cd["px"]
		var local := Vector2((float(px[0]) - float(origin[0])) * mpp, (float(px[1]) - float(origin[1])) * mpp)
		var id := str(cd["id"])
		chambers[id] = {
			"id": id, "name": str(cd["name"]), "local": local,
			"pos": Vector3(local.x, FLOOR_Y, local.y), "radius": float(cd["radius_m"]),
			"lake": bool(cd["lake"]), "block": i,
		}
		i += 1
	for t in data["tunnels"]:
		var pair: Array = t
		var a := str(pair[0])
		var b := str(pair[1])
		tunnels.append([a, b])
		var key := "%s|%s" % [a, b]
		tunnel_paths[key] = CaveSdf.tunnel_path(chambers[a]["local"], chambers[b]["local"], key)


func _read_blocks() -> void:
	walls = _decor.get("walls", [])
	floors = _decor.get("floors", [])
	var ids: Array = chambers.keys()
	ids.sort_custom(func(x: String, y: String) -> bool: return int(chambers[x]["block"]) < int(chambers[y]["block"]))
	for id in ids:
		var ch: Dictionary = chambers[id]
		blocks.append({"kind": "chamber", "id": id, "center": ch["pos"], "adj": [], "dist": INF,
			"depth": 0.0, "dead_end": false, "landmark": "", "landmark_pos": ch["pos"]})
	for ti in tunnels.size():
		var pair: Array = tunnels[ti]
		var key := "%s|%s" % [pair[0], pair[1]]
		var pts: PackedVector2Array = tunnel_paths[key]
		var mid := pts[pts.size() / 2]
		var bi := blocks.size()
		var ca: int = chambers[pair[0]]["block"]
		var cb: int = chambers[pair[1]]["block"]
		blocks.append({"kind": "tunnel", "id": key, "center": Vector3(mid.x, FLOOR_Y, mid.y), "adj": [ca, cb],
			"dist": INF, "depth": 0.0, "dead_end": false, "landmark": "", "landmark_pos": Vector3(mid.x, FLOOR_Y, mid.y),
			"length": _poly_len(pts)})
		(blocks[ca]["adj"] as Array).append(bi)
		(blocks[cb]["adj"] as Array).append(bi)
	# Path distance from the entrance (Dijkstra over chamber -> tunnel -> chamber).
	var start: int = chambers["entrance"]["block"]
	blocks[start]["dist"] = 0.0
	var open: Array[int] = [start]
	while not open.is_empty():
		var best := 0
		for k in open.size():
			if float(blocks[open[k]]["dist"]) < float(blocks[open[best]]["dist"]):
				best = k
		var cur: int = open.pop_at(best)
		for nb: int in blocks[cur]["adj"]:
			var step := 0.0
			if blocks[nb]["kind"] == "tunnel":
				step = float(blocks[nb]["length"]) * 0.5
			else:
				step = float(blocks[cur].get("length", 0.0)) * 0.5
			var nd := float(blocks[cur]["dist"]) + step
			if nd < float(blocks[nb]["dist"]):
				blocks[nb]["dist"] = nd
				if not open.has(nb):
					open.append(nb)
	max_dist = 1.0
	for b in blocks:
		max_dist = maxf(max_dist, float(b["dist"]))
	for b in blocks:
		b["depth"] = float(b["dist"]) / max_dist
		if b["kind"] == "chamber" and b["id"] != "entrance" and (b["adj"] as Array).size() == 1:
			b["dead_end"] = true
	_block_hops.clear()
	for bi in blocks.size():
		var seen := {bi: 0}
		var q: Array[int] = [bi]
		while not q.is_empty():
			var c: int = q.pop_front()
			if int(seen[c]) >= RADAR_HOPS:
				continue
			for nb: int in blocks[c]["adj"]:
				if not seen.has(nb):
					seen[nb] = int(seen[c]) + 1
					q.append(nb)
		_block_hops.append(seen)


static func _poly_len(pts: PackedVector2Array) -> float:
	var l := 0.0
	for k in pts.size() - 1:
		l += pts[k].distance_to(pts[k + 1])
	return l


## Block index under a world point: a chamber within 1.25 radii, else the nearest tunnel.
func block_at(p: Vector3) -> int:
	var q := Vector2(p.x, p.z)
	var best := -1
	var best_e := 1.25
	for id in chambers:
		var ch: Dictionary = chambers[id]
		var e := q.distance_to(ch["local"]) / float(ch["radius"])
		if e < best_e:
			best_e = e
			best = int(ch["block"])
	if best >= 0:
		return best
	var best_d := INF
	var nc := chambers.size()
	for ti in tunnels.size():
		var pair: Array = tunnels[ti]
		var pts: PackedVector2Array = tunnel_paths["%s|%s" % [pair[0], pair[1]]]
		for k in pts.size() - 1:
			var d := CaveGen._seg_point(pts[k], pts[k + 1], q)
			if d < best_d:
				best_d = d
				best = nc + ti
	return best


## True when block b is close enough on the graph for the radar standing in block from_b.
func radar_hears(from_b: int, b: int) -> bool:
	if from_b < 0 or from_b >= _block_hops.size():
		return true
	return (_block_hops[from_b] as Dictionary).has(b)


func _make_materials() -> void:
	_rock_mat = ShaderMaterial.new()
	_rock_mat.shader = load(ROCK_SHADER) as Shader
	_rock_mat.set_shader_parameter("noise_tex", load(NOISE_PATH))
	_water_mat = ShaderMaterial.new()
	_water_mat.shader = load(WATER_SHADER) as Shader


func rock_material() -> ShaderMaterial:
	return _rock_mat


func content() -> Node3D:
	return _content


func _load_geometry(dir: String) -> void:
	var body := StaticBody3D.new()
	body.name = "CaveBody"
	body.collision_layer = TERRAIN_LAYER
	body.collision_mask = 0
	body.position = Vector3(0.0, FLOOR_Y, 0.0)
	_content.add_child(body)
	var count := int(_decor.get("chunks", 0))
	for i in count:
		var mesh := load(dir + "/chunk_%02d.res" % i) as ArrayMesh
		if mesh == null:
			continue
		var mi := MeshInstance3D.new()
		mi.name = "Rock_%02d" % i
		mi.mesh = mesh
		mi.material_override = _rock_mat
		mi.position = Vector3(0.0, FLOOR_Y, 0.0)
		_content.add_child(mi)
		var shape := ConcavePolygonShape3D.new()
		shape.backface_collision = true
		shape.set_faces(mesh.get_faces())
		var cs := CollisionShape3D.new()
		cs.shape = shape
		body.add_child(cs)


func _build_water() -> void:
	var level := float(_decor.get("water_level", -0.2))
	for id in chambers:
		var ch: Dictionary = chambers[id]
		if not bool(ch["lake"]):
			continue
		var pos: Vector3 = ch["pos"]
		var mi := MeshInstance3D.new()
		mi.name = "Water_" + str(id)
		var cyl := CylinderMesh.new()
		cyl.top_radius = float(ch["radius"]) * 0.85
		cyl.bottom_radius = cyl.top_radius
		cyl.height = 0.02
		cyl.radial_segments = 32
		cyl.rings = 1
		mi.mesh = cyl
		mi.material_override = _water_mat
		mi.position = pos + Vector3(0.0, level, 0.0)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.add_to_group("cave_water")
		mi.set_meta("radius", cyl.top_radius)
		_content.add_child(mi)


# ------------------------------------------------------------------ teeth

## Teeth this cave must hold: what is still missing up to the next vanish (or the full jaw),
## minus finds already carried out, plus a reserve.
func teeth_wanted() -> Vector2i:
	var next := GameState.MAX_TEETH
	for th in GameState.VANISH_AT:
		if GameState.deposited < th:
			next = th
			break
	var need := maxi(next - GameState.deposited - GameState.bag_count(), 1)
	return Vector2i(maxi(need + TEETH_RESERVE, 3), need)


func _place_teeth(rng: RandomNumberGenerator) -> void:
	var want := teeth_wanted()
	if teeth_override.x > 0:  # loading a save: the same count as when this cave was first laid out
		want = teeth_override
		teeth_override = Vector2i.ZERO
	teeth_count = want
	var n := want.x
	var deep_n := mini(roundi(n * DEEP_SHARE), n - want.y)
	var entrance_b: int = chambers["entrance"]["block"]
	var banned := {entrance_b: true}
	for nb: int in blocks[entrance_b]["adj"]:
		banned[nb] = true
	# Candidates per block: wall anchors 0.8-2.2 m above the floor in front of them.
	var per_block: Dictionary = {}
	for w: Array in walls:
		var bi := int(w[6])
		if banned.has(bi) or bi < 0 or bi >= blocks.size():
			continue
		var h := float(w[1]) - float(w[7])
		if h < 0.8 or h > 2.0 or absf(float(w[4])) > 0.35:
			continue
		# Not behind the block's landmark (props would hide it or block the way to it).
		var lp: Vector3 = blocks[bi]["landmark_pos"]
		if Vector2(float(w[0]), float(w[2])).distance_to(Vector2(lp.x, lp.z)) < 2.5:
			continue
		if not per_block.has(bi):
			per_block[bi] = []
		(per_block[bi] as Array).append(w)
	# Depth bands: near 0.25-0.45, mid 0.45-0.75, far 0.75-1 (design 2); stage 3: 1 / 0 / 2.
	var bands: Array = [[0.0, 0.45, 1], [0.45, 0.75, 2], [0.75, 1.01, 2]]
	if stage >= 3:
		bands = [[0.0, 0.45, 1], [0.45, 0.75, 0], [0.75, 1.01, 2]]
	var picks: Array = []  # [anchor, block]
	var used := {}
	var want_dead_end := stage >= 1
	for pass_i in 2:
		for band: Array in bands:
			var quota := int(band[2]) if pass_i == 0 else n
			var got := 0
			var keys: Array = per_block.keys()
			keys.sort()
			_shuffle(keys, rng)
			if want_dead_end:
				keys.sort_custom(func(x: int, y: int) -> bool: return bool(blocks[x]["dead_end"]) and not bool(blocks[y]["dead_end"]))
			for bi: int in keys:
				if picks.size() >= n or got >= quota:
					break
				if used.has(bi):
					continue
				var d := float(blocks[bi]["depth"])
				if pass_i == 0 and (d < float(band[0]) or d >= float(band[1])):
					continue
				var cands: Array = per_block[bi]
				for tries in 8:
					var w: Array = cands[rng.randi() % cands.size()]
					var p := Vector3(float(w[0]), float(w[1]), float(w[2]))
					var ok := true
					for pk: Array in picks:
						var o: Array = pk[0]
						if p.distance_to(Vector3(float(o[0]), float(o[1]), float(o[2]))) < TOOTH_MIN_SEP * (1.0 if pass_i == 0 else 0.6):
							ok = false
							break
					if ok:
						picks.append([w, bi])
						used[bi] = true
						got += 1
						if bool(blocks[bi]["dead_end"]):
							want_dead_end = false
						break
		if picks.size() >= n:
			break
	# Deep teeth: the ones nearest to the entrance stay visible (the needed teeth are easy to see).
	var order: Array = range(picks.size())
	_shuffle(order, rng)
	var deep_set := {}
	for k in order:
		if deep_set.size() >= deep_n:
			break
		deep_set[k] = true
	for k in picks.size():
		var w: Array = picks[k][0]
		var bi: int = picks[k][1]
		var spot := DigSpot.new()
		spot.setup("T%d_%02d" % [stage, k + 1], str(blocks[bi]["id"]), bi, deep_set.has(k), _rock_mat)
		_content.add_child(spot)
		var nrm := Vector3(float(w[3]), float(w[4]), float(w[5])).normalized()
		var pos := Vector3(float(w[0]), float(w[1]) + FLOOR_Y, float(w[2])) - nrm * 0.06
		var up := Vector3.UP - nrm * nrm.y
		var x_ax := up.cross(nrm).normalized()
		spot.global_transform = Transform3D(Basis(x_ax, nrm.cross(x_ax).normalized(), nrm), pos)
		dig_spots.append(spot)


static func _shuffle(arr: Array, rng: RandomNumberGenerator) -> void:
	for i in range(arr.size() - 1, 0, -1):
		var j := rng.randi() % (i + 1)
		var tmp = arr[i]
		arr[i] = arr[j]
		arr[j] = tmp


## Fail: teeth lost from the bag go back into their walls (same cave; under the black screen).
func restore_spots(ids: Array[String]) -> void:
	for s in dig_spots:
		if s.spot_id in ids:
			s.restore()


# ------------------------------------------------------------------ entrance, dust

func _build_entrance() -> void:
	var ent: Dictionary = chambers["entrance"]
	var pos: Vector3 = ent["pos"]
	arrival_pos = pos + Vector3(0.0, 0.5, -0.5)
	var pad_pos := pos + Vector3(0.0, 0.0, PAD_OFFSET_Z)
	# The way back up: no sign, no glow. A low timber frame against the wall under a crack in the
	# ceiling; a thin grey shaft of daylight with dust falling through it, seen only inside the hall.
	var root := Node3D.new()
	root.name = "Exit"
	root.position = pad_pos
	_content.add_child(root)

	exit_area = Area3D.new()
	exit_area.name = "ExitArea"
	var cs := CollisionShape3D.new()
	var shape := CylinderShape3D.new()
	shape.radius = 1.0
	shape.height = 3.0
	cs.shape = shape
	exit_area.add_child(cs)
	exit_area.position = Vector3(0.0, 1.5, 0.0)
	root.add_child(exit_area)

	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color(0.32, 0.22, 0.14)
	wood.roughness = 0.95
	var wood_dark := StandardMaterial3D.new()
	wood_dark.albedo_color = Color(0.18, 0.12, 0.08)
	wood_dark.roughness = 1.0
	var parts: Array = [
		# posts, lintel, a leaning brace and two boards of an old ladder going up into the dark
		[Vector3(-0.85, 1.05, 0.9), Vector3(0.2, 2.1, 0.2), wood, 0.0],
		[Vector3(0.85, 1.05, 0.9), Vector3(0.2, 2.1, 0.2), wood, 0.06],
		[Vector3(0.0, 2.17, 0.9), Vector3(2.1, 0.22, 0.24), wood_dark, -0.03],
		[Vector3(-0.25, 1.6, 1.05), Vector3(0.08, 3.2, 0.06), wood_dark, 0.22],
		[Vector3(0.3, 1.6, 1.05), Vector3(0.08, 3.2, 0.06), wood_dark, 0.22],
	]
	for p: Array in parts:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = p[1]
		mi.mesh = bm
		mi.material_override = p[2]
		mi.position = p[0]
		mi.rotation = Vector3(float(p[3]), 0.0, 0.0)
		root.add_child(mi)
	for i in 6:
		var rung := MeshInstance3D.new()
		var rm := BoxMesh.new()
		rm.size = Vector3(0.66, 0.05, 0.05)
		rung.mesh = rm
		rung.material_override = wood
		var y := 0.35 + float(i) * 0.48
		rung.position = Vector3(0.025, y, 1.05 + (y - 1.6) * 0.22)
		root.add_child(rung)

	var light := SpotLight3D.new()
	light.light_color = Color(0.72, 0.8, 0.9)
	light.light_energy = 1.2
	light.spot_range = 6.0
	light.spot_angle = 22.0
	light.spot_attenuation = 1.6
	light.shadow_enabled = false
	light.position = Vector3(0.0, 4.5, 0.7)
	light.rotation = Vector3(-PI * 0.5, 0.0, 0.0)
	root.add_child(light)

	var motes := CPUParticles3D.new()
	motes.amount = 24
	motes.lifetime = 6.0
	motes.preprocess = 6.0
	motes.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	motes.emission_box_extents = Vector3(0.45, 0.1, 0.45)
	motes.direction = Vector3(0.0, -1.0, 0.0)
	motes.spread = 12.0
	motes.gravity = Vector3.ZERO
	motes.initial_velocity_min = 0.25
	motes.initial_velocity_max = 0.5
	motes.position = Vector3(0.0, 3.4, 0.7)
	motes.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var sm := SphereMesh.new()
	sm.radius = 0.012
	sm.height = 0.024
	sm.radial_segments = 4
	sm.rings = 2
	motes.mesh = sm
	var mm := StandardMaterial3D.new()
	mm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mm.albedo_color = Color(0.55, 0.58, 0.6)
	motes.material_override = mm
	root.add_child(motes)
	_exit_parts = [root]


func _build_dust() -> void:
	_dust = CPUParticles3D.new()
	_dust.name = "Dust"
	_dust.amount = 70
	_dust.lifetime = 12.0
	_dust.preprocess = 12.0
	_dust.local_coords = false
	_dust.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_dust.emission_box_extents = Vector3(6.0, 2.5, 6.0)
	_dust.direction = Vector3(0.0, 0.3, 0.0)
	_dust.spread = 180.0
	_dust.gravity = Vector3.ZERO
	_dust.initial_velocity_min = 0.02
	_dust.initial_velocity_max = 0.12
	_dust.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var sm := SphereMesh.new()
	sm.radius = 0.014
	sm.height = 0.028
	sm.radial_segments = 4
	sm.rings = 2
	_dust.mesh = sm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.9, 0.85, 0.75)
	mat.roughness = 1.0
	_dust.material_override = mat
	_dust.visible = false
	add_child(_dust)


func _process(_delta: float) -> void:
	var cam := get_viewport().get_camera_3d()
	var show := GameState.in_cave and cam != null
	_dust.visible = show
	if show:
		_dust.global_position = cam.global_position


## Casts a ray onto the cave rock; returns the floor height or fallback.
func floor_y_at(x: float, z: float, fallback: float) -> float:
	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(Vector3(x, FLOOR_Y + 2.5, z), Vector3(x, FLOOR_Y - 3.0, z), FLOOR_RAY_MASK)
	var hit := space.intersect_ray(q)
	if hit.is_empty():
		return fallback
	var p: Vector3 = hit["position"]
	return p.y


func _snap_to_floor() -> void:
	await get_tree().physics_frame
	await get_tree().physics_frame
	if _exit_parts.is_empty():
		return
	var ent: Dictionary = chambers["entrance"]
	var pos: Vector3 = ent["pos"]
	var py := floor_y_at(pos.x, pos.z + PAD_OFFSET_Z, FLOOR_Y)
	_exit_parts[0].position.y = py
	for n in get_tree().get_nodes_in_group("helmets"):
		var h := n as Node3D
		if is_ancestor_of(h):
			h.global_position.y = floor_y_at(h.global_position.x, h.global_position.z, h.global_position.y)


## Dark depth fog so the flashlight beam matters. Called by main when entering the cave.
func apply_fog(env: Environment) -> void:
	env.fog_enabled = true
	env.fog_light_color = Color(0.012, 0.016, 0.02)
	env.fog_density = 0.028
	env.fog_sky_affect = 0.0


func chamber_floor(id: String) -> Vector3:
	var ch: Dictionary = chambers[id]
	var p: Vector3 = ch["pos"]
	return p


## Tunnel centerline between two connected chambers as world points (direction a -> b).
func tunnel_points(a: String, b: String) -> Array[Vector3]:
	var out: Array[Vector3] = []
	var key := "%s|%s" % [a, b]
	var rev := false
	if not tunnel_paths.has(key):
		key = "%s|%s" % [b, a]
		rev = true
	if not tunnel_paths.has(key):
		return out
	var pts: PackedVector2Array = tunnel_paths[key]
	for p in pts:
		out.append(Vector3(p.x, FLOOR_Y, p.y))
	if rev:
		out.reverse()
	return out


## Roam loops for the (disabled) hunter AI: the three farthest chambers' paths, kept for shark.gd.
func shark_routes() -> Array:
	var ids: Array = chambers.keys()
	ids.sort_custom(func(x: String, y: String) -> bool:
		return float(blocks[int(chambers[x]["block"])]["dist"]) > float(blocks[int(chambers[y]["block"])]["dist"]))
	var out: Array = []
	for k in 3:
		var pts: Array[Vector3] = []
		for id in ids.slice(k, k + 4):
			pts.append(chamber_floor(str(id)))
		out.append(pts)
	return out


## A friend's helmet (coloured sphere + small lamp) on the floor of a deep block, dead ends first,
## away from teeth (design 5).
func spawn_helmet(index: int, color: Color) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("megadig_helmet_%d_%d_%d" % [run_seed, stage, index])
	var tooth_blocks := {}
	for s in dig_spots:
		tooth_blocks[s.block] = true
	var best: Array = []
	var best_score := -INF
	for f: Array in floors:
		var bi := int(f[4])
		if bi < 0 or bi >= blocks.size() or tooth_blocks.has(bi) or float(f[3]) < 0.8:
			continue
		var b: Dictionary = blocks[bi]
		if b["id"] == "entrance" or b["kind"] != "chamber":
			continue
		var d := float(b["depth"])
		var score := -absf(d - 0.62) * 3.0 + (1.0 if bool(b["dead_end"]) else 0.0) + rng.randf() * 0.8
		for n in get_tree().get_nodes_in_group("helmets"):
			if is_ancestor_of(n) and (n as Node3D).position.distance_to(Vector3(float(f[0]), float(f[1]) + FLOOR_Y, float(f[2]))) < 12.0:
				score -= 5.0
		if score > best_score:
			best_score = score
			best = f
	if best.is_empty():
		return
	var node := Node3D.new()
	node.name = "Helmet_%d" % index
	node.add_to_group("helmets")
	node.set_meta("friend", index)
	_content.add_child(node)
	node.position = Vector3(float(best[0]), float(best[1]) + FLOOR_Y, float(best[2]))
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.25
	sm.height = 0.4
	mi.mesh = sm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = 0.8
	mi.material_override = mat
	mi.position = Vector3(0.0, 0.2, 0.0)
	node.add_child(mi)
	var light := OmniLight3D.new()
	light.light_color = color
	light.light_energy = 1.2
	light.omni_range = 6.0
	light.position = Vector3(0.0, 0.6, 0.0)
	node.add_child(light)

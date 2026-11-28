class_name Lobby
extends Node3D
## Night expedition camp. Layout (positions of tents, campfire, tables, cave entrance) comes from
## the blockout glb; every visible prop is a primitive placeholder snapped to the terrain.
## Each prop is one node named Prop_*: to use a real model, add its path to PROP_MODELS.

const GLB_PATH := "res://assets/level/level_blockout.glb"
const GROUND_SHADER := "res://shaders/ground.gdshader"
## Ground grid: the blockout terrain has ~1.8 m between vertices, so 0.75 m follows it closely.
const GROUND_STEP_CAMP := 0.75
const GROUND_CAMP_MARGIN := 4.0
const FRIEND_COLORS: Array[Color] = [Color(0.9, 0.15, 0.1), Color(0.95, 0.8, 0.1), Color(0.2, 0.55, 1.0)]
## Friends in vanish order: professor (1st), Dina (2nd), Gena (3rd).
## [glb, sitting clip, hips height, hips distance behind the origin] (measured by tools/measure_sit.gd)
const FRIEND_MODELS: Array = [
	["res://assets/characters/professor/professor_idle_sit.glb", "Chair_Sit_Idle_M", 0.61, 0.39],
	["res://assets/characters/dina/dina_idle_sit.glb", "Chair_Sit_Idle_F", 0.65, 0.63],
	["res://assets/characters/gena/gena_idle_sit.glb", "Chair_Sit_Idle_M", 0.60, 0.39],
]
## Hip joint to the bottom of the seat (buttocks), meters.
const SIT_HIP_TO_SEAT := 0.1
## Swap placeholders for models: "Prop_Tent_1": "res://assets/props/tent.glb". Colliders/lights of the
## placeholder are moved onto the model, geometry is replaced.
const PROP_MODELS := {}
const ITEM_IDS: Array[String] = ["map", "radar", "bag"]
const TABLE_H := 1.05
## Furniture, crates and the jaw are scaled up from real-world size so the camp reads big in first person.
const PROP_SCALE := 1.4
const JAW_SCALE := 1.6
## Camp layout from the blockout is pulled toward the cave mouth (west edge) by this factor, and the
## playable area (fence, walls, forest edge) shrinks with it. 1.0 = the blockout as is.
const LAYOUT_SCALE := 0.68

var cave_enter_area: Area3D
var equip_area: Area3D
var jaw_area: Area3D
var spawn_pos: Vector3 = Vector3.ZERO
var spawn_yaw: float = 0.0
var return_pos: Vector3 = Vector3.ZERO
var fire_position: Vector3 = Vector3.ZERO
var friends: Array[Node3D] = []
var _seat_spots: Array[Vector3] = []
## Camp spots for friends (global): tent books, points in front of tent doors (yaw faces away from
## the tent), tables (pos + yaw, local +Z = spawn side), stump next to the fire.
var tent_books: Array[Vector3] = []
var tent_doors: Array[Transform3D] = []
var tent_cots: Array[Vector3] = []  # cot centre on the floor, per tent (index 3 = the player's)
var equip_xf: Transform3D
var jaw_xf: Transform3D
var stump_pos: Vector3 = Vector3.ZERO
var seat_walk_points: Array[Vector3] = []
## Height of the log tops above the ground (every new seat uses the same height).
var seat_height: float = 0.55
var _seat_tops: Array[float] = []
var hovered_item: String = ""

var _root: Node3D
var _props: Node3D
var _terrain: TriangleMesh
var _terrain_xf: Transform3D
var _bounds: AABB
var _terrain_bounds: AABB  # the terrain itself (before LAYOUT_SCALE)
var _fire_light: OmniLight3D
var _lamps: Array[OmniLight3D] = []
var _light_mult: float = 1.0
const DAY_LAMP_MULT := 0.2
var _jaw_teeth: Array[MeshInstance3D] = []
var _jaw_tooth_nodes: Array[Node3D] = []
## Every tooth on the frame (14 old + the player's), for the ending's empty frame.
var jaw_all_teeth: Array[Node3D] = []
var _item_nodes: Dictionary = {}
var _item_mats: Dictionary = {}
var _item_mode: Dictionary = {}
var _equip_center: Vector3 = Vector3.ZERO
var _rock_mats: Array[StandardMaterial3D] = []
var _rng := RandomNumberGenerator.new()
var _t: float = 0.0


## Cave: black void. The camp sky (day / night) is set by TimeOfDay.
static func configure_env(env: Environment, in_cave: bool) -> void:
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0, 0, 0)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.1, 0.1, 0.15)
	env.ambient_light_energy = 0.04
	env.fog_enabled = false
	if not in_cave:
		push_warning("Lobby.configure_env: use TimeOfDay.apply for the camp")


func build() -> void:
	_rng.seed = hash("megadig_lobby")
	_root = (load(GLB_PATH) as PackedScene).instantiate() as Node3D
	add_child(_root)
	_props = Node3D.new()
	_props.name = "Props"
	add_child(_props)
	_make_rock_mats()

	var terrain := _node("Plane")
	_terrain = terrain.mesh.generate_triangle_mesh()
	_terrain_xf = terrain.transform
	_bounds = terrain.transform * terrain.get_aabb()

	# Reference positions from the blockout, then hide the blockout boxes.
	var tent_centers: Array[Vector3] = []
	for child in _root.get_children():
		if child is MeshInstance3D and child != terrain:
			var nm := str(child.name)
			if nm.begins_with("camp") and not nm.begins_with("campfire"):
				tent_centers.append(_global_aabb(child as MeshInstance3D).get_center())
			(child as MeshInstance3D).visible = false
	var fire_ref := _node("campfire").position
	var jaw_ref := _global_aabb(_node("tablewithshark")).get_center()
	var equip_ref := _global_aabb(_node("tableup")).get_center()
	var cave_box := AABB()
	var first := true
	for child in _root.get_children():
		if child is MeshInstance3D and str(child.name).begins_with("EnterCave"):
			var a := _global_aabb(child as MeshInstance3D)
			cave_box = a if first else cave_box.merge(a)
			first = false

	# Tighter camp: pull everything toward the cave mouth on the west edge.
	_terrain_bounds = _bounds
	var anchor := Vector3(_bounds.position.x, 0.0, cave_box.get_center().z)
	var k := LAYOUT_SCALE
	var shrink := func(p: Vector3) -> Vector3:
		return Vector3(anchor.x + (p.x - anchor.x) * k, p.y, anchor.z + (p.z - anchor.z) * k)
	for i in tent_centers.size():
		tent_centers[i] = shrink.call(tent_centers[i])
	fire_ref = shrink.call(fire_ref)
	jaw_ref = shrink.call(jaw_ref)
	equip_ref = shrink.call(equip_ref)
	var bp: Vector3 = shrink.call(_bounds.position)
	_bounds = AABB(Vector3(bp.x, _bounds.position.y, bp.z), Vector3(_bounds.size.x * k, _bounds.size.y, _bounds.size.z * k))

	# Level pads under tents, tables and the fire so nothing sinks into slopes.
	var pads: Array[Vector4] = [Vector4(fire_ref.x, fire_ref.z, 4.5, 8.0), Vector4(jaw_ref.x, jaw_ref.z, 4.5, 7.5), Vector4(equip_ref.x, equip_ref.z, 4.5, 7.5)]
	for t in tent_centers:
		pads.append(Vector4(t.x, t.z, 5.5, 9.0))
	_flatten_terrain(terrain, pads)
	_add_trimesh_collision(terrain)
	terrain.visible = false  # the unified ground mesh (_build_outer_ground) draws the camp too
	_build_boundary()

	fire_position = _snap(fire_ref.x, fire_ref.z)
	var sp := fire_position + Vector3(-3.0, 0.0, -3.0)
	spawn_pos = _snap(sp.x, sp.z) + Vector3(0.0, 0.3, 0.0)
	var to_jaw := jaw_ref - spawn_pos
	spawn_yaw = atan2(-to_jaw.x, -to_jaw.z)

	_build_campfire()
	var tent_colors: Array[Color] = [Color(0.3, 0.38, 0.22), Color(0.55, 0.45, 0.28), Color(0.7, 0.35, 0.15), Color(0.28, 0.33, 0.42)]
	for i in tent_centers.size():
		var c := tent_centers[i]
		var p := _snap(c.x, c.z)
		var to_fire := fire_position - p
		var tyaw := atan2(to_fire.x, to_fire.z)
		var tent := _build_tent(tent_colors[i % 4], i == 0, i)
		var book_local: Vector3 = tent.get_meta("book_local", Vector3(0.0, 0.8, 0.0))
		var door_z: float = tent.get_meta("door_z", 2.7)
		_add_prop("Prop_Tent_%d" % (i + 1), tent, p, tyaw)
		var txf := Transform3D(Basis(Vector3.UP, tyaw), p)
		tent_books.append(txf * book_local)
		tent_cots.append(txf * (tent.get_meta("cot_local", Vector3(-1.0, 0.0, 0.0)) as Vector3))
		var door := txf * Vector3(0.0, 0.0, door_z + 1.8)
		tent_doors.append(Transform3D(Basis(Vector3.UP, tyaw), _snap(door.x, door.z)))
	_build_equip_table(equip_ref)
	_build_jaw_table(jaw_ref)
	_build_cave_mouth(cave_box)
	_build_lanterns()
	_build_fence()
	_build_clutter(equip_ref, tent_centers)
	_build_friends()
	_build_outer_ground()
	_build_forest()
	_build_grass(tent_centers, equip_ref, jaw_ref)


## pads: (x, z, inner radius, outer radius). Terrain vertices inside a pad move to the pad's ground
## height (sampled before the edit), blending out to the outer radius.
func _flatten_terrain(terrain: MeshInstance3D, pads: Array[Vector4]) -> void:
	var targets: Array[float] = []
	for p in pads:
		targets.append(ground_y(p.x, p.y))
	var src := terrain.mesh
	var out := ArrayMesh.new()
	var inv := _terrain_xf.affine_inverse()
	for si in src.get_surface_count():
		var arrays := src.surface_get_arrays(si)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		for vi in verts.size():
			var w := _terrain_xf * verts[vi]
			var best := 0.0
			var ty := w.y
			for k in pads.size():
				var p := pads[k]
				var d := Vector2(w.x - p.x, w.z - p.y).length()
				var f := 1.0 - smoothstep(p.z, p.w, d)
				if f > best:
					best = f
					ty = targets[k]
			w.y = lerpf(w.y, ty, best)
			verts[vi] = inv * w
		arrays[Mesh.ARRAY_VERTEX] = verts
		arrays[Mesh.ARRAY_NORMAL] = null
		arrays[Mesh.ARRAY_TANGENT] = null
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	terrain.mesh = out
	_terrain = out.generate_triangle_mesh()


func _process(delta: float) -> void:
	_t += delta
	if _fire_light:
		_fire_light.light_energy = (3.0 + sin(_t * 9.0) * 0.4 + sin(_t * 23.0) * 0.25) * maxf(_light_mult, 0.35)
	_update_item_fx()


# ------------------------------------------------------------------ helpers

## Exact name first, then name with a prefix (Godot may rename dots to underscores).
func _node(node_name: String) -> MeshInstance3D:
	for child in _root.get_children():
		if child is MeshInstance3D and child.name == node_name:
			return child as MeshInstance3D
	for child in _root.get_children():
		if child is MeshInstance3D and str(child.name).begins_with(node_name):
			return child as MeshInstance3D
	push_error("Lobby node not found: " + node_name)
	return null


func _global_aabb(mi: MeshInstance3D) -> AABB:
	return mi.transform * mi.get_aabb()


## Clamp a point into the playable area (x/z), `margin` metres from the fence; y = ground there.
func inside(p: Vector3, margin: float) -> Vector3:
	var x := clampf(p.x, _bounds.position.x + margin + 6.0, _bounds.end.x - margin)
	var z := clampf(p.z, _bounds.position.z + margin, _bounds.end.z - margin)
	return _snap(x, z)


func ground_y(x: float, z: float) -> float:
	var inv := _terrain_xf.affine_inverse()
	var from := inv * Vector3(x, 100.0, z)
	var to := inv * Vector3(x, -100.0, z)
	var hit: Dictionary = _terrain.intersect_ray(from, (to - from).normalized())
	if hit.is_empty():
		# The terrain border is jagged: step toward the center until the ray hits it.
		var c := _bounds.get_center()
		var dir := Vector2(c.x - x, c.z - z)
		if dir.length() < 0.01:
			return 0.0
		dir = dir.normalized()
		for k in range(1, 40):
			var px := x + dir.x * 0.4 * k
			var pz := z + dir.y * 0.4 * k
			var f2 := inv * Vector3(px, 100.0, pz)
			var h2: Dictionary = _terrain.intersect_ray(f2, (inv * Vector3(px, -100.0, pz) - f2).normalized())
			if not h2.is_empty():
				return (_terrain_xf * (h2["position"] as Vector3)).y
		return 0.0
	var local_hit: Vector3 = hit["position"]
	return (_terrain_xf * local_hit).y


func _snap(x: float, z: float) -> Vector3:
	return Vector3(x, ground_y(x, z), z)


func _mat(color: Color, rough: float = 0.9, emit: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = rough
	if emit > 0.0:
		m.emission_enabled = true
		m.emission = color
		m.emission_energy_multiplier = emit
	return m


func _mesh(parent: Node3D, mesh: Mesh, mat: Material, pos: Vector3 = Vector3.ZERO, rot_deg: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.rotation_degrees = rot_deg
	parent.add_child(mi)
	return mi


func _box_body(parent: Node3D, size: Vector3, pos: Vector3, rot_y: float = 0.0) -> StaticBody3D:
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	cs.shape = box
	body.add_child(cs)
	body.position = pos
	body.rotation.y = rot_y
	parent.add_child(body)
	return body


func _add_trimesh_collision(mi: MeshInstance3D) -> void:
	var shape := mi.mesh.create_trimesh_shape() as ConcavePolygonShape3D
	shape.backface_collision = true
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	cs.shape = shape
	body.add_child(cs)
	mi.add_child(body)


## Registers a prop under _props with its final name; swaps in a glb if PROP_MODELS has one.
func _add_prop(prop_name: String, node: Node3D, pos: Vector3, yaw: float = 0.0) -> Node3D:
	node.position = pos
	node.rotation.y = yaw
	if PROP_MODELS.has(prop_name) and ResourceLoader.exists(str(PROP_MODELS[prop_name])):
		var model := (load(str(PROP_MODELS[prop_name])) as PackedScene).instantiate() as Node3D
		model.position = pos
		model.rotation.y = yaw
		for c in node.get_children():
			if c is StaticBody3D or c is Light3D or c is CPUParticles3D:
				node.remove_child(c)
				model.add_child(c)
		node.free()
		node = model
	node.name = prop_name
	_props.add_child(node)
	return node


func _make_area(area_name: String, center: Vector3, size: Vector3, yaw: float = 0.0) -> Area3D:
	var area := Area3D.new()
	area.name = area_name
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	cs.shape = box
	area.add_child(cs)
	add_child(area)
	area.position = center
	area.rotation.y = yaw
	return area


func _omni(parent: Node3D, color: Color, energy: float, range_m: float, pos: Vector3) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.light_color = color
	l.light_energy = energy
	l.omni_range = range_m
	l.position = pos
	l.set_meta("base_energy", energy)
	l.light_energy = energy * _light_mult
	parent.add_child(l)
	_lamps.append(l)
	return l


## Lanterns and the fire are faint in daylight and full at night.
func set_daylight(is_day: bool) -> void:
	_light_mult = DAY_LAMP_MULT if is_day else 1.0
	for l in _lamps:
		if is_instance_valid(l):
			l.light_energy = float(l.get_meta("base_energy", 1.0)) * _light_mult


func _build_boundary() -> void:
	var c := _bounds.get_center()
	var s := _bounds.size
	var t := 2.0
	var h := 40.0
	var defs: Array[Array] = [
		[Vector3(c.x, 0.0, _bounds.position.z - t * 0.5), Vector3(s.x + t * 2.0, h, t)],
		[Vector3(c.x, 0.0, _bounds.end.z + t * 0.5), Vector3(s.x + t * 2.0, h, t)],
		[Vector3(_bounds.position.x - t * 0.5, 0.0, c.z), Vector3(t, h, s.z + t * 2.0)],
		[Vector3(_bounds.end.x + t * 0.5, 0.0, c.z), Vector3(t, h, s.z + t * 2.0)],
	]
	for d in defs:
		_box_body(self, d[1], d[0])


# ------------------------------------------------------------------ rocks

func _make_rock_mats() -> void:
	for c in [Color(0.26, 0.25, 0.25), Color(0.2, 0.2, 0.22), Color(0.3, 0.27, 0.24)]:
		_rock_mats.append(_mat(c, 1.0))


func _rock(parent: Node3D, pos: Vector3, size: Vector3, collide: bool = true) -> void:
	var sm := SphereMesh.new()
	sm.radius = 0.5
	sm.height = 1.0
	sm.radial_segments = 8
	sm.rings = 5
	var yaw := _rng.randf() * TAU
	var rock_model := "rock_a" if _rng.randf() < 0.5 else "rock_b"
	var parts := ModelLib.mesh_parts(rock_model)
	var mi: MeshInstance3D
	if parts.size() == 1:
		var rm: Mesh = parts[0][0]
		var ab := rm.get_aabb()
		mi = MeshInstance3D.new()
		mi.mesh = rm
		mi.position = pos - Vector3(0.0, size.y * 0.5, 0.0)
		parent.add_child(mi)
		mi.scale = size / ab.size.max(Vector3.ONE * 0.01)
	else:
		mi = _mesh(parent, sm, _rock_mats[_rng.randi() % _rock_mats.size()], pos)
		mi.scale = size
	mi.rotation = Vector3(_rng.randf_range(-0.2, 0.2), yaw, _rng.randf_range(-0.2, 0.2))
	if collide:
		_box_body(parent, size * 0.8, pos, yaw)


## One ground mesh for the camp and the land around it. Inside the camp it samples the (flattened)
## terrain at the terrain's own grid, so it matches the collision; outside it eases from the edge
## height into soft hills, without ridges running out from the edge.
var _edge_avg: float = 0.0


func _outer_y(x: float, z: float) -> float:
	var cx := clampf(x, _bounds.position.x, _bounds.end.x)
	var cz := clampf(z, _bounds.position.z, _bounds.end.z)
	var edge := ground_y(cx, cz)
	var d := Vector2(x - cx, z - cz).length()
	if d <= 0.001:
		return edge
	var t := smoothstep(0.0, 26.0, d)
	var hills := (sin(x * 0.07 + 0.4) * cos(z * 0.06 - 0.3) + 0.45 * sin(x * 0.19 + z * 0.13)) * 2.2
	return lerpf(edge, _edge_avg + hills, t) + d * 0.025


## Grid lines along one axis: GROUND_STEP_CAMP inside the camp (+ margin), then 1.5 m, then 3 m
## out to `reach`. A tensor grid of such lines has no cracks between the dense and coarse parts.
func _ground_lines(lo: float, hi: float, reach: float) -> PackedFloat32Array:
	var a := lo - GROUND_CAMP_MARGIN
	var b := hi + GROUND_CAMP_MARGIN
	var n := int(ceil((b - a) / GROUND_STEP_CAMP))
	var mid := PackedFloat32Array()
	for i in n + 1:
		mid.append(lerpf(a, b, float(i) / float(n)))
	var left := PackedFloat32Array()
	var x := a
	while x > lo - reach:
		x -= 1.5 if x > a - 12.0 else 3.0
		left.append(x)
	left.reverse()
	var out := left
	out.append_array(mid)
	x = b
	while x < hi + reach:
		x += 1.5 if x < b + 12.0 else 3.0
		out.append(x)
	return out


func _build_outer_ground() -> void:
	var sum := 0.0
	for k in 40:
		var f := float(k) / 39.0
		sum += ground_y(lerpf(_bounds.position.x, _bounds.end.x, f), _bounds.position.z) + ground_y(lerpf(_bounds.position.x, _bounds.end.x, f), _bounds.end.z)
		sum += ground_y(_bounds.position.x, lerpf(_bounds.position.z, _bounds.end.z, f)) + ground_y(_bounds.end.x, lerpf(_bounds.position.z, _bounds.end.z, f))
	_edge_avg = sum / 160.0
	var reach := 90.0
	var gx := _ground_lines(_bounds.position.x, _bounds.end.x, reach)
	var gz := _ground_lines(_bounds.position.z, _bounds.end.z, reach)
	var nx := gx.size() - 1
	var nz := gz.size() - 1
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in nz + 1:
		for i in nx + 1:
			st.add_vertex(Vector3(gx[i], _outer_y(gx[i], gz[j]), gz[j]))
	for j in nz:
		for i in nx:
			var a := j * (nx + 1) + i
			var b := a + 1
			var c := a + nx + 1
			var d := c + 1
			st.add_index(a)
			st.add_index(b)
			st.add_index(c)
			st.add_index(b)
			st.add_index(d)
			st.add_index(c)
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.name = "Ground"
	mi.mesh = st.commit()
	var sm := ShaderMaterial.new()
	sm.shader = load(GROUND_SHADER) as Shader
	mi.material_override = sm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	_add_trimesh_collision(mi)  # also covers the gaps at the terrain's jagged border


## Low-poly forest outside the playable area (MultiMesh, no collision: the boundary walls block).
func _build_forest() -> void:
	var node := Node3D.new()
	node.name = "Forest"
	add_child(node)
	var models: Array[String] = ["pine_a", "pine_b", "pine_c", "dead_tree", "bush", "rock_a", "rock_b"]
	var weights: Array[float] = [3.0, 3.0, 2.5, 0.5, 2.5, 0.6, 0.6]
	var buckets: Dictionary = {}
	for m in models:
		buckets[m] = [] as Array[Transform3D]
	var total := 0.0
	for w in weights:
		total += w
	var c := _bounds.get_center()
	var hx := _bounds.size.x * 0.5
	var hz := _bounds.size.z * 0.5
	var placed := 0
	var tries := 0
	while placed < 1100 and tries < 6000:
		tries += 1
		var x := c.x + _rng.randf_range(-hx - 80.0, hx + 80.0)
		var z := c.z + _rng.randf_range(-hz - 80.0, hz + 80.0)
		var outside := maxf(absf(x - c.x) - hx, absf(z - c.z) - hz)
		if outside < 1.0:
			continue
		# Denser right behind the fence, thinning with distance; the cliff side (west) starts later.
		if x < _bounds.position.x and outside < 9.0:
			continue
		if _rng.randf() > lerpf(1.0, 0.45, clampf(outside / 80.0, 0.0, 1.0)):
			continue
		var r := _rng.randf() * total
		var pick := 0
		while r > weights[pick]:
			r -= weights[pick]
			pick += 1
		var s := _rng.randf_range(0.75, 1.4)
		var xf := Transform3D(Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3(s, s * _rng.randf_range(0.9, 1.2), s)), Vector3(x, _outer_y(x, z) - 0.15, z))
		(buckets[models[pick]] as Array[Transform3D]).append(xf)
		placed += 1
	for m in models:
		ModelLib.scatter(node, m, buckets[m], "Forest_" + m, m.begins_with("pine") or m == "dead_tree")


## Stylized grass cards (shaders/grass.gdshader) in 8 m chunks with a view range, inside the camp and
## on the outer ground. Kept off the fire, tables, tents and the cave mouth.
func _build_grass(tents: Array[Vector3], equip_ref: Vector3, jaw_ref: Vector3) -> void:
	var card := _grass_card_mesh(0.7, 0.42)
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/grass.gdshader") as Shader
	card.surface_set_material(0, mat)
	var avoid: Array[Vector4] = [Vector4(fire_position.x, fire_position.z, 3.2, 0), Vector4(equip_ref.x, equip_ref.z, 3.5, 0), Vector4(jaw_ref.x, jaw_ref.z, 3.8, 0)]
	for t in tents:
		avoid.append(Vector4(t.x, t.z, 3.9, 1))
	if cave_enter_area != null:
		avoid.append(Vector4(cave_enter_area.position.x + 2.0, cave_enter_area.position.z, 5.0, 0))
	var chunk := 8.0
	var x0 := _bounds.position.x - 16.0
	var z0 := _bounds.position.z - 16.0
	var x1 := _bounds.end.x + 16.0
	var z1 := _bounds.end.z + 16.0
	var cells: Dictionary = {}
	var density := 3.2  # cards per m2
	var count := int((x1 - x0) * (z1 - z0) * density)
	for k in count:
		var x := _rng.randf_range(x0, x1)
		var z := _rng.randf_range(z0, z1)
		if x < _bounds.position.x + 3.0:
			continue  # cliff
		var ok := true
		for a in avoid:
			var dd := Vector2(x - a.x, z - a.y).length()
			if dd < a.z - (0.0 if a.w > 0.5 else _rng.randf() * 1.2):
				ok = false
				break
		if not ok:
			continue
		# Clumpy coverage: thin where the slow noise is low.
		var n := 0.5 + 0.5 * sin(x * 0.21 + 1.3) * cos(z * 0.17 - 0.7)
		if _rng.randf() > 0.25 + 0.75 * n:
			continue
		var inside := x > _bounds.position.x and x < _bounds.end.x and z > _bounds.position.z and z < _bounds.end.z
		var y := ground_y(x, z) if inside else _outer_y(x, z)
		var s := _rng.randf_range(0.7, 1.35)
		# Kind patches: tall thin grass along the fence, dry and broad-leaf patches by noise, low tufts mixed in.
		var edge_d := minf(minf(x - _bounds.position.x, _bounds.end.x - x), minf(z - _bounds.position.z, _bounds.end.z - z))
		var dry_n := sin(x * 0.09 + 2.1) * cos(z * 0.12 + 0.4)
		var fl_n := sin(x * 0.23 - 0.8) * sin(z * 0.19 + 1.7)
		var kind := 0
		if edge_d < 5.0 and _rng.randf() < 0.7 - edge_d * 0.1:
			kind = 1
		elif dry_n > 0.45 and _rng.randf() < 0.8:
			kind = 2
		elif fl_n > 0.4 and _rng.randf() < 0.55:
			kind = 3
		elif _rng.randf() < 0.22:
			kind = 4
		elif _rng.randf() < 0.08:
			kind = 1
		var key := Vector2i(int(floor((x - x0) / chunk)), int(floor((z - z0) / chunk)))
		if not cells.has(key):
			cells[key] = []
		(cells[key] as Array).append([Transform3D(Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3(s, s * _rng.randf_range(0.8, 1.3), s)), Vector3(x, y - 0.03, z)), kind])
	var node := Node3D.new()
	node.name = "Grass"
	add_child(node)
	for key in cells:
		var items: Array = cells[key]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_custom_data = true
		mm.mesh = card
		mm.instance_count = items.size()
		for i in items.size():
			mm.set_instance_transform(i, items[i][0])
			mm.set_instance_custom_data(i, Color(float(items[i][1]) / 4.0, _rng.randf(), 0.0, 0.0))
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mmi.visibility_range_end = 38.0
		node.add_child(mmi)


## Two crossed quads, UV.y = 0 at the root.
func _grass_card_mesh(w: float, h: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in 2:
		var a := k * PI * 0.5 + 0.4
		var d := Vector3(cos(a), 0.0, sin(a)) * w * 0.5
		var p := [-d, d, d + Vector3(0, h, 0), -d + Vector3(0, h, 0)]
		var uv := [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]
		for idx in [0, 1, 2, 0, 2, 3]:
			st.set_normal(Vector3.UP)
			st.set_uv(uv[idx])
			st.add_vertex(p[idx])
	return st.commit()


## Dig-site fence along the camp edge: wooden stakes with two rows of sagging red/white tape.
## The west side is the cliff and stays open; the invisible boundary walls still block the player.
func _build_fence() -> void:
	var inset := 1.2
	var x0 := _bounds.position.x + 7.0
	var x1 := _bounds.end.x - inset
	var z0 := _bounds.position.z + inset
	var z1 := _bounds.end.z - inset
	var path: Array[Vector2] = [Vector2(x0, z0), Vector2(x1, z0), Vector2(x1, z1), Vector2(x0, z1)]
	var posts: Array[Vector3] = []
	for e in 3:
		var a := path[e]
		var b := path[e + 1]
		var n := int(ceil(a.distance_to(b) / 3.2))
		for k in n + (1 if e == 2 else 0):
			var p := a.lerp(b, float(k) / float(n))
			p += Vector2(_rng.randf_range(-0.15, 0.15), _rng.randf_range(-0.15, 0.15))
			posts.append(Vector3(p.x, ground_y(p.x, p.y), p.y))
	var wood := _mat(Color(0.33, 0.24, 0.15), 1.0)
	var stake := BoxMesh.new()
	stake.size = Vector3(0.07, 1.25, 0.07)
	var post_xf: Array[Transform3D] = []
	var tops: Array[Vector3] = []
	for p in posts:
		var tilt := Basis.from_euler(Vector3(_rng.randf_range(-0.06, 0.06), _rng.randf() * TAU, _rng.randf_range(-0.06, 0.06)))
		var xf := Transform3D(tilt, p + tilt * Vector3(0, 0.5, 0))
		post_xf.append(xf)
		tops.append(xf * Vector3(0, 0.55, 0))
	var node := Node3D.new()
	node.name = "Fence"
	add_child(node)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = stake
	mm.instance_count = post_xf.size()
	for i in post_xf.size():
		mm.set_instance_transform(i, post_xf[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = wood
	node.add_child(mmi)
	# Tape: two rows, each span sags in the middle, UV.x in meters for the stripes.
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for row in [0.0, -0.4]:
		var u := 0.0
		for i in tops.size() - 1:
			var a: Vector3 = tops[i] + Vector3(0, row, 0)
			var b: Vector3 = tops[i + 1] + Vector3(0, row, 0)
			if Vector2(a.x - b.x, a.z - b.z).length() > 6.0:
				continue
			var segs := 6
			var sag := 0.06 + _rng.randf() * 0.08
			var prev := a
			var span_len := a.distance_to(b)
			for k in range(1, segs + 1):
				var t := float(k) / segs
				var p := a.lerp(b, t) - Vector3(0, sag * 4.0 * t * (1.0 - t), 0)
				var u0 := u + span_len * float(k - 1) / segs
				var u1 := u + span_len * t
				var h := Vector3(0, 0.05, 0)
				var q: Array[Vector3] = [prev - h, p - h, p + h, prev + h]
				var uv: Array[Vector2] = [Vector2(u0, 0), Vector2(u1, 0), Vector2(u1, 1), Vector2(u0, 1)]
				for idx in [0, 1, 2, 0, 2, 3]:
					st.set_normal(Vector3.UP)
					st.set_uv(uv[idx])
					st.add_vertex(q[idx])
				prev = p
			u += span_len
	var tape := MeshInstance3D.new()
	tape.mesh = st.commit()
	var tm := ShaderMaterial.new()
	tm.shader = load("res://shaders/tape.gdshader") as Shader
	tape.material_override = tm
	tape.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.add_child(tape)
	# Collision: a thin wall along every taped span (the tape blocks the player like a fence).
	var body := StaticBody3D.new()
	body.name = "FenceCollision"
	node.add_child(body)
	for i in posts.size() - 1:
		var a := posts[i]
		var b := posts[i + 1]
		var flat := Vector2(b.x - a.x, b.z - a.z)
		if flat.length() > 6.0:
			continue
		var cs := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(flat.length() + 0.1, 2.0, 0.2)
		cs.shape = box
		var mid := (a + b) * 0.5
		cs.transform = Transform3D(Basis(Vector3.UP, atan2(-flat.y, flat.x)), Vector3(mid.x, maxf(a.y, b.y) + 0.6, mid.z))
		body.add_child(cs)


func _build_border_rocks() -> void:
	var node := Node3D.new()
	var x0 := _bounds.position.x + 0.6
	var x1 := _bounds.end.x - 0.6
	var z0 := _bounds.position.z + 0.6
	var z1 := _bounds.end.z - 0.6
	var step := 4.5
	var x := x0 + 4.0
	while x < x1:
		for z in [z0, z1]:
			_border_rock(node, x + _rng.randf_range(-1.0, 1.0), z + _rng.randf_range(-0.5, 0.5))
		x += step
	var z := z0 + 4.0
	while z < z1:
		_border_rock(node, x1 + _rng.randf_range(-0.5, 0.5), z + _rng.randf_range(-1.0, 1.0))
		z += step
	_add_prop("Prop_BorderRocks", node, Vector3.ZERO)


func _border_rock(parent: Node3D, x: float, z: float) -> void:
	var s := Vector3(_rng.randf_range(1.6, 3.2), _rng.randf_range(1.2, 2.8), _rng.randf_range(1.6, 3.2))
	var g := ground_y(x, z)
	_rock(parent, Vector3(x, g + s.y * 0.3, z), s)


# ------------------------------------------------------------------ cave mouth

func _build_cave_mouth(box: AABB) -> void:
	var wx := _bounds.position.x
	var cz := box.get_center().z
	var gy := ground_y(wx + 2.0, cz)
	if ModelLib.has("cave_mouth"):
		_build_model_cave_mouth(wx, cz, gy)
		return
	var node := Node3D.new()
	# Pillars and lintel around the opening (clear gap ~3 m wide, ~3.4 m tall).
	for zp in [cz - 2.7, cz + 2.9]:
		_rock(node, Vector3(wx + 0.3, gy + 0.9, zp), Vector3(2.8, 2.4, 2.4))
		_rock(node, Vector3(wx + 0.3, gy + 2.7, zp), Vector3(2.5, 2.2, 2.2))
	for i in 3:
		_rock(node, Vector3(wx + 0.2, gy + 4.3, cz - 2.0 + i * 2.0), Vector3(2.8, 1.8, 2.5))
	# Cliff wall along the west edge (skipping the opening), then a taller back row.
	var z := _bounds.position.z - 2.0
	while z < _bounds.end.z + 2.0:
		if absf(z - cz) > 5.2:
			var s := Vector3(_rng.randf_range(3.5, 5.0), _rng.randf_range(5.0, 9.0), _rng.randf_range(3.0, 4.5))
			var gz := ground_y(wx + 1.0, clampf(z, _bounds.position.z + 1.0, _bounds.end.z - 1.0))
			_rock(node, Vector3(wx - 0.2 + _rng.randf_range(-0.5, 0.5), gz + s.y * 0.35, z), s)
		var tall := Vector3(_rng.randf_range(5.0, 7.0), _rng.randf_range(8.0, 13.0), _rng.randf_range(4.0, 6.0))
		_rock(node, Vector3(wx - 3.5, gy + tall.y * 0.3, z), tall, false)
		z += 3.4
	_rock(node, Vector3(wx - 2.5, gy + 9.0, cz), Vector3(6.0, 6.0, 8.0), false)
	# Dark interior.
	var dark := _mat(Color(0, 0, 0))
	dark.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dark.cull_mode = BaseMaterial3D.CULL_DISABLED
	var q := QuadMesh.new()
	q.size = Vector2(4.8, 4.2)
	_mesh(node, q, dark, Vector3(wx - 0.4, gy + 2.0, cz), Vector3(0.0, 90.0, 0.0))
	_add_prop("Prop_CaveMouth", node, Vector3.ZERO)

	var lbl := Label3D.new()
	lbl.text = "ПЕЩЕРА"
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.font_size = 64
	lbl.pixel_size = 0.008
	lbl.modulate = Color(1.0, 0.8, 0.4)
	add_child(lbl)
	lbl.position = Vector3(wx + 2.5, gy + 5.6, cz)

	cave_enter_area = _make_area("CaveEnterArea", Vector3(wx + 1.5, gy + 1.8, cz), Vector3(3.0, 3.6, 3.6))
	var rx := wx + 6.0
	return_pos = Vector3(rx, ground_y(rx, cz) + 0.3, cz)


## cave_mouth.glb: cliff with a timber-framed tunnel, opening faces +Z in the model, +X (east) in the lobby.
func _build_model_cave_mouth(wx: float, cz: float, gy: float) -> void:
	var node := Node3D.new()
	var model := ModelLib.instance("cave_mouth")
	node.add_child(model)
	ModelLib.make_glow(model, Color(1.0, 0.7, 0.35), 3.5)
	ModelLib.add_trimesh_collision(model)
	var ox := wx + 3.0
	var origin := Vector3(ox, ground_y(ox, cz), cz)
	var yaw := PI * 0.5
	var mb := ModelLib.bounds(model)
	var half_w := maxf(mb.size.x * 0.5, 5.0)
	# Rock wall continues the cliff along the west edge beyond the model.
	var wall := Node3D.new()
	var z := _bounds.position.z - 2.0
	while z < _bounds.end.z + 2.0:
		if absf(z - cz) > half_w - 1.0:
			var s := Vector3(_rng.randf_range(3.5, 5.0), _rng.randf_range(5.0, 9.0), _rng.randf_range(3.0, 4.5))
			var gz := ground_y(wx + 1.0, clampf(z, _bounds.position.z + 1.0, _bounds.end.z - 1.0))
			_rock(wall, Vector3(wx - 0.2 + _rng.randf_range(-0.5, 0.5), gz + s.y * 0.35, z), s)
		var tall := Vector3(_rng.randf_range(5.0, 7.0), _rng.randf_range(8.0, 13.0), _rng.randf_range(4.0, 6.0))
		_rock(wall, Vector3(wx - 5.0, gy + tall.y * 0.3, z), tall, false)
		z += 3.4
	_add_prop("Prop_CliffRocks", wall, Vector3.ZERO)
	_add_prop("Prop_CaveMouth", node, origin, yaw)

	var to_world := Transform3D(Basis(Vector3.UP, yaw), origin)
	var tp := ModelLib.find(model, "TeleportPoint")
	var tp_pos := to_world * (ModelLib.rel_xf(model, tp).origin if tp != null else Vector3(0.0, 1.5, -1.5))
	cave_enter_area = _make_area("CaveEnterArea", tp_pos + Vector3(0.0, 0.3, 0.0), Vector3(1.6, 3.6, 3.4))
	var sp := ModelLib.find(model, "SignPoint")
	var lbl := Label3D.new()
	lbl.text = "ПЕЩЕРА"
	lbl.font_size = 64
	lbl.pixel_size = 0.005
	lbl.modulate = Color(1.0, 0.85, 0.55)
	lbl.outline_size = 8
	add_child(lbl)
	if sp != null:
		var sxf := to_world * ModelLib.rel_xf(model, sp)
		lbl.transform = Transform3D(Basis(Vector3.UP, yaw), sxf.origin + Basis(Vector3.UP, yaw) * Vector3(0, 0, 0.03))
	else:
		lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		lbl.position = origin + Vector3(1.0, 5.0, 0.0)
	var rx := ox + 4.0
	return_pos = Vector3(rx, ground_y(rx, cz) + 0.3, cz)


# ------------------------------------------------------------------ tents, fire, clutter

func _build_tent(color: Color, lit: bool, index: int = 0) -> Node3D:
	if ModelLib.has("tent"):
		return _build_model_tent(index)
	var n := Node3D.new()
	var canvas := _mat(color, 1.0)
	if lit:
		canvas.emission_enabled = true
		canvas.emission = Color(1.0, 0.6, 0.25)
		canvas.emission_energy_multiplier = 0.3
	var prism := PrismMesh.new()
	prism.size = Vector3(4.2, 2.6, 5.4)
	_mesh(n, prism, canvas, Vector3(0, 1.3, 0))
	var door := PrismMesh.new()
	door.size = Vector3(1.5, 2.0, 0.06)
	_mesh(n, door, _mat(Color(0.03, 0.03, 0.03)), Vector3(0, 1.0, 2.72))
	_box_body(n, Vector3(3.4, 2.0, 5.2), Vector3(0, 1.0, 0))
	if lit:
		_omni(n, Color(1.0, 0.65, 0.3), 1.4, 7.0, Vector3(0, 1.3, 0.5))
	return n


## Walkable tent from tent.glb (entrance +Z) with a cot, table, chairs, book and a hanging lantern.
func _build_model_tent(index: int) -> Node3D:
	var n := Node3D.new()
	var shell := ModelLib.instance("tent")
	n.add_child(shell)
	shell.position.y = 0.02  # user's tent has a floor: keep it just above the ground
	var b := ModelLib.bounds(shell)
	var hw := b.size.x * 0.5
	var hl := b.size.z * 0.5
	var cz := b.get_center().z
	# Box walls with a 1.3 m gap at the user's door slit (+Z); the canvas flaps are walked through.
	var t := 0.2
	var wh := 3.0
	var gap := 1.3
	var side_w := hw - gap * 0.5
	_box_body(n, Vector3(t, wh, b.size.z), Vector3(-hw + t * 0.5, wh * 0.5, cz))
	_box_body(n, Vector3(t, wh, b.size.z), Vector3(hw - t * 0.5, wh * 0.5, cz))
	_box_body(n, Vector3(b.size.x, wh, t), Vector3(0.0, wh * 0.5, cz - hl + t * 0.5))
	for sx in [-1.0, 1.0]:
		_box_body(n, Vector3(side_w, wh, t), Vector3(sx * (gap * 0.5 + side_w * 0.5), wh * 0.5, cz + hl - t * 0.5))
	var cots: Array[String] = ["cot_a", "cot_b", "cot_c"]
	var cot := _furniture(n, cots[index % cots.size()], Vector3(-hw * 0.52, 0.0, cz - hl * 0.2), 0.0, true)
	n.set_meta("cot_local", Vector3(-hw * 0.52, 0.0, cz - hl * 0.2))
	if cot == null:
		var cm := BoxMesh.new()
		cm.size = Vector3(0.75, 0.4, 2.0)
		_mesh(n, cm, _mat(Color(0.3, 0.35, 0.45)), Vector3(-hw * 0.52, 0.2, cz - hl * 0.2))
	var tpos := Vector3(hw * 0.38, 0.0, cz - hl * 0.38)
	var table := _furniture(n, "camp_table", tpos, deg_to_rad(8.0 * index))
	var top_y := 0.7
	if table != null:
		top_y = ModelLib.bounds(table).end.y * PROP_SCALE
	for side in [-1.0, 1.0]:
		var cp := tpos + Vector3(0.0, 0.0, side * 0.62 * PROP_SCALE)
		_furniture(n, "camp_chair", cp, (0.0 if side < 0.0 else PI) + _rng.randf_range(-0.3, 0.3))
	var book := ModelLib.instance("book")
	if book != null:
		book.scale = Vector3.ONE * PROP_SCALE
		book.position = tpos + Vector3(_rng.randf_range(-0.1, 0.1), top_y + 0.005, 0.0)
		book.rotation.y = _rng.randf_range(-0.6, 0.6)
		n.add_child(book)
	n.set_meta("book_local", tpos + Vector3(0.0, top_y + 0.05, 0.0))
	n.set_meta("door_z", cz + hl)
	var lantern := ModelLib.instance("hanging_lantern")
	var lamp_pos := Vector3(tpos.x * 0.5, minf(2.9, b.end.y - 0.6), tpos.z)
	if lantern != null:
		lantern.scale = Vector3.ONE * PROP_SCALE
		lantern.position = lamp_pos
		ModelLib.make_glow(lantern, Color(1.0, 0.7, 0.35), 3.0)
		n.add_child(lantern)
	_omni(n, Color(1.0, 0.65, 0.3), 1.3, 6.0, lamp_pos + Vector3(0.0, -0.3, 0.0))
	return n


## Places a furniture glb on the tent floor with a box collider. Long side of cots goes along Z.
func _furniture(parent: Node3D, model: String, pos: Vector3, yaw: float, long_z: bool = false) -> Node3D:
	var m := ModelLib.instance(model)
	if m == null:
		return null
	m.scale = Vector3.ONE * PROP_SCALE
	var b := ModelLib.bounds(m)
	b = AABB(b.position * PROP_SCALE, b.size * PROP_SCALE)
	if long_z and b.size.x > b.size.z:
		yaw += PI * 0.5
	m.position = pos
	m.rotation.y = yaw
	parent.add_child(m)
	var body := _box_body(parent, Vector3(b.size.x * 0.9, b.size.y, b.size.z * 0.9), pos + Vector3(0.0, b.size.y * 0.5, 0.0), yaw)
	body.name = "Col_" + model
	return m


func _build_campfire() -> void:
	var n := Node3D.new()
	var model := ModelLib.instance("campfire")
	if model != null:
		n.add_child(model)
		ModelLib.make_glow(model, Color(1.0, 0.45, 0.12), 4.0)
		_fire_light = _omni(n, Color(1.0, 0.6, 0.25), 3.0, 22.0, Vector3(0, 1.3, 0))
		_make_fire_particles(n)
		_box_body(n, Vector3(2.0, 0.8, 2.0), Vector3(0, 0.4, 0))
		_add_prop("Prop_Campfire", n, fire_position)
		return
	var wood := _mat(Color(0.22, 0.14, 0.08), 1.0)
	for i in 6:
		var a := TAU * float(i) / 6.0
		var log_mesh := CylinderMesh.new()
		log_mesh.top_radius = 0.09
		log_mesh.bottom_radius = 0.09
		log_mesh.height = 1.1
		var l := _mesh(n, log_mesh, wood, Vector3(cos(a) * 0.3, 0.2, sin(a) * 0.3))
		l.rotation = Vector3(0.0, -a, deg_to_rad(65.0))
	var stone_mat := _mat(Color(0.3, 0.3, 0.3), 1.0)
	for i in 10:
		var a := TAU * float(i) / 10.0
		var sm := SphereMesh.new()
		sm.radius = 0.16
		sm.height = 0.22
		sm.radial_segments = 6
		sm.rings = 3
		_mesh(n, sm, stone_mat, Vector3(cos(a) * 0.85, 0.08, sin(a) * 0.85))
	_fire_light = _omni(n, Color(1.0, 0.6, 0.25), 3.0, 22.0, Vector3(0, 1.5, 0))
	_make_fire_particles(n)
	_box_body(n, Vector3(1.6, 0.8, 1.6), Vector3(0, 0.4, 0))
	_add_prop("Prop_Campfire", n, fire_position)


func _make_fire_particles(parent: Node3D) -> void:
	var soft := GradientTexture2D.new()
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	soft.gradient = g
	soft.fill = GradientTexture2D.FILL_RADIAL
	soft.fill_from = Vector2(0.5, 0.5)
	soft.fill_to = Vector2(1.0, 0.5)
	soft.width = 64
	soft.height = 64
	var pm := StandardMaterial3D.new()
	pm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	pm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	pm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	pm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	pm.vertex_color_use_as_albedo = true
	pm.albedo_texture = soft
	pm.billboard_keep_scale = true
	var quad := QuadMesh.new()
	quad.size = Vector2(0.6, 0.6)
	quad.material = pm
	var flames := CPUParticles3D.new()
	flames.amount = 18
	flames.lifetime = 0.9
	flames.mesh = quad
	flames.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	flames.emission_sphere_radius = 0.28
	flames.direction = Vector3.UP
	flames.spread = 10.0
	flames.initial_velocity_min = 0.7
	flames.initial_velocity_max = 1.4
	flames.gravity = Vector3(0, 0.4, 0)
	flames.scale_amount_min = 0.6
	flames.scale_amount_max = 1.2
	var shrink := Curve.new()
	shrink.add_point(Vector2(0, 1.0))
	shrink.add_point(Vector2(1, 0.2))
	flames.scale_amount_curve = shrink
	var ramp := Gradient.new()
	ramp.set_color(0, Color(1.0, 0.85, 0.3, 0.9))
	ramp.set_color(1, Color(0.7, 0.1, 0.0, 0.0))
	ramp.add_point(0.4, Color(1.0, 0.45, 0.08, 0.7))
	flames.color_ramp = ramp
	flames.position = Vector3(0, 0.35, 0)
	parent.add_child(flames)

	var spark_quad := QuadMesh.new()
	spark_quad.size = Vector2(0.05, 0.05)
	spark_quad.material = pm
	var sparks := CPUParticles3D.new()
	sparks.amount = 8
	sparks.lifetime = 1.8
	sparks.mesh = spark_quad
	sparks.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	sparks.emission_sphere_radius = 0.2
	sparks.direction = Vector3.UP
	sparks.spread = 35.0
	sparks.initial_velocity_min = 1.5
	sparks.initial_velocity_max = 3.0
	sparks.gravity = Vector3(0, -1.2, 0)
	var sramp := Gradient.new()
	sramp.set_color(0, Color(1.0, 0.9, 0.4, 1.0))
	sramp.set_color(1, Color(1.0, 0.3, 0.0, 0.0))
	sparks.color_ramp = sramp
	sparks.position = Vector3(0, 0.5, 0)
	parent.add_child(sparks)


func _build_clutter(equip_ref: Vector3, tents: Array[Vector3]) -> void:
	var crate_mat := _mat(Color(0.4, 0.3, 0.18), 1.0)
	var bm := BoxMesh.new()
	bm.size = Vector3(0.8, 0.7, 0.8)
	var crates := Node3D.new()
	var base := _snap(equip_ref.x + 3.5, equip_ref.z + 1.5)
	for i in 3:
		var off := Vector3(float(i % 2) * 0.9, 0.35 + (0.7 if i == 2 else 0.0), float(i / 2) * 0.1)
		_mesh(crates, bm, crate_mat, off + Vector3(0, 0.0, 0))
	_box_body(crates, Vector3(1.7, 0.7, 0.8), Vector3(0.45, 0.35, 0.0))
	_add_prop("Prop_Crates_1", crates, base)
	var barrel := Node3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.35
	cyl.bottom_radius = 0.35
	cyl.height = 0.9
	_mesh(barrel, cyl, _mat(Color(0.2, 0.3, 0.35), 0.6), Vector3(0, 0.45, 0))
	_box_body(barrel, Vector3(0.7, 0.9, 0.7), Vector3(0, 0.45, 0))
	if not tents.is_empty():
		var t := tents[0]
		_add_prop("Prop_Barrel_1", barrel, _snap(t.x + 3.2, t.z + 3.2))
	# Log seats around the fire (one in front of each friend) and a stump.
	if ModelLib.has("log_seat_a"):
		var seats: Array[String] = ["log_seat_a", "log_seat_b", "log_seat_a", "stump"]
		var angles: Array[float] = [110.0, 165.0, 220.0, 300.0]
		for i in seats.size():
			var a := deg_to_rad(angles[i] + _rng.randf_range(-6.0, 6.0))
			var r := 2.45 if seats[i] != "stump" else 2.2
			var seat := Node3D.new()
			var m := ModelLib.instance(seats[i])
			m.scale = Vector3.ONE * 1.25
			seat.add_child(m)
			var b := ModelLib.bounds(m)
			_box_body(seat, b.size * 1.25 * Vector3(0.95, 1.0, 0.8), b.get_center() * 1.25)
			var seat_pos := _snap(fire_position.x + cos(a) * r, fire_position.z + sin(a) * r)
			_add_prop("Prop_Seat_%d" % (i + 1), seat, seat_pos, -a - PI * 0.5 + _rng.randf_range(-0.15, 0.15))
			if seats[i] == "stump":
				stump_pos = seat_pos
			else:
				# x/z = log center on the ground, y = log top height above the ground.
				_seat_spots.append(seat_pos)
				_seat_tops.append(b.end.y * 1.25)
				seat_height = b.end.y * 1.25
		return
	for i in 3:
		var a := deg_to_rad(20.0 + i * 55.0)
		var seat := Node3D.new()
		var lm := CylinderMesh.new()
		lm.top_radius = 0.16
		lm.bottom_radius = 0.16
		lm.height = 1.4
		_mesh(seat, lm, _mat(Color(0.3, 0.2, 0.12), 1.0), Vector3(0, 0.22, 0), Vector3(0, 0, 90))
		_add_prop("Prop_Seat_%d" % (i + 1), seat, _snap(fire_position.x + cos(a) * 3.0, fire_position.z + sin(a) * 3.0), -a)


func _build_lanterns() -> void:
	var from := fire_position
	var to := Vector3(_bounds.position.x + 6.0, 0.0, cave_enter_area.position.z)
	var dir := (to - from)
	dir.y = 0.0
	var side := Vector3(-dir.z, 0.0, dir.x).normalized()
	for i in 5:
		var t := 0.2 + 0.17 * i
		var p := from.lerp(to, t) + side * (2.6 if i % 2 == 0 else -2.6)
		var crates: Array[String] = ["crate_lantern_a", "crate_lantern_b", "crate_lantern_c"]
		var crate := ModelLib.instance(crates[i % crates.size()])
		if crate != null:
			var cn := Node3D.new()
			crate.scale = Vector3.ONE * PROP_SCALE
			cn.add_child(crate)
			ModelLib.make_glow(crate, Color(1.0, 0.72, 0.35), 3.0)
			var lp := ModelLib.find(crate, "LightPoint")
			var light_pos := (ModelLib.rel_xf(crate, lp).origin if lp != null else Vector3(0.0, ModelLib.bounds(crate).end.y - 0.2, 0.0)) * PROP_SCALE
			_omni(cn, Color(1.0, 0.72, 0.4), 1.2, 10.0, light_pos + Vector3(0.0, 0.1, 0.0))
			var cb0 := ModelLib.bounds(crate)
			var cb := AABB(cb0.position * PROP_SCALE, cb0.size * PROP_SCALE)
			_box_body(cn, cb.size * Vector3(0.9, 1.0, 0.9), cb.get_center())
			_add_prop("Prop_Lantern_%d" % (i + 1), cn, _snap(p.x, p.z), _rng.randf() * TAU)
			continue
		var n := Node3D.new()
		var pole := CylinderMesh.new()
		pole.top_radius = 0.04
		pole.bottom_radius = 0.05
		pole.height = 2.4
		_mesh(n, pole, _mat(Color(0.12, 0.09, 0.06), 1.0), Vector3(0, 1.2, 0))
		var lamp := BoxMesh.new()
		lamp.size = Vector3(0.22, 0.3, 0.22)
		var lm := _mat(Color(1.0, 0.75, 0.35), 0.4, 2.0)
		_mesh(n, lamp, lm, Vector3(0, 2.5, 0))
		_omni(n, Color(1.0, 0.72, 0.4), 0.9, 8.0, Vector3(0, 2.4, 0))
		_box_body(n, Vector3(0.3, 2.4, 0.3), Vector3(0, 1.2, 0))
		_add_prop("Prop_Lantern_%d" % (i + 1), n, _snap(p.x, p.z))


# ------------------------------------------------------------------ tables

func _build_table(size: Vector3) -> Node3D:
	var n := Node3D.new()
	var model := ModelLib.instance("table_user")
	if model != null:
		# User's table stretched to the size; legs go 0.4 m into the ground for slopes.
		var b := ModelLib.bounds(model)
		var full := Vector3(size.x, size.y + 0.4, size.z)
		model.scale = full / b.size
		model.position = Vector3(-b.get_center().x * model.scale.x, -0.4 - b.position.y * model.scale.y, -b.get_center().z * model.scale.z)
		n.add_child(model)
		_box_body(n, full, Vector3(0, (size.y - 0.4) * 0.5, 0))
		return n
	var wood := _mat(Color(0.36, 0.25, 0.15), 0.9)
	var top := BoxMesh.new()
	top.size = Vector3(size.x, 0.08, size.z)
	_mesh(n, top, wood, Vector3(0, size.y - 0.04, 0))
	var leg_h := size.y - 0.08 + 0.4
	var leg := BoxMesh.new()
	leg.size = Vector3(0.1, leg_h, 0.1)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			_mesh(n, leg, wood, Vector3(sx * (size.x * 0.5 - 0.1), (size.y - 0.08 - 0.4) * 0.5, sz * (size.z * 0.5 - 0.1)))
	_box_body(n, Vector3(size.x, size.y + 0.4, size.z), Vector3(0, (size.y - 0.4) * 0.5, 0))
	return n


func _table_pose(ref: Vector3) -> Array:
	var p := _snap(ref.x, ref.z)
	var d := spawn_pos - p
	return [p, atan2(d.x, d.z)]  # local +Z faces the spawn side


func _build_equip_table(ref: Vector3) -> void:
	var pose := _table_pose(ref)
	var pos: Vector3 = pose[0]
	var yaw: float = pose[1]
	_equip_center = pos + Vector3(0, TABLE_H, 0)
	equip_xf = Transform3D(Basis(Vector3.UP, yaw), pos)
	var size := Vector3(4.2, TABLE_H, 1.7)
	_add_prop("Prop_EquipTable", _build_table(size), pos, yaw)
	var items := Node3D.new()
	var xs: Array[float] = [-1.1, 0.0, 1.1]
	for i in ITEM_IDS.size():
		var id := ITEM_IDS[i]
		var item := _build_item(id)
		item.position = Vector3(xs[i], TABLE_H, 0.0)
		items.add_child(item)
		_item_nodes[id] = item
	_add_prop("Prop_EquipItems", items, pos, yaw)
	_omni(self, Color(1.0, 0.85, 0.6), 1.2, 9.0, pos + Vector3(0, 2.6, 0))
	equip_area = _make_area("EquipArea", pos + Vector3(0, 2.0, 0), Vector3(size.x + 3.0, 6.0, size.z + 3.0), yaw)
	# Tutorial board.
	var lbl := Label3D.new()
	lbl.text = "СНАРЯЖЕНИЕ"
	lbl.font_size = 48
	lbl.pixel_size = 0.006
	lbl.modulate = Color(1.0, 0.9, 0.6)
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	add_child(lbl)
	lbl.position = pos + Vector3(0, 2.1, 0)


func _item_mat(id: String, color: Color, rough: float = 0.7) -> StandardMaterial3D:
	var m := _mat(color, rough)
	if not _item_mats.has(id):
		_item_mats[id] = []
	(_item_mats[id] as Array).append(m)
	return m


func _build_item(id: String) -> Node3D:
	var n := Node3D.new()
	n.name = "Item_" + id
	var user_models := {"radar": ["radar_user", 0.62], "sieve": ["sieve_user", 0.58]}
	if user_models.has(id) and ModelLib.has(str(user_models[id][0])):
		var m := ModelLib.instance(str(user_models[id][0]))
		var b := ModelLib.bounds(m)
		var s := float(user_models[id][1]) / maxf(b.size.x, b.size.z)
		m.scale = Vector3.ONE * s
		m.position = Vector3(-b.get_center().x * s, -b.position.y * s, -b.get_center().z * s)
		n.add_child(m)
		_register_item_surfaces(id, m)
		return n
	match id:
		"map":
			var b := BoxMesh.new()
			b.size = Vector3(0.5, 0.012, 0.36)
			_mesh(n, b, _item_mat(id, Color(0.8, 0.72, 0.5)), Vector3(0, 0.006, 0))
			var line := BoxMesh.new()
			line.size = Vector3(0.36, 0.004, 0.012)
			var lm := _item_mat(id, Color(0.5, 0.15, 0.1))
			_mesh(n, line, lm, Vector3(0, 0.014, 0.05), Vector3(0, 12, 0))
			_mesh(n, line, lm, Vector3(0, 0.014, -0.06), Vector3(0, -20, 0))
		"radar":
			var b := BoxMesh.new()
			b.size = Vector3(0.34, 0.08, 0.26)
			_mesh(n, b, _item_mat(id, Color(0.18, 0.2, 0.18)), Vector3(0, 0.04, 0))
			var d := CylinderMesh.new()
			d.top_radius = 0.1
			d.bottom_radius = 0.1
			d.height = 0.02
			_mesh(n, d, _item_mat(id, Color(0.1, 0.5, 0.2)), Vector3(0.04, 0.09, 0))
			var h := CylinderMesh.new()
			h.top_radius = 0.015
			h.bottom_radius = 0.015
			h.height = 0.3
			_mesh(n, h, _item_mat(id, Color(0.3, 0.3, 0.3)), Vector3(-0.2, 0.15, 0), Vector3(0, 0, 70))
		"sieve":
			var t := TorusMesh.new()
			t.inner_radius = 0.16
			t.outer_radius = 0.2
			_mesh(n, t, _item_mat(id, Color(0.4, 0.28, 0.15)), Vector3(0, 0.04, 0))
			var m := CylinderMesh.new()
			m.top_radius = 0.17
			m.bottom_radius = 0.17
			m.height = 0.01
			_mesh(n, m, _item_mat(id, Color(0.55, 0.55, 0.55)), Vector3(0, 0.04, 0))
		"camera":
			var b := BoxMesh.new()
			b.size = Vector3(0.22, 0.14, 0.1)
			_mesh(n, b, _item_mat(id, Color(0.12, 0.12, 0.14)), Vector3(0, 0.07, 0))
			var lens := CylinderMesh.new()
			lens.top_radius = 0.045
			lens.bottom_radius = 0.05
			lens.height = 0.07
			_mesh(n, lens, _item_mat(id, Color(0.3, 0.35, 0.4), 0.3), Vector3(0, 0.07, 0.08), Vector3(90, 0, 0))
			var fl := BoxMesh.new()
			fl.size = Vector3(0.05, 0.03, 0.02)
			_mesh(n, fl, _item_mat(id, Color(0.95, 0.95, 0.9), 0.3), Vector3(0.07, 0.15, 0.03))
		"bag":
			var c := CapsuleMesh.new()
			c.radius = 0.13
			c.height = 0.42
			_mesh(n, c, _item_mat(id, Color(0.35, 0.3, 0.15), 1.0), Vector3(0, 0.13, 0), Vector3(0, 0, 90))
			var strap := BoxMesh.new()
			strap.size = Vector3(0.05, 0.28, 0.28)
			_mesh(n, strap, _item_mat(id, Color(0.15, 0.12, 0.08), 1.0), Vector3(0, 0.13, 0))
	return n


## Gives every surface of a model its own material copy so hover/equipped glow works on it.
func _register_item_surfaces(id: String, root: Node) -> void:
	for c in root.get_children():
		if c is MeshInstance3D:
			var mi := c as MeshInstance3D
			for s in mi.mesh.get_surface_count():
				var src := mi.mesh.surface_get_material(s) as StandardMaterial3D
				if src == null:
					continue
				var m := src.duplicate() as StandardMaterial3D
				mi.set_surface_override_material(s, m)
				if not _item_mats.has(id):
					_item_mats[id] = []
				(_item_mats[id] as Array).append(m)
		_register_item_surfaces(id, c)


func _set_item_mode(id: String, mode: int) -> void:
	if _item_mode.get(id, -1) == mode:
		return
	_item_mode[id] = mode
	for m in _item_mats.get(id, []):
		var mat := m as StandardMaterial3D
		mat.emission_enabled = mode > 0
		if mode == 2:
			mat.emission = Color(1.0, 0.9, 0.5)
			mat.emission_energy_multiplier = 0.8
		elif mode == 1:
			mat.emission = Color(0.3, 1.0, 0.4)
			mat.emission_energy_multiplier = 0.35


func _update_item_fx() -> void:
	var hovered := ""
	if GameState.phase == GameState.Phase.PLAYING:
		var cam := get_viewport().get_camera_3d()
		if cam != null and cam.global_position.distance_to(_equip_center) < 5.0:
			var o := cam.global_position
			var d := -cam.global_transform.basis.z
			var best := 0.28
			for id in _item_nodes:
				var c := (_item_nodes[id] as Node3D).global_position + Vector3(0, 0.08, 0)
				var t := (c - o).dot(d)
				if t < 0.2 or t > 5.0:
					continue
				var dist := (o + d * t).distance_to(c)
				if dist < best:
					best = dist
					hovered = str(id)
	hovered_item = hovered
	for id in ITEM_IDS:
		if id == hovered:
			_set_item_mode(id, 2)
		elif GameState.has_item(id):
			_set_item_mode(id, 1)
		else:
			_set_item_mode(id, 0)


func _build_jaw_table(ref: Vector3) -> void:
	var pose := _table_pose(ref)
	var pos: Vector3 = pose[0]
	var yaw: float = pose[1]
	var size := Vector3(4.4, TABLE_H, 2.3)
	jaw_xf = Transform3D(Basis(Vector3.UP, yaw), pos)
	_add_prop("Prop_JawTable", _build_table(size), pos, yaw)
	if ModelLib.has("jaw_frame"):
		_build_model_jaw(pos, yaw)
		_omni(self, Color(1.0, 0.9, 0.7), 1.6, 10.0, pos + Vector3(0, 3.8, 1.0))
		jaw_area = _make_area("JawArea", pos + Vector3(0, 2.0, 0), Vector3(size.x + 3.0, 6.0, size.z + 3.0), yaw)
		return
	var disp := Node3D.new()
	var frame_mat := _mat(Color(0.28, 0.28, 0.3), 0.5)
	var socket_mat := _mat(Color(0.08, 0.08, 0.09), 0.8)
	var tooth_mat := _mat(Color(0.98, 0.97, 0.92), 0.4, 0.2)
	# Horseshoe frame (opens toward the player side, +Z).
	var steps := 28
	var prev := Vector3.ZERO
	for i in steps + 1:
		var a := deg_to_rad(lerpf(-105.0, 105.0, float(i) / steps))
		var p := Vector3(sin(a) * 1.0, TABLE_H + 0.02, -cos(a) * 0.62)
		if i > 0:
			var d := p - prev
			var seg := BoxMesh.new()
			seg.size = Vector3(d.length() + 0.02, 0.04, 0.07)
			var mi := _mesh(disp, seg, frame_mat, (p + prev) * 0.5)
			mi.rotation.y = atan2(-d.z, d.x)
		prev = p
	for i in GameState.MAX_TEETH:
		var a := deg_to_rad(lerpf(-85.0, 85.0, float(i) / float(GameState.MAX_TEETH - 1)))
		var p := Vector3(sin(a) * 1.0, TABLE_H + 0.02, -cos(a) * 0.62)
		var sock := CylinderMesh.new()
		sock.top_radius = 0.085
		sock.bottom_radius = 0.085
		sock.height = 0.03
		_mesh(disp, sock, socket_mat, p + Vector3(0, 0.015, 0))
		var center_w := 1.0 - absf(float(i) - 4.5) / 4.5 * 0.35
		var cone := CylinderMesh.new()
		cone.top_radius = 0.0
		cone.bottom_radius = 0.07 * center_w
		cone.height = 0.34 * center_w
		var tooth := _mesh(disp, cone, tooth_mat, p + Vector3(0, 0.03 + cone.height * 0.5, 0))
		tooth.visible = false
		_jaw_teeth.append(tooth)
	_add_prop("Prop_JawDisplay", disp, pos, yaw)
	_omni(self, Color(1.0, 0.9, 0.7), 1.4, 9.0, pos + Vector3(0, 2.4, 0))
	jaw_area = _make_area("JawArea", pos + Vector3(0, 2.0, 0), Vector3(size.x + 3.0, 6.0, size.z + 3.0), yaw)


## jaw_frame.glb has Socket_00..23 (00-11 lower, 12-23 upper, +Y = growth direction, extras.size =
## tooth height). Most sockets come with old teeth; JAW_EMPTY sockets are filled by the player's finds.
## The 10 missing teeth are the big front ones (5 lower + 5 upper), filled from the center outward
## alternating jaws, so the gap in the smile shrinks with every find.
const JAW_EMPTY: Array[int] = [5, 17, 6, 18, 4, 16, 7, 19, 3, 15]
const TOOTH_MODELS: Array[String] = ["tooth_a", "tooth_b", "tooth_c", "tooth_d"]
const JAW_TOOTH_MULT := 1.4
const JAW_SINK := 0.22  # part of the tooth height inside the bone
const JAW_SEATS_JSON := "res://data/jaw_teeth.json"
var _jaw_holes: Array[MeshInstance3D] = []


func _build_model_jaw(pos: Vector3, yaw: float) -> void:
	var disp := Node3D.new()
	var frame := ModelLib.instance("jaw_frame")
	frame.position = Vector3(0.0, TABLE_H, 0.0)
	frame.scale = Vector3.ONE * JAW_SCALE
	disp.add_child(frame)
	var seats := _jaw_seats(frame)
	var empty_mat := _mat(Color(0.05, 0.04, 0.04), 1.0)
	var new_slots: Dictionary = {}
	var holes: Dictionary = {}
	for i in seats:
		var seat: Dictionary = seats[i]
		var h: float = float(seat["size"]) * JAW_TOOTH_MULT
		# Near the jaw corners the lower and upper teeth would grow into each other: a tooth takes
		# at most 45% of the gap to the opposite one; tiny ones are left out (hinge area).
		h = minf(h, float(seat["gap"]) * 0.45)
		if h < 0.08 and not (i in JAW_EMPTY):
			continue
		var tooth := ModelLib.instance(TOOTH_MODELS[(i * 7 + 3) % TOOTH_MODELS.size()])
		if tooth == null:
			continue
		var b: Basis = seat["basis"]
		var at: Vector3 = seat["pos"]
		# Root sunk into the bone so the tooth grows out of it, not stands on it.
		tooth.transform = Transform3D(b.scaled_local(Vector3.ONE * h), at - b.y * h * JAW_SINK)
		frame.add_child(tooth)
		jaw_all_teeth.append(tooth)
		if i in JAW_EMPTY:
			new_slots[i] = tooth
			tooth.visible = false
			var hole := CylinderMesh.new()
			hole.top_radius = h * 0.2
			hole.bottom_radius = h * 0.16
			hole.height = 0.012
			hole.radial_segments = 10
			var hm := _mesh(frame, hole, empty_mat)
			hm.transform = Transform3D(b, at - b.y * 0.003)  # flush with the bone edge
			holes[i] = hm
	_jaw_tooth_nodes.clear()
	_jaw_holes.clear()
	for i in JAW_EMPTY:
		if new_slots.has(i):
			_jaw_tooth_nodes.append(new_slots[i])
			_jaw_holes.append(holes[i])
	_add_prop("Prop_JawDisplay", disp, pos, yaw)


## Tooth seats in frame space: {index: {pos, basis, size, gap}}. From data/jaw_teeth.json
## (tools/bake_jaw_teeth.gd puts them on the real bone ridge, turned with the diagonal arch);
## falls back to the raw glb sockets.
func _jaw_seats(frame: Node3D) -> Dictionary:
	var out: Dictionary = {}
	if FileAccess.file_exists(JAW_SEATS_JSON):
		var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(JAW_SEATS_JSON))
		if data is Dictionary:
			for t in (data as Dictionary).get("teeth", []):
				var d: Dictionary = t
				var v := func(k: String) -> Vector3:
					var a: Array = d[k]
					return Vector3(float(a[0]), float(a[1]), float(a[2]))
				out[int(d["i"])] = {"pos": v.call("pos"), "basis": Basis(v.call("x"), v.call("y"), v.call("z")),
					"size": float(d["size"]), "gap": float(d["gap"])}
	if not out.is_empty():
		return out
	for i in 24:
		var s := ModelLib.find(frame, "Socket_%02d" % i)
		if s == null:
			continue
		var sx := ModelLib.rel_xf(frame, s)
		var y := sx.basis.y.normalized()
		var z := (Vector3.BACK - y * Vector3.BACK.dot(y)).normalized()
		var extras: Variant = s.get_meta("extras", {})
		var size := 0.16
		if extras is Dictionary and (extras as Dictionary).has("size"):
			size = float((extras as Dictionary)["size"])
		out[i] = {"pos": sx.origin, "basis": Basis(y.cross(z), y, z), "size": size, "gap": 1.0}
	return out


func set_jaw_teeth(count: int) -> void:
	for i in _jaw_tooth_nodes.size():
		_jaw_tooth_nodes[i].visible = i < count
	for i in _jaw_holes.size():
		_jaw_holes[i].visible = i >= count  # the dark socket goes away once its tooth is in
	for i in _jaw_teeth.size():
		_jaw_teeth[i].visible = i < count


# ------------------------------------------------------------------ friends

func _build_friends() -> void:
	if _seat_spots.size() >= 3 and ResourceLoader.exists(FRIEND_MODELS[0][0]):
		for i in 3:
			var spot := _seat_spots[i]
			var f := Friend.new()
			f.name = "Friend_%d" % (i + 1)
			f.setup(i, FRIEND_MODELS[i][0], str(FRIEND_MODELS[i][0]).replace("_idle_sit.glb", "_walk.glb"), FRIEND_MODELS[i][1])
			f.ground = ground_y
			var to_fire := fire_position - spot
			to_fire.y = 0.0
			# Meshy characters face +Z. In the sit clip the pelvis is behind the origin (hips_z) and
			# above it (hips_y), so move the origin toward the fire and lift it so the seat touches the log.
			var hips_y: float = FRIEND_MODELS[i][2]
			var hips_z: float = FRIEND_MODELS[i][3]
			var pos := spot + to_fire.normalized() * hips_z
			pos.y = spot.y + _seat_tops[i] - (hips_y - SIT_HIP_TO_SEAT)
			f.seat_pos = pos
			f.hips_y = hips_y
			f.hips_z = hips_z
			f.seat_yaw = atan2(to_fire.x, to_fire.z)
			# Where he walks to before sitting down: on the ground just behind the log (outside the
			# ring of logs, which is not walkable), then he snaps onto the log.
			seat_walk_points.append(_snap(spot.x - to_fire.normalized().x * 0.9, spot.z - to_fire.normalized().z * 0.9))
			_add_prop("Prop_Friend_%d" % (i + 1), f, pos, f.seat_yaw)
			f.sit_now()
			friends.append(f)
		return
	var angles: Array[float] = [deg_to_rad(110.0), deg_to_rad(165.0), deg_to_rad(220.0)]
	var skin := _mat(Color(0.3, 0.32, 0.28), 1.0)
	for i in 3:
		var x := fire_position.x + cos(angles[i]) * 3.2
		var z := fire_position.z + sin(angles[i]) * 3.2
		var f := Node3D.new()
		var body := MeshInstance3D.new()
		var cm := CapsuleMesh.new()
		cm.radius = 0.3
		cm.height = 1.6
		_mesh(f, cm, skin, Vector3(0.0, 0.8, 0.0))
		var sm := SphereMesh.new()
		sm.radius = 0.27
		sm.height = 0.45
		_mesh(f, sm, _mat(FRIEND_COLORS[i], 0.5), Vector3(0.0, 1.7, 0.0))
		body.free()
		_add_prop("Prop_Friend_%d" % (i + 1), f, _snap(x, z), atan2(-(fire_position.x - x), -(fire_position.z - z)))
		friends.append(f)


func vanish_friend(index: int) -> void:
	if index >= 0 and index < friends.size():
		if friends[index] is Friend:
			(friends[index] as Friend).vanish()
		else:
			friends[index].visible = false

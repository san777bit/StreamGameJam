class_name Intro
extends Node
## Opening cutscene (design/CUTSCENES.md section 2, lines: CampDialogue intro scene from STORY_2):
## golden hour, the expedition UAZ drives a dirt track through the forest to the camp while the
## friends talk in the VN layer; third-person shots cut per line. Tab skips (same end state).
## The road is built at load (build_road) and stays as the camp's access track.

const SPEED := 7.0
const ROAD_W := 3.4
const TREE_CLEAR := 4.0
## uaz.glb: bonnet at -X. Rotating the model by +90 deg puts the nose on +Z.
const UAZ_NOSE_YAW := PI * 0.5

var main: Node
var lobby: Lobby
var camp: CampLife
var vn: VnDialogue
var player: Player

var road: Curve3D
var _road_len: float = 0.0
var _cam: Camera3D
var _car: Node3D
var _body: Node3D
var _dust: Array[CPUParticles3D] = []
var _s: float = 0.0
var _v: float = 0.0
var _t: float = 0.0
var _shot: String = ""
var _shot_t: float = 0.0
var _black: ColorRect
var _layer: CanvasLayer
var _stop_at: float = -1.0
var _skipped := false
var shots := false  # debug: save assets/screens/intro_<n>_<shot>.png on every cut


func setup(m: Node, l: Lobby, c: CampLife, v: VnDialogue, p: Player) -> void:
	main = m
	lobby = l
	camp = c
	vn = v
	player = p
	build_road()


# ------------------------------------------------------------------ road

## Dirt track from the east fence outward (S curve, ~85 m), follows the outer ground.
func build_road() -> void:
	var b: AABB = lobby._bounds
	var zc := lobby.fire_position.z
	var gx := b.end.x + 2.5
	var offs: Array[Vector2] = [Vector2(78, -2), Vector2(58, 3), Vector2(40, -4), Vector2(22, 5), Vector2(8, 0), Vector2(0, 0)]
	road = Curve3D.new()
	road.bake_interval = 0.5
	for o in offs:
		var x := gx + o.x
		var z := clampf(zc + o.y, b.position.z + 3.0, b.end.z - 3.0)
		road.add_point(Vector3(x, _h(x, z), z))
	_road_len = road.get_baked_length()
	_build_ribbon()
	_clear_forest()


func _h(x: float, z: float) -> float:
	return lobby._outer_y(x, z)


func _build_ribbon() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cols: Array[Color] = [Color("#6B5A3E"), Color("#4A3B28"), Color("#6B5A3E"), Color("#4A3B28"), Color("#6B5A3E")]
	var across: Array[float] = [-0.5, -0.27, 0.0, 0.27, 0.5]
	var n := int(_road_len / 1.5) + 1
	var rows: Array = []
	for k in n + 1:
		var s := minf(float(k) * 1.5, _road_len)
		var p := road.sample_baked(s)
		var q := road.sample_baked(minf(s + 0.5, _road_len)) if s < _road_len - 0.5 else p + (p - road.sample_baked(s - 0.5))
		var fwd := q - p
		fwd.y = 0.0
		fwd = fwd.normalized() if fwd.length() > 0.001 else Vector3.LEFT
		var side := fwd.cross(Vector3.UP)
		var row: Array[Vector3] = []
		for a in across:
			var v := p + side * a * ROAD_W
			v.y = _h(v.x, v.z) + 0.05
			row.append(v)
		rows.append(row)
	for k in rows.size() - 1:
		var r0: Array = rows[k]
		var r1: Array = rows[k + 1]
		for c in across.size() - 1:
			for v in [[r0[c], cols[c]], [r1[c], cols[c]], [r0[c + 1], cols[c + 1]], [r0[c + 1], cols[c + 1]], [r1[c], cols[c]], [r1[c + 1], cols[c + 1]]]:
				st.set_color(v[1])
				st.add_vertex(v[0])
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.name = "IntroRoad"
	mi.mesh = st.commit()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 1.0
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	lobby.add_child(mi)


## Trees (MultiMesh) on the track are scaled to zero: the road is a clearing.
func _clear_forest() -> void:
	var forest := lobby.get_node_or_null("Forest")
	if forest == null:
		return
	var pts := road.get_baked_points()
	for n in forest.find_children("*", "MultiMeshInstance3D", true, false):
		var mmi := n as MultiMeshInstance3D
		var mm := mmi.multimesh
		if mm == null:
			continue
		for i in mm.instance_count:
			var xf := mmi.global_transform * mm.get_instance_transform(i)
			var p := Vector2(xf.origin.x, xf.origin.z)
			for k in range(0, pts.size(), 3):
				if p.distance_to(Vector2(pts[k].x, pts[k].z)) < TREE_CLEAR:
					mm.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ONE * 0.001), Vector3(0, -50, 0)))
					break


# ------------------------------------------------------------------ play

func play() -> void:
	var scene := {}
	for sc in CampDialogue.SCENES:
		if str(sc["kind"]) == "intro":
			scene = sc
			break
	var lines: Array = scene.get("lines", [])
	if lines.is_empty():
		return
	_skipped = false
	GameState.set_phase(GameState.Phase.RESTING)
	_build_cut()
	_golden(true)
	for f in camp.friends:
		f.visible = false
	var uaz := _camp_uaz()
	if uaz:
		uaz.visible = false
	_black.color.a = 1.0
	_cam.current = true
	_place_car(0.0, 0.0)
	vn.line_started.connect(_on_line)
	_auto(lines)
	_skipped = await vn.play(lines, {"cast": [2, 0, 1], "solo": true})
	vn.line_started.disconnect(_on_line)
	await _arrive()


func _camp_uaz() -> Node3D:
	return camp._props_root.get_node_or_null("Camp_uaz") as Node3D if camp._props_root else null


## Auto-advance: typing, then 1.2 s + 0.06 s per char (max 6 s); the stage runner is not used here.
func _auto(lines: Array) -> void:
	await get_tree().process_frame
	while vn.active:
		var idx := _line
		if main.stage != null and main.stage.fast:
			vn._advance = true
			await get_tree().process_frame
			continue
		while vn.active and (vn._typing or vn.voice_left() > 0.0):
			await get_tree().process_frame
		var text := str(lines[clampi(idx, 0, lines.size() - 1)][1])
		var wait := 0.6 if vn.line_voiced() else minf(1.2 + 0.06 * text.length(), 6.0)
		var t := 0.0
		while t < wait and vn.active and _line == idx:
			await get_tree().process_frame
			t += get_process_delta_time()
		if vn.active and _line == idx and not vn._typing:
			vn._advance = true
		await get_tree().process_frame


var _line: int = -1


## Shot per line (18 lines in STORY_2; scales to other counts).
func _on_line(_who: int, i: int) -> void:
	_line = i
	var n := maxi(vn_line_count(), 1)
	var f := float(i) / float(n)
	var shot := ""
	if i == 0:
		shot = "AERIAL"
		_fade(0.0, 1.2)
	elif i >= n - 1:
		shot = "JAW"
	elif i >= n - 3:
		shot = "STOPPED"
	elif i == n - 4:
		shot = "ESTABLISH"
	elif f < 0.22:
		shot = "SIDE"
	elif f < 0.40:
		shot = "HOOD"
	elif f < 0.58:
		shot = "CHASE"
	else:
		shot = "DRONE"
	if shot != _shot:
		_start_shot(shot)
	if shots:
		_save_shot.call_deferred(i, shot)


func vn_line_count() -> int:
	for sc in CampDialogue.SCENES:
		if str(sc["kind"]) == "intro":
			return (sc["lines"] as Array).size()
	return 18


func _start_shot(shot: String) -> void:
	_shot = shot
	_shot_t = 0.0
	match shot:
		"AERIAL":
			_place_car(_road_len * 0.05, SPEED)
		"SIDE":
			_place_car(_road_len * 0.15, SPEED)
		"HOOD":
			_place_car(_road_len * 0.30, SPEED)
		"CHASE":
			_place_car(_road_len * 0.40, SPEED)
		"DRONE":
			_place_car(_road_len * 0.25, SPEED)
		"ESTABLISH":
			_place_car(maxf(_road_len - 28.0, 0.0), SPEED)
			_stop_at = _road_len - 2.0
		"STOPPED":
			_place_car(_road_len - 2.0, 0.0)
		"JAW":
			pass
	_update_cam(0.0, true)


# ------------------------------------------------------------------ car

func _build_cut() -> void:
	_layer = CanvasLayer.new()
	_layer.layer = 10
	add_child(_layer)
	_black = ColorRect.new()
	_black.color = Color(0, 0, 0, 1)
	_black.set_anchors_preset(Control.PRESET_FULL_RECT)
	_black.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer.add_child(_black)
	_cam = Camera3D.new()
	_cam.name = "IntroCam"
	_cam.fov = 50.0
	_cam.far = 400.0
	add_child(_cam)
	_car = Node3D.new()
	_car.name = "IntroCar"
	add_child(_car)
	_body = Node3D.new()
	_car.add_child(_body)
	var src := _camp_uaz()
	if src != null:
		var copy := src.duplicate() as Node3D
		for c in copy.find_children("*", "CollisionObject3D", true, false):
			c.queue_free()
		# uaz.glb has its bonnet at -X: turn it so the nose points along +Z (the car's forward).
		copy.transform = Transform3D(Basis(Vector3.UP, UAZ_NOSE_YAW), Vector3.ZERO)
		copy.visible = true
		_body.add_child(copy)
	else:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(1.9, 1.9, 4.0)
		mi.mesh = bm
		mi.position.y = 0.95
		_body.add_child(mi)
	for sx in [-0.75, 0.75]:
		var p := CPUParticles3D.new()
		p.amount = 40
		p.lifetime = 2.5
		p.local_coords = false
		p.position = Vector3(sx, 0.25, -1.6)
		var qm := QuadMesh.new()
		qm.size = Vector2(1, 1)
		var dm := StandardMaterial3D.new()
		dm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		dm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		dm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		dm.vertex_color_use_as_albedo = true
		dm.albedo_color = Color(0.72, 0.62, 0.45, 0.45)
		qm.material = dm
		p.mesh = qm
		p.direction = Vector3(0, 0.5, -1)
		p.spread = 25.0
		p.initial_velocity_min = 1.0
		p.initial_velocity_max = 2.0
		p.gravity = Vector3(0, -0.3, 0)
		var sc := Curve.new()
		sc.add_point(Vector2(0, 0.6))
		sc.add_point(Vector2(1, 2.5))
		p.scale_amount_curve = sc
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 1))
		g.set_color(1, Color(1, 1, 1, 0))
		p.color_ramp = g
		_car.add_child(p)
		_dust.append(p)


func _place_car(s: float, v: float) -> void:
	_s = clampf(s, 0.0, _road_len)
	_v = v
	_stop_at = -1.0
	_pose_car()


func _pose_car() -> void:
	var p := road.sample_baked(_s)
	var ahead := road.sample_baked(minf(_s + 1.0, _road_len))
	if _s >= _road_len - 1.0:
		ahead = p + (p - road.sample_baked(_s - 1.0))
	var d := ahead - p
	d.y = 0.0
	var yaw := atan2(d.x, d.z)
	var hf := _h(p.x + sin(yaw) * 1.2, p.z + cos(yaw) * 1.2)
	var hb := _h(p.x - sin(yaw) * 1.2, p.z - cos(yaw) * 1.2)
	var pitch := atan2(hf - hb, 2.4)
	_car.global_transform = Transform3D(Basis.from_euler(Vector3(-pitch, yaw, 0.0)), Vector3(p.x, _h(p.x, p.z), p.z))


func _process(delta: float) -> void:
	if _car == null:
		return
	_t += delta
	_shot_t += delta
	if _stop_at > 0.0:
		var left := _stop_at - _s
		_v = clampf(left / 1.2, 0.0, SPEED) if left < 8.0 else SPEED
		if left < 0.05:
			_v = 0.0
			_stop_at = -1.0
	_s = minf(_s + _v * delta, _road_len)
	if _s >= _road_len - 0.5 and _stop_at < 0.0 and _shot != "STOPPED" and _shot != "JAW" and _shot != "ESTABLISH":
		_s = _road_len * 0.1  # driving shots loop on the track; cuts hide it
	_pose_car()
	var moving := _v > 1.0
	_body.position.y = (0.025 * sin(_t * 11.0) + 0.015 * sin(_t * 17.3)) * (1.0 if moving else 0.2)
	_body.rotation.z = deg_to_rad(0.8) * sin(_t * 7.1) * (1.0 if moving else 0.0)
	for p in _dust:
		p.emitting = moving
	_update_cam(delta, false)


func _car_pt(local: Vector3) -> Vector3:
	return _car.global_transform * local


func _update_cam(delta: float, snap: bool) -> void:
	if _cam == null:
		return
	var car := _car.global_position
	var fwd := _car.global_basis.z
	fwd.y = 0.0
	fwd = fwd.normalized()
	var right := fwd.cross(Vector3.UP)
	var pos := Vector3.ZERO
	var look := car + Vector3.UP
	var fov := 50.0
	match _shot:
		"AERIAL":
			var start := road.sample_baked(0.0)
			pos = start + Vector3(10.0, 12.0, 0.0) - Vector3(_shot_t * 2.0, 0.0, 0.0)
			look = car + fwd * 20.0
			fov = 55.0
		"SIDE":
			pos = _car_pt(Vector3(2.4, 1.5, 0.3))
			look = _car_pt(Vector3(0.0, 1.3, 0.3))
			fov = 45.0
		"HOOD":
			pos = _car_pt(Vector3(0.0, 1.45, 2.1))
			look = _car_pt(Vector3(0.0, 1.2, 12.0))
			fov = 62.0
		"CHASE":
			var want := car - fwd * 7.0 + Vector3.UP * 2.5 + right * 2.0
			pos = want if snap else _cam.global_position.lerp(want, clampf(delta * 3.0, 0.0, 1.0))
			look = car + fwd * 6.0 + Vector3.UP
			fov = 50.0
		"DRONE":
			var a := deg_to_rad(_shot_t * 2.0)
			var off := (-fwd * 6.0).rotated(Vector3.UP, a) + Vector3.UP * 18.0
			pos = car + off
			look = car
			fov = 45.0
		"ESTABLISH":
			var end := road.sample_baked(_road_len)
			var back := road.sample_baked(maxf(_road_len - 6.0, 0.0))
			var dir := (end - back)
			dir.y = 0.0
			dir = dir.normalized()
			# High enough to see over the border rocks into the camp.
			pos = end - dir * 5.0 + dir.cross(Vector3.UP) * 2.5 + Vector3.UP * 4.2
			pos.y = maxf(pos.y, _h(pos.x, pos.z) + 4.0)
			look = lobby.jaw_xf.origin + Vector3.UP * 2.0
			fov = 55.0
		"STOPPED":
			pos = _car_pt(Vector3(4.0, 1.5, 1.0))
			look = _car_pt(Vector3(0.0, 1.0, 0.0))
			fov = 45.0
		"JAW":
			var jo := lobby.jaw_xf.origin
			pos = jo + lobby.jaw_xf.basis * Vector3(1.2, 1.9, 6.5)
			look = jo + Vector3.UP * 1.7
			fov = 42.0
	pos.y = maxf(pos.y, _h(pos.x, pos.z) + 0.4)
	_cam.global_position = pos
	if (look - pos).length() > 0.05:
		_cam.look_at(look, Vector3.UP)
	_cam.fov = fov


# ------------------------------------------------------------------ light, fades, arrival

## Golden hour: low warm sun from the west (behind the cliff).
func _golden(on: bool) -> void:
	var env: Environment = main._env
	var light: DirectionalLight3D = main._moon
	if not on:
		main._set_env(false)
		return
	TimeOfDay.apply(env, light, false, 0.0)
	var to_light := (Vector3.LEFT * cos(deg_to_rad(14.0)) + Vector3.UP * sin(deg_to_rad(14.0))).normalized()
	light.global_basis = Basis.looking_at(-to_light, Vector3.UP)
	light.light_color = Color(1.0, 0.70, 0.42)
	light.light_energy = 1.25
	env.ambient_light_color = Color(0.55, 0.45, 0.38)
	env.ambient_light_energy = 0.6
	env.fog_light_color = Color(0.85, 0.62, 0.42)
	env.fog_density = 0.008


func _fade(alpha: float, secs: float) -> void:
	var tw := create_tween()
	tw.tween_property(_black, "color:a", alpha, secs)
	await tw.finished


## End state (also after a skip): car parked = the camp UAZ, friends by it, player in first person.
func _arrive() -> void:
	await _fade(1.0, 0.6)
	if is_instance_valid(_car):
		_car.queue_free()
	_car = null
	var uaz := _camp_uaz()
	if uaz:
		uaz.visible = true
	_golden(false)
	var base := uaz.global_transform if uaz else Transform3D(Basis(), lobby.fire_position + Vector3(6, 0, 0))
	var jaw := lobby.jaw_xf.origin
	var offs: Array[Vector3] = [Vector3(1.6, 0, 0.6), Vector3(1.5, 0, -1.4), Vector3(-1.6, 0, 1.2)]
	for f in camp.friends:
		f.visible = true
		if not f.is_present():
			continue
		var p: Vector3 = base * offs[f.index]
		p = lobby._snap(p.x, p.z)
		var to := jaw - p
		f.stand_at(p, atan2(to.x, to.z), "car")
		f.activity = "arrive"
		f.stay = [1.5, 2.5, 8.0][f.index]
	var pp: Vector3 = base * Vector3(2.4, 0, -2.6)
	pp = lobby._snap(pp.x, pp.z) + Vector3(0.0, 0.3, 0.0)
	var tj := jaw - pp
	player.teleport_to(pp, atan2(-tj.x, -tj.z))
	player.camera.current = true
	if is_instance_valid(_cam):
		_cam.queue_free()
	GameState.set_phase(GameState.Phase.PLAYING)
	await _fade(0.0, 1.0)
	if is_instance_valid(_layer):
		_layer.queue_free()


func _save_shot(i: int, shot: String) -> void:
	await get_tree().create_timer(1.3).timeout
	var img := get_viewport().get_texture().get_image()
	img.save_png("res://assets/screens/intro_%02d_%s.png" % [i, shot.to_lower()])
	print("[intro] saved ", i, " ", shot)

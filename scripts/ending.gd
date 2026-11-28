class_name Ending
extends Node
## Ending "Тридцать шестой кадр" (design/STORY_2.md section 7, staging from design/CUTSCENES.md 3):
## the 10th tooth clicks in, the steppe goes silent, the radio turns itself on, 17 helmet lamps walk
## out of the cave (the three friends + the 1961 crew) and stand at the jaw. The air turns into water,
## the shark circles high above, calm. The player takes the last photo (LMB / E, auto after 12 s),
## white flash, dawn: an empty frame, the UAZ leaves, Gena on the radio. Epilogue cards, then WON.

const LAMP_1961 := Color(1.0, 0.86, 0.55)
const FIG_H := 1.72
const PHOTO_AUTO := 12.0
const CARD_TIME := 5.0
const EPILOGUE_FALLBACK: Array[String] = [
	"Мангышлак, август 1987 года. Экспедиция КазГУ: четыре человека. В Шевченко вернулся один.",
]

var main: Node
var lobby: Lobby
var camp: CampLife
var vn: VnDialogue
var player: Player
var hud: HUD

var _cam: Camera3D
var _layer: CanvasLayer
var _veil: ColorRect
var _water: ColorRect
var _figs: Array[Node3D] = []
var _fig_head: Array[Vector3] = []
var _shark: Node3D
var _bubbles: CPUParticles3D
var _focus: Vector3
var _fwd: Vector3
var _right: Vector3
var _stand: Vector3
var _t: float = 0.0
var _shot_pull: Tween
var _photo := false
var _photo_wait := false
var _skip := false
var _night_lines: Array = []


func setup(m: Node) -> void:
	main = m
	lobby = m.lobby
	camp = m.camp
	vn = m.vn
	player = m.player
	hud = m.hud


func play() -> void:
	var lines: Array = []
	for sc in CampDialogue.SCENES:
		if str(sc["kind"]) == "ending":
			lines = sc["lines"]
			break
	hud.map_view.visible = false
	hud.clear_subtitle()
	hud.set_prompt("")
	_build()
	_silence()
	var cut := _find_photo_line(lines)
	_night_lines = lines.slice(0, cut + 1)
	var dawn := lines.slice(cut + 1)
	# 1. Ease from the eyes to the jaw.
	await _ease_to(_jaw_med())
	vn.line_started.connect(_on_night_line)
	_auto(_night_lines)
	_skip = await vn.play(_night_lines, {"cast": [0, 1, 2], "ghosts": [0, 1, 2], "solo": true})
	vn.line_started.disconnect(_on_night_line)
	if not _skip:
		await _take_photo()
	await _white(1.0, 0.15)
	_dawn()
	await get_tree().create_timer(1.5).timeout
	await _white(0.0, 2.0)
	if not _skip and not dawn.is_empty():
		vn.line_started.connect(_on_dawn_line)
		_auto(dawn)
		await vn.play(dawn, {"cast": [2], "ghosts": [2], "solo": true})
		vn.line_started.disconnect(_on_dawn_line)
	await _black(1.0, 2.0)
	await _epilogue()
	GameState.set_phase(GameState.Phase.WON)


## The line with "ЛКМ" in its direction (the photo), else the last night line before "Утро".
func _find_photo_line(lines: Array) -> int:
	for i in lines.size():
		var ln: Array = lines[i]
		if ln.size() > 3 and str(ln[3]).contains("ЛКМ"):
			return i
	for i in lines.size():
		if str(lines[i][1]).begins_with("Утро"):
			return maxi(i - 1, 0)
	return lines.size() - 1


# ------------------------------------------------------------------ build

func _build() -> void:
	var xf := lobby.jaw_area.global_transform
	_fwd = xf.basis.z
	_fwd.y = 0.0
	_fwd = _fwd.normalized() if _fwd.length() > 0.01 else Vector3.BACK
	_right = _fwd.cross(Vector3.UP).normalized()
	_focus = lobby.jaw_xf.origin + Vector3(0.0, 1.3, 0.0)
	_stand = lobby._snap((_focus + _fwd * 7.5).x, (_focus + _fwd * 7.5).z)
	_cam = Camera3D.new()
	_cam.name = "EndingCamera"
	_cam.fov = 50.0
	add_child(_cam)
	_layer = CanvasLayer.new()
	_layer.layer = 10
	add_child(_layer)
	_water = ColorRect.new()
	_water.color = Color(0.1, 0.45, 0.5, 0.0)
	_water.set_anchors_preset(Control.PRESET_FULL_RECT)
	_water.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer.add_child(_water)
	_veil = ColorRect.new()
	_veil.color = Color(1, 1, 1, 0)
	_veil.set_anchors_preset(Control.PRESET_FULL_RECT)
	_veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer.add_child(_veil)
	# Present friends (should be none by now) fade away; their real bodies are not in the line-up.
	for f in camp.friends:
		if f.is_present():
			f.vanish()
	_build_figures()


func _silhouette(src: String, lamp: Color) -> Node3D:
	var root := Node3D.new()
	add_child(root)
	if ResourceLoader.exists(src):
		var m := (load(src) as PackedScene).instantiate() as Node3D
		root.add_child(m)
		var b := ModelLib.bounds(m)
		var sc := FIG_H / maxf(b.size.y, 0.01)
		m.scale = Vector3.ONE * sc
		m.position = Vector3(-b.get_center().x * sc, -b.position.y * sc, -b.get_center().z * sc)
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = Color(0.01, 0.012, 0.02)
		for mi in m.find_children("*", "MeshInstance3D", true, false):
			(mi as MeshInstance3D).material_override = mat
			(mi as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Helmet lamp: an emissive dot, no light (web).
	var dot := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.07
	sm.height = 0.14
	dot.mesh = sm
	var lm := StandardMaterial3D.new()
	lm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	lm.albedo_color = lamp
	lm.emission_enabled = true
	lm.emission = lamp
	lm.emission_energy_multiplier = 3.0
	dot.material_override = lm
	dot.position = Vector3(0.0, FIG_H + 0.02, 0.12)
	root.add_child(dot)
	return root


## 3 friends in front of the jaw, 14 of 1961 on a wider arc behind them; all start at the cave mouth.
func _build_figures() -> void:
	var srcs: Array[String] = []
	for row in Lobby.FRIEND_MODELS:
		srcs.append(str(row[0]).replace("_idle_sit.glb", "_static.glb"))
	var c := _focus + _fwd * 3.0
	var slots: Array[Vector3] = [c + _right * 0.0 + _fwd * 0.9, c - _right * 1.5 + _fwd * 0.4, c + _right * 1.5 + _fwd * 0.4]
	for k in 14:
		var a := deg_to_rad(lerpf(-80.0, 80.0, float(k) / 13.0))
		slots.append(c + _right * sin(a) * 4.2 - _fwd * cos(a) * 1.6 - _fwd * 0.6)
	var mouth := lobby.cave_enter_area.global_position
	for i in slots.size():
		var lamp: Color = Lobby.FRIEND_COLORS[i] if i < 3 else LAMP_1961
		var fig := _silhouette(srcs[i % srcs.size()], lamp)
		var target := lobby._snap(slots[i].x, slots[i].z)
		var start := lobby._snap(mouth.x + randf_range(-1.0, 1.0), mouth.z + randf_range(-1.0, 1.0))
		fig.global_position = start
		fig.visible = false
		fig.set_meta("target", target)
		_figs.append(fig)
		_fig_head.append(target + Vector3.UP * (FIG_H - 0.15))


## Walk out of the cave (glide, they are not quite alive), three first, then the fourteen.
func _walk_out() -> void:
	for i in _figs.size():
		if i >= _figs.size() or not is_instance_valid(_figs[i]):
			return  # dawn already cleared the line-up (skip / fast mode)
		var fig := _figs[i]
		var target: Vector3 = fig.get_meta("target")
		fig.visible = true
		var face := _stand - target
		fig.rotation.y = atan2(face.x, face.z)
		var tw := create_tween()
		tw.tween_property(fig, "global_position", target, 7.0 if i < 3 else 8.5).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		await get_tree().create_timer(0.9 if i < 3 else 0.25).timeout


func _silence() -> void:
	if main.get("_amb") != null:
		for p in (main._amb as Node).find_children("*", "AudioStreamPlayer", true, false):
			(p as AudioStreamPlayer).stop()
		(main._amb as Node).process_mode = Node.PROCESS_MODE_DISABLED
	if main.get("sanity") != null:
		(main.sanity as Node).process_mode = Node.PROCESS_MODE_DISABLED
		for p in (main.sanity as Node).find_children("*", "AudioStreamPlayer", true, false):
			(p as AudioStreamPlayer).stop()
	if main.get("halluc") != null:
		(main.halluc as Node).process_mode = Node.PROCESS_MODE_DISABLED


# ------------------------------------------------------------------ shots

func _jaw_med() -> Transform3D:
	return _look(_focus + _fwd * 4.2 + Vector3.UP * 0.2, _focus)


func _look(pos: Vector3, at: Vector3) -> Transform3D:
	pos.y = maxf(pos.y, lobby.ground_y(pos.x, pos.z) + 0.4)
	return Transform3D(Basis(), pos).looking_at(at, Vector3.UP)


func _close_on(fig: int) -> Transform3D:
	var head := _fig_head[fig]
	var to_cam := _stand - head
	to_cam.y = 0.0
	to_cam = to_cam.normalized()
	return _look(head + to_cam * 1.8 + Vector3.UP * 0.05 + _right * 0.3, head - Vector3.UP * 0.1)


func _cut(xf: Transform3D, fov: float = 45.0, push: float = 0.0) -> void:
	if _shot_pull:
		_shot_pull.kill()
	_cam.global_transform = xf
	_cam.fov = fov
	if push > 0.0:
		var to := xf.translated_local(Vector3(0, 0, -push))
		_shot_pull = create_tween()
		_shot_pull.tween_property(_cam, "global_transform", to, 6.0).set_trans(Tween.TRANS_SINE)


func _ease_to(xf: Transform3D) -> void:
	var from := player.camera.global_transform
	_cam.global_transform = from
	_cam.fov = player.camera.fov
	_cam.current = true
	var tw := create_tween()
	tw.tween_property(_cam, "global_transform", xf, 1.4).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	await tw.finished


func _radio_shot() -> Transform3D:
	var r := camp._props_root.get_node_or_null("Camp_radio_crate") as Node3D if camp._props_root else null
	if r == null:
		return _jaw_med()
	var p := r.global_position + Vector3.UP * 0.7
	var out := (r.global_basis * Vector3.BACK)
	out.y = 0.0
	return _look(p + out.normalized() * 1.3 + Vector3.UP * 0.25, p)


## Night: shot per line. Who speaks gets his silhouette; narrator lines get wide shots.
func _on_night_line(who: int, i: int) -> void:
	var text := str(_night_lines[i][1])
	var dir := str(_night_lines[i][3]) if (_night_lines[i] as Array).size() > 3 else ""
	if dir.contains("рация") or (i <= 2 and (text.contains("Рация") or dir.contains("radio"))):
		_cut(_radio_shot(), 40.0, 0.2)
		return
	if text.contains("выходят") or dir.contains("строй"):
		_walk_out()
		_cut(_look(_focus + _fwd * 11.0 + Vector3.UP * 5.5, _focus - _fwd * 2.0), 55.0, 1.0)
		return
	if text.contains("Голос из строя"):
		_cut(_look(_stand + Vector3.UP * 1.2, _fig_head[8]), 34.0, 0.4)
		return
	if dir.contains("водой") or text.contains("тёплое море"):
		_flood()
		_cut(_look(_stand + Vector3.UP * 0.4, _focus + Vector3.UP * 7.0), 60.0, 0.3)
		return
	if dir.contains("ЛКМ") or text.contains("Последний"):
		_cut(_look(_stand + Vector3.UP * 1.5, _focus + _fwd * 3.0 + Vector3.UP * 0.6), 52.0, 0.0)
		return
	if who >= 0 and who < 3:
		_cut(_close_on(who), 36.0, 0.25)
		return
	_cut(_jaw_med(), 50.0, 0.3)


func _on_dawn_line(_who: int, i: int) -> void:
	var mouth := lobby.cave_enter_area.global_position
	if i == 0:
		var to_camp := lobby.fire_position - mouth
		to_camp.y = 0.0
		_cut(_look(mouth + to_camp.normalized() * 2.0 + Vector3.UP * 1.6, _focus), 50.0, 0.6)
	elif i == 1:
		_drive_away()
	# the radio line stays on the road shot


# ------------------------------------------------------------------ water, shark, photo

func _flood() -> void:
	var tw := create_tween().set_parallel(true)
	tw.tween_property(_water, "color:a", 0.24, 4.0)
	var env: Environment = main._env
	tw.tween_property(env, "fog_light_color", Color(0.08, 0.32, 0.36), 4.0)
	_bubbles = CPUParticles3D.new()
	_bubbles.amount = 160
	_bubbles.lifetime = 9.0
	_bubbles.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_bubbles.emission_box_extents = Vector3(12, 1, 12)
	_bubbles.direction = Vector3.UP
	_bubbles.spread = 8.0
	_bubbles.gravity = Vector3(0, 0.25, 0)
	_bubbles.initial_velocity_min = 0.2
	_bubbles.initial_velocity_max = 0.6
	var qm := QuadMesh.new()
	qm.size = Vector2(0.07, 0.07)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(0.75, 0.95, 1.0, 0.6)
	qm.material = m
	_bubbles.mesh = qm
	add_child(_bubbles)
	_bubbles.global_position = _focus + _fwd * 3.0 - Vector3.UP * 1.0
	_shark = Shark.new()
	_shark.name = "EndingShark"
	add_child(_shark)
	_shark.visible = true
	for n in _shark.find_children("GhostModel", "", true, false):
		(n as Node3D).visible = true


func _process(delta: float) -> void:
	_t += delta
	if _shark != null and is_instance_valid(_shark):
		var a := _t * 0.18
		var r := 11.0
		var c := _focus + _fwd * 2.0 + Vector3.UP * 9.0
		var p := c + Vector3(cos(a) * r, sin(_t * 0.4) * 0.6, sin(a) * r)
		var nxt := c + Vector3(cos(a + 0.1) * r, 0.0, sin(a + 0.1) * r)
		_shark.global_position = p
		if (nxt - p).length() > 0.01:
			_shark.look_at(nxt, Vector3.UP)
	if _photo_wait:
		_photo_wait_t += delta


var _photo_wait_t: float = 0.0


func _take_photo() -> void:
	hud.set_prompt("ЛКМ / E: снять")
	_photo = false
	_photo_wait = true
	_photo_wait_t = 0.0
	var auto_t: float = 0.2 if (main.stage != null and main.stage.fast) else PHOTO_AUTO
	while not _photo and _photo_wait_t < auto_t:
		await get_tree().process_frame
	_photo_wait = false
	hud.set_prompt("")


func _input(event: InputEvent) -> void:
	if not _photo_wait:
		return
	if event.is_action_pressed("interact") or (event is InputEventMouseButton and (event as InputEventMouseButton).pressed):
		_photo = true
		get_viewport().set_input_as_handled()


func _white(alpha: float, secs: float) -> void:
	_veil.color = Color(1, 1, 1, _veil.color.a)
	var tw := create_tween()
	tw.tween_property(_veil, "color:a", alpha, secs)
	await tw.finished


func _black(alpha: float, secs: float) -> void:
	_veil.color = Color(0, 0, 0, _veil.color.a)
	var tw := create_tween()
	tw.tween_property(_veil, "color:a", alpha, secs)
	await tw.finished


## Behind the white: morning, nobody, an empty frame.
func _dawn() -> void:
	for f in _figs:
		f.queue_free()
	_figs.clear()
	if _shark:
		_shark.queue_free()
		_shark = null
	if _bubbles:
		_bubbles.queue_free()
	_water.color.a = 0.0
	for t in lobby.jaw_all_teeth:
		if is_instance_valid(t):
			t.visible = false
	for h in lobby._jaw_holes:
		h.visible = false
	GameState.night = false
	var env: Environment = main._env
	var light: DirectionalLight3D = main._moon
	TimeOfDay.aim_light(light, -_fwd, false)
	TimeOfDay.apply(env, light, false, 0.66)
	lobby.set_daylight(true)
	var mouth := lobby.cave_enter_area.global_position
	var to_camp := lobby.fire_position - mouth
	to_camp.y = 0.0
	_cut(_look(mouth + to_camp.normalized() * 2.0 + Vector3.UP * 1.6, _focus), 50.0, 0.0)


## The camp UAZ leaves along the access track, seen from the camp edge.
func _drive_away() -> void:
	var uaz := camp._props_root.get_node_or_null("Camp_uaz") as Node3D if camp._props_root else null
	var intro: Intro = main.intro
	if uaz == null or intro == null or intro.road == null:
		return
	var road := intro.road
	var L := road.get_baked_length()
	var start := road.sample_baked(L)
	uaz.global_position = start
	var end := road.sample_baked(maxf(L - 60.0, 0.0))
	_cut(_look(start + Vector3.UP * 1.6 - (end - start).normalized() * 6.0 + (end - start).normalized().cross(Vector3.UP) * 3.0, end + Vector3.UP), 45.0, 0.0)
	var tw := create_tween()
	tw.tween_method(func(s: float) -> void:
		var p := road.sample_baked(s)
		var q := road.sample_baked(maxf(s - 1.0, 0.0))
		uaz.global_position = p
		var d := q - p
		d.y = 0.0
		if d.length() > 0.01:
			uaz.rotation.y = atan2(d.x, d.z) + Intro.UAZ_NOSE_YAW, L, maxf(L - 60.0, 0.0), 9.0).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)


# ------------------------------------------------------------------ epilogue

func _epilogue() -> void:
	_veil.color = Color(0, 0, 0, 1)
	var cards: Array = CampDialogue.EPILOGUE if "EPILOGUE" in CampDialogue else EPILOGUE_FALLBACK
	var lbl := Label.new()
	lbl.set_anchors_preset(Control.PRESET_FULL_RECT)
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl.add_theme_font_size_override("font_size", 34)
	if ResourceLoader.exists(HUD.HAND_FONT):
		lbl.add_theme_font_override("font", load(HUD.HAND_FONT) as Font)
	lbl.add_theme_color_override("font_color", Color(0.92, 0.88, 0.78))
	lbl.offset_left = 180
	lbl.offset_right = -180
	_layer.add_child(lbl)
	var cards_all: Array = cards.duplicate()
	cards_all.append("MEGADIG")
	var vb: VoiceBank = main.get_node_or_null("VoiceBank") as VoiceBank
	var ci := 0
	for c in cards_all:
		lbl.text = str(c)
		var vlen := 0.0
		if vb != null and ci < cards.size():
			vlen = vb.say_id("epilogue_%02d" % ci)
		ci += 1
		lbl.visible_ratio = 0.0
		var t := 0.0
		_photo = false
		_photo_wait = true
		var fast: bool = main.stage != null and main.stage.fast
		var hold := 0.1 if fast else maxf(CARD_TIME, vlen + 0.8)
		while t < hold and not _photo:
			await get_tree().process_frame
			t += get_process_delta_time()
			lbl.visible_ratio = minf(t / 1.6, 1.0)
		_photo_wait = false
	lbl.queue_free()


## Auto-advance for the ending lines: typing done, then 1.2 s + 0.06 s per char (max 6 s).
func _auto(lines: Array) -> void:
	await get_tree().process_frame
	while vn.active:
		if main.stage != null and main.stage.fast:
			vn._advance = true
			await get_tree().process_frame
			continue
		while vn.active and (vn._typing or vn.voice_left() > 0.0):
			await get_tree().process_frame
		if not vn.active:
			return
		var cur := vn._text.get_parsed_text()
		var wait := 0.6 if vn.line_voiced() else minf(1.2 + 0.06 * cur.length(), 6.0)
		var t := 0.0
		while t < wait and vn.active and vn._text.get_parsed_text() == cur:
			await get_tree().process_frame
			t += get_process_delta_time()
		if vn.active and vn._text.get_parsed_text() == cur and not vn._typing:
			vn._advance = true
		await get_tree().process_frame

class_name Stage
extends Node
## Camera director for staged camp dialogue (design/CUTSCENES.md section 1). Owns "DirectorCam":
## eases in from the player's eyes, cuts per line, eases back out. Text and portraits are the
## VnDialogue layer. Modes: "fire" (rest scene), "jaw" (deposit exchange), "morning" (after a vanish).
##   await stage.play(lines, "fire")
## Lines: [speaker, text, mood, dir?]; speaker -1 = narrator. A line of a friend who is gone (or with
## "[radio]" in dir) is a ghost voice: his sprite is shown grey.

const EASE_IN := 1.0
const EASE_OUT := 0.8
const AUTO_BASE := 1.2
const AUTO_PER_CHAR := 0.06
const AUTO_MAX := 6.0
const FIRE_MIN_DIST := 0.9

var lobby: Lobby
var player: Player
var camp: CampLife
var vn: VnDialogue
var cam: Camera3D
var fast: bool = false  # autotest: lines advance by themselves at once
var playing: bool = false

var _lines: Array = []
var _mode: String = ""
var _last_shot: String = ""
var _same_shot: int = 0
var _pairs: Dictionary = {}
var _hidden: Array[Node3D] = []
var _drift: Tween
var _line_index: int = -1
var _focus_friend: int = -1


func setup(l: Lobby, p: Player, c: CampLife, v: VnDialogue) -> void:
	lobby = l
	player = p
	camp = c
	vn = v
	cam = Camera3D.new()
	cam.name = "DirectorCam"
	cam.near = 0.05
	add_child(cam)
	vn.line_started.connect(_on_line)
	var args := OS.get_cmdline_args() + OS.get_cmdline_user_args()
	fast = "--autotest" in args


# ------------------------------------------------------------------ public

## Stage a conversation. Returns true if the player skipped it.
func play(lines: Array, mode: String, focus: int = -1) -> bool:
	if lines.is_empty():
		return false
	playing = true
	var locked_here := GameState.phase == GameState.Phase.PLAYING
	if locked_here:
		GameState.set_phase(GameState.Phase.RESTING)
	_lines = lines
	_mode = mode
	_focus_friend = focus
	_pairs.clear()
	_last_shot = ""
	_same_shot = 0
	_line_index = -1
	var cast: Array = []
	var ghosts: Array = []
	for ln in lines:
		var who := int(ln[0])
		if who < 0 or cast.has(who):
			continue
		cast.append(who)
		var dir := str(ln[3]) if (ln as Array).size() > 3 else ""
		if not camp._is_present(who) or dir.contains("[radio]"):
			ghosts.append(who)
	_hide_player_view(true)
	var first := _shot_for(0)
	await _ease_in(first)
	_auto_runner()
	var skipped := await vn.play(lines, {"cast": cast, "ghosts": ghosts})
	if _drift:
		_drift.kill()
	if _mode == "fire" and not skipped:
		var wide := _shot("WIDE", -1, -1)
		_apply(wide)
		await get_tree().create_timer(0.8 if not fast else 0.01).timeout
	for f in camp.present():
		f.reset_lean(0.3)
	await _ease_out()
	_hide_player_view(false)
	playing = false
	if locked_here and GameState.phase == GameState.Phase.RESTING:
		GameState.set_phase(GameState.Phase.PLAYING)
	return skipped


# ------------------------------------------------------------------ auto advance

## Auto-advance: after a line is fully typed, wait 1.2 s + 0.06 s/char (max 6 s) and go on.
func _auto_runner() -> void:
	await get_tree().process_frame  # vn.play() starts right after this call
	while vn.active:
		var idx := _line_index
		if fast:
			vn._advance = true
			await get_tree().process_frame
			continue
		while vn.active and (vn._typing or vn.voice_left() > 0.0):
			await get_tree().process_frame
		if not vn.active:
			return
		var text := str(_lines[clampi(idx, 0, _lines.size() - 1)][1]) if idx >= 0 else ""
		var wait := 0.6 if vn.line_voiced() else minf(AUTO_BASE + AUTO_PER_CHAR * text.length(), AUTO_MAX)
		var t := 0.0
		while t < wait and vn.active and _line_index == idx:
			await get_tree().process_frame
			t += get_process_delta_time()
		if vn.active and _line_index == idx and not vn._typing:
			vn._advance = true
		await get_tree().process_frame


# ------------------------------------------------------------------ per line

func _on_line(who: int, index: int) -> void:
	if not playing:
		return
	_line_index = index
	var shot := _shot_for(index)
	_cut(shot)
	# Heads: the speaker leans to whom he talks to, listeners to the speaker (a beat later).
	if who >= 0 and camp._is_present(who):
		var sp: Friend = camp.friends[who]
		var to := _addressee_point(index)
		sp.lean_to(to, 25.0, 0.35)
		for f in camp.present():
			if f != sp:
				get_tree().create_timer(0.15).timeout.connect(f.lean_to.bind(sp.eye(), 18.0, 0.4))


func _addressee(index: int) -> int:
	var who := int(_lines[index][0])
	for k in range(index + 1, _lines.size()):
		var w := int(_lines[k][0])
		if w >= 0 and w != who and camp._is_present(w):
			return w
	for k in range(index - 1, -1, -1):
		var w := int(_lines[k][0])
		if w >= 0 and w != who and camp._is_present(w):
			return w
	return -1


func _addressee_point(index: int) -> Vector3:
	var a := _addressee(index)
	if a >= 0:
		return camp.friends[a].eye()
	return _player_eye()


## Shot rules (CUTSCENES.md 1.3): returns {xf, fov, name}.
func _shot_for(index: int) -> Dictionary:
	var who := int(_lines[index][0])
	var present := who >= 0 and camp._is_present(who)
	match _mode:
		"jaw":
			var g := who if present else _focus_friend
			if g < 0 or not camp._is_present(g):
				return _shot("JAWWIDE", -1, -1)
			return _shot("JAW_TWO", g, -1)
		"morning":
			if not present:
				return _shot("EMPTY", _focus_friend, -1)
			return _shot("POV", who, -1)
	# fire
	if index == 0 and _lines.size() >= 3:
		return _shot("WIDE", -1, -1)
	if not present:
		return _shot("FIRE", -1, -1)
	var prev := int(_lines[index - 1][0]) if index > 0 else -2
	if prev == who and (_last_shot.begins_with("CLOSE") or _last_shot.begins_with("POV")):
		return _shot(_last_shot.get_slice(":", 0), who, _addressee(index))
	if str(_scene_kind()) == "last" and who == GameState.friends_vanished:
		return _shot("CLOSE", who, _addressee(index))
	var a := _addressee(index)
	if a < 0:
		return _shot("POV" if index % 2 == 0 else "CLOSE", who, -1)
	var key := "%d-%d" % [mini(who, a), maxi(who, a)]
	if not _pairs.has(key):
		_pairs[key] = true
		return _shot("TWO", who, a)
	return _shot("DIRTY" if index % 2 == 0 else "CLOSE", who, a)


func _scene_kind() -> String:
	return camp._scene_kind if "_scene_kind" in camp else ""


# ------------------------------------------------------------------ shot builders

func _player_eye() -> Vector3:
	return player.camera.global_position


func _flat(v: Vector3) -> Vector3:
	v.y = 0.0
	return v.normalized() if v.length() > 0.001 else Vector3.FORWARD


func _look_xf(pos: Vector3, target: Vector3) -> Transform3D:
	var xf := Transform3D(Basis(), pos)
	if (target - pos).length() > 0.01:
		xf = xf.looking_at(target, Vector3.UP)
	return xf


func _shot(kind: String, i: int, j: int) -> Dictionary:
	var F := lobby.fire_position
	var Pe := _player_eye()
	var pos := Vector3.ZERO
	var look := F
	var fov := 50.0
	match kind:
		"WIDE":
			pos = Pe + _flat(Pe - F) * 1.6 + Vector3.UP * 0.5
			look = F + Vector3.UP * 0.7
			fov = 60.0
		"FIRE":
			pos = F + _flat(Pe - F) * 1.1 + Vector3.UP * 0.45
			look = F + Vector3.UP * 0.35
			fov = 45.0
		"CLOSE":
			var f: Friend = camp.friends[i]
			var e := f.eye()
			var fwd := Basis(Vector3.UP, f.rotation.y) * Vector3.BACK
			var L := camp.friends[j].eye() if j >= 0 else Pe
			pos = e + fwd * 0.95 + _flat(L - e) * 0.45
			look = e - Vector3.UP * 0.03
			fov = 40.0
		"DIRTY":
			var ei := camp.friends[i].eye()
			var fj: Friend = camp.friends[j]
			var ej := fj.eye()
			var fwdj := Basis(Vector3.UP, fj.rotation.y) * Vector3.BACK
			pos = ej + fwdj * 0.6 + _flat(ei - ej) * 0.2 + Vector3.UP * 0.05
			look = ei
			fov = 44.0
		"TWO":
			var a := camp.friends[i].eye()
			var b := camp.friends[j].eye()
			var M := (a + b) * 0.5
			pos = F - _flat(M - F) * 1.3 + Vector3.UP * 1.25
			look = M - Vector3.UP * 0.1
			var ang := rad_to_deg((a - pos).angle_to(b - pos))
			fov = clampf(ang + 18.0, 40.0, 70.0)
		"POV":
			var e2 := camp.friends[i].eye()
			pos = Pe
			look = e2
			fov = clampf(rad_to_deg(2.0 * atan(0.9 / maxf(Pe.distance_to(e2), 0.1))), 14.0, 40.0)
		"EMPTY":
			var top := F
			var yaw := 0.0
			if i >= 0 and i < camp.friends.size():
				top = camp.friends[i].seat_pos + Vector3.UP * 0.45
				yaw = camp.friends[i].seat_yaw
			var fwd2 := Basis(Vector3.UP, yaw) * Vector3.BACK
			pos = top + fwd2 * 1.4 + Vector3.UP * 0.35
			look = top
			fov = 40.0
		"JAW_TWO":
			var jo := lobby.jaw_xf.origin
			var jb := lobby.jaw_xf.basis
			var g := camp.friends[i].global_position
			var s := signf((jb.inverse() * (g - jo)).x)
			if s == 0.0:
				s = 1.0
			pos = jo + jb * Vector3(s * 4.2, 1.6, 3.4)
			look = (camp.friends[i].eye() + jo + Vector3.UP * 0.9) * 0.5
			fov = 50.0
		"JAWWIDE":
			var jo2 := lobby.jaw_xf.origin
			pos = jo2 + lobby.jaw_xf.basis * Vector3(0.0, 1.8, 5.0)
			look = jo2 + Vector3.UP * 1.0
			fov = 50.0
	pos = _safe(pos, look, kind, i)
	return {"xf": _look_xf(pos, look), "fov": fov, "name": "%s:%d" % [kind, i]}


## Keep the camera above the ground, out of the flames and with a clear view of the subject.
func _safe(pos: Vector3, look: Vector3, kind: String, i: int) -> Vector3:
	var gy := lobby.ground_y(pos.x, pos.z)
	pos.y = maxf(pos.y, gy + 0.35)
	if kind != "POV":
		var F := lobby.fire_position
		var d := Vector2(pos.x - F.x, pos.z - F.z)
		if d.length() < FIRE_MIN_DIST:
			var n := d.normalized() if d.length() > 0.01 else Vector2(1, 0)
			pos.x = F.x + n.x * FIRE_MIN_DIST
			pos.z = F.z + n.y * FIRE_MIN_DIST
	if kind == "WIDE" or kind == "POV" or kind == "JAWWIDE":
		return pos
	var space := lobby.get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(pos, look)
	q.exclude = [player.get_rid()]
	if space.intersect_ray(q).is_empty():
		return pos
	# Mirror the side offset around the subject.
	var side := pos - look
	var mirrored := look + Vector3(-side.x, side.y, -side.z)
	q = PhysicsRayQueryParameters3D.create(mirrored, look)
	q.exclude = [player.get_rid()]
	if space.intersect_ray(q).is_empty():
		return mirrored
	return pos


# ------------------------------------------------------------------ camera moves

func _apply(shot: Dictionary) -> void:
	cam.global_transform = shot["xf"]
	cam.fov = float(shot["fov"])


func _cut(shot: Dictionary) -> void:
	var name := str(shot["name"])
	_same_shot = _same_shot + 1 if name == _last_shot else 0
	_last_shot = name
	_apply(shot)
	if _drift:
		_drift.kill()
	if fast or name.begins_with("POV"):
		return
	# Slow drift so the frame lives.
	var to := cam.global_transform.translated_local(Vector3(0.12, 0.0, 0.0))
	_drift = create_tween()
	_drift.tween_property(cam, "global_transform", to, 5.0).set_trans(Tween.TRANS_SINE)


func _ease_in(shot: Dictionary) -> void:
	var from := player.camera.global_transform
	var fov0 := player.camera.fov
	cam.global_transform = from
	cam.fov = fov0
	cam.current = true
	_last_shot = str(shot["name"])
	if fast:
		_apply(shot)
		return
	var to: Transform3D = shot["xf"]
	var fov1 := float(shot["fov"])
	var tw := create_tween()
	tw.tween_method(func(t: float) -> void:
		cam.global_transform = from.interpolate_with(to, t)
		cam.fov = lerpf(fov0, fov1, t), 0.0, 1.0, EASE_IN).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	await tw.finished


func _ease_out() -> void:
	if not fast:
		var from := cam.global_transform
		var fov0 := cam.fov
		var to := player.camera.global_transform
		var fov1 := player.camera.fov
		var tw := create_tween()
		tw.tween_method(func(t: float) -> void:
			cam.global_transform = from.interpolate_with(to, t)
			cam.fov = lerpf(fov0, fov1, t), 0.0, 1.0, EASE_OUT).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		await tw.finished
	player.camera.current = true


## Viewmodels (flashlight, tools) belong to the player's eyes: hide them while the director films.
func _hide_player_view(on: bool) -> void:
	if on:
		_hidden.clear()
		for n in player.find_children("*", "GeometryInstance3D", true, false):
			var g := n as GeometryInstance3D
			if g.visible:
				_hidden.append(g)
				g.visible = false
	else:
		for g in _hidden:
			if is_instance_valid(g):
				g.visible = true
		_hidden.clear()

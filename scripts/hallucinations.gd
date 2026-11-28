class_name Hallucinations
extends Node
## Hallucination director (design/SANITY.md). Ticks in the cave while playing. Events come in
## arcs of three (hint -> build -> payoff), the payoff is a vision (after a sound warning) or a
## fake (warning, then nothing), then a quiet window. Tier by sanity (Sanity.tier) widens the
## pool and shortens the pauses; every missing friend shortens them too. Memory: the last 4 ids
## never repeat, the same kind twice in a row is rarer, frequent events fade. A few scripted
## beats per missing-friend count are guaranteed once per run. No text anywhere.

const TICK := 0.5
## Pause between arcs per tier (s): calm -> panic.
const PAUSES := [Vector2(50, 90), Vector2(30, 55), Vector2(18, 32), Vector2(10, 18)]
const ARC_STEP := 0.4  # pause inside an arc = pause * this
const QUIET := Vector2(40, 60)  # after a payoff
const FAKE_CHANCE := [0.25, 0.25, 0.3, 0.4]
const MEMORY := 4
const BREATH := "res://assets/audio/shark_breath.ogg"
const BREATH_INHALE_AT := 1.4

## Minor events: sounds, light, body. tier = available from this sanity tier down.
const MINOR := [
	{"id": "breath_behind", "kind": "sound", "tier": 0, "w": 3.0, "cd": 60.0},
	{"id": "rocks", "kind": "sound", "tier": 0, "w": 3.0, "cd": 45.0},
	{"id": "echo_steps", "kind": "sound", "tier": 0, "w": 2.0, "cd": 50.0},
	{"id": "flicker", "kind": "light", "tier": 0, "w": 3.0, "cd": 45.0},
	{"id": "silence", "kind": "sound", "tier": 1, "w": 2.0, "cd": 60.0},
	{"id": "ring", "kind": "body", "tier": 1, "w": 2.0, "cd": 50.0},
	{"id": "beam_dim", "kind": "light", "tier": 1, "w": 2.0, "cd": 60.0},
	{"id": "heart", "kind": "body", "tier": 2, "w": 2.0, "cd": 40.0},
]
## Visions (payoffs). min_trip = seconds into the trip before it may show.
const VISIONS := [
	{"id": "silhouette", "tier": 0, "w": 3.0, "cd": 60.0, "min_trip": 120.0},
	{"id": "friend_light", "tier": 1, "w": 3.0, "cd": 120.0, "need_d": 1},
	{"id": "friend_ghost", "tier": 0, "w": 3.5, "cd": 80.0, "need_d": 1},
	{"id": "shadow", "tier": 1, "w": 2.0, "cd": 70.0},
	{"id": "rush", "tier": 3, "w": 1.0, "cd": 240.0, "max_run": 2},
]
const WARNINGS := ["silence", "breath_behind", "rocks"]
## Missing friends' figures (vanish order: professor, Dina, Gena = friend index 0, 1, 2).
const FRIEND_GHOSTS := [
	"res://assets/characters/professor/professor_static.glb",
	"res://assets/characters/dina/dina_static.glb",
	"res://assets/characters/gena/gena_static.glb",
]
const GHOST_HEIGHT := 1.75
const GHOST_ALPHA := 0.92
const GHOST_COST := 5.0

var player: Player
var shark: Shark
var sanity: Sanity

var _rng := RandomNumberGenerator.new()
var _tick: float = 0.0
var _wait: float = 30.0
var _quiet: float = 0.0
var _arc: int = 0
var _last: Array[String] = []
var _last_kind: String = ""
var _cd: Dictionary = {}  # id -> seconds left
var _count: Dictionary = {}  # id -> times this run
var _pending: Array = []  # [seconds_left, Callable]
var _trip_t: float = 0.0
var _beats_done: Dictionary = {}  # friends_vanished -> true
var _in_trip: bool = false

var _flicker_t: float = 0.0
var _duck_t: float = 0.0
var _dim_t: float = 0.0
var _panic_t: float = 0.0
var _still_t: float = 0.0
var _dig_t: float = 0.0
var _dark_t: float = 0.0
var _run_end_t: float = 99.0
var _was_running: bool = false
var _yaw_hist: Array[Vector2] = []  # (time, yaw)
var _friend_light: Node3D
var _friend_light_t: float = 0.0
var _friend_seen_t: float = 0.0
var _breath_stream: AudioStreamOggVorbis
var _ghost_scenes: Array[PackedScene] = []
var _ghost: Node3D
var _ghost_mat: StandardMaterial3D
var _ghost_lamp: OmniLight3D
var _ghost_t: float = 0.0
var _ghost_life: float = 0.0
var _ghost_mode: int = 0  # 0 stands and stares, 1 glides sideways, 2 turns and walks off
var _ghost_seen_t: float = 0.0
var _ghost_fade: float = 0.0
var _ghost_out: bool = false


func _ready() -> void:
	_rng.randomize()
	_breath_stream = (load(BREATH) as AudioStreamOggVorbis).duplicate() as AudioStreamOggVorbis
	_breath_stream.loop = false
	for path in FRIEND_GHOSTS:
		_ghost_scenes.append(load(path) as PackedScene if ResourceLoader.exists(path) else null)


func bind(p: Player, s: Shark, san: Sanity) -> void:
	player = p
	shark = s
	sanity = san
	shark.apparition_seen.connect(func(cost: float) -> void: sanity.vision_seen(cost))
	shark.apparition_lit.connect(func(burst: bool) -> void: sanity.vision_lit(burst))


## 0..1 for the flashlight stutter (main.gd combines it with the shark's own).
func interference() -> float:
	if _panic_t > 0.0:
		return 0.8
	return 0.9 if _flicker_t > 0.0 else 0.0


## dB offset for the cave room tone (silence events, panic).
func duck_db() -> float:
	if _panic_t > 0.0:
		return -30.0
	return -22.0 if _duck_t > 0.0 else 0.0


func beam_mult() -> float:
	return 0.6 if _dim_t > 0.0 else 1.0


## Rescued from the breakdown: the panic stops, scheduled visions are dropped, a quiet window.
func calm() -> void:
	_panic_t = 0.0
	_pending.clear()
	shark.hide_apparition()
	_clear_friend_ghost()
	_clear_friend_light()
	_arc = 0
	_quiet = _rng.randf_range(QUIET.x, QUIET.y)


## Breakdown started (Sanity at 0): everything at once.
func panic() -> void:
	_panic_t = 4.0
	_run("breath_behind")
	_run("rocks")
	sanity.spike_ring(4.0)
	sanity.spike_heart(4.0)
	_schedule(0.8, func() -> void: _run_vision("shadow", true))


func _process(delta: float) -> void:
	_flicker_t = maxf(_flicker_t - delta, 0.0)
	_duck_t = maxf(_duck_t - delta, 0.0)
	_dim_t = maxf(_dim_t - delta, 0.0)
	_panic_t = maxf(_panic_t - delta, 0.0)
	if player == null:
		return
	var playing := GameState.in_cave and GameState.phase == GameState.Phase.PLAYING
	if not playing:
		if not GameState.in_cave and _in_trip:
			_end_trip()
		return
	if not _in_trip:
		_start_trip()
	_track(delta)
	_update_friend_light(delta)
	_update_friend_ghost(delta)
	for i in range(_pending.size() - 1, -1, -1):
		var p: Array = _pending[i]
		p[0] = float(p[0]) - delta
		if float(p[0]) <= 0.0:
			_pending.remove_at(i)
			(p[1] as Callable).call()
	_tick -= delta
	if _tick > 0.0:
		return
	_tick = TICK
	_trip_t += TICK
	for k in _cd.keys():
		_cd[k] = float(_cd[k]) - TICK
	if _quiet > 0.0:
		_quiet -= TICK
		return
	_wait -= TICK
	if _wait > 0.0:
		return
	_step()


func _start_trip() -> void:
	_in_trip = true
	_trip_t = 0.0
	_arc = 0
	_quiet = 0.0
	_wait = _pause() * 0.6
	var d := GameState.friends_vanished
	if _beats_done.has(d):
		return
	_beats_done[d] = true
	# Guaranteed first-time beat per missing-friend count (sound before sight).
	match d:
		0:
			_schedule(_rng.randf_range(60.0, 90.0), func() -> void:
				_run("silence")
				_schedule(3.0, func() -> void: _run("breath_behind")))
		1:
			_schedule(_rng.randf_range(40.0, 100.0), func() -> void:
				_run("echo_steps")
				_schedule(6.0, func() -> void: _run_vision("friend_light", true)))
		2:
			_schedule(_rng.randf_range(40.0, 100.0), func() -> void:
				_run("rocks")
				_schedule(20.0, func() -> void:
					_run("silence")
					_schedule(1.5, func() -> void: _run_vision("friend_ghost", true))))
		_:
			_schedule(120.0, func() -> void:
				_run("silence")
				_schedule(2.0, func() -> void: _run_vision("rush", true)))


func _end_trip() -> void:
	_in_trip = false
	_pending.clear()
	_clear_friend_light()
	_clear_friend_ghost()


func _schedule(seconds: float, fn: Callable) -> void:
	_pending.append([seconds, fn])


func _pause() -> float:
	var t := sanity.tier()
	var r: Vector2 = PAUSES[t]
	var d := float(GameState.friends_vanished)
	var heat := minf(1.0, _trip_t / 300.0)
	return _rng.randf_range(r.x, r.y) * (1.0 - 0.25 * d) * (1.0 - 0.2 * heat)


func _step() -> void:
	if _arc < 2:
		var ev := _pick(MINOR)
		if ev != "":
			_run(ev)
		_arc += 1
		_wait = _pause() * ARC_STEP
		return
	# Payoff: a warning, then the vision (or nothing: a fake).
	var t := sanity.tier()
	var warn: String = WARNINGS[_rng.randi() % WARNINGS.size()]
	if warn in _last:
		warn = "silence"
	_run(warn)
	if _rng.randf() >= float(FAKE_CHANCE[t]):
		var v := _pick(VISIONS)
		if v != "":
			var lead := _rng.randf_range(1.0, 2.5) if t < 3 else _rng.randf_range(0.0, 0.6)
			_schedule(lead, func() -> void:
				if not _run_vision(v, false):
					_run("breath_behind"))
	else:
		print("[halluc] fake payoff")
	_arc = 0
	_quiet = _rng.randf_range(QUIET.x, QUIET.y)
	_wait = _pause()


## Weighted pick with tier, conditions, cooldowns, memory and reactivity.
func _pick(pool: Array) -> String:
	var t := sanity.tier()
	var d := GameState.friends_vanished
	var total := 0.0
	var cands: Array = []
	for e: Dictionary in pool:
		var id: String = e["id"]
		if int(e["tier"]) > t or d < int(e.get("need_d", 0)):
			continue
		if float(_cd.get(id, 0.0)) > 0.0 or id in _last:
			continue
		if _trip_t < float(e.get("min_trip", 0.0)) and t == 0:
			continue
		if e.has("max_run") and int(_count.get(id, 0)) >= int(e["max_run"]):
			continue
		var w: float = e["w"]
		if str(e.get("kind", "vision")) == _last_kind:
			w *= 0.3
		if int(_count.get(id, 0)) >= 3:
			w *= 0.5
		# React to what the player does.
		if _dig_t > 1.5 and id in ["breath_behind", "silence"]:
			w *= 3.0
		if _dark_t > 3.0 and id in ["shadow", "silhouette", "flicker"]:
			w *= 2.0
		if _still_t > 8.0 and id in ["rocks", "breath_behind"]:
			w *= 2.0
		if _run_end_t < 3.0 and id == "echo_steps":
			w *= 3.0
		cands.append([id, w])
		total += w
	if cands.is_empty():
		return ""
	var r := _rng.randf() * total
	for c: Array in cands:
		r -= float(c[1])
		if r <= 0.0:
			return c[0]
	return cands[cands.size() - 1][0]


func _remember(id: String, kind: String, cd: float) -> void:
	_last.append(id)
	while _last.size() > MEMORY:
		_last.pop_front()
	_last_kind = kind
	_cd[id] = cd
	_count[id] = int(_count.get(id, 0)) + 1
	print("[halluc] %s (sanity %.0f, tier %d, d %d)" % [id, GameState.sanity, sanity.tier(), GameState.friends_vanished])


func _def(pool: Array, id: String) -> Dictionary:
	for e: Dictionary in pool:
		if e["id"] == id:
			return e
	return {}


# --- tracking ------------------------------------------------------------------------------

func _track(delta: float) -> void:
	var moving := Vector2(player.velocity.x, player.velocity.z).length() > 0.5
	_still_t = 0.0 if moving else _still_t + delta
	_dig_t = _dig_t + delta if player.is_digging else 0.0
	_dark_t = _dark_t + delta if (not player.light_on or player.charge < 10.0) else 0.0
	var running := player.is_sprinting
	if _was_running and not running:
		_run_end_t = 0.0
	_run_end_t += delta
	_was_running = running
	# A fast turn (> 120 deg in 0.5 s) may show it where you were not looking.
	var now := Time.get_ticks_msec() / 1000.0
	var f := -player.camera.global_basis.z
	_yaw_hist.append(Vector2(now, atan2(f.x, f.z)))
	while _yaw_hist.size() > 1 and now - _yaw_hist[0].x > 0.5:
		_yaw_hist.pop_front()
	if _yaw_hist.size() > 2 and sanity.tier() >= 1 and _quiet <= 0.0:
		var turned := absf(angle_difference(_yaw_hist[0].y, _yaw_hist[_yaw_hist.size() - 1].y))
		if turned > deg_to_rad(120.0) and float(_cd.get("shadow", 0.0)) <= 0.0 and _rng.randf() < 0.5:
			_yaw_hist.clear()
			if _run_vision("shadow", false):
				_arc = 0
				_quiet = _rng.randf_range(QUIET.x, QUIET.y) * 0.6


# --- events ----------------------------------------------------------------------------------

func _run(id: String) -> void:
	var e := _def(MINOR, id)
	_remember(id, str(e.get("kind", "sound")), float(e.get("cd", 30.0)))
	var cam := player.camera.global_position
	var fwd := -player.camera.global_basis.z
	fwd.y = 0.0
	fwd = fwd.normalized()
	match id:
		"breath_behind":
			_play3d(_breath_stream, cam - fwd * 2.5, -4.0, 1.0, BREATH_INHALE_AT, 3.5)
		"rocks":
			# Pebbles rolling somewhere behind: real cave-gravel steps, slowed, each one quieter.
			var at := cam - fwd * _rng.randf_range(7.0, 10.0) + fwd.cross(Vector3.UP) * _rng.randf_range(-4.0, 4.0)
			var steps_r := Player.CAVE_STEP_SFX
			var t_r := 0.0
			for k in _rng.randi_range(4, 7):
				var path_r: String = steps_r[_rng.randi() % steps_r.size()]
				var db_r := -2.0 - 3.0 * k
				var pitch_r := _rng.randf_range(0.5, 0.8)
				_schedule(t_r, func() -> void: _play3d(load(path_r) as AudioStream, at, db_r, pitch_r))
				t_r += _rng.randf_range(0.12, 0.4)
		"echo_steps":
			var steps := Player.CAVE_STEP_SFX
			for k in 3:
				var path: String = steps[_rng.randi() % steps.size()]
				_schedule(0.35 + 0.62 * k, func() -> void:
					_play3d(load(path) as AudioStream, player.camera.global_position - fwd * 3.0, -10.0, 0.97))
		"flicker":
			_flicker_t = 1.2
		"beam_dim":
			_dim_t = 5.0
		"silence":
			_duck_t = _rng.randf_range(4.0, 6.0)
		"ring":
			sanity.spike_ring(3.5)
		"heart":
			sanity.spike_heart(6.0)


## Returns false if there is no place for it right now.
func _run_vision(id: String, forced: bool) -> bool:
	var e := _def(VISIONS, id)
	var ok := false
	var cam := player.camera.global_position
	match id:
		"silhouette":
			ok = shark.spawn_silhouette()
		"friend_light":
			ok = _spawn_friend_light()
		"friend_ghost":
			ok = _spawn_friend_ghost()
		"shadow":
			var pts := shark.visible_points(cam, 8.0, 13.0, 35.0)
			if not pts.is_empty():
				var p: Vector3 = pts[_rng.randi() % pts.size()]
				var away := p + (p - player.global_position).normalized() * 8.0
				var path := shark.graph_path(p, away)
				if path.size() < 2:
					path = PackedVector3Array([p, away])
				ok = shark.show_apparition(path, 4.0, 6.0)
		"rush":
			var pts := shark.visible_points(cam, 16.0, 28.0, 25.0)
			if not pts.is_empty():
				var p: Vector3 = pts[_rng.randi() % pts.size()]
				var target := player.global_position + Vector3(0.0, -0.3, 0.0)
				ok = shark.show_apparition(PackedVector3Array([p, target]), 14.0, 8.0, true)
	if ok:
		_remember(id, "vision", float(e.get("cd", 60.0)))
	elif forced:
		_run("breath_behind")
	return ok


func _play3d(stream: AudioStream, pos: Vector3, db: float, pitch: float = 1.0, from: float = 0.0, dur: float = -1.0) -> void:
	var p := AudioStreamPlayer3D.new()
	p.stream = stream
	p.volume_db = db
	p.pitch_scale = pitch
	p.unit_size = 5.0
	p.max_distance = 45.0
	get_parent().add_child(p)
	p.global_position = pos
	p.play(from)
	p.finished.connect(p.queue_free)
	if dur > 0.0:
		get_tree().create_timer(dur).timeout.connect(func() -> void:
			if is_instance_valid(p):
				p.queue_free())


## A missing friend's helmet lamp far ahead, drifting away; gone when you come close or light it.
func _spawn_friend_light() -> bool:
	_clear_friend_light()
	var pts := shark.visible_points(player.camera.global_position, 18.0, 30.0, 50.0)
	if pts.is_empty():
		return false
	var p: Vector3 = pts[_rng.randi() % pts.size()]
	var idx := clampi(GameState.friends_vanished - 1, 0, 2)
	var col: Color = Lobby.FRIEND_COLORS[idx]
	var n := Node3D.new()
	n.name = "FriendLight"
	get_parent().add_child(n)
	n.global_position = p + Vector3(0.0, 1.6, 0.0)
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.08
	sm.height = 0.16
	mi.mesh = sm
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = col.lightened(0.5)
	mi.material_override = mat
	n.add_child(mi)
	var l := OmniLight3D.new()
	l.light_color = col
	l.light_energy = 1.6
	l.omni_range = 5.0
	n.add_child(l)
	n.set_meta("dir", (p - player.global_position).normalized() * Vector3(1, 0, 1))
	_friend_light = n
	_friend_light_t = 0.0
	_friend_seen_t = 0.0
	return true


func _update_friend_light(delta: float) -> void:
	if _friend_light == null:
		return
	_friend_light_t += delta
	var dir: Vector3 = _friend_light.get_meta("dir")
	_friend_light.global_position += dir * 0.6 * delta
	var to := _friend_light.global_position - player.camera.global_position
	if rad_to_deg((-player.camera.global_basis.z).angle_to(to)) < 45.0:
		_friend_seen_t += delta
		if _friend_seen_t >= 0.3 and not _friend_light.has_meta("seen"):
			_friend_light.set_meta("seen", true)
			sanity.vision_seen(3.0)
	var lit := shark._in_beam(_friend_light.global_position) and _friend_light_t > 1.0
	if lit:
		sanity.vision_lit(false)
	if to.length() < 12.0 or _friend_light_t > 6.0 or lit:
		_clear_friend_light()


func _clear_friend_light() -> void:
	if _friend_light != null and is_instance_valid(_friend_light):
		_friend_light.queue_free()
	_friend_light = null



## A missing friend's figure: their own model as a black silhouette with a faint helmet lamp
## in their colour, 12-22 m ahead. It stares at you, glides sideways, or turns and walks off,
## then fades. Gone at once in the beam (calms you) or when you come within 9 m.
func _spawn_friend_ghost() -> bool:
	if GameState.friends_vanished <= 0:
		return false
	_clear_friend_ghost()
	var pts := shark.visible_points(player.camera.global_position, 12.0, 22.0, 40.0)
	if pts.is_empty():
		return false
	var idx := _rng.randi_range(0, clampi(GameState.friends_vanished, 1, 3) - 1)
	var scene: PackedScene = _ghost_scenes[idx]
	if scene == null:
		return false
	var p: Vector3 = pts[_rng.randi() % pts.size()]
	var root := Node3D.new()
	root.name = "FriendGhost"
	get_parent().add_child(root)
	root.global_position = p
	var m := scene.instantiate() as Node3D
	root.add_child(m)
	var b := ModelLib.bounds(m)
	var sc := GHOST_HEIGHT / maxf(b.size.y, 0.01)
	m.scale = Vector3.ONE * sc
	m.position = Vector3(-b.get_center().x * sc, -b.position.y * sc, -b.get_center().z * sc)
	_ghost_mat = StandardMaterial3D.new()
	_ghost_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ghost_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ghost_mat.albedo_color = Color(0.0, 0.0, 0.0, 0.0)
	for mi in m.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).material_override = _ghost_mat
		(mi as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ghost_lamp = OmniLight3D.new()
	_ghost_lamp.light_color = Lobby.FRIEND_COLORS[idx]
	_ghost_lamp.light_energy = 0.0
	_ghost_lamp.omni_range = 3.0
	_ghost_lamp.position = Vector3(0.0, GHOST_HEIGHT + 0.1, 0.0)
	root.add_child(_ghost_lamp)
	# Face the player (the glb faces +Z).
	var to_player := player.global_position - p
	root.rotation.y = atan2(to_player.x, to_player.z)
	_ghost = root
	_ghost_t = 0.0
	_ghost_life = _rng.randf_range(2.5, 4.5)
	_ghost_mode = _rng.randi_range(0, 2)
	_ghost_seen_t = 0.0
	_ghost_fade = 0.0
	_ghost_out = false
	return true


func _update_friend_ghost(delta: float) -> void:
	if _ghost == null:
		return
	if not is_instance_valid(_ghost):
		_ghost = null
		return
	_ghost_t += delta
	var to := _ghost.global_position + Vector3(0.0, 1.2, 0.0) - player.camera.global_position
	var fwd := Vector3(sin(_ghost.rotation.y), 0.0, cos(_ghost.rotation.y))
	match _ghost_mode:
		1:
			_ghost.global_position += fwd.cross(Vector3.UP) * 0.7 * delta
		2:
			if _ghost_t > 1.2:
				_ghost.rotation.y = lerp_angle(_ghost.rotation.y, atan2(-to.x, -to.z), clampf(2.0 * delta, 0.0, 1.0))
				_ghost.global_position += Vector3(to.x, 0.0, to.z).normalized() * 0.8 * delta
	if not _ghost_out:
		if rad_to_deg((-player.camera.global_basis.z).angle_to(to)) < 45.0:
			_ghost_seen_t += delta
			if _ghost_seen_t >= 0.3 and not _ghost.has_meta("seen"):
				_ghost.set_meta("seen", true)
				sanity.vision_seen(GHOST_COST)
		var lit := _ghost_t > 0.6 and shark._in_beam(_ghost.global_position + Vector3(0.0, 1.2, 0.0))
		if lit:
			sanity.vision_lit(false)
		if lit or to.length() < 9.0 or _ghost_t > _ghost_life:
			_ghost_out = true
	_ghost_fade = move_toward(_ghost_fade, 0.0 if _ghost_out else 1.0, delta / (0.35 if _ghost_out else 0.6))
	_ghost_mat.albedo_color.a = GHOST_ALPHA * _ghost_fade
	_ghost_lamp.light_energy = 0.7 * _ghost_fade
	if _ghost_out and _ghost_fade <= 0.0:
		_clear_friend_ghost()


func _clear_friend_ghost() -> void:
	if _ghost != null and is_instance_valid(_ghost):
		_ghost.queue_free()
	_ghost = null

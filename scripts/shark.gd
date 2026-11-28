class_name Shark
extends Node3D
## Ghost shark (design/SHARK_AI.md).
## Phase A (no friend gone yet): no hunter, only a rare silhouette crossing a tunnel ahead of
## the player, mostly when the light is dying. It cannot catch anyone.
## Phase B (after the first vanish): a stalker that only moves along the cave graph (chamber
## centres + tunnel centrelines, AStar3D), never through rock. It roams, stalks out of the beam,
## flanks round to the player's back, gives a tell (breath stops, then a loud inhale) and lunges.
## A light burst in its face sends it away; it comes back by another route.

signal caught_player
## Sanity mode (design/SANITY.md): the shark is only an apparition the director shows.
signal apparition_seen(cost: float)  # was on screen long enough to count
signal apparition_lit(burst: bool)  # pushed away by the beam / a light burst

enum State { HIDDEN, SILHOUETTE, ROAM, STALK, FLANK, AMBUSH, TELL, LUNGE, RETREAT }

const HEIGHT := 1.5
const CATCH_DIST := 1.2
## Speeds at speed_mult 1.0 (each missing friend adds 15%).
const ROAM_SPEED := 2.5
const STALK_SPEED := 3.5
const FLANK_SPEED := 4.5
const LUNGE_SPEED := 7.5
const RETREAT_SPEED := 6.0
const SIL_SPEED := 5.0
const TURN_RATE := 2.2  # rad/s, how fast the heading turns (radius = speed / rate)
const LUNGE_TURN_RATE := 4.0
const ACCEL := 2.5  # m/s2 speed change; lunge / retreat start harder
const ACCEL_FAST := 10.0
const LOOK_AHEAD := 2.5  # m along the path: aim here, not at the next point (smooth arcs)
const BEAT_FREQ := 1.1  # tail beats per second at cruise; speed pulses with each beat
const BANK_MAX := 0.4  # rad
## Show less: in the hunt the model is invisible except brief glimpses in view / the beam,
## when very close, and during the tell + lunge. The breath carries the rest.
const GLIMPSE_DIST := 16.0
const GLIMPSE_ANGLE := 40.0
const GLIMPSE_MIN := 0.6
const GLIMPSE_MAX := 1.4
const GLIMPSE_CD_MIN := 6.0
const GLIMPSE_CD_MAX := 10.0
const SHOW_CLOSE := 6.0
## Flashlight interference / ambience ducking when it is near (main.gd reads these).
const INTERFERE_FAR := 14.0
const INTERFERE_NEAR := 4.0
## Hunting.
const NOTICE_NOISE_DIST := 25.0  # sprint / dig heard within (straight distance)
const SEE_DIST := 30.0  # player in line of sight within -> stalk
const STALK_MIN_DIST := 8.0
const LUNGE_TRIGGER_DIST := 10.0
const DIRECT_DIST := 6.0  # final metres straight at the player if nothing is in between
const FLANK_BEHIND := 8.0
const FRONT_PENALTY := 6.0
const BEAM_PENALTY := 6.0
const PLAYER_EDGE_PENALTY := 8.0
const RETREAT_PATH_PENALTY := 10.0
const REPLAN := 1.5
const TELL_SILENCE := 0.4
const TELL_TIME := 1.2
const ATTACK_COOLDOWN := 5.0
const STALK_MAX := 25.0
const FLANK_MAX := 20.0
const AMBUSH_TIME := 6.0
const RETREAT_DIST := 35.0
const LOST_DIST := 60.0
const LOST_TIME := 15.0
const BEAM_ANGLE := 25.0
const BEAM_RANGE := 20.0
## Silhouettes (phase A).
const SIL_FIRST := 40.0  # s in the cave before the first one on a trip
const SIL_COOLDOWN := 75.0
const SIL_MAX := 4
const SIL_BASE_CHANCE := 0.015  # per second
const SIL_LOWLIGHT := 4.0  # charge < SIL_LOW_CHARGE or light off
const SIL_LOW_CHARGE := 15.0
const SIL_NOISY := 2.0  # sprinting / winded
const SIL_SPAN := 10.0

const MODEL := "res://assets/models/camp/ghost_shark.glb"
const LENGTH := 4.5
const GHOST_SHADER := "res://shaders/ghost.gdshader"
const GHOST_ALPHA := 0.97  # user: was too see-through at 0.9
const EYE_GLOW := 2.5
## Vertex animation (shaders/ghost.gdshader), mesh units (mesh length ~0.96).
const WAVE_AMP_MIN := 0.025  # idle tail sway
const WAVE_AMP_PER_MS := 0.012  # more per m/s of speed
const WAVE_AMP_MAX := 0.09
const BEND_PER_BANK := 0.22
const JAW_IDLE := 0.04  # slow breathing of the mouth
const JAW_TELL := 0.3
const JAW_LUNGE := 0.6
## Breathing of a cave monster (sclolex, freesound 203117), 3D on the shark. One breath every
## ~7 s, loud for ~2 s. Volume follows the PATH distance (sound goes round the rock, not
## through it), muffled by a low-pass bus when rock is in between.
const BREATH := "res://assets/audio/shark_breath.ogg"
const BREATH_FAR := 45.0
const BREATH_NEAR := 4.0
const BREATH_FAR_DB := -18.0
const BREATH_NEAR_DB := 4.0
const BREATH_INHALE_AT := 1.4  # s into the file: start of a loud inhale (the tell)
## Attack roar: the loudest breath of the same recording, pitched down 0.82 (plays on LUNGE).
const ATTACK := "res://assets/audio/shark_attack.ogg"
const BUS := "SharkBreath"
const CUTOFF_OPEN := 20000.0
const CUTOFF_MUFFLED := 700.0
const WALL_MASK := 2  # cave rock (CaveBuilder.FLOOR_RAY_MASK)

var active: bool = false
var state: State = State.HIDDEN
var player: Player
var speed_mult: float = 1.0

## Kept for route unlocking: roam targets come from the unlocked loops' chambers.
var routes: Array = []  # Array of Array[Vector3]
var unlocked_routes: int = 1
var route_index: int = 0
var laps: int = 0

var _cave: CaveBuilder
var _astar := AStar3D.new()
var _graph_ready: bool = false
var _heights_done: bool = false
var _heights_wait: int = 2  # physics frames before floor raycasts see freshly built collision
var _tunnel_nodes: Array = []  # Array of PackedInt32Array (node ids along each tunnel)
var _node_edge: Dictionary = {}  # node id -> tunnel index (chamber nodes absent)
var _path: PackedVector3Array = PackedVector3Array()
var _path_ids: PackedInt64Array = PackedInt64Array()
var _pi: int = 0
var _path_dist: float = INF  # path distance shark -> player (cached on replan)
var _replan_t: float = 0.0
var _dist_t: float = 0.0
var _state_t: float = 0.0
var _attack_cd: float = 0.0
var _lost_t: float = 0.0
var _hunt_t: float = 0.0
var _retreat_ids: PackedInt64Array = PackedInt64Array()
var _retreat_pause: float = -1.0
var _bursts: Array[float] = []
var _sees_player: bool = false

var _sil_check: float = 0.0
var _sil_cd: float = 0.0
var _sil_count: int = 0
var _cave_time: float = 0.0
var _fade: float = 1.0
var _fade_target: float = 1.0

var _hum: AudioStreamPlayer3D
var _sting: AudioStreamPlayer
var _lowpass: AudioEffectLowPassFilter
var _rng := RandomNumberGenerator.new()
var _model: Node3D
var _mats: Array[ShaderMaterial] = []
var _t: float = 0.0
var _spd: float = 0.0
var _heading := Vector3.FORWARD  # unit, where it swims
var _bank: float = 0.0
var _beat: float = 0.0
var _beat_rate: float = 2.6
var _wave_amp: float = WAVE_AMP_MIN
var _jaw: float = 0.0
var _glimpse_t: float = 0.0
## Old phase-A random silhouettes; off: the hallucination director decides now.
var auto_silhouettes: bool = false
var _sil_speed: float = SIL_SPEED
var _app_cost: float = 0.0
var _app_seen_t: float = 0.0
var _app_seen: bool = false
var _app_rush: bool = false
var _app_life: float = 0.0
var _glimpse_cd: float = 0.0


func _ready() -> void:
	visible = false
	_rng.randomize()
	_build_mesh()
	_hum = AudioStreamPlayer3D.new()
	_hum.name = "Breath"
	var breath := load(BREATH) as AudioStreamOggVorbis
	breath.loop = true
	_hum.stream = breath
	# Distance is handled by hand (path distance); the 3D player only pans.
	_hum.attenuation_model = AudioStreamPlayer3D.ATTENUATION_DISABLED
	_hum.volume_db = -60.0
	_hum.bus = _ensure_bus()
	add_child(_hum)
	_sting = AudioStreamPlayer.new()
	_sting.name = "Sting"
	_sting.stream = load(ATTACK) as AudioStream
	_sting.volume_db = 0.0
	add_child(_sting)


func _ensure_bus() -> String:
	var idx := AudioServer.get_bus_index(BUS)
	if idx < 0:
		idx = AudioServer.bus_count
		AudioServer.add_bus(idx)
		AudioServer.set_bus_name(idx, BUS)
		AudioServer.set_bus_send(idx, "Master")
		var lp := AudioEffectLowPassFilter.new()
		lp.cutoff_hz = CUTOFF_OPEN
		AudioServer.add_bus_effect(idx, lp)
	_lowpass = AudioServer.get_bus_effect(idx, 0) as AudioEffectLowPassFilter
	return BUS


## Old entry point (routes only). Prefer setup_cave.
func setup(p_routes: Array, p: Player) -> void:
	routes = p_routes
	player = p
	reset()


func setup_cave(cave: CaveBuilder, p: Player) -> void:
	_cave = cave
	routes = cave.shark_routes()
	player = p
	_heights_done = false
	_heights_wait = 2
	_build_graph()
	reset()


# --- navigation graph ------------------------------------------------------------------------

func _build_graph() -> void:
	_astar.clear()
	_tunnel_nodes.clear()
	_node_edge.clear()
	var chamber_id: Dictionary = {}
	var next := 0
	var ids: Array = _cave.chambers.keys()
	ids.sort()
	for cid in ids:
		_astar.add_point(next, _cave.chamber_floor(str(cid)))
		chamber_id[cid] = next
		next += 1
	for ti in _cave.tunnels.size():
		var pair: Array = _cave.tunnels[ti]
		var pts := _cave.tunnel_points(str(pair[0]), str(pair[1]))
		var chain := PackedInt32Array()
		var prev: int = chamber_id[pair[0]]
		chain.append(prev)
		for i in range(1, pts.size() - 1):
			_astar.add_point(next, pts[i])
			_astar.connect_points(prev, next)
			_node_edge[next] = ti
			chain.append(next)
			prev = next
			next += 1
		_astar.connect_points(prev, chamber_id[pair[1]])
		chain.append(chamber_id[pair[1]])
		_tunnel_nodes.append(chain)
	_graph_ready = _astar.get_point_count() > 0


## Snap graph points to the real floor once physics is up (raycasts need a physics frame).
func _refine_heights() -> void:
	_heights_done = true
	for id in _astar.get_point_ids():
		var p := _astar.get_point_position(id)
		p.y = _cave.floor_y_at(p.x, p.z, p.y)
		_astar.set_point_position(id, p)


func graph_point_count() -> int:
	return _astar.get_point_count()


func _fly(p: Vector3) -> Vector3:
	return p + Vector3(0.0, HEIGHT, 0.0)


func _clear(a: Vector3, b: Vector3) -> bool:
	var q := PhysicsRayQueryParameters3D.create(a, b, WALL_MASK)
	return get_world_3d().direct_space_state.intersect_ray(q).is_empty()


## Nearest graph node; with los, prefer the nearest one with no rock in between.
func _nearest_node(pos: Vector3, los: bool = true) -> int:
	var cands: Array = []
	for id in _astar.get_point_ids():
		cands.append([pos.distance_squared_to(_astar.get_point_position(id)), id])
	cands.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	if los:
		for i in mini(4, cands.size()):
			var id: int = cands[i][1]
			if _clear(pos + Vector3(0.0, 1.0, 0.0), _fly(_astar.get_point_position(id))):
				return id
	return cands[0][1] if not cands.is_empty() else -1


func _path_len(ids: PackedInt64Array) -> float:
	var d := 0.0
	for i in range(1, ids.size()):
		d += _astar.get_point_position(ids[i - 1]).distance_to(_astar.get_point_position(ids[i]))
	return d


## Path from the shark to node `goal` with node penalties {id: scale}. Sets _path.
func _plan(goal: int, penalties: Dictionary = {}) -> bool:
	var from := _nearest_node(global_position)
	if from < 0 or goal < 0:
		return false
	for id in penalties:
		if id != from and id != goal:
			_astar.set_point_weight_scale(id, penalties[id])
	var ids := _astar.get_id_path(from, goal)
	for id in penalties:
		_astar.set_point_weight_scale(id, 1.0)
	if ids.is_empty():
		return false
	_path_ids = ids
	_path = PackedVector3Array()
	for id in ids:
		_path.append(_astar.get_point_position(id))
	_pi = 0
	# Already past the first node? Skip it instead of swimming back.
	if _path.size() > 1 and global_position.distance_to(_fly(_path[1])) < _path[0].distance_to(_path[1]):
		_pi = 1
	return true


func _player_pos() -> Vector3:
	return player.global_position


func _cam_fwd_flat() -> Vector3:
	var f := -player.camera.global_basis.z
	f.y = 0.0
	return f.normalized() if f.length() > 0.01 else Vector3.FORWARD


## Angle (deg) between where the player looks and the direction to `p`, flat.
func _view_angle(p: Vector3) -> float:
	var to := p - _player_pos()
	to.y = 0.0
	if to.length() < 0.01:
		return 0.0
	return rad_to_deg(_cam_fwd_flat().angle_to(to.normalized()))


func _in_beam(p: Vector3) -> bool:
	if not player.light_on or player.charge <= 5.0:
		return false
	var origin := player.camera.global_position
	var to := p - origin
	if to.length() > BEAM_RANGE:
		return false
	return rad_to_deg((-player.camera.global_basis.z).angle_to(to)) < BEAM_ANGLE and _clear(origin, p)


## Penalties for nodes the player looks at / stands in, so paths go round the back.
func _front_penalties(extra: Dictionary = {}) -> Dictionary:
	var pen: Dictionary = extra.duplicate()
	var pp := _player_pos()
	var player_node := _nearest_node(pp)
	var player_edge := int(_node_edge.get(player_node, -1))
	for id in _astar.get_point_ids():
		var p := _astar.get_point_position(id)
		var d := p.distance_to(pp)
		var s := float(pen.get(id, 1.0))
		if d < 14.0 and _view_angle(p) < 50.0:
			s = maxf(s, FRONT_PENALTY)
		if d < 20.0 and _view_angle(p) < BEAM_ANGLE and player.light_on:
			s = maxf(s, BEAM_PENALTY)
		if player_edge >= 0 and int(_node_edge.get(id, -2)) == player_edge:
			s = maxf(s, PLAYER_EDGE_PENALTY)
		if s > 1.0:
			pen[id] = s
	return pen


func _update_path_dist() -> void:
	var a := _nearest_node(global_position)
	var b := _nearest_node(_player_pos())
	if a < 0 or b < 0:
		_path_dist = global_position.distance_to(_player_pos())
		return
	var ids := _astar.get_id_path(a, b)
	if ids.is_empty():
		_path_dist = INF
		return
	_path_dist = _path_len(ids) + global_position.distance_to(_fly(_astar.get_point_position(a))) \
		+ _player_pos().distance_to(_astar.get_point_position(b))
	_sees_player = global_position.distance_to(player.camera.global_position) < SEE_DIST \
		and _clear(global_position, player.camera.global_position)


## Follow _path. Returns true once the end is reached. Aims LOOK_AHEAD m down the path,
## so corners become arcs; slows down near the end.
func _follow(speed: float, delta: float) -> bool:
	while _pi < _path.size() and global_position.distance_to(_fly(_path[_pi])) < 1.2:
		_pi += 1
	if _pi >= _path.size():
		return true
	var aim := _fly(_path[_pi])
	var left := LOOK_AHEAD - global_position.distance_to(aim)
	var k := _pi
	while left > 0.0 and k + 1 < _path.size():
		var a := _fly(_path[k])
		var b := _fly(_path[k + 1])
		var seg := a.distance_to(b)
		if seg >= left:
			aim = a.lerp(b, left / maxf(seg, 0.001))
			left = 0.0
		else:
			aim = b
			left -= seg
		k += 1
	var to_end := global_position.distance_to(_fly(_path[_path.size() - 1]))
	_steer(aim, speed * clampf(to_end / 3.0, 0.35, 1.0), delta)
	return false


## Fish-like steering: speed eases toward `speed` (no instant start/stop), the heading turns at
## a limited rate (it swims in arcs and slows down for sharp turns), and a tail-beat rhythm
## pulses the speed: push, glide, push.
func _steer(target: Vector3, speed: float, delta: float) -> void:
	var dir := target - global_position
	var dist := dir.length()
	if dist < 0.02:
		_spd = move_toward(_spd, 0.0, ACCEL * 2.0 * delta)
		return
	dir /= dist
	var fast := state in [State.LUNGE, State.RETREAT]
	var turn := (LUNGE_TURN_RATE if state == State.LUNGE else TURN_RATE) * delta
	var angle := _heading.angle_to(dir)
	if angle > 0.001:
		var axis := _heading.cross(dir)
		if axis.length() < 0.001:
			axis = Vector3.UP
		_heading = _heading.rotated(axis.normalized(), minf(angle, turn)).normalized()
	# Sharp turn ahead: slow down to make it, like a fish braking with its fins.
	var turn_slow := clampf(1.0 - angle / PI * 1.4, 0.35, 1.0)
	var pulse := 0.85 + 0.3 * pow(maxf(sin(_beat), 0.0), 2.0)
	var want := speed * turn_slow * (1.0 if fast else pulse)
	_spd = move_toward(_spd, want, (ACCEL_FAST if fast else ACCEL) * delta)
	var step := minf(_spd * delta, dist)
	global_position += _heading * step
	var face := Vector3(_heading.x, _heading.y * 0.5, _heading.z)
	if face.length() > 0.01 and absf(face.normalized().dot(Vector3.UP)) < 0.98:
		var want_b := Basis.looking_at(face.normalized(), Vector3.UP)
		global_basis = Basis(global_basis.get_rotation_quaternion().slerp(want_b.get_rotation_quaternion(), clampf(8.0 * delta, 0.0, 1.0)))
	# Bank into the turn (roll toward the inside), eased.
	var side := signf(global_basis.x.dot(dir)) * minf(angle, 1.0)
	_bank = lerpf(_bank, clampf(-side * 0.6, -BANK_MAX, BANK_MAX), clampf(3.0 * delta, 0.0, 1.0))


# --- public API ------------------------------------------------------------------------------

func reset() -> void:
	_path = PackedVector3Array()
	_path_ids = PackedInt64Array()
	_attack_cd = 0.0
	_retreat_pause = -1.0
	_set_fade(1.0, true)
	if not active:
		state = State.HIDDEN
		visible = false
		return
	visible = true
	_set_state(State.ROAM)
	if _graph_ready:
		var far := _far_node(40.0)
		if far >= 0:
			global_position = _fly(_astar.get_point_position(far))
	elif not routes.is_empty() and not (routes[0] as Array).is_empty():
		global_position = (routes[0] as Array)[0] + Vector3(0.0, HEIGHT, 0.0)
	_spd = 0.0
	_heading = -global_basis.z.normalized()
	_glimpse_t = 0.0
	_glimpse_cd = 0.0
	_set_fade(0.0, true)


func activate(friends_vanished: int) -> void:
	speed_mult = 1.0 + 0.15 * friends_vanished
	unlocked_routes = clampi(friends_vanished, 1, maxi(routes.size(), 1))
	if not active:
		active = true
		reset()


## Light burst in its face: retreat, then come back from another side.
func scare() -> void:
	if not active:
		return
	var now := Time.get_ticks_msec() / 1000.0
	_bursts.append(now)
	while not _bursts.is_empty() and now - _bursts[0] > 30.0:
		_bursts.pop_front()
	_set_state(State.RETREAT)
	_retreat_pause = -1.0
	_attack_cd = ATTACK_COOLDOWN
	var pen := _front_penalties()
	var goal := _retreat_node()
	if not (goal >= 0 and _plan(goal, pen)):
		_path = PackedVector3Array()
	_retreat_ids = _path_ids


## Kept for older callers: any flee is a scare now.
func flee(_duration: float = 0.0) -> void:
	scare()


## Noise heard by the shark (dynamo squeeze, panting): it comes to look.
func hear_noise(pos: Vector3, radius: float) -> void:
	if not active or not GameState.in_cave:
		return
	if global_position.distance_to(pos + Vector3(0.0, 0.9, 0.0)) < radius * 2.0 and state in [State.ROAM, State.STALK]:
		_set_state(State.STALK)


func is_hunting() -> bool:
	return state in [State.STALK, State.FLANK, State.AMBUSH, State.TELL, State.LUNGE]


func _set_state(s: State) -> void:
	if s == state:
		return
	var prev := state
	state = s
	_state_t = 0.0
	_replan_t = 0.0
	if s == State.LUNGE or (s == State.FLANK and prev == State.STALK and _rng.randf() < 0.35):
		if GameState.in_cave:
			_sting.play()


# --- main loop -------------------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	var playing := GameState.in_cave and GameState.phase == GameState.Phase.PLAYING
	if _cave != null and not _heights_done and is_inside_tree():
		_heights_wait -= 1
		if _heights_wait <= 0:
			_refine_heights()
	if player == null or not _graph_ready:
		_update_audio(delta)
		return
	if not GameState.in_cave:
		_cave_time = 0.0
	if not playing:
		if state == State.SILHOUETTE:
			state = State.HIDDEN
			visible = false
			_hum.stop()
		_update_audio(delta)
		return
	_cave_time += delta
	if not active:
		_silhouette_tick(delta)
	else:
		_hunt_tick(delta)
	_update_audio(delta)


func _hunt_tick(delta: float) -> void:
	_state_t += delta
	_attack_cd = maxf(_attack_cd - delta, 0.0)
	_replan_t -= delta
	_dist_t -= delta
	if _dist_t <= 0.0 and state != State.TELL:
		_dist_t = 0.4
		_update_path_dist()
	var pp := _player_pos()
	var facing := _view_angle(global_position) < 60.0
	var behind := _view_angle(global_position) > 100.0
	var mult := speed_mult
	match state:
		State.ROAM:
			_hunt_t += delta
			var noisy := (player.is_sprinting or player.is_digging) and global_position.distance_to(pp) < NOTICE_NOISE_DIST
			if noisy or _sees_player or _path_dist < 30.0 or _hunt_t > _rng.randf_range(20.0, 30.0):
				_hunt_t = 0.0
				_set_state(State.STALK)
			elif _path.is_empty() or _follow(ROAM_SPEED * mult, delta):
				_plan_roam()
		State.STALK:
			if _replan_t <= 0.0:
				_replan_t = REPLAN
				_plan(_nearest_node(pp), _front_penalties())
			if _path_dist <= LUNGE_TRIGGER_DIST and behind and _attack_cd <= 0.0:
				_set_state(State.TELL)
			elif (_path_dist < STALK_MIN_DIST * 2.0 and facing) or _in_beam(global_position) or _state_t > STALK_MAX:
				_set_state(State.FLANK)
			elif _path_dist < STALK_MIN_DIST and facing:
				pass  # hold: it will not walk into the beam
			else:
				_follow(STALK_SPEED * mult, delta)
			_check_lost(delta)
		State.FLANK:
			if _replan_t <= 0.0:
				_replan_t = REPLAN
				if not _plan_flank():
					_set_state(State.AMBUSH)
					return
			if _path_dist <= LUNGE_TRIGGER_DIST and behind and _attack_cd <= 0.0:
				_set_state(State.TELL)
			elif _state_t > FLANK_MAX:
				_set_state(State.STALK)
			elif _follow(FLANK_SPEED * mult, delta):
				_replan_t = 0.0
			_check_lost(delta)
		State.AMBUSH:
			# Dead end, no way round: wait out of reach with the breath rising, then come.
			if _state_t > AMBUSH_TIME and _attack_cd <= 0.0:
				_set_state(State.TELL)
		State.TELL:
			if _state_t >= TELL_TIME:
				_set_state(State.LUNGE)
		State.LUNGE:
			var cam := player.camera.global_position
			if global_position.distance_to(cam) < DIRECT_DIST and _clear(global_position, cam):
				_steer(pp + Vector3(0.0, 0.9, 0.0), LUNGE_SPEED * mult, delta)
			else:
				if _replan_t <= 0.0:
					_replan_t = 0.3
					_plan(_nearest_node(pp))
				if _follow(LUNGE_SPEED * mult, delta):
					_steer(pp + Vector3(0.0, 0.9, 0.0), LUNGE_SPEED * mult, delta)
			if _state_t > 4.0 or _path_dist > 25.0:
				_attack_cd = ATTACK_COOLDOWN * 0.5
				_set_state(State.FLANK)
		State.RETREAT:
			if _retreat_pause < 0.0:
				if _path.is_empty() or _follow(RETREAT_SPEED * mult, delta):
					var breather := _bursts.size() >= 2
					_retreat_pause = (8.0 if breather else _rng.randf_range(3.0, 5.0))
			else:
				_retreat_pause -= delta
				if _retreat_pause <= 0.0:
					_retreat_pause = -1.0
					_set_state(State.FLANK)
	if state in [State.STALK, State.FLANK, State.LUNGE] and global_position.distance_to(pp + Vector3(0.0, 0.9, 0.0)) < CATCH_DIST:
		caught_player.emit()
	_update_visibility(delta)


## Show less: glimpses only. Visible when very close, in the tell / lunge, or for a short
## window when it drifts into view (then it melts back into the dark and waits a while).
func _update_visibility(delta: float) -> void:
	var cam := player.camera
	var to := global_position - cam.global_position
	var d := to.length()
	_glimpse_cd = maxf(_glimpse_cd - delta, 0.0)
	var want := 0.0
	if state in [State.TELL, State.LUNGE] or d < SHOW_CLOSE:
		want = 1.0
	else:
		var in_view := d < GLIMPSE_DIST and rad_to_deg((-cam.global_basis.z).angle_to(to)) < GLIMPSE_ANGLE and _sees_player
		if _glimpse_t > 0.0:
			_glimpse_t -= delta
			want = 1.0
			if _glimpse_t <= 0.0:
				_glimpse_cd = _rng.randf_range(GLIMPSE_CD_MIN, GLIMPSE_CD_MAX)
		elif in_view and _glimpse_cd <= 0.0:
			_glimpse_t = _rng.randf_range(GLIMPSE_MIN, GLIMPSE_MAX)
			want = 1.0
	if not is_equal_approx(want, _fade_target):
		_set_fade(want)


## 0..1: how hard it messes with the flashlight (close by path, or about to attack).
func interference() -> float:
	if not active or state in [State.HIDDEN, State.RETREAT, State.SILHOUETTE] or player == null:
		return 0.0
	var d := _path_dist if _path_dist < INF else global_position.distance_to(player.global_position)
	var k := 1.0 - clampf((d - INTERFERE_NEAR) / (INTERFERE_FAR - INTERFERE_NEAR), 0.0, 1.0)
	if state in [State.TELL, State.AMBUSH, State.LUNGE]:
		k = maxf(k, 0.7)
	return k


## dB offset for the cave room tone: the cave goes quiet when it is near / about to attack.
func duck_db() -> float:
	if not active:
		return 0.0
	if state in [State.TELL, State.AMBUSH, State.LUNGE]:
		return -30.0
	if state in [State.STALK, State.FLANK] and _path_dist < 15.0:
		return -10.0
	return 0.0


func _check_lost(delta: float) -> void:
	if _path_dist > LOST_DIST:
		_lost_t += delta
		if _lost_t > LOST_TIME:
			_lost_t = 0.0
			_set_state(State.ROAM)
	else:
		_lost_t = 0.0


func _plan_roam() -> void:
	var cands: Array[int] = []
	var pp := _player_pos()
	for ri in mini(unlocked_routes, routes.size()):
		for p: Vector3 in routes[ri]:
			var id := _astar.get_closest_point(p)
			var d := _astar.get_point_position(id).distance_to(pp)
			if d > 20.0 and d < 60.0:
				cands.append(id)
	if cands.is_empty():
		var far := _far_node(20.0)
		if far >= 0:
			cands.append(far)
	if cands.is_empty():
		return
	laps += 1
	_plan(cands[_rng.randi() % cands.size()])


## Node 6-10 m behind the player, reached by a route that avoids the player's view and tunnel.
func _plan_flank() -> bool:
	var pp := _player_pos()
	var behind := pp - _cam_fwd_flat() * FLANK_BEHIND
	var player_node := _nearest_node(pp)
	var goal := -1
	var best := INF
	for id in _astar.get_point_ids():
		if id == player_node:
			continue
		var p := _astar.get_point_position(id)
		var d := p.distance_to(behind)
		if d < best and _view_angle(p) > 100.0 and p.distance_to(pp) > 4.0:
			best = d
			goal = id
	if goal < 0 or best > 8.0:
		goal = player_node
	var extra: Dictionary = {}
	for id in _retreat_ids:
		extra[id] = RETREAT_PATH_PENALTY
	if not _plan(goal, _front_penalties(extra)):
		return false
	# The only way round passes in front of the player: it is a dead end, ambush instead.
	for i in range(_pi, _path.size()):
		var p := _path[i]
		if p.distance_to(pp) < 5.0 and _view_angle(p) < 60.0:
			_path = PackedVector3Array()
			return false
	return true


func _far_node(min_dist: float) -> int:
	var pp := _player_pos() if player != null else Vector3.ZERO
	var ids: Array = []
	for id in _astar.get_point_ids():
		if _astar.get_point_position(id).distance_to(pp) > min_dist and not _node_edge.has(id):
			ids.append(id)
	if ids.is_empty():
		return -1
	return ids[_rng.randi() % ids.size()]


func _retreat_node() -> int:
	var pp := _player_pos()
	var best := -1
	var best_d := INF
	for id in _astar.get_point_ids():
		var p := _astar.get_point_position(id)
		var d := p.distance_to(pp)
		if d >= RETREAT_DIST and d < best_d and _view_angle(p) > 60.0:
			best_d = d
			best = id
	return best if best >= 0 else _far_node(RETREAT_DIST)


# --- phase A: silhouettes --------------------------------------------------------------------

func _silhouette_tick(delta: float) -> void:
	_sil_cd = maxf(_sil_cd - delta, 0.0)
	if state == State.SILHOUETTE:
		var cam := player.camera.global_position
		_app_life += delta
		var to := global_position - cam
		var on_screen := _fade > 0.5 and rad_to_deg((-player.camera.global_basis.z).angle_to(to)) < 45.0 and _clear(cam, global_position)
		if on_screen and not _app_seen:
			_app_seen_t += delta
			if _app_seen_t >= 0.3:
				_app_seen = true
				apparition_seen.emit(_app_cost)
		if _fade_target > 0.0:
			if _app_rush and to.length() < 3.5:
				_sting.play()  # the fake lunge: it vanishes right in your face
				_set_fade(0.0)
				_fade = 0.15
			elif _in_beam(global_position) and _app_life > 0.25 and not _app_rush:
				_set_fade(0.0)  # lit: it melts away
				apparition_lit.emit(false)
			elif not _app_rush and to.length() < 5.0:
				_set_fade(0.0)
		if _follow(_sil_speed, delta) and _fade_target > 0.0:
			_set_fade(0.0)
		if _fade <= 0.01 and _fade_target <= 0.0:
			state = State.HIDDEN
			visible = false
			_hum.stop()
		return
	if not auto_silhouettes or GameState.friends_vanished > 0 or _sil_count >= SIL_MAX:
		return
	_sil_check -= delta
	if _sil_check > 0.0:
		return
	_sil_check = 1.0
	if _sil_cd > 0.0 or _cave_time < SIL_FIRST:
		return
	var chance := SIL_BASE_CHANCE
	if not player.light_on or player.charge < SIL_LOW_CHARGE:
		chance *= SIL_LOWLIGHT
	if player.is_sprinting or player.winded:
		chance *= SIL_NOISY
	if player.is_digging:
		chance = 0.0
	if _rng.randf() < chance:
		spawn_silhouette()


## Puts the silhouette on a tunnel stretch 8-18 m ahead that crosses the player's view.
## Returns false if there is no such stretch right now.
func spawn_silhouette() -> bool:
	var cam := player.camera.global_position
	var pp := _player_pos()
	var picks: Array = []  # crossing the view
	var away: Array = []  # fallback: swimming off down a tunnel, away from the player
	for chain: PackedInt32Array in _tunnel_nodes:
		for i in range(1, chain.size() - 1):
			var a := _astar.get_point_position(chain[i - 1])
			var b := _astar.get_point_position(chain[i + 1])
			var mid := _astar.get_point_position(chain[i])
			var d := mid.distance_to(pp)
			if d < 8.0 or d > 22.0 or _view_angle(mid) > 60.0:
				continue
			var seg := Vector3(b.x - a.x, 0.0, b.z - a.z).normalized()
			var view := Vector3(mid.x - pp.x, 0.0, mid.z - pp.z).normalized()
			if not _clear(cam, _fly(mid)):
				continue
			var dt := seg.dot(view)
			if absf(dt) <= 0.5:
				picks.append([chain, i, 1 if _rng.randf() < 0.5 else -1])
			else:
				away.append([chain, i, 1 if dt > 0.0 else -1])
	if picks.is_empty():
		picks = away
	if picks.is_empty():
		return false
	var pick: Array = picks[_rng.randi() % picks.size()]
	var chain: PackedInt32Array = pick[0]
	var i: int = pick[1]
	var dir: int = pick[2]
	# Walk back half the span, then build the crossing path forward.
	var start := i
	var acc := 0.0
	while start - dir >= 0 and start - dir < chain.size() and acc < SIL_SPAN * 0.5:
		acc += _astar.get_point_position(chain[start]).distance_to(_astar.get_point_position(chain[start - dir]))
		start -= dir
	_path = PackedVector3Array()
	acc = 0.0
	var k := start
	while k >= 0 and k < chain.size() and acc < SIL_SPAN:
		var p := _astar.get_point_position(chain[k])
		if not _path.is_empty():
			acc += _path[_path.size() - 1].distance_to(p)
		_path.append(p)
		k += dir
	if _path.size() < 2:
		return false
	_sil_count += 1
	_sil_cd = SIL_COOLDOWN
	var fly := PackedVector3Array()
	for p in _path:
		fly.append(p)
	return show_apparition(fly, SIL_SPEED, 6.0, false, true)


## Shows the shark as a vision moving along `path` (floor points; it swims HEIGHT above).
## cost = sanity lost if the player really sees it. rush = the fake lunge at the camera.
func show_apparition(path: PackedVector3Array, speed: float, cost: float, rush: bool = false, breath: bool = true) -> bool:
	if path.size() < 2 or player == null:
		return false
	_path = path
	_pi = 1
	global_position = _fly(_path[0])
	_heading = (_path[1] - _path[0]).normalized()
	if absf(_heading.dot(Vector3.UP)) < 0.98:
		global_basis = Basis.looking_at(_heading, Vector3.UP)
	_spd = speed
	_sil_speed = speed
	_app_cost = cost
	_app_seen = false
	_app_seen_t = 0.0
	_app_rush = rush
	_app_life = 0.0
	state = State.SILHOUETTE
	visible = true
	_set_fade(0.0, true)
	_set_fade(1.0)
	if breath:
		_hum.play(BREATH_INHALE_AT)
	return true


## Light burst hit the vision: it is gone at once.
func dismiss_apparition() -> void:
	if state != State.SILHOUETTE or _fade_target <= 0.0:
		return
	_set_fade(0.0)
	apparition_lit.emit(true)


## Quietly fades a vision out (no sanity effect).
func hide_apparition() -> void:
	if state == State.SILHOUETTE:
		_set_fade(0.0)


func apparition_visible() -> bool:
	return state == State.SILHOUETTE and _fade_target > 0.0


## Graph points between rmin and rmax of `center` that the camera can see (for visions).
func visible_points(center: Vector3, rmin: float, rmax: float, max_angle: float = 180.0) -> Array[Vector3]:
	var out: Array[Vector3] = []
	if player == null:
		return out
	var cam := player.camera.global_position
	for id in _astar.get_point_ids():
		var p := _astar.get_point_position(id)
		var d := p.distance_to(center)
		if d < rmin or d > rmax:
			continue
		if max_angle < 180.0 and _view_angle(p) > max_angle:
			continue
		if _clear(cam, _fly(p)):
			out.append(p)
	return out


## Graph path between two floor points (for visions that swim along tunnels).
func graph_path(from: Vector3, to: Vector3) -> PackedVector3Array:
	var out := PackedVector3Array()
	if not _graph_ready:
		return out
	var a := _astar.get_closest_point(from)
	var b := _astar.get_closest_point(to)
	for id in _astar.get_id_path(a, b):
		out.append(_astar.get_point_position(id))
	return out


func _set_fade(target: float, instant: bool = false) -> void:
	_fade_target = target
	if instant:
		_fade = target
		_apply_fade()


func _apply_fade() -> void:
	for m in _mats:
		m.set_shader_parameter("alpha", GHOST_ALPHA * _fade)
		m.set_shader_parameter("eye_glow", EYE_GLOW * _fade)
	if _model != null:
		_model.visible = _fade > 0.01


# --- audio -----------------------------------------------------------------------------------

func _update_audio(delta: float) -> void:
	var in_play := GameState.in_cave and GameState.phase == GameState.Phase.PLAYING
	if state == State.SILHOUETTE:
		_hum.volume_db = move_toward(_hum.volume_db, -10.0 if _fade_target > 0.0 else -40.0, 40.0 * delta)
		_lowpass.cutoff_hz = CUTOFF_OPEN
		return
	var audible := active and in_play and state != State.HIDDEN
	if audible and not _hum.playing:
		_hum.play(_rng.randf() * _hum.stream.get_length())
	elif not audible and _hum.playing:
		_hum.stop()
	if not audible or player == null:
		return
	var d := _path_dist if _path_dist < INF else global_position.distance_to(player.global_position)
	var near := 1.0 - clampf((d - BREATH_NEAR) / (BREATH_FAR - BREATH_NEAR), 0.0, 1.0)
	var target := lerpf(BREATH_FAR_DB, BREATH_NEAR_DB, near * near)
	match state:
		State.ROAM:
			target -= 4.0
		State.RETREAT:
			target -= 6.0
		State.FLANK, State.AMBUSH:
			target += 3.0 + (minf(_state_t / AMBUSH_TIME, 1.0) * 4.0 if state == State.AMBUSH else 0.0)
		State.TELL:
			if _state_t < TELL_SILENCE:
				target = -50.0  # the breath stops: something is very close
			else:
				target = BREATH_NEAR_DB + 4.0
		State.LUNGE:
			target = BREATH_NEAR_DB + 4.0
	# The inhale at the end of the silence.
	if state == State.TELL and _state_t >= TELL_SILENCE and _state_t - delta < TELL_SILENCE:
		_hum.play(BREATH_INHALE_AT)
		_hum.volume_db = target
	_hum.volume_db = move_toward(_hum.volume_db, target, (200.0 if state == State.TELL else 30.0) * delta)
	_hum.pitch_scale = 1.15 if state in [State.TELL, State.LUNGE] else 1.0
	var open := _sees_player or global_position.distance_to(player.camera.global_position) < 6.0
	_lowpass.cutoff_hz = lerpf(_lowpass.cutoff_hz, CUTOFF_OPEN if open else CUTOFF_MUFFLED, clampf(4.0 * delta, 0.0, 1.0))


# --- visuals ---------------------------------------------------------------------------------

func _process(delta: float) -> void:
	if not visible:
		return
	if not is_equal_approx(_fade, _fade_target):
		_fade = move_toward(_fade, _fade_target, delta / (0.2 if _fade_target <= 0.0 and state == State.SILHOUETTE and _in_beam_safe() else 0.4))
		_apply_fade()
	if _model == null:
		return
	_animate(delta)


## Swim animation. The tail-beat phase runs with the speed (eased, so it never jumps) and drives
## the travelling body wave in the shader; the body bends and rolls into turns, bobs when idle;
## the jaw breathes, opens during the tell and gapes in the lunge.
func _animate(delta: float) -> void:
	var rate := TAU * BEAT_FREQ * clampf(0.35 + _spd / 4.0, 0.35, 2.2)
	_beat_rate = lerpf(_beat_rate, rate, clampf(2.0 * delta, 0.0, 1.0))
	_beat += _beat_rate * delta
	_t += delta
	var amp := clampf(WAVE_AMP_MIN + _spd * WAVE_AMP_PER_MS, WAVE_AMP_MIN, WAVE_AMP_MAX)
	_wave_amp = lerpf(_wave_amp, amp, clampf(3.0 * delta, 0.0, 1.0))
	var jaw := JAW_IDLE * (0.5 + 0.5 * sin(_t * 0.8))
	match state:
		State.TELL:
			jaw = JAW_TELL * clampf(_state_t / TELL_TIME, 0.0, 1.0)
		State.LUNGE:
			jaw = JAW_LUNGE
		State.AMBUSH:
			jaw = JAW_IDLE + 0.08 * clampf(_state_t / AMBUSH_TIME, 0.0, 1.0)
	_jaw = lerpf(_jaw, jaw, clampf((10.0 if state == State.LUNGE else 3.0) * delta, 0.0, 1.0))
	for m in _mats:
		m.set_shader_parameter("wave_phase", _beat)
		m.set_shader_parameter("wave_amp", _wave_amp)
		m.set_shader_parameter("bend", _bank * BEND_PER_BANK)
		m.set_shader_parameter("jaw_open", _jaw)
	_model.rotation.y = PI + sin(_beat - 0.6) * _wave_amp * 0.25  # head follows the tail a little
	_model.rotation.z = _bank * 0.6 + sin(_t * 0.7) * 0.03
	_model.position.y = sin(_t * 0.9) * 0.06 * clampf(1.0 - _spd / 3.0, 0.0, 1.0)


func _in_beam_safe() -> bool:
	return player != null and is_inside_tree() and _in_beam(global_position)


func _build_mesh() -> void:
	if ResourceLoader.exists(MODEL):
		_build_model()
		return
	var body_mat := StandardMaterial3D.new()
	body_mat.albedo_color = Color(0.05, 0.08, 0.12, 0.55)
	body_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	body_mat.emission_enabled = true
	body_mat.emission = Color(0.03, 0.08, 0.14)
	body_mat.emission_energy_multiplier = 0.8
	var body := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.5
	sm.height = 1.0
	body.mesh = sm
	body.scale = Vector3(1.1, 0.9, 4.0)
	body.material_override = body_mat
	add_child(body)


func _build_model() -> void:
	var holder := Node3D.new()
	holder.name = "GhostModel"
	add_child(holder)
	var m := (load(MODEL) as PackedScene).instantiate() as Node3D
	holder.add_child(m)
	var b := ModelLib.bounds(m)
	var longest := maxf(b.size.x, maxf(b.size.y, b.size.z))
	var s := LENGTH / maxf(longest, 0.01)
	m.scale = Vector3.ONE * s
	m.position = -b.get_center() * s
	holder.rotation.y = PI  # head (+Z) -> -Z
	_model = holder
	var shader := load(GHOST_SHADER) as Shader
	for mi in m.find_children("*", "MeshInstance3D", true, false):
		var mesh_i := mi as MeshInstance3D
		for si in mesh_i.mesh.get_surface_count():
			var src := mesh_i.get_active_material(si) as BaseMaterial3D
			var smat := ShaderMaterial.new()
			smat.shader = shader
			if src != null and src.albedo_texture != null:
				smat.set_shader_parameter("albedo_tex", src.albedo_texture)
			mesh_i.set_surface_override_material(si, smat)
			_mats.append(smat)
		mesh_i.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

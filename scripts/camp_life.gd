class_name CampLife
extends Node
## Camp life (design/CAMP_LIFE.md): friends wander between spots, a greeter walks to the jaw when the
## player brings teeth and reacts to the deposit, rest by the fire after every trip, diaries in tents.

const WANDER_MIN := 8.0
const WANDER_MAX := 15.0
const FIRE_REST_RADIUS := 3.0
const REST_HOLD := 0.6
const SLEEP_HOLD := 0.8
const COT_RADIUS := 1.9
const PLAYER_TENT := 3
const FIRE_SCENE_MAX_LINES := 9
const SKIP_SCENE_HOLD := 0.8
const DREAM_SKIP_AFTER := 1.2
const HINT_DIG_CHANCE := 0.7
const BOOK_RADIUS := 1.5
const JAW_LINE_TIME := 4.0
const GREETER_RETURN := 6.0
const RAY_HEIGHT := 0.9
const GREETER_LEAD := 5.0
const FIRE_CLEAR := 1.7
const NAV_CELL := 0.25
const NAV_MARGIN := 6.0

var _nav_region: NavigationRegion3D

## Activities (design/CAMP_LIFE_2.md): spot, sit or stand, stay range (s), clip to use when bought.
const ACTS := {
	"fire_sit": {"spot": "seat", "sit": true, "stay": [25.0, 45.0], "clip": "sit_drink"},
	"prof_jaw": {"spot": "jaw", "sit": false, "stay": [20.0, 35.0], "clip": "stand_work"},
	"prof_read": {"spot": "stool_prof", "sit": true, "stay": [30.0, 50.0], "clip": "sit_read"},
	"fence_look": {"spot": "fence", "sit": false, "stay": [20.0, 30.0], "clip": "look_around"},
	"dina_sieve": {"spot": "sieve", "sit": false, "stay": [25.0, 40.0], "clip": "stand_work"},
	"dina_table": {"spot": "table", "sit": false, "stay": [20.0, 30.0], "clip": "stand_work"},
	"dina_wash": {"spot": "wash", "sit": false, "stay": [15.0, 25.0], "clip": "stand_work"},
	"dina_tent": {"spot": "tent_1", "sit": false, "stay": [20.0, 30.0], "clip": "arms_crossed"},
	"gena_radio": {"spot": "radio", "sit": true, "stay": [30.0, 60.0], "clip": "sit_type"},
	"gena_kettle": {"spot": "kettle", "sit": true, "stay": [20.0, 30.0], "clip": "sit_drink"},
	"gena_watch": {"spot": "cave", "sit": false, "stay": [30.0, 50.0], "clip": "arms_crossed"},
}
## Weights per friend and stage ("doomed" = he vanishes on the next cave entry). No UAZ yet: its
## weight went to the radio.
const ACT_WEIGHTS := {
	"0_0": {"fire_sit": 20, "prof_jaw": 40, "prof_read": 20, "fence_look": 20},
	"0_doomed": {"fire_sit": 10, "prof_jaw": 70, "prof_read": 10, "fence_look": 10},
	"1_0": {"fire_sit": 15, "dina_sieve": 30, "dina_table": 25, "dina_wash": 15, "dina_tent": 15},
	"1_1": {"fire_sit": 25, "fence_look": 25, "dina_sieve": 15, "dina_table": 20, "dina_tent": 15},
	"1_doomed": {"fire_sit": 20, "fence_look": 50, "dina_sieve": 10, "dina_table": 10, "dina_tent": 10},
	"2_0": {"fire_sit": 15, "gena_radio": 60, "gena_kettle": 25},
	"2_1": {"fire_sit": 15, "gena_radio": 40, "gena_kettle": 15, "gena_watch": 30},
	"2_2": {"gena_radio": 45, "gena_kettle": 15, "gena_watch": 40},
	"2_doomed": {"gena_radio": 30, "gena_kettle": 10, "gena_watch": 60},
}
const BARK_NEAR := 3.0
const BARK_LEAVE := 4.0
const BARK_CD_FRIEND := 40.0
const BARK_CD_GLOBAL := 12.0
const BARK_MAX_VISIT := 3
## Placeholder camp props; a glb at res://assets/models/camp/<name>.glb replaces the primitive.
const CAMP_MODELS := "res://assets/models/camp/%s.glb"

var lobby: Lobby
## Camera director for staged dialogue (set by main; null in tools -> plain subtitles).
var stage: Stage
## Voice-over (set by main; null = silent).
var voice: VoiceBank
var _staged_this_trip: bool = false
var hud: HUD
var player: Player
var friends: Array[Friend] = []

var _rng := RandomNumberGenerator.new()
var _wander_t: float = 0.0
var _greeter: Friend = null
var _greeter_t: float = -1.0
var _hold: float = 0.0
var _holding: bool = false
var _hold_kind: String = ""  # "fire" | "cot"
var _scene_kind: String = ""
var _dream_used: Dictionary = {}  # dread -> Array[int]
var _dream: DreamOverlay
## Washing table for lake-silt samples (Dina's sorting table next to the equipment).
const SIEVE_TABLE_RADIUS := 2.0
const WASH_FROM_JAW := 6.5  # m from the jaw table toward the cave mouth
const WASH_OFF_PATH := 2.6  # m to the side of the cave -> jaw line
var sieve_table_pos: Vector3 = Vector3.INF
var sieve_table_basis: Basis = Basis.IDENTITY
var _washer: SieveTable
## Set by main: makes the pending friends vanish (camp, helmet in the cave, shark). Returns indices.
var vanish_cb: Callable
var _resting: bool = false
var _skip_line: bool = false
var _diary_id: int = -1
var _diary_page: int = 0
var _used: Dictionary = {}  # pool key -> Array[int] of used indices
var _last_words_said: Array[int] = []
var _rest_after_vanish: bool = false
var _diary_notice_pending: Array[int] = []
var _spots: Dictionary = {}  # id -> Transform3D (origin on the ground, basis faces the target)
var _seats: Dictionary = {}  # sit spot id -> Transform3D (origin = seat top centre, basis faces forward)
var _bark_cd: Dictionary = {}  # friend index -> seconds
var _bark_global: float = 0.0
var _bark_armed: Dictionary = {}  # friend index -> bool (player left 4 m since the last bark)
var _bark_visit: Dictionary = {}  # friend index -> barks this lobby visit
var _bark_tick: float = 0.0
var _jaw_window: float = 0.0
var _scenes_played: Array[String] = []
var _props_root: Node3D
## Calm camp moment (morning after waking, after the fire scene): main writes the autosave.
signal autosave_point
var _hub: Vector3


func setup(l: Lobby, h: HUD, p: Player) -> void:
	lobby = l
	hud = h
	player = p
	_rng.randomize()
	for f in l.friends:
		if f is Friend:
			(f as Friend).player = p
			friends.append(f as Friend)
	_build_spots()
	_build_props()
	_build_nav()
	_dream = DreamOverlay.new()
	_dream.name = "Dream"
	add_child(_dream)
	_washer = SieveTable.new()
	_washer.name = "SieveTable"
	add_child(_washer)
	_wander_t = _rng.randf_range(WANDER_MIN, WANDER_MAX)
	GameState.friend_vanished.connect(_on_friend_vanished)


# ------------------------------------------------------------------ spots

func _xf_facing(pos: Vector3, look: Vector3) -> Transform3D:
	var p := lobby._snap(pos.x, pos.z)
	var d := look - p
	return Transform3D(Basis(Vector3.UP, atan2(d.x, d.z)), p)


func _build_spots() -> void:
	var fire := lobby.fire_position
	# Hub: 3.5 m from the fire toward the camp centre (between tents and tables).
	var centre := (lobby.jaw_xf.origin + lobby.equip_xf.origin) * 0.5
	var to_c := centre - fire
	to_c.y = 0.0
	_hub = lobby._snap(fire.x + to_c.normalized().x * 3.5, fire.z + to_c.normalized().z * 3.5)
	# Jaw: two spots at the sides of the frame front, facing the frame (the middle stays free for the player).
	var jb := lobby.jaw_xf.basis
	var jo := lobby.jaw_xf.origin
	for s in [-1.0, 1.0]:
		var p: Vector3 = jo + jb * Vector3(s * 2.9, 0.0, 1.6)
		_spots["jaw_%d" % (0 if s < 0.0 else 1)] = _xf_facing(p, jo)
	# Equipment table: on the side away from the fire, facing the table.
	var eo := lobby.equip_xf.origin
	var eb := lobby.equip_xf.basis
	var side := 1.0 if (eb * Vector3.BACK).dot(fire - eo) < 0.0 else -1.0
	_spots["table"] = _xf_facing(eo + eb * Vector3(0.0, 0.0, side * 2.45), eo)
	# Tent doors of friends' tents (tent i belongs to friend i), facing the camp.
	for i in mini(3, lobby.tent_doors.size()):
		var d := lobby.tent_doors[i]
		_spots["tent_%d" % i] = _xf_facing(d.origin, d.origin + d.basis * Vector3.BACK)
	# Cave watch: 4 m in front of the cave mouth, 1.5 m to the side, facing the cave.
	var ca := lobby.cave_enter_area.global_position
	var out := lobby.return_pos - ca
	out.y = 0.0
	var o := out.normalized()
	var watch := ca + o * 4.0 + Vector3(-o.z, 0.0, o.x) * 1.5
	_spots["cave"] = _xf_facing(watch, ca)


func _spot_free(id: String, me: Friend) -> bool:
	if id == "seat":
		return true
	if not _spots.has(id) and not _seats.has(id):
		return false
	return not _spot_taken(id, me)


## Resolve an activity's spot for this friend ("" if not available now).
func _act_spot(f: Friend, act: String) -> String:
	var spot: String = ACTS[act]["spot"]
	if spot == "jaw":
		for id in ["jaw_0", "jaw_1"]:
			if _spot_free(id, f):
				return id
		return ""
	return spot if _spot_free(spot, f) else ""


func _spot_taken(id: String, me: Friend) -> bool:
	for f in friends:
		if f != me and f.is_present() and f.spot_id == id:
			return true
	return false


## Navmesh baked at load from the camp's static colliders (tents, tables, logs, crates, fire...),
## limited to the camp area. Friends follow its paths, so they walk around props.
func _build_nav() -> void:
	var t0 := Time.get_ticks_msec()
	var nm := NavigationMesh.new()
	nm.cell_size = NAV_CELL
	nm.cell_height = NAV_CELL
	nm.agent_radius = 0.35
	nm.agent_height = 1.8
	nm.agent_max_climb = 0.3
	nm.agent_max_slope = 40.0
	nm.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	var pts: Array[Vector3] = [lobby.fire_position, lobby.jaw_xf.origin, lobby.equip_xf.origin, lobby.cave_enter_area.global_position]
	for d in lobby.tent_doors:
		pts.append(d.origin)
	var box := AABB(pts[0], Vector3.ZERO)
	for p in pts:
		box = box.expand(p)
	box = box.grow(NAV_MARGIN)
	box.position.y -= 20.0
	box.size.y += 40.0
	nm.filter_baking_aabb = box
	var src := NavigationMeshSourceGeometryData3D.new()
	NavigationServer3D.parse_source_geometry_data(nm, src, lobby)
	NavigationServer3D.bake_from_source_geometry_data(nm, src)
	_nav_region = NavigationRegion3D.new()
	_nav_region.name = "CampNav"
	_nav_region.navigation_mesh = nm
	lobby.add_child(_nav_region)
	NavigationServer3D.map_set_cell_size(_nav_region.get_navigation_map(), NAV_CELL)
	NavigationServer3D.map_set_cell_height(_nav_region.get_navigation_map(), NAV_CELL)
	print("[camp] navmesh baked: %d polygons, %d ms" % [nm.get_polygon_count(), Time.get_ticks_msec() - t0])


## Navmesh path (without the start point), or [] if no navmesh path exists yet.
func _nav_path(from: Vector3, to: Vector3) -> Array[Vector3]:
	var out: Array[Vector3] = []
	if _nav_region == null:
		return out
	var map := _nav_region.get_navigation_map()
	if NavigationServer3D.map_get_iteration_id(map) == 0:
		return out
	var p := NavigationServer3D.map_get_path(map, from, to, true)
	if p.size() < 2:
		return out
	var end := p[p.size() - 1]
	if Vector2(end.x - to.x, end.z - to.z).length() > 1.0:
		return out  # target not reachable on the mesh: fall back
	for i in range(1, p.size()):
		out.append(p[i])
	out[-1] = to
	return out


## Navmesh path; fallback: straight line, through the hub if blocked, around the fire.
func _path(from: Vector3, to: Vector3) -> Array[Vector3]:
	var nav := _nav_path(from, to)
	if not nav.is_empty():
		return nav
	var pts: Array[Vector3] = []
	if _blocked(from, to) and not _blocked(_hub, to):
		pts.append(_hub)
	# Never walk through the campfire (its stones are below the ray height): detour around it.
	var a := pts[-1] if not pts.is_empty() else from
	var fire := lobby.fire_position
	var ab := Vector3(to.x - a.x, 0.0, to.z - a.z)
	var af := Vector3(fire.x - a.x, 0.0, fire.z - a.z)
	var t: float = clampf(af.dot(ab) / maxf(ab.length_squared(), 0.001), 0.0, 1.0)
	var closest := Vector3(a.x, 0.0, a.z) + ab * t
	var off := closest - Vector3(fire.x, 0.0, fire.z)
	if off.length() < FIRE_CLEAR and t > 0.05 and t < 0.95:
		var side := off.normalized() if off.length() > 0.05 else Vector3(-ab.z, 0.0, ab.x).normalized()
		var w := fire + side * (FIRE_CLEAR + 0.6)
		pts.append(lobby._snap(w.x, w.z))
	pts.append(to)
	return pts


func _blocked(a: Vector3, b: Vector3) -> bool:
	var space := lobby.get_world_3d().direct_space_state
	var dir := b - a
	dir.y = 0.0
	if dir.length() < 0.8:
		return false
	var n := dir.normalized()
	# Skip the first/last 0.6 m: friends start on logs and end next to tables.
	var q := PhysicsRayQueryParameters3D.create(a + n * 0.6 + Vector3.UP * RAY_HEIGHT, b - n * 0.6 + Vector3.UP * RAY_HEIGHT)
	q.exclude = [player.get_rid()]
	return not space.intersect_ray(q).is_empty()


func send_to(f: Friend, id: String) -> void:
	if id == "seat":
		f.activity = "fire_sit"
		var wp := lobby.seat_walk_points[f.index]
		f.walk_to(_path(f.global_position, wp), f.seat_yaw, "seat", Transform3D(Basis(Vector3.UP, f.seat_yaw), f.seat_pos))
		return
	var xf: Transform3D = _spots[id]
	f.walk_to(_path(f.global_position, xf.origin), xf.basis.get_euler().y, id)


# ------------------------------------------------------------------ state

func present() -> Array[Friend]:
	var out: Array[Friend] = []
	for f in friends:
		if f.is_present():
			out.append(f)
	return out


func _is_present(i: int) -> bool:
	return i < friends.size() and friends[i].is_present()


func _is_doomed(f: Friend) -> bool:
	return GameState.pending_vanish > 0 and f.index == GameState.friends_vanished


func _act_weights(f: Friend) -> Dictionary:
	if _is_doomed(f) and ACT_WEIGHTS.has("%d_doomed" % f.index):
		return ACT_WEIGHTS["%d_doomed" % f.index]
	var st := mini(GameState.friends_vanished, 2)
	while st >= 0:
		var k := "%d_%d" % [f.index, st]
		if ACT_WEIGHTS.has(k):
			return ACT_WEIGHTS[k]
		st -= 1
	return {"fire_sit": 1}


## Walk to a new activity (weighted, never the same twice in a row). Returns true if he goes.
func start_activity(f: Friend) -> bool:
	var w := _act_weights(f)
	var total := 0
	var cands: Array[String] = []
	for act in w:
		if act != f.activity and int(w[act]) > 0 and _act_spot(f, act) != "":
			cands.append(act)
			total += int(w[act])
	if cands.is_empty():
		return false
	var r := _rng.randi_range(1, total)
	for act in cands:
		r -= int(w[act])
		if r <= 0:
			go_activity(f, act)
			return true
	return false


func go_activity(f: Friend, act: String) -> void:
	var id := _act_spot(f, act)
	if id == "":
		return
	var a: Dictionary = ACTS[act]
	f.activity = act
	var stay: Array = a["stay"]
	f.stay = _rng.randf_range(float(stay[0]), float(stay[1]))
	var clip: String = a["clip"]
	if id == "seat":
		var wp0 := lobby.seat_walk_points[f.index]
		f.walk_to(_path(f.global_position, wp0), f.seat_yaw, "seat", Transform3D(Basis(Vector3.UP, f.seat_yaw), f.seat_pos), clip)
		return
	if bool(a["sit"]):
		var seat: Transform3D = _seats[id]
		var sxf := f.seat_origin(seat.origin, seat.basis.get_euler().y)
		var fwd := seat.basis * Vector3.BACK
		var wp := seat.origin - fwd * 0.75  # approach from behind the seat
		f.walk_to(_path(f.global_position, lobby._snap(wp.x, wp.z)), 0.0, id, sxf, clip)
		return
	var xf: Transform3D = _spots[id]
	f.walk_to(_path(f.global_position, xf.origin), xf.basis.get_euler().y, id, null, clip)


func _on_friend_vanished(index: int) -> void:
	if _greeter != null and _greeter.index == index:
		_greeter = null
	_rest_after_vanish = true
	_diary_notice_pending.append(index)


## Player came back from the cave (normal exit or fail respawn).
func on_return(failed: bool) -> void:
	GameState.needs_rest = true
	GameState.last_trip_failed = failed
	for f in present():
		f.sit_now()
	_greeter = null
	_greeter_t = -1.0
	_bark_visit.clear()
	_staged_this_trip = false
	for f in present():
		f.stay = _rng.randf_range(4.0, 12.0)
	if GameState.carried > 0 and not failed:
		var ps := present()
		if not ps.is_empty():
			_greeter = friends[0] if _is_present(0) else ps[_rng.randi() % ps.size()]
			var id := _act_spot(_greeter, "prof_jaw")
			_greeter.activity = "greet"
			if id == "":
				id = "jaw_0"
			# The fire is ~20 m from the jaw: start him GREETER_LEAD m before his jaw spot (on the way
			# from the fire) so he arrives in a few seconds, while the player walks over.
			var xf: Transform3D = _spots[id]
			var from := lobby.fire_position - xf.origin
			from.y = 0.0
			var start := xf.origin + from.normalized() * minf(GREETER_LEAD, from.length())
			start = lobby._snap(start.x, start.z)
			var to := xf.origin - start
			_greeter.stand_at(start, atan2(to.x, to.z), id)
			send_to(_greeter, id)
	_wander_t = _rng.randf_range(WANDER_MIN, WANDER_MAX)


func on_cave_entered() -> void:
	hud.clear_subtitle()
	_holding = false
	hud.set_hold(0.0, false)


## E at the jaw put teeth in; `total` = teeth in the jaw now.
func on_deposit(total: int) -> void:
	if total >= GameState.MAX_TEETH:
		hud.clear_subtitle()
		return
	var stage_band := "A" if total <= 3 else ("B" if total <= 6 else "C")
	# First deposit of a trip: a staged exchange of the greeter (STORY_2 section 5).
	if stage != null and not _staged_this_trip:
		var g := _greeter.index if _greeter != null and _greeter.is_present() else -1
		if g < 0 and not present().is_empty():
			g = present()[0].index
		if g >= 0:
			var sc := _pick_scene("jaw", func(d: Dictionary) -> bool: return int(d["who"]) == g and str(d.get("band", "")) == stage_band)
			if not sc.is_empty():
				var lines := _present_lines(sc["lines"])
				if not lines.is_empty():
					_staged_this_trip = true
					_jaw_window = GREETER_RETURN
					if _greeter != null:
						_greeter_t = GREETER_RETURN
					camp_face_player(g)
					stage.play(lines, "jaw", g)
					return
	var speakers: Array[Friend] = []
	if _greeter != null and _greeter.is_present():
		speakers.append(_greeter)
	var others := present()
	others.shuffle()
	for f in others:
		if not speakers.has(f):
			speakers.append(f)
	for f in speakers:
		var line := _pick("jaw_%d_%s" % [f.index, stage_band], CampTexts.JAW[f.index][stage_band])
		if line.is_empty():
			continue
		_say(f.index, line)
		_jaw_window = GREETER_RETURN
		f.face(player.global_position)
		if f == _greeter:
			_greeter_t = GREETER_RETURN
		return


## Portrait mood for a line: scared when friends are gone or the line is about the radio/voices,
## worried for the doomed friend and later stages, else "" (HUD guesses from the text).
func _mood(i: int, line: String) -> String:
	var l := line.to_lower()
	for k in ["эфир", "голос", "рация", "каска", "лампа", "холодно", "не отвечай"]:
		if l.contains(k) and GameState.friends_vanished > 0:
			return "scared"
	if GameState.pending_vanish > 0 and i == GameState.friends_vanished:
		return "worried"
	if GameState.last_trip_failed:
		return "worried"
	if GameState.friends_vanished >= 2:
		return "worried"
	return ""


func _say(i: int, line: String, seconds: float = -1.0) -> void:
	var t: float = seconds if seconds > 0.0 else clampf(2.0 + 0.04 * line.length(), 2.0, 4.0)
	hud.show_subtitle(CampTexts.NAMES[i], Lobby.FRIEND_COLORS[i], line, t + 1.0, _mood(i, line))


## Random unused line from a pool ("" when it is used up).
func _pick(key: String, pool: Array) -> String:
	if pool.is_empty():
		return ""
	var used: Array = _used.get(key, [])
	var free: Array[int] = []
	for i in pool.size():
		if not used.has(i):
			free.append(i)
	if free.is_empty():
		return ""
	var k := free[_rng.randi() % free.size()]
	used.append(k)
	_used[key] = used
	return str(pool[k])


func _ambient() -> String:
	var pool: Array = CampTexts.AMBIENT + CampDialogue.AMBIENT_EXTRA
	var line := _pick("ambient", pool)
	if line.is_empty():
		_used["ambient"] = []
		line = _pick("ambient", pool)
	return line


# ------------------------------------------------------------------ input / prompts

func near_fire() -> bool:
	var d := player.global_position - lobby.fire_position
	d.y = 0.0
	return d.length() < FIRE_REST_RADIUS


## Index of the diary book in reach: 0..2 friends, 3 = 1961 journal, -1 none.
func near_book() -> int:
	for i in lobby.tent_books.size():
		if player.global_position.distance_to(lobby.tent_books[i]) < BOOK_RADIUS + 0.9:
			return mini(i, 3)
	return -1


func prompt_text() -> String:
	if GameState.in_cave:
		return ""
	if _hold_target() == "cot":
		return CampTexts.COT_PROMPT  # bedtime wins over the journal on the table next to the cot
	if near_sieve_table():
		if GameState.samples.is_empty():
			return "Стол для промывки. Пусто: принеси породу из пещеры."
		return "E: промыть породу (%d)" % GameState.samples.size()
	var b := near_book()
	if b >= 0:
		if b == 3 or not _is_present(b):
			return CampTexts.DIARY_OPEN[b]
		return CampTexts.DIARY_LOCKED[b]
	var step := GameState.camp_step
	if near_cot():
		match step:
			GameState.CampStep.NEED_FIRE:
				return CampTexts.COT_NEED_FIRE
			GameState.CampStep.NEED_SLEEP:
				return CampTexts.COT_PROMPT
			_:
				return CampTexts.COT_MORNING
	if near_fire():
		if step == GameState.CampStep.NEED_FIRE:
			return CampTexts.REST_PROMPT
		if step == GameState.CampStep.NEED_SLEEP:
			return CampTexts.FIRE_NEED_SLEEP
	return ""


func near_sieve_table() -> bool:
	if sieve_table_pos == Vector3.INF or GameState.in_cave:
		return false
	var d := player.global_position - sieve_table_pos
	d.y = 0.0
	return d.length() < SIEVE_TABLE_RADIUS


## Opens the washing mini-game for the first sample; a found tooth goes into the bag.
func wash_sample() -> void:
	if GameState.samples.is_empty() or _washer.is_open():
		return
	GameState.set_phase(GameState.Phase.PROCESSING)
	# In the world: the user's sieve on this table, seen from the player's side.
	var top := Transform3D(sieve_table_basis, sieve_table_pos + Vector3(0.0, 0.9, 0.0))
	_washer.open(hash(GameState.samples[0]) + GameState.deposited, top)
	var found: bool = await _washer.finished
	if found and GameState.sample_to_tooth():
		GameState.message_requested.emit("Зуб отмыт! Неси его к челюсти.")
	if GameState.phase == GameState.Phase.PROCESSING:
		GameState.set_phase(GameState.Phase.PLAYING)


## The player's own cot (tent 4).
func near_cot() -> bool:
	if lobby.tent_cots.size() <= PLAYER_TENT:
		return false
	var d := player.global_position - lobby.tent_cots[PLAYER_TENT]
	d.y = 0.0
	return d.length() < COT_RADIUS


func _hold_target() -> String:
	if GameState.camp_step == GameState.CampStep.NEED_FIRE and near_fire():
		return "fire"
	if GameState.camp_step == GameState.CampStep.NEED_SLEEP and near_cot():
		return "cot"
	return ""


## E pressed while playing in the lobby. Returns true if camp life used it.
func on_interact() -> bool:
	if GameState.in_cave:
		return false
	if near_sieve_table() and not GameState.samples.is_empty():
		wash_sample()
		return true
	var b := near_book() if _hold_target() != "cot" else -1
	if b >= 0:
		if b == 3 or not _is_present(b):
			open_diary(b)
		return true
	var target := _hold_target()
	if target != "":
		_holding = true
		_hold_kind = target
		_hold = 0.0
		return true
	return false


## Keys while a diary is open or a rest line is shown.
func handle_key(event: InputEvent) -> bool:
	if GameState.phase == GameState.Phase.READING:
		if not (event is InputEventKey and (event as InputEventKey).pressed and not (event as InputEventKey).echo):
			return true
		var k := (event as InputEventKey).keycode
		if k == KEY_ESCAPE:
			close_diary()
		elif k == KEY_A or k == KEY_LEFT:
			_flip(-1)
		elif k == KEY_D or k == KEY_RIGHT or k == KEY_E or k == KEY_SPACE:
			if _diary_page + 2 >= CampTexts.DIARY_PAGES[_diary_id].size() and k == KEY_E:
				close_diary()
			else:
				_flip(1)
		return true
	if GameState.phase == GameState.Phase.RESTING:
		if event.is_action_pressed("interact") or (event is InputEventMouseButton and (event as InputEventMouseButton).pressed):
			_skip_line = true
		return true
	return false


# ------------------------------------------------------------------ diaries

func open_diary(i: int) -> void:
	_diary_id = i
	_diary_page = 0
	GameState.set_phase(GameState.Phase.READING)
	_show_page()


func _flip(d: int) -> void:
	# Two-page spreads: the left page index is always even.
	var n: int = CampTexts.DIARY_PAGES[_diary_id].size() - 1
	var last_spread := n - n % 2
	_diary_page = clampi(_diary_page + d * 2, 0, last_spread)
	_show_page()


func _show_page() -> void:
	var pages: Array = CampTexts.DIARY_PAGES[_diary_id]
	var right := str(pages[_diary_page + 1]) if _diary_page + 1 < pages.size() else ""
	hud.show_diary(CampTexts.DIARY_HEADERS[_diary_id], str(pages[_diary_page]), _diary_page, pages.size(), right)


func close_diary() -> void:
	hud.hide_diary()
	_diary_id = -1
	GameState.set_phase(GameState.Phase.PLAYING)


# ------------------------------------------------------------------ rest

func _rest_lines() -> Array:
	# Returns [[speaker index or -1, text], ...] (1-2 entries).
	var out: Array = []
	var ps := present()
	if ps.is_empty():
		return [[-1, _ambient()]]
	var stage := GameState.friends_vanished
	var first_speaker := -1
	# 1. The doomed friend's last words (he vanishes on the next cave entry).
	var doomed := GameState.friends_vanished
	if GameState.pending_vanish > 0 and _is_present(doomed) and not _last_words_said.has(doomed):
		_last_words_said.append(doomed)
		out.append([doomed, CampTexts.LAST_WORDS[doomed]])
		first_speaker = doomed
	# 2. After a fail.
	elif GameState.last_trip_failed:
		var f: Friend = ps[_rng.randi() % ps.size()]
		var line := _pick("fail_%d" % f.index, CampTexts.FAIL_LINES[f.index])
		if not line.is_empty():
			out.append([f.index, line])
			first_speaker = f.index
	# 3. First rest after a vanish.
	elif _rest_after_vanish and CampTexts.REST_FIRST.has(stage):
		var firsts: Dictionary = CampTexts.REST_FIRST[stage]
		var keys := firsts.keys()
		keys.shuffle()
		for k in keys:
			if _is_present(int(k)):
				out.append([int(k), str(firsts[k])])
				first_speaker = int(k)
				break
	_rest_after_vanish = false
	# Fill to 2 lines from the stage pool, a different speaker for the second line.
	var pool: Dictionary = CampTexts.REST_POOL.get(stage, {})
	var order := ps.duplicate()
	order.shuffle()
	for f in order:
		if out.size() >= 2 or (out.size() == 1 and ps.size() == 1):
			break
		if f.index == first_speaker:
			continue
		var line := _pick("rest_%d_%d" % [stage, f.index], pool.get(f.index, []))
		if not line.is_empty():
			out.append([f.index, line])
			first_speaker = f.index
	if out.is_empty():
		out.append([-1, _ambient()])
	return out


## Rest scene (design/CAMP_LIFE_2.md section 3): [[speaker or -1, text], ...].
func _rest_scene() -> Array:
	_scene_kind = "ambient"
	if present().is_empty():
		return [[-1, _ambient()]]
	var stage := GameState.friends_vanished
	var doomed := stage if GameState.pending_vanish > 0 and _is_present(stage) else -1
	var picks: Array = []
	for kind in ["last", "fail", "first", "pool"]:
		if kind == "last" and doomed < 0:
			continue
		if kind == "fail" and not GameState.last_trip_failed:
			continue
		var cands: Array = []
		for sc in CampDialogue.SCENES:
			var d: Dictionary = sc
			if str(d["kind"]) != kind or _scenes_played.has(str(d["id"])):
				continue
			if kind == "last":
				if int(d["who"]) != doomed:
					continue
			elif int(d["stage"]) != stage:
				continue
			if int(d.get("min_teeth", 0)) > GameState.deposited:
				continue
			if d.has("requires") and not _scenes_played.has(str(d["requires"])):
				continue
			var ok := _speakers_ok(d["lines"])
			if ok:
				cands.append(d)
		if cands.is_empty():
			continue
		var low := 1 << 30
		for d in cands:
			low = mini(low, int(d.get("order", 0)))
		for d in cands:
			if int(d.get("order", 0)) == low:
				picks.append(d)
		break
	if picks.is_empty():
		_scene_kind = "fallback"
		return _rest_lines()
	var scene: Dictionary = picks[_rng.randi() % picks.size()]
	_scene_kind = str(scene["kind"])
	_scenes_played.append(str(scene["id"]))
	if str(scene["kind"]) == "last":
		_last_words_said.append(doomed)
	return scene["lines"]


## Every speaker of the lines is in camp, or speaks as a radio voice ([radio] in the direction).
func _speakers_ok(lines: Array) -> bool:
	for ln in lines:
		var w := int(ln[0])
		if w < 0 or _is_present(w):
			continue
		if (ln as Array).size() > 3 and str(ln[3]).contains("[radio]"):
			continue
		return false
	return true


## First unplayed scene of `kind` that passes `accept` (Callable(scene) -> bool), lowest order first.
func _pick_scene(kind: String, accept: Callable) -> Dictionary:
	var best: Array = []
	var low := 1 << 30
	for sc in CampDialogue.SCENES:
		var d: Dictionary = sc
		if str(d["kind"]) != kind or _scenes_played.has(str(d["id"])):
			continue
		if int(d.get("min_teeth", 0)) > GameState.deposited:
			continue
		if not accept.call(d):
			continue
		var o := int(d.get("order", 0))
		if o < low:
			low = o
			best = [d]
		elif o == low:
			best.append(d)
	if best.is_empty():
		return {}
	var pick: Dictionary = best[_rng.randi() % best.size()]
	_scenes_played.append(str(pick["id"]))
	return pick


## Lines without speakers who are gone (radio voices stay).
func _present_lines(lines: Array) -> Array:
	var out: Array = []
	for ln in lines:
		var w := int(ln[0])
		if w < 0 or _is_present(w) or ((ln as Array).size() > 3 and str(ln[3]).contains("[radio]")):
			out.append(ln)
	return out


func _start_rest() -> void:
	_resting = true
	_holding = false
	hud.set_hold(0.0, false)
	GameState.set_phase(GameState.Phase.RESTING)
	hud.rest_veil(1.0, 0.3)
	await get_tree().create_timer(0.3).timeout
	for f in present():
		f.sit_now()
	if _greeter != null:
		_greeter = null
	# Player sits by the stump, facing the fire.
	var fire := lobby.fire_position
	var sp := lobby.stump_pos if lobby.stump_pos != Vector3.ZERO else fire + Vector3(3.0, 0.0, 0.0)
	var d := sp - fire
	d.y = 0.0
	var p := fire + d.normalized() * (d.length() + 0.9)
	p = lobby._snap(p.x, p.z) + Vector3(0.0, 0.3, 0.0)
	var look := fire - p
	player.teleport_to(p, atan2(-look.x, -look.z))
	var lines: Array = _rest_scene()
	# Short by design: last words and first-after-vanish scenes are told in full, the others are
	# capped, and a used-up pool gives one line.
	if _scene_kind == "fallback":
		lines = lines.slice(0, 1)
	elif _scene_kind != "last" and _scene_kind != "first":
		lines = lines.slice(0, FIRE_SCENE_MAX_LINES)
	if stage != null:
		hud.rest_veil(0.0, 0.3)
		await stage.play(lines, "fire")
	else:
		await _play_lines(lines)
	hud.clear_subtitle()
	GameState.camp_step = GameState.CampStep.NEED_SLEEP
	GameState.last_trip_failed = false
	hud.rest_veil(0.0, 0.4)
	_resting = false
	if GameState.phase == GameState.Phase.RESTING:
		GameState.set_phase(GameState.Phase.PLAYING)
	GameState.message_requested.emit(CampTexts.FIRE_NEED_SLEEP)
	autosave_point.emit()


## Shows lines one by one. E skips a line, holding E (a fresh press) skips the rest.
func _play_lines(lines: Array) -> void:
	hud.set_prompt(CampTexts.SKIP_HINT)
	var released := not Input.is_action_pressed("interact")
	var held := 0.0
	var skip_all := false
	for entry in lines:
		if skip_all:
			break
		var who: int = entry[0]
		var text: String = entry[1]
		var t: float = clampf(1.4 + 0.045 * text.length(), 2.2, 4.5)
		if who < 0:
			hud.show_subtitle("", Color.WHITE, text, t + 0.5)
		else:
			_say(who, text, t)
		_skip_line = false
		var shown := 0.0
		while shown < t:
			await get_tree().process_frame
			var dt := get_process_delta_time()
			shown += dt
			if Input.is_action_pressed("interact"):
				if released:
					held += dt
			else:
				released = true
				held = 0.0
			if held >= SKIP_SCENE_HOLD:
				skip_all = true
				break
			if _skip_line and shown > 0.6:
				break
		await get_tree().create_timer(0.15).timeout
	hud.set_prompt("")


## Sleep in the player's tent: black screen, a dream, the doomed friend vanishes, morning.
func _start_sleep() -> void:
	_resting = true
	_holding = false
	hud.set_hold(0.0, false)
	hud.clear_subtitle()
	GameState.set_phase(GameState.Phase.RESTING)
	await _dream.fade_to_black(0.6)
	# While the screen is black the world changes.
	var dream_stage := GameState.friends_vanished
	var vanished: Array = []
	if vanish_cb.is_valid():
		vanished = vanish_cb.call()
	for f in present():
		f.sit_now()
		f.stay = _rng.randf_range(4.0, 12.0)
	_greeter = null
	_greeter_t = -1.0
	_bark_visit.clear()
	player.charge = 100.0
	player.charge_changed.emit(player.charge)
	GameState.sanity = GameState.sanity_ceiling()  # sleep heals, each missing friend leaves a scar
	_wake_in_tent()
	var seconds := 2.5 if GameState.deposited <= 1 else 3.6
	_dream.dream(_dream_line(dream_stage + vanished.size()), GameState.dread(), seconds)
	_skip_line = false
	var shown := 0.0
	while shown < seconds:
		await get_tree().process_frame
		shown += get_process_delta_time()
		if _skip_line and shown > DREAM_SKIP_AFTER:
			break
	GameState.camp_step = GameState.CampStep.MORNING
	GameState.set_night(false)  # main re-applies the sky (morning by dread)
	await _dream.wake(1.0)
	_resting = false
	if GameState.phase == GameState.Phase.RESTING:
		GameState.set_phase(GameState.Phase.PLAYING)
	_wander_t = _rng.randf_range(WANDER_MIN, WANDER_MAX)
	_morning(vanished)


func _dream_line(d: int) -> String:
	d = clampi(d, 0, CampTexts.DREAMS.size() - 1)
	var pool: Array = CampTexts.DREAMS[d]
	var used: Array = _dream_used.get(d, [])
	if used.size() >= pool.size():
		used = []
	var free: Array[int] = []
	for i in pool.size():
		if not used.has(i):
			free.append(i)
	var k := free[_rng.randi() % free.size()]
	used.append(k)
	_dream_used[d] = used
	return str(pool[k])


## Stands the player inside his tent door, looking out at the camp.
func _wake_in_tent() -> void:
	if lobby.tent_doors.size() <= PLAYER_TENT:
		return
	var door := lobby.tent_doors[PLAYER_TENT]
	var out := door.basis.z
	out.y = 0.0
	out = out.normalized()
	var p := door.origin - out * 2.4
	p = lobby._snap(p.x, p.z) + Vector3(0.0, 0.3, 0.0)
	player.teleport_to(p, atan2(-out.x, -out.z))


## Morning: who is gone (or the weather), then a friend's advice on what to take.
func _morning(vanished: Array) -> void:
	for i in _diary_notice_pending:
		GameState.message_requested.emit(CampTexts.DIARY_LEFT[i])
	_diary_notice_pending.clear()
	var scene := {}
	var focus := -1
	if not vanished.is_empty():
		focus = clampi(int(vanished[0]), 0, 2)
		scene = _pick_scene("gone", func(d: Dictionary) -> bool: return int(d["who"]) == focus)
	else:
		var st := GameState.friends_vanished
		scene = _pick_scene("morning", func(d: Dictionary) -> bool: return int(d["stage"]) == st and _speakers_ok(d["lines"]))
	if not scene.is_empty() and stage != null:
		await stage.play(_present_lines(scene["lines"]), "morning", focus)
	else:
		var first := ""
		if not vanished.is_empty():
			first = CampTexts.MORNING_GONE[clampi(int(vanished[0]), 0, 2)]
		else:
			first = CampTexts.MORNING_WEATHER[clampi(GameState.friends_vanished, 0, 3)]
		hud.show_subtitle("", Color.WHITE, first, 3.0)
		await get_tree().create_timer(3.4).timeout
	autosave_point.emit()
	if GameState.phase != GameState.Phase.PLAYING or GameState.in_cave:
		return
	var hint := _morning_hint()
	if not hint.is_empty():
		_say(int(hint[0]), str(hint[1]))


## [friend, line] or []. 70 %: the digger for the type with more teeth left; else the camera.
func _morning_hint() -> Array:
	var ps := present()
	if ps.is_empty():
		return []
	var floor_left := 0
	var lake_left := 0
	for n in get_tree().get_nodes_in_group("dig_spots"):
		var spot := n as DigSpot
		if spot == null or spot.extracted:
			continue
		if spot.spot_type != "lake":
			floor_left += 1
		else:
			lake_left += 1
	# Radar while floor teeth remain; once the shark is out, advice on scaring it with light.
	var tool := "radar" if floor_left > 0 else "light"
	if GameState.friends_vanished >= 1 and _rng.randf() > HINT_DIG_CHANCE:
		tool = "light"
	if tool == "light" and GameState.friends_vanished == 0:
		return []
	var lines: Array = CampTexts.HINTS[tool]
	ps.shuffle()
	for f in ps:
		var line := str(lines[f.index])
		if not line.is_empty():
			return [f.index, line]
	return []


## Save: scenes and lines already used, so a loaded game does not repeat them.
func save_data() -> Dictionary:
	var dream := {}
	for k in _dream_used:
		dream[str(k)] = _dream_used[k]
	return {
		"scenes_played": Array(_scenes_played),
		"used": _used.duplicate(true),
		"last_words_said": Array(_last_words_said),
		"dream_used": dream,
		"rest_after_vanish": _rest_after_vanish,
		"diary_notice_pending": Array(_diary_notice_pending),
	}


## Load: restores save_data() and puts the player at his tent door, friends by the fire.
func load_data(d: Dictionary) -> void:
	_scenes_played.assign(SaveGame._strings(d.get("scenes_played", [])))
	_used.clear()
	var used: Variant = d.get("used", {})
	if used is Dictionary:
		for k in used:
			_used[str(k)] = SaveGame.ints(used[k])
	_last_words_said.assign(SaveGame.ints(d.get("last_words_said", [])))
	_dream_used.clear()
	var dream: Variant = d.get("dream_used", {})
	if dream is Dictionary:
		for k in dream:
			_dream_used[int(k)] = SaveGame.ints(dream[k])
	_rest_after_vanish = bool(d.get("rest_after_vanish", false))
	_diary_notice_pending.assign(SaveGame.ints(d.get("diary_notice_pending", [])))
	_greeter = null
	_greeter_t = -1.0
	_holding = false
	_resting = false
	_staged_this_trip = false
	_bark_visit.clear()
	for f in present():
		f.sit_now()
		f.stay = _rng.randf_range(4.0, 12.0)
	_wander_t = _rng.randf_range(WANDER_MIN, WANDER_MAX)
	_wake_in_tent()


## Instant rest / sleep for tests.
func rest_now() -> void:
	await _start_rest()


func sleep_now() -> void:
	await _start_sleep()


# ------------------------------------------------------------------ tick

func _process(delta: float) -> void:
	if lobby == null or GameState.phase != GameState.Phase.PLAYING:
		if _holding and GameState.phase != GameState.Phase.PLAYING:
			_holding = false
			hud.set_hold(0.0, false)
		return
	if _holding:
		var need := REST_HOLD if _hold_kind == "fire" else SLEEP_HOLD
		if Input.is_action_pressed("interact") and _hold_target() == _hold_kind:
			_hold += delta
			hud.set_hold(_hold / need, true)
			if _hold >= need:
				if _hold_kind == "fire":
					_start_rest()
				else:
					_start_sleep()
		else:
			_holding = false
			hud.set_hold(0.0, false)
	if GameState.in_cave:
		return
	# Greeter goes back to his log some seconds after his line.
	if _greeter_t > 0.0:
		_greeter_t -= delta
		if _greeter_t <= 0.0 and _greeter != null and _greeter.is_present():
			send_to(_greeter, "seat")
			_greeter = null
	for f in friends:
		if f.state != Friend.State.WALK:
			f.stay -= delta
	_tick_barks(delta)
	_wander_t -= delta
	if _wander_t > 0.0:
		return
	_wander_t = _rng.randf_range(WANDER_MIN, WANDER_MAX)
	for f in friends:
		if f.is_walking():
			return
	var cands: Array[Friend] = []
	for f in present():
		if f != _greeter and f.stay <= 0.0:
			cands.append(f)
	if cands.is_empty():
		return
	cands.shuffle()
	for f in cands:
		if start_activity(f):
			return


# ------------------------------------------------------------------ camp props for activities

## Prop node: the Meshy glb if it exists (assets/models/camp/<name>.glb), else the primitive built by `build`.
## Always gets one collision box so the navmesh routes around it.
func _camp_prop(prop_name: String, pos: Vector3, yaw: float, box: Vector3, build: Callable) -> Node3D:
	var n := Node3D.new()
	var path := CAMP_MODELS % prop_name
	if ResourceLoader.exists(path):
		# Meshy glb: uniform scale to the target height (box.y), bottom on the ground, centred;
		# the collision box follows the fitted footprint.
		var m := (load(path) as PackedScene).instantiate() as Node3D
		n.add_child(m)
		var b := ModelLib.bounds(m)
		var sc := box.y / maxf(b.size.y, 0.01)
		m.scale = Vector3.ONE * sc
		var c := b.get_center()
		m.position = Vector3(-c.x * sc, -b.position.y * sc, -c.z * sc)
		box = Vector3(b.size.x * sc, box.y, b.size.z * sc)
	elif build.is_valid():
		build.call(n)
	if prop_name != "kettle":  # the tripod stands by the fire, inside the ring: no collision
		lobby._box_body(n, box, Vector3(0.0, box.y * 0.5, 0.0))
	n.name = "Camp_" + prop_name
	n.position = pos
	n.rotation.y = yaw
	_props_root.add_child(n)
	return n


func _yaw_to(from: Vector3, to: Vector3) -> float:
	var d := to - from
	return atan2(d.x, d.z)


func _flat(v: Vector3) -> Vector3:
	return lobby._snap(v.x, v.z)


## Seat (stool/stump) at `pos` with its top at the log seat height; `face_yaw` = where the sitter looks.
func _add_seat(id: String, prop_name: String, pos: Vector3, face_yaw: float, build: Callable) -> void:
	var h := lobby.seat_height
	_camp_prop(prop_name, pos, face_yaw, Vector3(0.42, h, 0.42), build)
	_seats[id] = Transform3D(Basis(Vector3.UP, face_yaw), pos + Vector3(0.0, h, 0.0))


func _cyl(r_top: float, r_bot: float, height: float) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = r_top
	c.bottom_radius = r_bot
	c.height = height
	return c


func _box(size: Vector3) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = size
	return b


func _build_props() -> void:
	_props_root = Node3D.new()
	_props_root.name = "CampActivityProps"
	lobby.add_child(_props_root)
	var wood := lobby._mat(Color(0.42, 0.3, 0.18))
	var dark := lobby._mat(Color(0.2, 0.17, 0.12))
	var khaki := lobby._mat(Color(0.36, 0.38, 0.24))
	var metal := lobby._mat(Color(0.35, 0.37, 0.4), 0.5)
	var h := lobby.seat_height
	var fire := lobby.fire_position
	var cave := lobby.cave_enter_area.global_position

	# Radio: ammo crate with the field radio beside Gena's tent door; stool behind it.
	if lobby.tent_doors.size() > 2:
		var d := lobby.tent_doors[2]
		var right := d.basis * Vector3.RIGHT
		var fwd := d.basis * Vector3.BACK
		var crate_pos := _flat(d.origin + right * 2.2)
		var stool_pos := _flat(d.origin + right * 2.2 - fwd * 0.9)
		var face := _yaw_to(stool_pos, crate_pos)
		_camp_prop("radio_crate", crate_pos, face, Vector3(0.7, 0.85, 0.5), func(n: Node3D) -> void:
			lobby._mesh(n, _box(Vector3(0.7, 0.5, 0.5)), wood, Vector3(0, 0.25, 0))
			lobby._mesh(n, _box(Vector3(0.5, 0.3, 0.3)), khaki, Vector3(0, 0.65, 0))
			lobby._mesh(n, _cyl(0.04, 0.04, 0.03), lobby._mat(Color(1.0, 0.75, 0.3), 0.5, 1.5), Vector3(-0.12, 0.68, -0.16), Vector3(90, 0, 0))
			lobby._mesh(n, _cyl(0.006, 0.01, 1.5), metal, Vector3(0.2, 1.5, 0.1)))
		_add_seat("radio", "stool", stool_pos, face, _stool_builder(wood, khaki))

	# Kettle: a second stump by the fire (free arc between the player's stump and the first log).
	var a := deg_to_rad(30.0)
	var kp := lobby._snap(fire.x + cos(a) * 2.4, fire.z + sin(a) * 2.4)
	_add_seat("kettle", "stump2", kp, _yaw_to(kp, fire), func(n: Node3D) -> void:
		lobby._mesh(n, _cyl(0.24, 0.28, h), wood, Vector3(0, h * 0.5, 0)))
	var kpos := _flat(kp + (kp - fire).normalized().cross(Vector3.UP) * 0.9)
	_camp_prop("kettle", kpos, _yaw_to(kpos, fire), Vector3(0.6, 1.1, 0.6), func(n: Node3D) -> void:
		for i in 3:
			var la := TAU * i / 3.0
			lobby._mesh(n, _cyl(0.015, 0.02, 1.1), dark, Vector3(cos(la) * 0.2, 0.52, sin(la) * 0.2), Vector3(sin(la) * 12.0, 0, -cos(la) * 12.0))
		lobby._mesh(n, _cyl(0.1, 0.13, 0.22), lobby._mat(Color(0.12, 0.12, 0.12), 0.6), Vector3(0, 0.55, 0)))

	# Washing table: on the way from the cave mouth to the jaw, a little off the path, so the player
	# walks right past it with the rock in the bag. Faces the path (+Z = where the player stands).
	var jo := lobby.jaw_xf.origin
	var wash_dir := cave - jo
	wash_dir.y = 0.0
	wash_dir = wash_dir.normalized()
	var side := wash_dir.cross(Vector3.UP).normalized()
	if side.dot(lobby.equip_xf.origin - jo) > 0.0:
		side = -side  # the other side of the path from the equipment table
	var sp := _flat(jo + wash_dir * WASH_FROM_JAW + side * WASH_OFF_PATH)
	var eb := Basis(Vector3.UP, atan2(-side.x, -side.z))
	_camp_prop("sieve_table", sp, eb.get_euler().y, Vector3(1.2, 0.9, 0.6), func(n: Node3D) -> void:
		lobby._mesh(n, _box(Vector3(1.2, 0.05, 0.6)), wood, Vector3(0, 0.85, 0))
		for lx in [-0.5, 0.5]:
			lobby._mesh(n, _box(Vector3(0.05, 0.85, 0.5)), dark, Vector3(lx, 0.42, 0))
		lobby._mesh(n, _cyl(0.22, 0.22, 0.08), lobby._mat(Color(0.55, 0.45, 0.3)), Vector3(-0.25, 0.92, 0))
		for k in 5:
			lobby._mesh(n, _box(Vector3(0.06, 0.03, 0.04)), lobby._mat(Color(0.6, 0.6, 0.58)), Vector3(0.2 + k * 0.07, 0.89, -0.1 + (k % 2) * 0.15)))
	_spots["sieve"] = _xf_facing(sp + eb * Vector3(0, 0, 1.0), sp)
	sieve_table_pos = sp
	sieve_table_basis = eb
	_build_wash_marker(sp, eb)

	# Wash: blue water barrel + basin on a stand beside Dina's tent door.
	if lobby.tent_doors.size() > 1:
		var d1 := lobby.tent_doors[1]
		var wp := _flat(d1.origin + (d1.basis * Vector3.LEFT) * 2.2)
		_camp_prop("wash", wp, d1.basis.get_euler().y, Vector3(1.2, 1.05, 0.6), func(n: Node3D) -> void:
			lobby._mesh(n, _cyl(0.28, 0.28, 0.9), lobby._mat(Color(0.2, 0.35, 0.6), 0.6), Vector3(-0.35, 0.45, 0))
			lobby._mesh(n, _box(Vector3(0.45, 0.8, 0.45)), wood, Vector3(0.35, 0.4, 0))
			lobby._mesh(n, _cyl(0.24, 0.16, 0.1), lobby._mat(Color(0.92, 0.92, 0.9), 0.4), Vector3(0.35, 0.85, 0)))
		var wfront := wp + (d1.basis * Vector3.BACK) * 0.9 + (d1.basis * Vector3.RIGHT) * 0.35
		_spots["wash"] = _xf_facing(wfront, wp + (d1.basis * Vector3.RIGHT) * 0.35)

	# Fence: camp edge on the side away from the cave; theodolite 1 m in front, looking outward.
	var out := fire - cave
	out.y = 0.0
	var fp := lobby.inside(fire + out.normalized() * 9.0, 2.6)
	var tpos := _flat(fp + out.normalized() * 1.0)
	_camp_prop("theodolite", tpos, _yaw_to(fp, tpos), Vector3(0.5, 1.45, 0.5), func(n: Node3D) -> void:
		for i in 3:
			var la := TAU * i / 3.0
			lobby._mesh(n, _cyl(0.015, 0.02, 1.4), wood, Vector3(cos(la) * 0.18, 0.68, sin(la) * 0.18), Vector3(sin(la) * 10.0, 0, -cos(la) * 10.0))
		lobby._mesh(n, _box(Vector3(0.14, 0.2, 0.22)), lobby._mat(Color(0.75, 0.7, 0.3), 0.5), Vector3(0, 1.45, 0)))
	_spots["fence"] = Transform3D(Basis(Vector3.UP, _yaw_to(fp, tpos)), fp)

	# Professor's folding stool beside his tent door, facing the camp.
	if lobby.tent_doors.size() > 0:
		var d0 := lobby.tent_doors[0]
		var stp := _flat(d0.origin + (d0.basis * Vector3.RIGHT) * 1.3)
		_add_seat("stool_prof", "stool", stp, d0.basis.get_euler().y, _stool_builder(wood, khaki))

	# Dressing (no activity): UAZ at the camp edge, tool rack behind the equipment table, bags at tent doors.
	var to_cave := cave - fire
	to_cave.y = 0.0
	var side_dir := to_cave.normalized().cross(Vector3.UP)
	var up := lobby.inside(fire + side_dir * 12.0 - to_cave.normalized() * 3.0, 3.0)
	_camp_prop("uaz", up, _yaw_to(up, up + to_cave) + Intro.UAZ_NOSE_YAW, Vector3(1.9, 2.0, 4.0), Callable())
	# Tool rack behind the equipment table, on its cave side.
	var eo := lobby.equip_xf.origin
	var qb := lobby.equip_xf.basis
	var sx := 1.0 if (qb * Vector3.RIGHT).dot(cave - eo) < 0.0 else -1.0
	var back := 1.0 if (qb * Vector3.BACK).dot(fire - eo) < 0.0 else -1.0
	var rp := _flat(eo + qb * Vector3(-sx * 3.4, 0.0, back * 1.8))
	_camp_prop("tool_rack", rp, qb.get_euler().y, Vector3(1.0, 1.4, 0.4), Callable())
	for i in mini(3, lobby.tent_doors.size()):
		var d := lobby.tent_doors[i]
		var bp := _flat(d.origin - (d.basis * Vector3.BACK) * 1.2 + (d.basis * (Vector3.LEFT if i == 2 else Vector3.RIGHT)) * 1.6)
		_camp_prop("bags", bp, d.basis.get_euler().y + _rng.randf_range(-0.5, 0.5), Vector3(0.9, 0.7, 0.6), Callable())


## Makes the washing table readable from afar: a sign like "СНАРЯЖЕНИЕ", a lamp over it, and
## the user's sieve standing on its edge next to a heap of rock.
func _build_wash_marker(sp: Vector3, eb: Basis) -> void:
	var lbl := Label3D.new()
	lbl.name = "WashSign"
	lbl.outline_size = 10
	lbl.text = "ПРОМЫВКА"
	lbl.font_size = 72
	lbl.pixel_size = 0.006
	lbl.modulate = Color(1.0, 0.9, 0.6)
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_props_root.add_child(lbl)
	lbl.global_position = sp + Vector3(0, 2.3, 0)
	lobby._omni(_props_root, Color(1.0, 0.82, 0.55), 1.3, 7.0, sp + Vector3(0, 2.0, 0.3))
	var sieve := ModelLib.instance("sieve_user")
	if sieve != null:
		var holder := Node3D.new()
		holder.name = "WashSieve"
		_props_root.add_child(holder)
		var b := ModelLib.bounds(sieve)
		var sc := 0.5 / maxf(b.size.x, b.size.z)
		sieve.scale = Vector3.ONE * sc
		sieve.position = -b.get_center() * sc
		holder.add_child(sieve)
		# Leaning against the far edge of the table top, tilted toward the player.
		holder.global_transform = Transform3D(eb * Basis(Vector3.RIGHT, deg_to_rad(65.0)), sp + eb * Vector3(0.45, 0.9 + 0.22, -0.2))
	var heap := MeshInstance3D.new()
	var hm := SphereMesh.new()
	hm.radius = 0.17
	hm.height = 0.14
	heap.mesh = hm
	heap.material_override = lobby._mat(Color(0.4, 0.33, 0.26))
	_props_root.add_child(heap)
	heap.global_position = sp + eb * Vector3(-0.3, 0.92, 0.08)  # rock waiting on the table top


func _stool_builder(wood: Material, canvas: Material) -> Callable:
	var h := lobby.seat_height
	return func(n: Node3D) -> void:
		lobby._mesh(n, _box(Vector3(0.42, 0.04, 0.38)), canvas, Vector3(0, h - 0.02, 0))
		for lx in [-0.18, 0.18]:
			for lz in [-0.15, 0.15]:
				lobby._mesh(n, _box(Vector3(0.03, h, 0.03)), wood, Vector3(lx, h * 0.5, lz))


# ------------------------------------------------------------------ proximity barks

func _tick_barks(delta: float) -> void:
	_bark_global = maxf(_bark_global - delta, 0.0)
	_jaw_window = maxf(_jaw_window - delta, 0.0)
	for k in _bark_cd:
		_bark_cd[k] = maxf(float(_bark_cd[k]) - delta, 0.0)
	_bark_tick -= delta
	if _bark_tick > 0.0:
		return
	_bark_tick = 0.2
	for f in present():
		var d := f.global_position.distance_to(player.global_position)
		if d > BARK_LEAVE:
			_bark_armed[f.index] = true
		if d > BARK_NEAR or f.is_walking() or not bool(_bark_armed.get(f.index, true)):
			continue
		_bark_armed[f.index] = false
		if _bark_global > 0.0 or _jaw_window > 0.0 or float(_bark_cd.get(f.index, 0.0)) > 0.0:
			continue
		if int(_bark_visit.get(f.index, 0)) >= BARK_MAX_VISIT or not hud.subtitle_text().is_empty():
			continue
		var line := _bark_line(f)
		if line.is_empty():
			continue
		_bark_global = BARK_CD_GLOBAL
		_bark_cd[f.index] = BARK_CD_FRIEND
		_bark_visit[f.index] = int(_bark_visit.get(f.index, 0)) + 1
		var t: float = clampf(1.4 + 0.045 * line.length(), 2.0, 3.5)
		if voice != null:
			t = maxf(t, voice.say(f.index, line, false, true) + 0.4)
		hud.show_subtitle(CampTexts.NAMES[f.index], Lobby.FRIEND_COLORS[f.index], line, t, _mood(f.index, line))
		if f.state == Friend.State.STAND:
			f.face(player.global_position)
			get_tree().create_timer(t + 0.5).timeout.connect(f.stop_facing)
		return


func _bark_pool(i: int, key: String) -> Array:
	if i >= CampDialogue.BARKS.size():
		return []
	var all: Dictionary = CampDialogue.BARKS[i]
	var pool: Array = all.get(key, [])
	if GameState.night:
		# Daytime lines ("on the sun") make no sense after the first expedition.
		return pool.filter(func(l: Variant) -> bool: return not ("солнц" in str(l)))
	return pool


func _bark_line(f: Friend) -> String:
	var i := f.index
	var st := GameState.friends_vanished
	if _is_doomed(f):
		var dl := _pick("bark_%d_doomed" % i, _bark_pool(i, "doomed"))
		if not dl.is_empty():
			return dl
	var act_keys: Array[String] = ["%s_%d" % [f.activity, st], f.activity]
	var gen_keys: Array[String] = ["generic_%d" % st, "generic_%d" % maxi(st - 1, 0), "generic_0"]
	var keys: Array[String] = act_keys + gen_keys if _rng.randf() < 0.65 else gen_keys + act_keys
	for k in keys:
		var pool := _bark_pool(i, k)
		if pool.is_empty():
			continue
		var key := "bark_%d_%s" % [i, k]
		var line := _pick(key, pool)
		if line.is_empty():
			_used[key] = []  # pool used up: reshuffle
			line = _pick(key, pool)
		if not line.is_empty():
			return line
	return ""


func camp_face_player(i: int) -> void:
	if _is_present(i):
		friends[i].face(player.global_position)

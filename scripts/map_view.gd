class_name MapView
extends Control
## Cave map on a white sheet of paper (design/PROC_CAVE.md 4): drawn as the player explores.
## Chambers appear whole once entered, tunnels only along the walked stretch, unexplored exits as
## short fading stubs. No names, no player mark: only landmark icons (MapIcons) and the compass.
## Exploration is tracked every frame in the cave, map open or not; a new cave = a clean sheet.

const HAND_FONT := "res://assets/fonts/Caveat.ttf"
const ICONS_SCRIPT := "res://scripts/map_icons.gd"
const PAPER := Color("#F2EFE6")
const PAPER_EDGE := Color("#D9D3C4")
const INK := Color("#2A2F55")
const RED := Color("#8A2216")
const WASH := Color(0.16, 0.19, 0.36, 0.07)
const LAKE := Color(0.25, 0.38, 0.55, 0.18)
const REVEAL_R := 2.5  # tunnel samples within this distance of the player get drawn
const SAMPLE_STEP := 2.0
const STUB_LEN := 2.6  # visible start of an unexplored tunnel from a seen chamber

var cave: CaveBuilder
var player: Player
var chambers: Dictionary = {}
var tunnels: Array = []
var tunnel_width: float = 3.0
## Exploration state (reset per cave).
var seen_chambers: Dictionary = {}  # chamber id -> true
var _samples: Array = []  # per tunnel: PackedVector2Array of points every SAMPLE_STEP
var _seen: Array = []  # per tunnel: PackedByteArray, 1 = walked past

var _min: Vector2 = Vector2.ZERO
var _max: Vector2 = Vector2.ONE
var _scale: float = 1.0
var _offset: Vector2 = Vector2.ZERO
var _font: Font
var _icons: GDScript
var _rot := false  # tall caves are turned 90 degrees to fill the sheet


func setup(p_cave: CaveBuilder) -> void:
	cave = p_cave
	chambers = cave.chambers
	tunnels = cave.tunnels
	tunnel_width = cave.tunnel_width
	seen_chambers.clear()
	_samples.clear()
	_seen.clear()
	for t: Array in tunnels:
		var pts: PackedVector2Array = cave.tunnel_paths["%s|%s" % [t[0], t[1]]]
		var out := PackedVector2Array()
		var carry := 0.0
		out.append(pts[0])
		for k in pts.size() - 1:
			var a := pts[k]
			var b := pts[k + 1]
			var seg := a.distance_to(b)
			var d := SAMPLE_STEP - carry
			while d <= seg:
				out.append(a.lerp(b, d / seg))
				d += SAMPLE_STEP
			carry = seg - (d - SAMPLE_STEP)
		out.append(pts[pts.size() - 1])
		_samples.append(out)
		var flags := PackedByteArray()
		flags.resize(out.size())
		_seen.append(flags)
	for pass_i in 2:
		_min = Vector2(INF, INF)
		_max = Vector2(-INF, -INF)
		for id in chambers:
			var ch: Dictionary = chambers[id]
			var l: Vector2 = _rotp(ch["local"])
			var r := float(ch["radius"]) + 2.0
			_min = _min.min(l - Vector2(r, r))
			_max = _max.max(l + Vector2(r, r))
		if pass_i == 0:
			var ext := _max - _min
			_rot = ext.y > ext.x * 1.15


func _ready() -> void:
	if ResourceLoader.exists(HAND_FONT):
		var fv := FontVariation.new()
		fv.base_font = load(HAND_FONT) as Font
		fv.variation_opentype = {"wght": 600}
		_font = fv
	else:
		_font = ThemeDB.fallback_font
	if ResourceLoader.exists(ICONS_SCRIPT):
		_icons = load(ICONS_SCRIPT) as GDScript


func _process(_delta: float) -> void:
	if cave != null and player != null and GameState.in_cave:
		_track(Vector2(player.global_position.x, player.global_position.z))
	if visible:
		queue_redraw()


func _track(p: Vector2) -> void:
	for id in chambers:
		var ch: Dictionary = chambers[id]
		if not seen_chambers.has(id) and p.distance_to(ch["local"]) < float(ch["radius"]) + 1.0:
			seen_chambers[id] = true
	for ti in _samples.size():
		var pts: PackedVector2Array = _samples[ti]
		var flags: PackedByteArray = _seen[ti]
		var changed := false
		for k in pts.size():
			if flags[k] == 0 and pts[k].distance_to(p) < REVEAL_R:
				flags[k] = 1
				changed = true
		if changed:
			_seen[ti] = flags


## Fraction of the tunnel's samples walked past (autotest, icons).
func tunnel_seen_fraction(ti: int) -> float:
	var flags: PackedByteArray = _seen[ti]
	var n := 0
	for f in flags:
		n += f
	return float(n) / maxf(flags.size(), 1.0)


func _rotp(p: Vector2) -> Vector2:
	return Vector2(p.y, -p.x) if _rot else p


func _to_screen(p: Vector2) -> Vector2:
	return _offset + (_rotp(p) - _min) * _scale


func _j(seed_v: Vector2, amp: float) -> Vector2:
	var h := sin(seed_v.dot(Vector2(12.9898, 78.233))) * 43758.5453
	var h2 := sin(seed_v.dot(Vector2(39.3468, 11.135))) * 24634.6345
	return Vector2(h - floorf(h) - 0.5, h2 - floorf(h2) - 0.5) * 2.0 * amp


## Pen wobble; grows and crawls when sanity is low (design: map_wrong as shaky lines).
func _amp(base: float) -> float:
	var s := GameState.sanity
	if s >= 40.0:
		return base
	return base * (1.0 + (40.0 - s) / 40.0 * 2.5)


func _shaky() -> float:
	return 0.0 if GameState.sanity >= 40.0 else floorf(Time.get_ticks_msec() / 180.0)


func _wobbly_poly(pts: PackedVector2Array, col: Color, w: float, amp: float, salt: float) -> void:
	if pts.size() < 2:
		return
	var out := PackedVector2Array()
	var sh := _shaky()
	for i in pts.size():
		out.append(pts[i] + _j(Vector2(i * 1.7 + salt, salt * 0.37 + sh), _amp(amp)))
	draw_polyline(out, col, w, true)


func _wobbly_circle(c: Vector2, r: float, col: Color, w: float, salt: float, filled: Color = Color(0, 0, 0, 0)) -> void:
	var n := clampi(int(r * 0.6), 14, 48)
	var pts := PackedVector2Array()
	var sh := _shaky()
	for i in n:
		var ang := TAU * i / n
		var rr := r * (1.0 + _j(Vector2(i + salt, salt + sh), 0.06 * _amp(1.0)).x)
		pts.append(c + Vector2(cos(ang), sin(ang)) * rr)
	if filled.a > 0.0:
		draw_colored_polygon(pts, filled)
	pts.append(pts[0] + (pts[1] - pts[0]) * 0.4)  # pen overshoot at the closing point
	draw_polyline(pts, col, w, true)


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.0, 0.0, 0.0, 0.6))
	var aspect := 1.414
	var sw := minf(size.x * 0.86, size.y * 0.9 * aspect)
	var sheet := Rect2((size - Vector2(sw, sw / aspect)) * 0.5, Vector2(sw, sw / aspect))
	_draw_paper(sheet)
	var area := sheet.grow(-sheet.size.x * 0.06)
	_text(sheet.position + Vector2(sheet.size.x - 16.0, sheet.size.y - 14.0), "Tab", 20, Color(INK, 0.35), HORIZONTAL_ALIGNMENT_RIGHT)
	_draw_compass(sheet.position + Vector2(sheet.size.x - 48.0, 58.0))
	if cave == null or chambers.is_empty():
		return
	var ext := _max - _min
	_scale = minf(area.size.x / ext.x, area.size.y / ext.y)
	_offset = area.position + (area.size - ext * _scale) * 0.5
	var hw := tunnel_width * 0.5 * _scale * 0.85

	# Tunnels: only the walked stretches, two ink walls + a light wash.
	for ti in _samples.size():
		var pts: PackedVector2Array = _samples[ti]
		var flags: PackedByteArray = _seen[ti]
		var run := PackedVector2Array()
		var t: Array = tunnels[ti]
		var ca: Dictionary = chambers[str(t[0])]
		var cb: Dictionary = chambers[str(t[1])]
		for k in pts.size() + 1:
			# Inside a chamber the tunnel walls are not drawn (the chamber outline is).
			var inside := k < pts.size() and (pts[k].distance_to(ca["local"]) < float(ca["radius"]) - 0.6 					or pts[k].distance_to(cb["local"]) < float(cb["radius"]) - 0.6)
			if k < pts.size() and flags[k] == 1 and not inside:
				run.append(_to_screen(pts[k]))
			elif run.size() > 0:
				if run.size() == 1:
					run.append(run[0] + Vector2(0.5, 0.5))
				_draw_tunnel_run(run, hw, ti)
				run = PackedVector2Array()
	# Unexplored exits from seen chambers: a short faint stub.
	for ti in tunnels.size():
		var t: Array = tunnels[ti]
		var pts: PackedVector2Array = _samples[ti]
		var flags: PackedByteArray = _seen[ti]
		for end in 2:
			var cid := str(t[end])
			if not seen_chambers.has(cid):
				continue
			var ch: Dictionary = chambers[cid]
			var c: Vector2 = ch["local"]
			var order: Array = range(pts.size()) if end == 0 else range(pts.size() - 1, -1, -1)
			var edge := float(ch["radius"])
			var stub := PackedVector2Array()
			for k: int in order:
				var dc := pts[k].distance_to(c)
				if dc < edge - 0.5:
					continue
				if dc > edge + STUB_LEN or flags[k] == 1:
					break
				stub.append(_to_screen(pts[k]))
			if stub.size() >= 2:
				var nrm := (stub[stub.size() - 1] - stub[0]).orthogonal().normalized() * hw
				for side: float in [-1.0, 1.0]:
					var sp := PackedVector2Array()
					for q in stub:
						sp.append(q + nrm * side)
					_wobbly_poly(sp, Color(INK, 0.35), 1.2, 1.0, ti * 3.1 + end + side)

	# Chambers seen.
	var k2 := 0
	for id in chambers:
		k2 += 1
		if not seen_chambers.has(id):
			continue
		var ch: Dictionary = chambers[id]
		var c := _to_screen(ch["local"])
		var r := float(ch["radius"]) * _scale
		var col := RED if id == "entrance" else INK
		_wobbly_circle(c, r, Color(col, 0.9), 2.0, k2 * 3.7, WASH)
		if bool(ch["lake"]):
			_wobbly_circle(c, r * 0.62, Color(INK, 0.5), 1.0, k2 * 5.1, LAKE)
			var y := -r * 0.35
			while y <= r * 0.35:
				var hx := sqrt(maxf(r * r * 0.38 - y * y, 0.0)) * 0.8
				_wobbly_poly(PackedVector2Array([c + Vector2(-hx, y), c + Vector2(hx, y)]), Color(INK, 0.4), 1.0, 1.0, y + k2)
				y += 6.0
	# Landmark icons: chambers once seen, tunnels once a third is walked.
	var icon := clampf(_scale * 2.6, 16.0, 30.0)
	for bi in cave.blocks.size():
		var b: Dictionary = cave.blocks[bi]
		var kind := str(b.get("landmark", ""))
		if kind.is_empty():
			continue
		var show := false
		var at := Vector2.ZERO
		if b["kind"] == "chamber":
			var ch: Dictionary = chambers[str(b["id"])]
			show = seen_chambers.has(str(b["id"]))
			var lp: Vector3 = b["landmark_pos"]
			var cc := _to_screen(ch["local"])
			at = _to_screen(Vector2(lp.x, lp.z))
			var lim := float(ch["radius"]) * _scale * 0.55
			if bool(ch["lake"]) or at.distance_to(cc) > lim:
				at = cc + (at - cc).limit_length(lim)
		else:
			var ti: int = bi - chambers.size()
			if ti < 0 or ti >= _seen.size():
				continue
			show = tunnel_seen_fraction(ti) >= 0.3
			var pts: PackedVector2Array = _samples[ti]
			var mid := _to_screen(pts[pts.size() / 2])
			var nx := _to_screen(pts[mini(pts.size() / 2 + 1, pts.size() - 1)])
			var dir := (nx - mid).normalized() if nx.distance_to(mid) > 0.01 else Vector2.RIGHT
			at = mid + dir.orthogonal() * (hw + icon * 0.7)
		if show:
			_draw_icon(kind, at, icon)


func _draw_icon(kind: String, at: Vector2, sz: float) -> void:
	if _icons != null:
		_icons.call("draw", self, kind, at, sz, INK, _font)
	else:
		draw_circle(at, sz * 0.2, INK)


func _draw_tunnel_run(run: PackedVector2Array, hw: float, ti: int) -> void:
	draw_polyline(run, WASH, hw * 2.0, true)
	for side: float in [-1.0, 1.0]:
		var sp := PackedVector2Array()
		for i in run.size():
			var a := run[maxi(i - 1, 0)]
			var b := run[mini(i + 1, run.size() - 1)]
			var nrm := (b - a).orthogonal().normalized() if a.distance_to(b) > 0.01 else Vector2.UP
			sp.append(run[i] + nrm * hw * side)
		_wobbly_poly(sp, Color(INK, 0.85), 1.6, 1.2, ti * 7.1 + side)


func _draw_paper(r: Rect2) -> void:
	draw_rect(Rect2(r.position + Vector2(6, 8), r.size), Color(0, 0, 0, 0.35))
	var pts := PackedVector2Array()
	var n := 64
	for i in n:
		var t := float(i) / n
		var p: Vector2
		if t < 0.25:
			p = r.position + Vector2(r.size.x * t * 4.0, 0.0)
		elif t < 0.5:
			p = r.position + Vector2(r.size.x, r.size.y * (t - 0.25) * 4.0)
		elif t < 0.75:
			p = r.position + Vector2(r.size.x * (1.0 - (t - 0.5) * 4.0), r.size.y)
		else:
			p = r.position + Vector2(0.0, r.size.y * (1.0 - (t - 0.75) * 4.0))
		pts.append(p + _j(Vector2(i, 3.3), 1.6))
	draw_colored_polygon(pts, PAPER)
	pts.append(pts[0])
	draw_polyline(pts, PAPER_EDGE, 1.5, true)
	# Faint fibres and a fold line.
	for i in 40:
		var a := r.position + Vector2((_j(Vector2(i, 1.1), 0.5).x + 0.5) * r.size.x, (_j(Vector2(i, 2.2), 0.5).y + 0.5) * r.size.y)
		var d := _j(Vector2(i, 4.4), 14.0)
		draw_line(a, a + d, Color(0.55, 0.5, 0.4, 0.07), 1.0, true)
	draw_line(r.position + Vector2(r.size.x * 0.5, 4.0), r.position + Vector2(r.size.x * 0.5, r.size.y - 4.0), Color(0.5, 0.45, 0.35, 0.08), 2.0)


func _text(pos: Vector2, s: String, font_size: int, col: Color, align := HORIZONTAL_ALIGNMENT_LEFT) -> void:
	if align == HORIZONTAL_ALIGNMENT_RIGHT:
		pos.x -= _font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	draw_string(_font, pos, s, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, col)


func _draw_compass(c: Vector2) -> void:
	var n := _rotp(Vector2(0, -1))  # north = -Z in world, up on an unrotated map
	var e := n.orthogonal() * -1.0
	draw_line(c - n * 22.0, c + n * 22.0, INK, 1.6, true)
	draw_line(c - e * 14.0, c + e * 14.0, INK, 1.2, true)
	draw_colored_polygon(PackedVector2Array([c + n * 26.0, c + n * 12.0 + e * 5.0, c + n * 12.0 - e * 5.0]), INK)
	_text(c + n * 40.0 + Vector2(-6, 8), "С", 22, INK)

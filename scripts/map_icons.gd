class_name MapIcons
extends RefCounted
## Hand-drawn ink icons for the cave map (design/PROC_CAVE.md 4): one per chamber landmark kind,
## and the sign itself (number / letter / geologist symbol) for tunnels. Strokes are polylines in a
## unit box (x right, y down) with a small deterministic wobble.


static func _pl(flat: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in range(0, flat.size(), 2):
		out.append(Vector2(float(flat[i]), float(flat[i + 1])))
	return out


static func _ell(cx: float, cy: float, rx: float, ry: float, a0: float = 0.0, a1: float = TAU, n: int = 14) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in n + 1:
		var a := lerpf(a0, a1, float(i) / float(n))
		out.append(Vector2(cx + cos(a) * rx, cy + sin(a) * ry))
	return out


static func _noise(h: int, i: int) -> float:
	return float((((h + i * 7919) * 2654435761) >> 7) & 0xffff) / 32767.5 - 1.0


static func _strokes(kind: String) -> Array:
	match kind:
		"timber_arch":
			return [_pl([0.15, 1.0, 0.15, 0.2, 0.85, 0.2, 0.85, 1.0]), _pl([0.05, 0.2, 0.95, 0.2]), _pl([0.15, 0.55, 0.38, 0.2]), _pl([0.85, 0.55, 0.62, 0.2]), _pl([0.5, 0.2, 0.5, 0.06])]
		"crates_rope":
			return [_pl([0.05, 0.45, 0.55, 0.45, 0.55, 0.95, 0.05, 0.95, 0.05, 0.45]), _pl([0.05, 0.45, 0.55, 0.95]), _pl([0.55, 0.45, 0.05, 0.95]),
				_ell(0.78, 0.7, 0.18, 0.18, 0.0, TAU * 1.6, 16), _ell(0.78, 0.7, 0.07, 0.07, 0.0, TAU, 8)]
		"crate_barrel":
			return [_pl([0.03, 0.4, 0.47, 0.4, 0.47, 0.95, 0.03, 0.95, 0.03, 0.4]), _ell(0.75, 0.38, 0.2, 0.08), _pl([0.55, 0.38, 0.55, 0.9]), _pl([0.95, 0.38, 0.95, 0.9]),
				_ell(0.75, 0.9, 0.2, 0.08, 0.0, PI, 8), _pl([0.55, 0.62, 0.75, 0.7, 0.95, 0.62])]
		"theodolite":
			return [_pl([0.5, 0.5, 0.15, 0.97]), _pl([0.5, 0.5, 0.85, 0.97]), _pl([0.5, 0.5, 0.5, 0.97]), _ell(0.45, 0.32, 0.15, 0.15, 0.0, TAU, 10), _pl([0.5, 0.28, 0.95, 0.08, 0.98, 0.16, 0.52, 0.38])]
		"abandoned_camp":
			return [_pl([0.04, 0.92, 0.5, 0.1, 0.96, 0.92, 0.04, 0.92]), _pl([0.36, 0.92, 0.5, 0.5, 0.64, 0.92]), _pl([0.5, 0.1, 0.5, 0.0])]
		"tool_rack":
			return [_pl([0.04, 0.15, 0.96, 0.15]), _pl([0.22, 0.15, 0.22, 0.95]), _pl([0.06, 0.32, 0.22, 0.22, 0.38, 0.32]), _pl([0.55, 0.15, 0.55, 0.7]), _ell(0.55, 0.82, 0.1, 0.13), _pl([0.85, 0.15, 0.85, 0.95]), _pl([0.78, 0.95, 0.92, 0.95])]
		"radio_bags":
			return [_pl([0.05, 0.5, 0.65, 0.5, 0.65, 0.95, 0.05, 0.95, 0.05, 0.5]), _ell(0.25, 0.72, 0.1, 0.1, 0.0, TAU, 8), _pl([0.5, 0.6, 0.55, 0.6]), _pl([0.55, 0.5, 0.7, 0.05]),
				_ell(0.7, 0.05, 0.14, 0.14, -0.2, 1.4, 6), _ell(0.7, 0.05, 0.26, 0.26, -0.2, 1.4, 6)]
		"table_book":
			return [_pl([0.03, 0.45, 0.97, 0.45]), _pl([0.14, 0.45, 0.08, 0.97]), _pl([0.86, 0.45, 0.92, 0.97]), _pl([0.3, 0.45, 0.3, 0.2, 0.5, 0.27, 0.7, 0.2, 0.7, 0.45]), _pl([0.5, 0.27, 0.5, 0.45])]
		"cairn":
			return [_ell(0.5, 0.82, 0.42, 0.14), _ell(0.5, 0.57, 0.3, 0.12), _ell(0.5, 0.36, 0.21, 0.1), _ell(0.5, 0.17, 0.12, 0.08)]
		"helmet_hooks":
			return [_ell(0.5, 0.7, 0.4, 0.5, PI, TAU, 12), _pl([0.02, 0.7, 0.98, 0.7]), _pl([0.5, 0.2, 0.5, 0.02, 0.64, 0.02]), _pl([0.2, 0.9, 0.8, 0.9])]
		"hanging_rope":
			return [_pl([0.5, 0.0, 0.5, 0.62]), _ell(0.5, 0.82, 0.42, 0.15), _ell(0.5, 0.82, 0.22, 0.07)]
		"fish_bones":
			return [_pl([0.08, 0.5, 0.78, 0.5]), _pl([0.3, 0.2, 0.3, 0.8]), _pl([0.45, 0.17, 0.45, 0.83]), _pl([0.6, 0.22, 0.6, 0.78]), _ell(0.88, 0.5, 0.1, 0.12, 0.0, TAU, 8), _pl([0.08, 0.5, 0.0, 0.25]), _pl([0.08, 0.5, 0.0, 0.75])]
		"ladder":
			return [_pl([0.25, 0.0, 0.25, 1.0]), _pl([0.75, 0.0, 0.75, 1.0]), _pl([0.25, 0.15, 0.75, 0.15]), _pl([0.25, 0.4, 0.75, 0.4]), _pl([0.25, 0.65, 0.75, 0.65]), _pl([0.25, 0.9, 0.75, 0.9])]
		"minecart":
			return [_pl([0.08, 0.2, 0.92, 0.2, 0.78, 0.65, 0.22, 0.65, 0.08, 0.2]), _ell(0.32, 0.8, 0.1, 0.1, 0.0, TAU, 8), _ell(0.68, 0.8, 0.1, 0.1, 0.0, TAU, 8), _pl([0.0, 0.97, 1.0, 0.97]), _pl([0.3, 0.1, 0.5, 0.0, 0.7, 0.1])]
		"crystals":
			return [_pl([0.5, 0.0, 0.66, 0.5, 0.5, 1.0, 0.34, 0.5, 0.5, 0.0]), _pl([0.15, 0.35, 0.26, 0.65, 0.15, 0.95, 0.04, 0.65, 0.15, 0.35]), _pl([0.85, 0.35, 0.96, 0.65, 0.85, 0.95, 0.74, 0.65, 0.85, 0.35]), _pl([0.5, 0.0, 0.5, 1.0])]
		"stalagmite_forest":
			return [_pl([0.04, 0.95, 0.2, 0.4, 0.36, 0.95]), _pl([0.3, 0.95, 0.5, 0.05, 0.7, 0.95]), _pl([0.64, 0.95, 0.8, 0.5, 0.96, 0.95]), _pl([0.0, 0.97, 1.0, 0.97])]
		"white_column":
			return [_pl([0.3, 0.12, 0.3, 0.88]), _pl([0.7, 0.12, 0.7, 0.88]), _pl([0.12, 0.12, 0.88, 0.12, 0.88, 0.03, 0.12, 0.03, 0.12, 0.12]), _pl([0.12, 0.88, 0.88, 0.88, 0.88, 0.97, 0.12, 0.97, 0.12, 0.88]), _pl([0.5, 0.2, 0.5, 0.8])]
		"firepit":
			return [_ell(0.5, 0.82, 0.46, 0.15), _pl([0.3, 0.72, 0.38, 0.38, 0.48, 0.55, 0.54, 0.05, 0.64, 0.5, 0.74, 0.32, 0.72, 0.72])]
		"ochre_hands":
			return [_ell(0.5, 0.72, 0.22, 0.22, 0.0, TAU, 10), _pl([0.34, 0.6, 0.28, 0.2]), _pl([0.44, 0.52, 0.43, 0.05]), _pl([0.56, 0.52, 0.58, 0.07]), _pl([0.66, 0.6, 0.73, 0.22]), _pl([0.3, 0.75, 0.06, 0.55])]
		"moss":
			return [_pl([0.5, 0.95, 0.5, 0.45]), _pl([0.5, 0.95, 0.28, 0.5]), _pl([0.5, 0.95, 0.72, 0.5]), _pl([0.5, 0.95, 0.1, 0.72]), _pl([0.5, 0.95, 0.9, 0.72]), _pl([0.0, 0.98, 0.25, 0.92, 0.5, 0.98, 0.75, 0.92, 1.0, 0.98])]
		"petroglyph":
			return [_ell(0.38, 0.5, 0.32, 0.22, 0.0, TAU, 14), _pl([0.7, 0.5, 0.96, 0.25, 0.96, 0.75, 0.7, 0.5]), _pl([0.2, 0.44, 0.22, 0.46]), _pl([0.38, 0.1, 0.5, 0.3])]
		"big_letter":
			var out: Array = [_pl([0.03, 0.03, 0.97, 0.03, 0.97, 0.97, 0.03, 0.97, 0.03, 0.03])]
			out.append_array(_in_box(CaveLandmarks.glyph_strokes("А"), 0.25, 0.2, 0.5, 0.6))
			return out
		"shaft_number":
			var out: Array = [_pl([0.03, 0.03, 0.97, 0.03, 0.97, 0.97, 0.03, 0.97, 0.03, 0.03]), _pl([0.03, 0.88, 0.97, 0.88])]
			out.append_array(_in_box(CaveLandmarks.glyph_strokes("7"), 0.28, 0.14, 0.44, 0.6))
			return out
	return [_ell(0.5, 0.5, 0.4, 0.4, 0.0, TAU, 10)]


static func _in_box(strokes: Array, x: float, y: float, w: float, h: float) -> Array:
	var out: Array = []
	for s: PackedVector2Array in strokes:
		var t := PackedVector2Array()
		for p in s:
			t.append(Vector2(x + p.x * w, y + p.y * h))
		out.append(t)
	return out


static func draw(ci: CanvasItem, kind: String, center: Vector2, size: float, col: Color, font: Font) -> void:
	var h := hash(kind)
	var strokes: Array
	if kind.begins_with("sign:"):
		var text := kind.substr(5)
		if not text.begins_with("sym_"):
			var f: Font = font if font != null else ThemeDB.fallback_font
			var fs := int(size * (0.95 if text.length() == 1 else 0.7))
			var dim := f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
			var asc := f.get_ascent(fs)
			ci.draw_string(f, center + Vector2(-dim.x * 0.5, (asc - f.get_descent(fs)) * 0.5), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
			return
		strokes = _in_box(CaveLandmarks.glyph_strokes(text), 0.1, 0.1, 0.8, 0.8)
	else:
		strokes = _strokes(kind)
	var width := maxf(1.3, size * 0.075)
	for si in strokes.size():
		var s: PackedVector2Array = strokes[si]
		var pts := PackedVector2Array()
		for k in s.size():
			var j := Vector2(_noise(h, si * 41 + k * 2), _noise(h, si * 41 + k * 2 + 1)) * 0.03
			pts.append(center + (s[k] + j - Vector2(0.5, 0.5)) * size)
		if pts.size() >= 2:
			ci.draw_polyline(pts, col, width, true)

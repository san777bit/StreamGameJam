class_name VnDialogue
extends CanvasLayer
## Visual-novel dialogue layer: letterbox bars, big half-body sprites (assets/ui/vn/<who>_<mood>.png)
## on the left / right, the speaker lit and raised, listeners dimmed; a paper text box with the name
## in the speaker's colour and typewriter text. E / Space / Enter / LMB: finish the line or go on;
## Tab: skip the whole scene.
##   await vn.play([[0, "текст", "worried"], [-1, "ремарка"], ...], {"cast": [0, 2]})
## Speaker -1 = narration (italic, no sprite lit). line_started(who, index) lets the caller move cameras.

signal line_started(who: int, index: int)
signal finished(skipped: bool)

const WHO: Array[String] = ["professor", "dina", "gena"]
const NAMES: Array[String] = ["Профессор", "Дина", "Гена"]
const MOODS: Array[String] = ["neutral", "happy", "worried", "scared"]
const SPRITE_DIR := "res://assets/ui/vn/%s_%s.png"
const CHARS_PER_SEC := 42.0
const BAR_FRAC := 0.11
const SPRITE_FRAC := 0.5  # sprite height / viewport height (the 3D shot must stay readable)
const DIM := Color(0.42, 0.42, 0.48, 1.0)
const LIT := Color(1, 1, 1, 1)
const GHOST := Color(0.55, 0.55, 0.55, 1.0)  # opts "ghosts": vanished friends / radio voices

var active: bool = false
## Voice-over player (set by main); null = silent.
var voice: VoiceBank
var _voiced := false
var _ghosts: Array = []
var _solo := false  # only the speaker's sprite is on screen (cutscenes where the 3D shot matters)

var _root: Control
var _bar_top: ColorRect
var _bar_bottom: ColorRect
var _box: PanelContainer
var _name: Label
var _text: RichTextLabel
var _more: Label
var _sprites: Dictionary = {}  # who -> TextureRect
var _slots: Dictionary = {}  # who -> slot index (0 left, 1 right, 2 left back, 3 right back)
var _advance := false
var _skip := false
var _typing := false
var _cache: Dictionary = {}


func _ready() -> void:
	layer = 11
	process_mode = Node.PROCESS_MODE_ALWAYS
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.visible = false
	add_child(_root)
	_bar_top = _bar(true)
	_bar_bottom = _bar(false)
	_build_box()


func _bar(top: bool) -> ColorRect:
	var r := ColorRect.new()
	r.color = Color.BLACK
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.set_anchors_preset(Control.PRESET_TOP_WIDE if top else Control.PRESET_BOTTOM_WIDE)
	_root.add_child(r)
	return r


func _build_box() -> void:
	_box = PanelContainer.new()
	var strip := load("res://assets/ui/paper_strip.png") as Texture2D if ResourceLoader.exists("res://assets/ui/paper_strip.png") else null
	if strip != null:
		var sb := StyleBoxTexture.new()
		sb.texture = strip
		sb.texture_margin_left = 30
		sb.texture_margin_right = 26
		sb.texture_margin_top = 18
		sb.texture_margin_bottom = 18
		sb.content_margin_left = 40
		sb.content_margin_right = 36
		sb.content_margin_top = 14
		sb.content_margin_bottom = 16
		_box.add_theme_stylebox_override("panel", sb)
	else:
		var flat := StyleBoxFlat.new()
		flat.bg_color = HUD.PAPER
		flat.set_content_margin_all(16)
		_box.add_theme_stylebox_override("panel", flat)
	_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_box)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 2)
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_box.add_child(vb)
	var font := _font()
	_name = Label.new()
	_name.add_theme_font_override("font", font)
	_name.add_theme_font_size_override("font_size", 34)
	_name.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(_name)
	_text = RichTextLabel.new()
	_text.bbcode_enabled = true
	_text.fit_content = true
	_text.scroll_active = false
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text.custom_minimum_size = Vector2(0, 84)
	for k in ["normal_font", "italics_font", "bold_font"]:
		_text.add_theme_font_override(k, font)
	for k in ["normal_font_size", "italics_font_size", "bold_font_size"]:
		_text.add_theme_font_size_override(k, 35)
	_text.add_theme_color_override("default_color", HUD.INK)
	_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(_text)
	_more = Label.new()
	_more.text = "E ▸      Tab: пропустить"
	_more.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_more.add_theme_font_override("font", font)
	_more.add_theme_font_size_override("font_size", 20)
	_more.add_theme_color_override("font_color", Color(HUD.INK, 0.6))
	_more.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(_more)


func _font() -> Font:
	if ResourceLoader.exists(HUD.HAND_FONT):
		var fv := FontVariation.new()
		fv.base_font = load(HUD.HAND_FONT) as Font
		fv.variation_opentype = {"wght": 600}
		return fv
	return ThemeDB.fallback_font


func _layout() -> void:
	var vs := _root.get_viewport_rect().size
	var bar := vs.y * BAR_FRAC
	_bar_top.offset_bottom = bar
	_bar_bottom.offset_top = -bar
	# Text box: a full-width strip flush with the bottom edge (it covers the lower letterbox bar).
	var bh := maxf(bar + 70.0, 170.0)
	_box.position = Vector2(0.0, vs.y - bh)
	_box.size = Vector2(vs.x, bh)
	_box.custom_minimum_size = Vector2(vs.x, bh)


func _tex(who: int, mood: String) -> Texture2D:
	var m := mood if MOODS.has(mood) else "neutral"
	var p := SPRITE_DIR % [WHO[who], m]
	if not _cache.has(p):
		_cache[p] = load(p) as Texture2D if ResourceLoader.exists(p) else null
	return _cache[p]


## Sprite for a cast member, placed in its slot (0 left, 1 right, 2 left back, 3 right back).
func _sprite(who: int) -> TextureRect:
	if _sprites.has(who):
		return _sprites[who]
	var slot := _slots.size()
	_slots[who] = slot
	var tr := TextureRect.new()
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tr.texture = _tex(who, "neutral")
	var vs := _root.get_viewport_rect().size
	var h := vs.y * SPRITE_FRAC
	var w := h * 0.747
	tr.size = Vector2(w, h)
	tr.pivot_offset = Vector2(w * 0.5, h)
	var right := slot % 2 == 1
	var back := slot >= 2
	var x := vs.x * (0.02 if not right else 0.98) - (0.0 if not right else w)
	if back:
		x += w * (0.42 if not right else -0.42)
	tr.position = Vector2(x, vs.y - h + (vs.y * 0.04 if back else 0.0))
	tr.flip_h = right  # everyone faces the middle
	tr.modulate = Color(DIM, 0.0)
	_root.add_child(tr)
	_root.move_child(tr, 2 if not back else 2)  # behind the box, above the bars
	if back:
		_root.move_child(tr, 2)
	_sprites[who] = tr
	var from := tr.position + Vector2(-70.0 if not right else 70.0, 0.0)
	var to := tr.position
	tr.position = from
	var tw := create_tween().set_parallel(true)
	tw.tween_property(tr, "position", to, 0.35).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(tr, "modulate:a", 0.0 if _solo else 1.0, 0.3)
	return tr


func _light(speaker: int) -> void:
	for who in _sprites:
		var tr: TextureRect = _sprites[who]
		var on := int(who) == speaker
		var col := LIT if on else DIM
		if _ghosts.has(int(who)):
			col *= GHOST
		if _solo and not on:
			col.a = 0.0
		var tw := create_tween().set_parallel(true)
		tw.tween_property(tr, "modulate", col, 0.18)
		tw.tween_property(tr, "scale", Vector2.ONE * (1.0 if on else 0.94), 0.18)
		if on:
			_root.move_child(tr, _root.get_child_count() - 2)  # in front of the other sprites, under the box
	_root.move_child(_box, _root.get_child_count() - 1)


## Show the lines one by one. opts: "cast" (Array of speakers to bring in before the first line),
## "bars" (bool, default true), "ghosts" (Array of speakers drawn grey: vanished friends, radio voices).
## Returns when done; finished(skipped) is emitted too.
func play(lines: Array, opts: Dictionary = {}) -> bool:
	_clear()
	_ghosts.clear()
	_solo = bool(opts.get("solo", false))
	for g in opts.get("ghosts", []):
		_ghosts.append(int(g))
	active = true
	_skip = false
	_root.visible = true
	_layout()
	var bars := bool(opts.get("bars", true))
	_bar_top.visible = bars
	_bar_bottom.visible = bars
	for who in opts.get("cast", []):
		if int(who) >= 0 and int(who) < WHO.size():
			_sprite(int(who))
	for i in lines.size():
		if _skip:
			break
		var ln: Array = lines[i]
		var who := int(ln[0])
		var text := str(ln[1])
		var mood := str(ln[2]) if ln.size() > 2 else ""
		if mood.is_empty() and who >= 0:
			mood = HUD._guess_mood(text)
		if who >= 0 and who < WHO.size():
			var tr := _sprite(who)
			var t := _tex(who, mood)
			if t != null:
				tr.texture = t
			_name.text = NAMES[who]
			_name.add_theme_color_override("font_color", Lobby.FRIEND_COLORS[who].darkened(0.45))
			_text.text = text
		else:
			_name.text = ""
			_text.text = "[i][color=#%s]%s[/color][/i]" % [Color(HUD.INK, 0.7).to_html(true), text]
		_light(who)
		_voiced = false
		if voice != null:
			_voiced = voice.say(who, text, _ghosts.has(who)) > 0.0
		line_started.emit(who, i)
		await _type_line(text.length())
	var skipped := _skip
	if voice != null:
		voice.stop()
	await _close()
	finished.emit(skipped)
	return skipped


func _type_line(n: int) -> void:
	_text.visible_ratio = 0.0
	_advance = false
	_typing = true
	_more.modulate.a = 0.0
	var t := 0.0
	var dur := maxf(float(n) / CHARS_PER_SEC, 0.05)
	while t < dur and not _advance and not _skip:
		await get_tree().process_frame
		t += get_process_delta_time()
		_text.visible_ratio = t / dur
	_text.visible_ratio = 1.0
	_typing = false
	_advance = false
	_more.modulate.a = 1.0
	while not _advance and not _skip:
		await get_tree().process_frame
	_advance = false


func _close() -> void:
	var tw := create_tween().set_parallel(true)
	for who in _sprites:
		tw.tween_property(_sprites[who], "modulate:a", 0.0, 0.25)
	tw.tween_property(_box, "modulate:a", 0.0, 0.25)
	await tw.finished
	_clear()
	_root.visible = false
	_box.modulate.a = 1.0
	active = false


func _clear() -> void:
	for who in _sprites:
		(_sprites[who] as Node).queue_free()
	_sprites.clear()
	_slots.clear()


## Skip from code (e.g. the scene is interrupted).
func skip() -> void:
	_skip = true


func _input(event: InputEvent) -> void:
	if not active:
		return
	var go := event.is_action_pressed("interact") or event.is_action_pressed("ui_accept")
	if event is InputEventMouseButton and (event as InputEventMouseButton).pressed and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		go = true
	if event is InputEventKey and (event as InputEventKey).pressed and not (event as InputEventKey).echo:
		var k := (event as InputEventKey).keycode
		if k == KEY_SPACE or k == KEY_ENTER:
			go = true
		elif k == KEY_TAB:
			_skip = true
			get_viewport().set_input_as_handled()
			return
	if go:
		_advance = true
		get_viewport().set_input_as_handled()


## Seconds of voice left on the current line (0 when silent or not voiced).
func voice_left() -> float:
	return voice.left() if voice != null and _voiced else 0.0


func line_voiced() -> bool:
	return _voiced

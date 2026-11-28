class_name HUD
extends CanvasLayer
## All UI is built in code: info panel, prompts, messages, overlays, equipment menu, map.

signal start_pressed
signal continue_pressed
signal new_game_pressed
signal restart_pressed
signal respawn_pressed
signal resume_pressed

const SHOW_STATUS_HUD := false  # equipment/teeth/charge/crosshair widgets; off by design

var map_view: MapView

var _root: Control
var _info: Label
var _teeth: Label
var _prompt: Label
var _hint: Label
var _message: Label
var _flash_label: Label
var _dig_bar: ProgressBar
var _charge_bar: ProgressBar
var _charge_hint: Label
var _flash_rect: ColorRect
var _msg_until: int = 0
var _hint_until: int = 0
var _player: Player

var _start_panel: Control
var _equip_panel: Control
var _win_panel: Control
var _fail_panel: Control
var _pause_panel: Control
var _equip_buttons: Dictionary = {}
var _sub_panel: PanelContainer
var _sub_label: RichTextLabel
var _sub_until: int = 0
var _diary: Control
var _diary_header: Label
var _diary_text: Label
var _diary_footer: Label
var _rest_rect: ColorRect


func _ready() -> void:
	layer = 10
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)

	_info = _label("", 20)
	_info.position = Vector2(16, 12)
	_root.add_child(_info)

	_teeth = _label("", 30)
	_teeth.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_teeth.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_teeth.position = Vector2(-16, 12)
	_root.add_child(_teeth)

	var cross := ColorRect.new()
	cross.color = Color(1, 1, 1, 0.7)
	cross.custom_minimum_size = Vector2(4, 4)
	cross.set_anchors_preset(Control.PRESET_CENTER)
	cross.size = Vector2(4, 4)
	cross.position = Vector2(-2, -2)
	cross.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(cross)

	_message = _label("", 26)
	_message.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_message.offset_top = 70
	_message.offset_bottom = 120
	_message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_root.add_child(_message)

	var vb := VBoxContainer.new()
	vb.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	vb.offset_top = -170
	vb.offset_bottom = -30
	vb.alignment = BoxContainer.ALIGNMENT_END
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(vb)
	_hint = _label("", 24)
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint.add_theme_color_override("font_color", Color(1.0, 0.45, 0.4))
	vb.add_child(_hint)
	_prompt = _label("", 22)
	_prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(_prompt)
	_dig_bar = ProgressBar.new()
	_dig_bar.custom_minimum_size = Vector2(320, 16)
	_dig_bar.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_dig_bar.max_value = 1.0
	_dig_bar.show_percentage = false
	_dig_bar.visible = false
	vb.add_child(_dig_bar)

	_flash_label = _label("", 18)
	_flash_label.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_flash_label.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_flash_label.position = Vector2(16, -40)
	_root.add_child(_flash_label)

	var charge_label := _label("Заряд", 16)
	charge_label.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	charge_label.grow_vertical = Control.GROW_DIRECTION_BEGIN
	charge_label.position = Vector2(16, -100)
	_root.add_child(charge_label)
	_charge_bar = ProgressBar.new()
	_charge_bar.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_charge_bar.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_charge_bar.position = Vector2(16, -76)
	_charge_bar.custom_minimum_size = Vector2(140, 12)
	_charge_bar.max_value = 100.0
	_charge_bar.value = 100.0
	_charge_bar.show_percentage = false
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.08, 0.08, 0.08, 0.8)
	bg.set_corner_radius_all(3)
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color(1.0, 0.82, 0.2)
	fill.set_corner_radius_all(3)
	_charge_bar.add_theme_stylebox_override("background", bg)
	_charge_bar.add_theme_stylebox_override("fill", fill)
	_charge_hint = _label("R - подзарядить", 16)
	_charge_hint.add_theme_color_override("font_color", Color(1.0, 0.82, 0.2))
	_charge_hint.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_charge_hint.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_charge_hint.position = Vector2(166, -78)
	_charge_hint.visible = false
	_root.add_child(_charge_hint)
	_root.add_child(_charge_bar)
	# No persistent HUD (user decision): status widgets are built for debugging but hidden.
	# Only contextual prompts, hints, messages, the dig bar, the map and menus stay visible.
	for w: Control in [_info, _teeth, cross, _flash_label, charge_label, _charge_bar, _charge_hint]:
		w.visible = SHOW_STATUS_HUD

	map_view = MapView.new()
	map_view.set_anchors_preset(Control.PRESET_FULL_RECT)
	map_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	map_view.visible = false
	_root.add_child(map_view)

	_flash_rect = ColorRect.new()
	_flash_rect.color = Color(1, 1, 1, 0)
	_flash_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_flash_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_flash_rect)

	_build_subtitles()
	_build_diary()
	_rest_rect = ColorRect.new()
	_rest_rect.color = Color(0.1, 0.04, 0.0, 0.0)
	_rest_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_rest_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_rest_rect)
	_root.move_child(_rest_rect, _sub_panel.get_index())

	_root.theme = _make_theme()
	_build_equip_panel()
	_start_panel = _build_main_menu()
	_win_panel = _overlay("Челюсть собрана", "Все 10 зубов на месте. Ты остался один.", "Играть заново", restart_pressed)
	_fail_panel = _overlay("Темнота", "", "Очнуться", respawn_pressed)
	_pause_panel = _build_pause_menu()

	GameState.equipment_changed.connect(func(_i: Array) -> void: _refresh())
	GameState.carried_changed.connect(func(_c: int, _cap: int) -> void: _refresh())
	GameState.teeth_changed.connect(func(_d: int) -> void: _refresh())
	GameState.message_requested.connect(show_message)
	GameState.hint_requested.connect(show_hint)
	GameState.phase_changed.connect(_on_phase)
	_refresh()
	_on_phase(GameState.phase)


func bind_player(p: Player) -> void:
	_player = p
	p.dig_progress_changed.connect(_on_dig_progress)
	# The camera flash lights the scene ahead (ToolViewmodel); no white screen any more.
	p.charge_changed.connect(func(c: float) -> void: _charge_bar.value = c)


func _process(_delta: float) -> void:
	var now := Time.get_ticks_msec()
	if _msg_until > 0 and now > _msg_until:
		_message.text = ""
		_msg_until = 0
	if _hint_until > 0 and now > _hint_until:
		_hint.text = ""
		_hint_until = 0
	if _sub_until > 0 and now > _sub_until:
		clear_subtitle()
	if SHOW_STATUS_HUD and _player != null:
		_charge_hint.visible = _player.charge < 30.0 and GameState.in_cave
	_flash_label.text = ""


func _label(text: String, font_size: int) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_outline_color", Color.BLACK)
	l.add_theme_constant_override("outline_size", 6)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _overlay(title: String, body: String, button_text: String, sig: Signal) -> Control:
	var bg := ColorRect.new()
	bg.color = Color(0, 0, 0, 0.85)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.visible = false
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.add_child(center)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 18)
	center.add_child(vb)
	var t := _label(title, 48)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var plate := _ui_tex("plate_black")
	if plate != null:
		var pc := PanelContainer.new()
		pc.add_theme_stylebox_override("panel", _plate_box(plate, 18))
		pc.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		t.add_theme_color_override("font_color", PAPER)
		pc.add_child(t)
		vb.add_child(pc)
	else:
		vb.add_child(t)
	var b := _label(body, 22)
	b.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(b)
	var btn := Button.new()
	btn.text = button_text
	btn.custom_minimum_size = Vector2(240, 48)
	btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	btn.pressed.connect(func() -> void: sig.emit())
	vb.add_child(btn)
	_root.add_child(bg)
	return bg


func _build_equip_panel() -> void:
	var bg := ColorRect.new()
	bg.color = Color(0, 0, 0, 0.75)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.visible = false
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.add_child(center)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	center.add_child(vb)
	var t := _label("Стол снаряжения: выбери до 2 предметов", 30)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(t)
	for id in GameState.ITEM_ORDER:
		var btn := Button.new()
		btn.toggle_mode = true
		btn.custom_minimum_size = Vector2(380, 52)
		btn.text = GameState.item_name(id)
		btn.pressed.connect(func() -> void:
			GameState.toggle_item(id)
			_refresh())
		vb.add_child(btn)
		_equip_buttons[id] = btn
	# One press: the same two items as on the last trip.
	_same_btn = Button.new()
	_same_btn.custom_minimum_size = Vector2(380, 52)
	_same_btn.pressed.connect(func() -> void:
		GameState.equip_last()
		_refresh())
	vb.add_child(_same_btn)
	var close := Button.new()
	close.text = "Готово (E)"
	close.custom_minimum_size = Vector2(380, 52)
	close.pressed.connect(func() -> void: GameState.set_phase(GameState.Phase.PLAYING))
	vb.add_child(close)
	_root.add_child(bg)
	_equip_panel = bg


var _same_btn: Button


func _refresh() -> void:
	var names: Array[String] = []
	for id in GameState.equipped:
		names.append(GameState.item_name(id))
	_info.text = "Снаряжение: %s\nВ сумке: %d/%d" % [", ".join(names) if not names.is_empty() else "-", GameState.bag_count(), GameState.capacity()]
	_teeth.text = "Зубы: %d/%d" % [GameState.deposited, GameState.MAX_TEETH]
	for id in _equip_buttons:
		var btn: Button = _equip_buttons[id]
		btn.set_pressed_no_signal(GameState.has_item(str(id)))
	if _same_btn != null:
		var last: Array[String] = []
		for id in GameState.last_loadout:
			last.append(GameState.item_name(id).to_lower())
		_same_btn.visible = not last.is_empty()
		_same_btn.text = "Как вчера (%s)" % " + ".join(last)


func _on_phase(p: int) -> void:
	_start_panel.visible = p == GameState.Phase.MENU
	_equip_panel.visible = p == GameState.Phase.UI
	if p == GameState.Phase.UI:
		_refresh()
	_win_panel.visible = p == GameState.Phase.WON
	_fail_panel.visible = p == GameState.Phase.DEAD
	_pause_panel.visible = p == GameState.Phase.PAUSED
	if p != GameState.Phase.PLAYING:
		_prompt.text = ""
	for pair in _settings_pages:
		_toggle_settings(pair[0], pair[1], true)


func _on_dig_progress(progress: float, active: bool) -> void:
	_dig_bar.visible = active
	_dig_bar.value = progress


func set_prompt(text: String) -> void:
	_prompt.text = text


func show_message(text: String, seconds: float = 4.0) -> void:
	_message.text = text
	_msg_until = Time.get_ticks_msec() + int(seconds * 1000.0)


func show_hint(text: String) -> void:
	_hint.text = text
	_hint_until = Time.get_ticks_msec() + 300


func fade_to_black(seconds: float) -> void:
	_flash_rect.color = Color(0, 0, 0, 0)
	var tw := create_tween()
	tw.tween_property(_flash_rect, "color:a", 1.0, seconds)


func flash() -> void:
	_flash_rect.color = Color(1, 1, 1, 1)
	var tw := create_tween()
	tw.tween_property(_flash_rect, "color:a", 0.0, 0.7)


# ------------------------------------------------------------------ subtitles

## Portrait sheet rows (CampTexts.NAMES order) and mood columns: assets/ui/portrait_<who>_<mood>.png
const PORTRAIT_WHO: Array[String] = ["professor", "dina", "gena"]
const MOODS: Array[String] = ["neutral", "happy", "worried", "scared"]

var _sub_portrait: TextureRect


func _build_subtitles() -> void:
	_sub_panel = PanelContainer.new()
	var strip := _ui_tex("paper_strip")
	if strip != null:
		var sb := StyleBoxTexture.new()
		sb.texture = strip
		sb.texture_margin_left = 30
		sb.texture_margin_right = 26
		sb.texture_margin_top = 18
		sb.texture_margin_bottom = 18
		sb.content_margin_left = 34
		sb.content_margin_right = 30
		sb.content_margin_top = 12
		sb.content_margin_bottom = 12
		_sub_panel.add_theme_stylebox_override("panel", sb)
	else:
		var flat := StyleBoxFlat.new()
		flat.bg_color = PAPER
		flat.set_content_margin_all(14)
		_sub_panel.add_theme_stylebox_override("panel", flat)
	_sub_panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_sub_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_sub_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_sub_panel.offset_top = -250
	_sub_panel.offset_bottom = -150
	_sub_panel.offset_left = -500
	_sub_panel.offset_right = 500
	_sub_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sub_panel.visible = false
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sub_panel.add_child(row)
	_sub_portrait = TextureRect.new()
	_sub_portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_sub_portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_sub_portrait.custom_minimum_size = Vector2(112, 116)
	_sub_portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(_sub_portrait)
	_sub_label = RichTextLabel.new()
	_sub_label.bbcode_enabled = true
	_sub_label.fit_content = true
	_sub_label.scroll_active = false
	_sub_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_sub_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_sub_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_sub_label.custom_minimum_size = Vector2(780, 0)
	var hand := _hand_font()
	_sub_label.add_theme_font_override("normal_font", hand)
	_sub_label.add_theme_font_override("italics_font", hand)
	_sub_label.add_theme_font_override("bold_font", hand)
	_sub_label.add_theme_font_size_override("normal_font_size", 30)
	_sub_label.add_theme_font_size_override("italics_font_size", 30)
	_sub_label.add_theme_font_size_override("bold_font_size", 32)
	_sub_label.add_theme_color_override("default_color", INK)
	_sub_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(_sub_label)
	_root.add_child(_sub_panel)


## Guesses a face for a line when the caller gives none.
static func _guess_mood(text: String) -> String:
	var t := text.to_lower()
	for w in ["помог", "беги", "что это", "слышал", "страшн", "!?", "господи", "мама"]:
		if t.contains(w):
			return "scared"
	for w in ["ха-", "хах", "смешн", "отлично", "здорово", "молодец", "ура"]:
		if t.contains(w):
			return "happy"
	if t.contains("?") or t.contains("...") or t.contains("тревож") or t.contains("где "):
		return "worried"
	return "neutral"


## Name on top in the speaker's colour, the line below, with the speaker's portrait on the left.
## mood: "neutral" | "happy" | "worried" | "scared"; empty = guessed from the text.
## Empty speaker = italic narrator caption without a portrait.
func show_subtitle(speaker: String, color: Color, text: String, seconds: float, mood: String = "") -> void:
	var tex: Texture2D = null
	var who := CampTexts.NAMES.find(speaker)
	if who >= 0 and who < PORTRAIT_WHO.size():
		var m := mood if MOODS.has(mood) else _guess_mood(text)
		tex = _ui_tex("portrait_%s_%s" % [PORTRAIT_WHO[who], m])
	_sub_portrait.texture = tex
	_sub_portrait.visible = tex != null
	if speaker.is_empty():
		_sub_label.text = "[center][i][color=#%s]%s[/color][/i][/center]" % [Color(INK, 0.75).to_html(true), text]
	else:
		var c := color.darkened(0.45)
		_sub_label.text = "[b][color=#%s]%s:[/color][/b]\n%s" % [c.to_html(false), speaker, text]
	_sub_panel.visible = true
	_sub_until = Time.get_ticks_msec() + int(seconds * 1000.0)


func clear_subtitle() -> void:
	_sub_panel.visible = false
	_sub_label.text = ""
	_sub_until = 0


func subtitle_text() -> String:
	return _sub_label.get_parsed_text() if _sub_panel.visible else ""


## Hold-to-rest progress reuses the dig bar.
func set_hold(progress: float, active: bool) -> void:
	_on_dig_progress(progress, active)


## Warm dark veil for the rest by the fire (alpha 0..1).
func rest_veil(alpha: float, seconds: float) -> void:
	var tw := create_tween()
	tw.tween_property(_rest_rect, "color:a", alpha, seconds)


# ------------------------------------------------------------------ diary

const UI_DIR := "res://assets/ui/"
const HAND_FONT := "res://assets/fonts/Caveat.ttf"
const INK := Color("#2A2F55")
const INK_RED := Color("#7A1E14")
const PAPER := Color("#EAD9B5")
const BOOK_SIZE := Vector2(860, 547)
const MENU_BOOK := Vector2(1010, 642)  # main menu notebook, as big as 1280x720 allows
const MENU_LOGO_RISE := 58.0  # logo plate sits on the notebook's top edge
## Page areas inside the open book texture, as fractions of its rect (x0, y0, x1, y1).
const PAGE_LEFT := Rect2(0.075, 0.09, 0.39, 0.79)
const PAGE_RIGHT := Rect2(0.535, 0.09, 0.39, 0.79)
const CONTROLS_TEXT := "WASD - идти, Shift - бег, мышь - смотреть\n" \
	+ "F - свет, R - динамо (шумно!), R прямо в морду акуле - отпугнуть\n" \
	+ "ЛКМ, держать - добыть породу с зубом\n" \
	+ "E - столы (снаряжение, промывка), челюсть, тетради\n" \
	+ "вечером костёр, потом сон в своей палатке\n" \
	+ "Tab - карта, Esc - пауза"

var _hand: Font
var _diary_right: Label


func _ui_tex(name: String) -> Texture2D:
	var p := UI_DIR + name + ".png"
	return load(p) as Texture2D if ResourceLoader.exists(p) else null


func _hand_font() -> Font:
	if _hand == null:
		if ResourceLoader.exists(HAND_FONT):
			var fv := FontVariation.new()
			fv.base_font = load(HAND_FONT) as Font
			fv.variation_opentype = {"wght": 600}
			_hand = fv
		else:
			_hand = ThemeDB.fallback_font
	return _hand


## Handwritten ink label for paper pages.
func _hand_label(text: String, font_size: int, color: Color = INK) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", _hand_font())
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_constant_override("line_spacing", -4)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _plate_box(tex: Texture2D, margin: float) -> StyleBox:
	var sb := StyleBoxTexture.new()
	sb.texture = tex
	var m := minf(margin, minf(tex.get_width(), tex.get_height()) * 0.45)
	sb.texture_margin_left = m
	sb.texture_margin_right = m
	sb.texture_margin_top = m
	sb.texture_margin_bottom = m
	sb.content_margin_left = m + 10.0
	sb.content_margin_right = m + 10.0
	sb.content_margin_top = 8.0
	sb.content_margin_bottom = 8.0
	return sb


## Buttons use the riveted metal plates: green = normal, yellow = hover/selected, red = pressed.
func _make_theme() -> Theme:
	var th := Theme.new()
	var green := _ui_tex("plate_green")
	if green == null:
		return th
	var yellow := _ui_tex("plate_yellow")
	var red := _ui_tex("plate_red")
	var n := _plate_box(green, 26)
	var h := _plate_box(yellow if yellow != null else green, 26)
	var p := _plate_box(red if red != null else green, 26)
	th.set_stylebox("normal", "Button", n)
	th.set_stylebox("hover", "Button", h)
	th.set_stylebox("pressed", "Button", p)
	th.set_stylebox("hover_pressed", "Button", h)
	th.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	var bold := SystemFont.new()
	bold.font_names = PackedStringArray(["Arial Black", "Impact", "sans-serif"])
	bold.font_weight = 800
	th.set_font("font", "Button", bold)
	th.set_font_size("font_size", "Button", 24)
	th.set_color("font_color", "Button", PAPER)
	th.set_color("font_hover_color", "Button", Color("#2B2414"))
	th.set_color("font_pressed_color", "Button", Color("#2B2414"))
	th.set_color("font_hover_pressed_color", "Button", Color("#2B2414"))
	th.set_color("font_focus_color", "Button", PAPER)
	th.set_color("font_outline_color", "Button", Color(0, 0, 0, 0.8))
	th.set_constant("outline_size", "Button", 4)
	return th


## Open field notebook with two page containers: returns [book, left_vbox, right_vbox].
func _make_book(book_size: Vector2 = BOOK_SIZE) -> Array[Control]:
	var book := Control.new()
	book.custom_minimum_size = book_size
	book.size = book_size
	book.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tex := _ui_tex("diary_book")
	if tex != null:
		var tr := TextureRect.new()
		tr.texture = tex
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_SCALE
		tr.set_anchors_preset(Control.PRESET_FULL_RECT)
		tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		book.add_child(tr)
	else:
		var fb := ColorRect.new()
		fb.color = Color("#E9D3A6")
		fb.set_anchors_preset(Control.PRESET_FULL_RECT)
		fb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		book.add_child(fb)
	var pages: Array[Control] = [book]
	for r: Rect2 in [PAGE_LEFT, PAGE_RIGHT]:
		var vb := VBoxContainer.new()
		vb.anchor_left = r.position.x
		vb.anchor_top = r.position.y
		vb.anchor_right = r.end.x
		vb.anchor_bottom = r.end.y
		vb.add_theme_constant_override("separation", 8)
		vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		book.add_child(vb)
		pages.append(vb)
	return pages


func _menu_button(text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, 58)
	b.pressed.connect(cb)
	return b


func _build_main_menu() -> Control:
	var bg := ColorRect.new()
	bg.color = Color("#0B0A08")
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.visible = false
	# Warm lamp light behind the notebook so the edges are not flat black.
	var glow_g := Gradient.new()
	glow_g.set_color(0, Color(0.42, 0.27, 0.12, 0.55))
	glow_g.set_color(1, Color(0, 0, 0, 0))
	var glow_t := GradientTexture2D.new()
	glow_t.gradient = glow_g
	glow_t.fill = GradientTexture2D.FILL_RADIAL
	glow_t.fill_from = Vector2(0.5, 0.5)
	glow_t.fill_to = Vector2(1.0, 0.5)
	var glow := TextureRect.new()
	glow.texture = glow_t
	glow.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	glow.stretch_mode = TextureRect.STRETCH_SCALE
	glow.set_anchors_preset(Control.PRESET_FULL_RECT)
	glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bg.add_child(glow)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.add_child(center)
	# Wrapper: the big notebook with the logo plate overlapping its top edge.
	var wrap := Control.new()
	wrap.custom_minimum_size = Vector2(MENU_BOOK.x, MENU_BOOK.y + MENU_LOGO_RISE)
	wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.add_child(wrap)
	var parts := _make_book(MENU_BOOK)
	parts[0].position = Vector2(0, MENU_LOGO_RISE)
	wrap.add_child(parts[0])

	var plate := PanelContainer.new()
	var black := _ui_tex("plate_black")
	if black != null:
		var sb := _plate_box(black, 22)
		sb.content_margin_left = 34
		sb.content_margin_right = 34
		sb.content_margin_top = 12
		sb.content_margin_bottom = 12
		plate.add_theme_stylebox_override("panel", sb)
	else:
		plate.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	var logo_tex := _ui_tex("logo")
	if logo_tex != null:
		var logo := TextureRect.new()
		logo.texture = logo_tex
		logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		logo.custom_minimum_size = Vector2(520, 520.0 * logo_tex.get_height() / logo_tex.get_width())
		plate.add_child(logo)
	else:
		var t := _label("МАНГЫШЛАК-87", 52)
		t.add_theme_color_override("font_color", PAPER)
		plate.add_child(t)
	wrap.add_child(plate)
	plate.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP, Control.PRESET_MODE_MINSIZE)

	var left: VBoxContainer = parts[1]
	var right: VBoxContainer = parts[2]

	left.add_child(_hand_label("Полевой дневник экспедиции.\nПолуостров Мангышлак, 1987 г.", 26, INK_RED))
	var buttons := VBoxContainer.new()
	buttons.add_theme_constant_override("separation", 6)
	left.add_child(buttons)
	# With an autosave: ПРОДОЛЖИТЬ + НОВАЯ ИГРА (wipes it, intro again); else just НАЧАТЬ.
	if SaveGame.has_save():
		buttons.add_child(_menu_button("ПРОДОЛЖИТЬ", func() -> void: continue_pressed.emit()))
		buttons.add_child(_menu_button("НОВАЯ ИГРА", func() -> void: new_game_pressed.emit()))
	else:
		buttons.add_child(_menu_button("НАЧАТЬ", func() -> void: start_pressed.emit()))
	var goal := _hand_label("Собрать челюсть из 10 зубов.\nС каждым зубом кто-то пропадает.", 22)
	left.add_child(goal)
	var ctl := _hand_label(CONTROLS_TEXT, 19)
	ctl.size_flags_vertical = Control.SIZE_EXPAND_FILL
	ctl.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	left.add_child(ctl)

	var shark_tex := _ui_tex("shark_sketch")
	var sketch: Control
	if shark_tex != null:
		var sh := TextureRect.new()
		sh.texture = shark_tex
		sh.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		sh.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		sh.mouse_filter = Control.MOUSE_FILTER_IGNORE
		sketch = sh
	else:
		var ph := _hand_label("[ эскиз ]", 30, Color(INK, 0.4))
		ph.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		ph.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		sketch = ph
	sketch.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right.add_child(sketch)
	var settings := _settings_page(right)
	buttons.add_child(_menu_button("НАСТРОЙКИ", func() -> void: _toggle_settings(right, settings)))
	if not OS.has_feature("web"):
		buttons.add_child(_menu_button("ВЫХОД", func() -> void: get_tree().quit()))
	_root.add_child(bg)
	return bg


func _build_pause_menu() -> Control:
	var bg := ColorRect.new()
	bg.color = Color(0, 0, 0, 0.6)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.visible = false
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.add_child(center)
	var parts := _make_book()
	center.add_child(parts[0])
	var left: VBoxContainer = parts[1]
	var right: VBoxContainer = parts[2]
	left.add_child(_hand_label("Привал.", 40, INK_RED))
	left.add_child(_hand_label("Дневник подождёт, пещера тоже.", 22))
	var sp := Control.new()
	sp.custom_minimum_size = Vector2(0, 16)
	left.add_child(sp)
	left.add_child(_menu_button("ПРОДОЛЖИТЬ", func() -> void: resume_pressed.emit()))
	right.add_child(_hand_label("Памятка:", 30, INK_RED))
	right.add_child(_hand_label(CONTROLS_TEXT, 21))
	var settings := _settings_page(right)
	left.add_child(_menu_button("НАСТРОЙКИ", func() -> void: _toggle_settings(right, settings)))
	left.add_child(_menu_button("ЗАНОВО", func() -> void: restart_pressed.emit()))
	if not OS.has_feature("web"):
		left.add_child(_menu_button("ВЫХОД", func() -> void: get_tree().quit()))
	_root.add_child(bg)
	return bg


# ------------------------------------------------------------------ settings

var _settings_pages: Array[Array] = []  # [right_page, settings_box] pairs, reset on phase change


## Builds a hidden settings box on the given page; _toggle_settings swaps it with the page content.
func _settings_page(page: VBoxContainer) -> VBoxContainer:
	Settings.ensure_loaded()
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.visible = false
	box.add_child(_hand_label("Настройки", 34, INK_RED))

	box.add_child(_hand_label("Громкость", 24))
	var vol := _ink_slider(0.0, 1.0, 0.05, Settings.volume)
	vol.value_changed.connect(func(v: float) -> void:
		Settings.volume = v
		Settings.apply_audio()
		Settings.save())
	box.add_child(vol)

	box.add_child(_hand_label("Чувствительность мыши", 24))
	var sens := _ink_slider(0.3, 2.5, 0.05, Settings.mouse_sens)
	sens.value_changed.connect(func(v: float) -> void:
		Settings.mouse_sens = v
		Settings.save())
	box.add_child(sens)

	var fs := Button.new()
	fs.toggle_mode = true
	fs.alignment = HORIZONTAL_ALIGNMENT_LEFT
	fs.add_theme_font_override("font", _hand_font())
	fs.add_theme_font_size_override("font_size", 26)
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
		fs.add_theme_color_override(c, INK)
	fs.add_theme_constant_override("outline_size", 0)
	for s in ["normal", "hover", "pressed", "hover_pressed", "focus"]:
		fs.add_theme_stylebox_override(s, StyleBoxEmpty.new())
	var fs_text := func() -> void:
		fs.text = ("[x]" if Settings.fullscreen else "[  ]") + "  Во весь экран"
	fs.set_pressed_no_signal(Settings.fullscreen)
	fs_text.call()
	fs.toggled.connect(func(on: bool) -> void:
		Settings.fullscreen = on
		Settings.apply_fullscreen()
		Settings.save()
		fs_text.call())
	box.add_child(fs)

	# Picture look (PostFx): click cycles the presets, F2 does the same in game.
	var look := Button.new()
	look.alignment = HORIZONTAL_ALIGNMENT_LEFT
	look.add_theme_font_override("font", _hand_font())
	look.add_theme_font_size_override("font_size", 26)
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
		look.add_theme_color_override(c, INK)
	look.add_theme_constant_override("outline_size", 0)
	for s in ["normal", "hover", "pressed", "hover_pressed", "focus"]:
		look.add_theme_stylebox_override(s, StyleBoxEmpty.new())
	look.text = "Картинка: " + PostFx.look_name(Settings.look) + "  >"
	look.pressed.connect(func() -> void:
		look.text = "Картинка: " + PostFx.cycle() + "  >")
	box.add_child(look)

	var sp := Control.new()
	sp.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(sp)
	box.add_child(_menu_button("ГОТОВО", func() -> void: _toggle_settings(page, box)))
	page.add_child(box)
	_settings_pages.append([page, box])
	return box


## Shows the settings box on the page (hiding its other content), or restores the content.
func _toggle_settings(page: VBoxContainer, box: VBoxContainer, force_off: bool = false) -> void:
	var on := not box.visible and not force_off
	for c in page.get_children():
		(c as Control).visible = (c == box) == on


func _ink_slider(lo: float, hi: float, step: float, value: float) -> HSlider:
	var s := HSlider.new()
	s.min_value = lo
	s.max_value = hi
	s.step = step
	s.value = value
	s.custom_minimum_size = Vector2(0, 28)
	var line := StyleBoxFlat.new()
	line.bg_color = Color(INK, 0.55)
	line.content_margin_top = 2
	line.content_margin_bottom = 2
	var fill := StyleBoxFlat.new()
	fill.bg_color = INK_RED
	fill.content_margin_top = 2
	fill.content_margin_bottom = 2
	s.add_theme_stylebox_override("slider", line)
	s.add_theme_stylebox_override("grabber_area", fill)
	s.add_theme_stylebox_override("grabber_area_highlight", fill)
	var dot := _ink_dot(18, INK)
	s.add_theme_icon_override("grabber", dot)
	s.add_theme_icon_override("grabber_highlight", _ink_dot(20, INK_RED))
	return s


func _ink_dot(d: int, c: Color) -> Texture2D:
	var img := Image.create(d, d, false, Image.FORMAT_RGBA8)
	var r := d * 0.5
	for y in d:
		for x in d:
			var dist := Vector2(x + 0.5 - r, y + 0.5 - r).length()
			var a := clampf(r - dist, 0.0, 1.0)
			img.set_pixel(x, y, Color(c, a))
	return ImageTexture.create_from_image(img)


func _build_diary() -> void:
	var bg := ColorRect.new()
	bg.color = Color(0, 0, 0, 0.55)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.visible = false
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.add_child(center)
	var parts := _make_book()
	center.add_child(parts[0])
	var left: VBoxContainer = parts[1]
	var right: VBoxContainer = parts[2]
	_diary_header = _hand_label("", 22, INK_RED)
	_diary_text = _hand_label("", 28)
	_diary_text.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_diary_right = _hand_label("", 28)
	_diary_right.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_diary_footer = _hand_label("", 18, Color(INK, 0.65))
	_diary_footer.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	left.add_child(_diary_header)
	left.add_child(_diary_text)
	right.add_child(_diary_right)
	right.add_child(_diary_footer)
	_root.add_child(bg)
	_diary = bg


## Shows a two-page spread: page_text on the left, right_text (next page) on the right.
func show_diary(header: String, page_text: String, page: int, pages: int, right_text: String = "") -> void:
	clear_subtitle()
	_diary_header.text = header
	_diary_text.text = page_text
	_diary_right.text = right_text
	var last := mini(page + 2, pages)
	var nums := "%d-%d" % [page + 1, last] if last > page + 1 else "%d" % [page + 1]
	_diary_footer.text = "стр. %s из %d    A/D: листать    Esc: закрыть" % [nums, pages]
	_diary.visible = true


func hide_diary() -> void:
	_diary.visible = false


func diary_open() -> bool:
	return _diary.visible

class_name DreamOverlay
extends CanvasLayer
## Sleep in the tent (design/CAMP_LOOP_3.md 2.1): black screen, one dream line in hand-written
## grey, a red shark sketch swelling in the dark, shark hum + heartbeat. Above the HUD.

const FONT := "res://assets/fonts/Caveat.ttf"
const SHARK := "res://assets/ui/shark_sketch.png"

var _black: ColorRect
var _shark: TextureRect
var _text: Label
var _hum: AudioStreamPlayer
var _heart: AudioStreamPlayer


func _ready() -> void:
	layer = 15
	_black = ColorRect.new()
	_black.color = Color(0, 0, 0, 0)
	_black.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_black.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_black)
	_shark = TextureRect.new()
	if ResourceLoader.exists(SHARK):
		_shark.texture = load(SHARK) as Texture2D
	_shark.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_shark.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_shark.set_anchors_preset(Control.PRESET_FULL_RECT)
	_shark.anchor_left = 0.15
	_shark.anchor_right = 0.85
	_shark.anchor_top = 0.1
	_shark.anchor_bottom = 0.75
	_shark.modulate = Color(0.75, 0.08, 0.06, 0.0)
	_shark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_shark)
	_text = Label.new()
	if ResourceLoader.exists(FONT):
		_text.add_theme_font_override("font", load(FONT) as Font)
	_text.add_theme_font_size_override("font_size", 40)
	_text.add_theme_color_override("font_color", Color(0.72, 0.72, 0.7))
	_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text.set_anchors_preset(Control.PRESET_FULL_RECT)
	_text.anchor_left = 0.15
	_text.anchor_right = 0.85
	_text.anchor_top = 0.7
	_text.anchor_bottom = 0.9
	_text.modulate.a = 0.0
	add_child(_text)
	_hum = AudioStreamPlayer.new()
	var breath := load("res://assets/audio/shark_breath.ogg") as AudioStreamOggVorbis
	breath.loop = true
	_hum.stream = breath  # the same monster breathing as in the cave
	_hum.volume_db = -60.0
	add_child(_hum)
	_heart = AudioStreamPlayer.new()
	# The user's recorded heartbeat (176 bpm) slowed to ~105 bpm: no synth in the dream.
	var heart := load("res://assets/audio/sanity/heartbeat.ogg") as AudioStreamOggVorbis
	heart.loop = true
	_heart.stream = heart
	_heart.pitch_scale = 0.6
	_heart.volume_db = -60.0
	add_child(_heart)
	visible = false


func fade_to_black(seconds: float) -> void:
	visible = true
	var tw := create_tween()
	tw.tween_property(_black, "color:a", 1.0, seconds)
	await tw.finished


## Starts the dream picture and sound. `dread` 0..1 scales the shark and the hum.
func dream(line: String, dread: float, seconds: float) -> void:
	_text.text = line
	_shark.pivot_offset = _shark.size * 0.5
	_shark.scale = Vector2.ONE
	var a := lerpf(0.1, 0.5, dread)
	var tw := create_tween().set_parallel(true)
	tw.tween_property(_text, "modulate:a", 1.0, 0.5)
	tw.tween_property(_shark, "scale", Vector2.ONE * 1.15, seconds)
	var sk := create_tween()
	sk.tween_property(_shark, "modulate:a", a, seconds * 0.5)
	sk.tween_property(_shark, "modulate:a", 0.0, seconds * 0.5)
	_hum.play(1.4)  # start on an inhale
	_heart.play()
	var hum_db := lerpf(-26.0, -10.0, dread)
	create_tween().tween_property(_hum, "volume_db", hum_db, seconds * 0.6)
	create_tween().tween_property(_heart, "volume_db", -10.0, 0.6)


## Ends the dream and fades the black away.
func wake(seconds: float) -> void:
	var tw := create_tween().set_parallel(true)
	tw.tween_property(_text, "modulate:a", 0.0, 0.3)
	tw.tween_property(_shark, "modulate:a", 0.0, 0.3)
	tw.tween_property(_hum, "volume_db", -60.0, 0.5)
	tw.tween_property(_heart, "volume_db", -60.0, 0.5)
	tw.tween_property(_black, "color:a", 0.0, seconds).set_delay(0.2)
	await tw.finished
	_hum.stop()
	_heart.stop()
	visible = false

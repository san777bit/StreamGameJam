class_name VoiceBank
extends Node
## Voice-over (ElevenLabs v4 via fal: professor "Bill", Dina "Jessica", Gena "Liam", narrator "Brian").
## Clips: res://assets/audio/voice/<id>.mp3, ids from data/voice_lines.json (tools/dump_voice_lines.gd).
## A line is found by speaker + text, so filtered or shortened scenes still get their clips.
## Radio voices (vanished friends) go through the "VoiceRadio" bus: band-pass + a little distortion.

const DIR := "res://assets/audio/voice/%s.mp3"
const LINES_JSON := "res://data/voice_lines.json"
const VOLUME_DB := 0.0
const BARK_DB := -4.0

static var _by_text: Dictionary = {}  # "speaker|text" -> id
static var _loaded := false

var _player: AudioStreamPlayer


static func _load() -> void:
	if _loaded:
		return
	_loaded = true
	if not FileAccess.file_exists(LINES_JSON):
		return
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(LINES_JSON))
	if data is Array:
		for e in data:
			_by_text["%d|%s" % [int(e["speaker"]), str(e["text"])]] = str(e["id"])


## The clip for a line, or null if it is not voiced.
static func stream_for(speaker: int, text: String) -> AudioStream:
	_load()
	var id: String = _by_text.get("%d|%s" % [speaker, text], "")
	return stream_by_id(id)


static func stream_by_id(id: String) -> AudioStream:
	if id.is_empty():
		return null
	var p := DIR % id
	return load(p) as AudioStream if ResourceLoader.exists(p) else null


func _ready() -> void:
	_ensure_radio_bus()
	_player = AudioStreamPlayer.new()
	_player.name = "Voice"
	_player.volume_db = VOLUME_DB
	add_child(_player)


static func _ensure_radio_bus() -> void:
	if AudioServer.get_bus_index("VoiceRadio") >= 0:
		return
	AudioServer.add_bus()
	var i := AudioServer.bus_count - 1
	AudioServer.set_bus_name(i, "VoiceRadio")
	AudioServer.set_bus_send(i, "Master")
	var bp := AudioEffectBandPassFilter.new()
	bp.cutoff_hz = 1600.0
	bp.resonance = 0.6
	AudioServer.add_bus_effect(i, bp)
	var dist := AudioEffectDistortion.new()
	dist.mode = AudioEffectDistortion.MODE_OVERDRIVE
	dist.drive = 0.35
	dist.post_gain = -4.0
	AudioServer.add_bus_effect(i, dist)


## Play a line (stops the previous one). Returns the clip length in seconds (0 if not voiced).
func say(speaker: int, text: String, radio: bool = false, bark: bool = false) -> float:
	var s := stream_for(speaker, text)
	return _play(s, radio, bark)


func say_id(id: String) -> float:
	return _play(stream_by_id(id), false, false)


func _play(s: AudioStream, radio: bool, bark: bool) -> float:
	_player.stop()
	if s == null:
		return 0.0
	_player.stream = s
	_player.bus = "VoiceRadio" if radio else "Master"
	_player.volume_db = (BARK_DB if bark else VOLUME_DB) + (3.0 if radio else 0.0)
	_player.play()
	return s.get_length()


func stop() -> void:
	_player.stop()


func playing() -> bool:
	return _player.playing


## Seconds left of the current clip.
func left() -> float:
	if not _player.playing or _player.stream == null:
		return 0.0
	return maxf(_player.stream.get_length() - _player.get_playback_position(), 0.0)

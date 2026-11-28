class_name Ambience
extends Node
## Background loops: forest by day, crickets at night (outside), cave room tone (inside).
## The cave tone is the quiet parts of the shark's breathing recording, so the shark's
## loud breaths (shark.gd) sound like the same cave getting closer.

const FOREST := "res://assets/audio/amb/forest_loop.ogg"
const NIGHT := "res://assets/audio/amb/night_loop.ogg"
const CAVE := "res://assets/audio/amb/cave_ambient.ogg"
const FOREST_DB := -6.0
const NIGHT_DB := -4.0
const CAVE_DB := -18.0  # user: too loud at -2; -18 so the shark's own breath stands out
const FADE_DB_PER_SEC := 40.0  # ~1.5 s from silence to full
const SILENT_DB := -60.0

## dB offset on the cave room tone, set by main.gd from the shark (the cave goes quiet).
var duck_db: float = 0.0
var _players: Dictionary = {}  # name -> AudioStreamPlayer
var _targets: Dictionary = {}  # name -> target volume_db (SILENT_DB = off)


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_add("forest", FOREST)
	_add("night", NIGHT)
	_add("cave", CAVE)
	_retarget()
	for k in _players:
		(_players[k] as AudioStreamPlayer).volume_db = _targets[k]
	GameState.location_changed.connect(func(_c: bool) -> void: _retarget())
	GameState.night_changed.connect(func(_n: bool) -> void: _retarget())


func _add(key: String, path: String) -> void:
	var s := load(path) as AudioStreamOggVorbis
	if s == null:
		push_warning("Ambience: missing " + path)
		return
	s.loop = true
	var p := AudioStreamPlayer.new()
	p.name = key.capitalize()
	p.stream = s
	p.volume_db = SILENT_DB
	add_child(p)
	_players[key] = p
	_targets[key] = SILENT_DB


func _retarget() -> void:
	var cave := GameState.in_cave
	_targets["forest"] = FOREST_DB if not cave and not GameState.night else SILENT_DB
	_targets["night"] = NIGHT_DB if not cave and GameState.night else SILENT_DB
	_targets["cave"] = CAVE_DB if cave else SILENT_DB


func _process(delta: float) -> void:
	for k in _players:
		var p := _players[k] as AudioStreamPlayer
		var t: float = _targets[k]
		if k == "cave" and t > SILENT_DB:
			t = maxf(t + duck_db, -48.0)
		p.volume_db = move_toward(p.volume_db, t, FADE_DB_PER_SEC * delta)
		var on := p.volume_db > SILENT_DB + 0.5
		if on and not p.playing:
			p.play(randf() * p.stream.get_length())  # random start so it never sounds the same
		elif not on and p.playing:
			p.stop()

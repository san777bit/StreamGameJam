class_name Sanity
extends Node
## Sanity 0..100 (design/SANITY.md). Drains in the cave (time, darkness, running, digging in the
## dark, seen visions, helmets), restores with light on a vision, teeth, washing, the jaw and the
## camp. Shown only through the body: vignette + desaturation overlay, heartbeat, heavy
## breathing and ringing in the ears. No text. At 0: a 4 s breakdown (one rescue per trip by a
## dynamo squeeze with the light on), then black and GameState.fail() (bag lost, as before).
##
## The user's own sounds replace the placeholders if these files exist:
const HEART_FILE := "res://assets/audio/sanity/heartbeat.ogg"
const TINNITUS_FILE := "res://assets/audio/sanity/tinnitus.ogg"
const BREATH_FILE := "res://assets/audio/sanity/breath_heavy.ogg"
const BREATH_FALLBACK := "res://assets/audio/breath_run.ogg"

const DRAIN_BASE := 0.12  # per s in the cave, x (1 + 0.4 d)
const DRAIN_DARK := 0.35  # replaces the base while dark (light off / charge < 10 for > 2 s)
const DRAIN_RUN := 0.25
const DRAIN_DIG_DARK := 0.30
## The radar's beeping frays the nerves: drain = RADAR_DRAIN x intensity^2 per s
## (far, slow beeps ~0; 5 m away ~0.25/s; locked on ~0.6/s). A tooth hunt of ~10 s costs
## ~3-5, the found tooth gives +4 back: roughly even if you are quick, a loss if you dawdle.
const DRAIN_RADAR := 0.6
const CAMP_REGEN := 3.0
const GAIN_TOOTH := 4.0
const GAIN_WASH := 5.0
const GAIN_DEPOSIT := 8.0
const GAIN_LIT := 3.0
const GAIN_BURST := 5.0
const GAIN_SQUEEZE_LOW := 1.5
const LOSS_HELMET := 12.0
const COLLAPSE_TIME := 4.0
const RESCUE_GAIN := 10.0
const BLACK_TIME := 1.5

var player: Player
var director: Node  # Hallucinations, told about the breakdown

var _dark_t: float = 0.0
var _collapse_t: float = -1.0
var _collapse_charge: float = 0.0
var _rescue_used: bool = false
var _black_t: float = -1.0
var _heart_spike: float = 0.0
var _ring_spike: float = 0.0
var _beat_t: float = 0.0
var _last_charge: float = 100.0
var _heart_real: bool = false

var _layer: CanvasLayer
var _rect: ColorRect
var _mat: ShaderMaterial
var _heart: AudioStreamPlayer
var _ring: AudioStreamPlayer
var _breath: AudioStreamPlayer


func _ready() -> void:
	_layer = CanvasLayer.new()
	_layer.layer = 6  # above PostFx (5), under the HUD (10)
	add_child(_layer)
	_rect = ColorRect.new()
	_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mat = ShaderMaterial.new()
	_mat.shader = load("res://shaders/sanity_overlay.gdshader") as Shader
	_rect.material = _mat
	_rect.visible = false
	_layer.add_child(_rect)
	_heart = _loop_player("Heart", HEART_FILE, Sfx.heartbeat())
	_heart_real = ResourceLoader.exists(HEART_FILE)
	_ring = _loop_player("Tinnitus", TINNITUS_FILE, Sfx.tinnitus())
	var breath: AudioStream = null
	if ResourceLoader.exists(BREATH_FILE):
		breath = load(BREATH_FILE)
	else:
		breath = load(BREATH_FALLBACK)
	_breath = _loop_player("HeavyBreath", "", breath)
	GameState.tooth_washed.connect(func() -> void: add(GAIN_WASH))
	GameState.teeth_changed.connect(func(_d: int) -> void: add(GAIN_DEPOSIT))
	GameState.location_changed.connect(func(c: bool) -> void:
		if c:
			_rescue_used = false
			_dark_t = 0.0)


func bind(p: Player) -> void:
	player = p
	player.tooth_extracted.connect(func() -> void: add(GAIN_TOOTH))


func _loop_player(node_name: String, file: String, fallback: AudioStream) -> AudioStreamPlayer:
	var s: AudioStream = fallback
	if file != "" and ResourceLoader.exists(file):
		s = load(file)
	if s is AudioStreamOggVorbis:
		(s as AudioStreamOggVorbis).loop = true
	var p := AudioStreamPlayer.new()
	p.name = node_name
	p.stream = s
	p.volume_db = -60.0
	add_child(p)
	return p


func value() -> float:
	return GameState.sanity


## 0: 100-70, 1: 70-40, 2: 40-15, 3: 15-0.
func tier() -> int:
	var s := GameState.sanity
	if s > 70.0:
		return 0
	if s > 40.0:
		return 1
	if s > 15.0:
		return 2
	return 3


func add(v: float) -> void:
	if _collapse_t >= 0.0 and v < 0.0:
		return
	GameState.sanity = clampf(GameState.sanity + v, 0.0, 100.0)


## A vision was seen (cost) or pushed away by light (gain): called by the director / main.
func vision_seen(cost: float) -> void:
	add(-cost)


func vision_lit(burst: bool) -> void:
	add(GAIN_BURST if burst else GAIN_LIT)


func helmet_found() -> void:
	add(-LOSS_HELMET)


func spike_heart(seconds: float) -> void:
	_heart_spike = maxf(_heart_spike, seconds)


func spike_ring(seconds: float) -> void:
	_ring_spike = maxf(_ring_spike, seconds)


func in_collapse() -> bool:
	return _collapse_t >= 0.0 or _black_t >= 0.0


## After a fail / respawn: clear the breakdown state and the black screen.
func clear_collapse() -> void:
	_collapse_t = -1.0
	_black_t = -1.0


func _process(delta: float) -> void:
	var playing := GameState.phase == GameState.Phase.PLAYING
	if playing and player != null:
		if GameState.in_cave:
			_drain(delta)
		else:
			var ceil := maxf(GameState.sanity_ceiling(), GameState.sanity)
			GameState.sanity = minf(GameState.sanity + CAMP_REGEN * delta, ceil)
		_breakdown(delta)
	_heart_spike = maxf(_heart_spike - delta, 0.0)
	_ring_spike = maxf(_ring_spike - delta, 0.0)
	_update_body(delta, playing and GameState.in_cave)


func _drain(delta: float) -> void:
	var d := float(GameState.friends_vanished)
	var dark := not player.light_on or player.charge < 10.0
	_dark_t = _dark_t + delta if dark else 0.0
	var rate := DRAIN_BASE
	if _dark_t > 2.0:
		rate = DRAIN_DARK
	rate *= 1.0 + 0.4 * d
	if player.is_sprinting or player.winded:
		rate += DRAIN_RUN
	if player.is_digging and dark:
		rate += DRAIN_DIG_DARK
	rate += DRAIN_RADAR * player.radar_intensity * player.radar_intensity
	add(-rate * delta)
	# Fighting the dark: a squeeze from a low charge calms a little.
	if player.charge - _last_charge >= 20.0 and _last_charge < 30.0:
		add(GAIN_SQUEEZE_LOW)
	_last_charge = player.charge


func _breakdown(delta: float) -> void:
	if _black_t >= 0.0:
		_black_t += delta
		if _black_t >= BLACK_TIME:
			_black_t = -1.0
			GameState.fail_reason = "sanity"
			GameState.fail()
		return
	if _collapse_t < 0.0:
		if GameState.in_cave and GameState.sanity <= 0.0:
			_collapse_t = 0.0
			_collapse_charge = player.charge
			if director != null and director.has_method("panic"):
				director.panic()
		return
	_collapse_t += delta
	# One rescue per trip: a squeeze with the light on pulls you back.
	if not _rescue_used and player.light_on and player.charge >= _collapse_charge + 20.0:
		_rescue_used = true
		_collapse_t = -1.0
		GameState.sanity = RESCUE_GAIN
		if director != null and director.has_method("calm"):
			director.calm()
		return
	_collapse_charge = minf(_collapse_charge, player.charge)
	if _collapse_t >= COLLAPSE_TIME:
		_collapse_t = -1.0
		_black_t = 0.0


## Body signals: heartbeat under 60, heavy breathing under 50, ringing under 35; overlay.
func _update_body(delta: float, active: bool) -> void:
	var s := GameState.sanity if active else 100.0
	var low := 1.0 - s / 100.0
	var collapse := _collapse_t >= 0.0
	var heart_k := clampf((60.0 - s) / 60.0, 0.0, 1.0)
	if _heart_spike > 0.0:
		heart_k = maxf(heart_k, 0.6)
	if collapse:
		heart_k = 1.0
	var breath_k := clampf((50.0 - s) / 50.0, 0.0, 1.0)
	var ring_k := clampf((35.0 - s) / 35.0, 0.0, 1.0)
	if _ring_spike > 0.0:
		ring_k = maxf(ring_k, 0.7)
	if collapse:
		ring_k = 1.0
	# The recorded heartbeat is already ~176 bpm: slowed to ~100 when uneasy, full speed in panic.
	# The synth fallback is ~70 bpm and speeds up instead.
	_set_loop(_heart, heart_k, -34.0, -6.0, delta)
	_heart.pitch_scale = lerpf(0.58, 1.0, heart_k) if _heart_real else lerpf(1.0, 1.7, heart_k)
	_set_loop(_breath, breath_k, -32.0, -8.0, delta)
	_breath.pitch_scale = lerpf(0.94, 1.02, breath_k)
	# Ringing: soft (tinnitus.ogg is pitched down to ~2.2 kHz, high partials cut, -30 dB RMS)
	# and it creeps in slowly instead of hitting the ears.
	_set_loop(_ring, ring_k, -40.0, -14.0, delta, 8.0)
	# Overlay: pulse on the heartbeat rhythm (~70 -> 120 bpm).
	_beat_t += delta * (2.93 * _heart.pitch_scale if _heart_real else lerpf(1.15, 2.0, heart_k))  # 176 bpm recording
	var pulse := pow(maxf(sin(_beat_t * TAU), 0.0), 6.0) * heart_k
	var vig := clampf(low * 1.1 - 0.15, 0.0, 1.0)
	var desat := clampf((40.0 - s) / 40.0, 0.0, 1.0) * 0.6
	var fringe := clampf((15.0 - s) / 15.0, 0.0, 1.0)
	var black := 0.0
	if collapse:
		vig = maxf(vig, 0.8 + 0.2 * _collapse_t / COLLAPSE_TIME)
	if _black_t >= 0.0:
		black = clampf(_black_t / 0.6, 0.0, 1.0)
		vig = 1.0
	_mat.set_shader_parameter("vignette", vig)
	_mat.set_shader_parameter("desat", desat)
	_mat.set_shader_parameter("pulse", pulse)
	_mat.set_shader_parameter("fringe", fringe)
	_mat.set_shader_parameter("black", black)
	_rect.visible = vig > 0.01 or black > 0.0 or desat > 0.01


func _set_loop(p: AudioStreamPlayer, k: float, min_db: float, max_db: float, delta: float, db_per_s: float = 30.0) -> void:
	var target := lerpf(min_db, max_db, k) if k > 0.01 else -60.0
	p.volume_db = move_toward(p.volume_db, target, db_per_s * delta)
	var on := p.volume_db > -59.0
	if on and not p.playing:
		p.play()
	elif not on and p.playing:
		p.stop()

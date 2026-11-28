class_name Player
extends CharacterBody3D
## First-person controller: movement, flashlight, digging, ground radar, camera flash.

signal dig_progress_changed(progress: float, active: bool)
signal radar_beeped
signal tooth_extracted
signal charge_changed(charge: float)
signal noise_made(position: Vector3, radius: float)

const WALK_SPEED := 3.5
const SPRINT_SPEED := 6.0
const GRAVITY := 20.0
const MOUSE_SENS := 0.0025
const DIG_TIME := 1.6  # hold LMB or E on a wall tooth (design/PROC_CAVE.md 2)
const DIG_RANGE := 2.4  # camera to the tooth
const RADAR_MAX := 14.0
const RADAR_MIN := 1.5
const FLASHLIGHT_GLB := "res://assets/props/flashlight_dynamo.glb"
const DRAIN_PER_SEC := 100.0 / 6.0  # like a real dynamo: full charge dies in ~6 s
const SQUEEZE_GAIN := 30.0  # one squeeze ~ 1.8 s of light
const SQUEEZE_INTERVAL := 0.25  # debounce: one press = one squeeze, no hold-repeat
const SQUEEZE_VOLUME_DB := -4.0
# Recorded single squeeze: dry take for outdoors, take with a long echo tail for the cave.
const SQUEEZE_SFX_OUTDOOR: AudioStream = preload("res://assets/audio/squeeze_outdoor.ogg")
const SQUEEZE_SFX_CAVE: AudioStream = preload("res://assets/audio/squeeze_cave.ogg")
const SQUEEZE_NOISE_RADIUS := 10.0
# Cave footsteps: 10 single steps cut raw from the user's recording (no denoise, one common gain).
const CAVE_STEP_SFX: Array[String] = [
	"res://assets/audio/steps/cave_step_01.ogg", "res://assets/audio/steps/cave_step_02.ogg",
	"res://assets/audio/steps/cave_step_03.ogg", "res://assets/audio/steps/cave_step_04.ogg",
	"res://assets/audio/steps/cave_step_05.ogg", "res://assets/audio/steps/cave_step_06.ogg",
	"res://assets/audio/steps/cave_step_07.ogg", "res://assets/audio/steps/cave_step_08.ogg",
	"res://assets/audio/steps/cave_step_09.ogg", "res://assets/audio/steps/cave_step_10.ogg",
]
# Outdoor footsteps: 10 single steps cut from "quick steps 3" (hubis000, freesound 316825).
const GRASS_STEP_SFX: Array[String] = [
	"res://assets/audio/steps/grass_step_01.ogg", "res://assets/audio/steps/grass_step_02.ogg",
	"res://assets/audio/steps/grass_step_03.ogg", "res://assets/audio/steps/grass_step_04.ogg",
	"res://assets/audio/steps/grass_step_05.ogg", "res://assets/audio/steps/grass_step_06.ogg",
	"res://assets/audio/steps/grass_step_07.ogg", "res://assets/audio/steps/grass_step_08.ogg",
	"res://assets/audio/steps/grass_step_09.ogg", "res://assets/audio/steps/grass_step_10.ogg",
]
const GRASS_STEP_VOLUME_DB := -10.0
# Radar = a real metal detector recording (fennelliott, freesound 426404): one 1318 Hz beep
# per tick, and its steady "on target" tone when the tooth is right under the player.
const RADAR_BEEP_SFX: AudioStream = preload("res://assets/audio/radar_beep.ogg")
const RADAR_LOCK_SFX := "res://assets/audio/radar_lock.ogg"
const RADAR_LOCK_DIST := 2.6
const RADAR_MIN_INTERVAL := 0.22  # the beep itself is ~0.45 s; faster than this smears
# Running out of breath (breathing: davidjohnson2019, freesound 798336, cleaned + looped).
const BREATH_SFX := "res://assets/audio/breath_run.ogg"
const SPRINT_TIME := 7.0          # full stamina -> 0 in 7 s of sprinting
const STAMINA_REGEN_STILL := 0.22  # per second standing (~4.5 s to full)
const STAMINA_REGEN_WALK := 0.12   # per second walking
const STAMINA_RECOVER := 0.4       # winded until stamina is back to this
const BREATH_START := 0.55         # breathing fades in below this stamina
const BREATH_QUIET_DB := -30.0
const BREATH_LOUD_DB := -6.0
const BREATH_NOISE_RADIUS := 6.0   # winded panting in the cave carries this far
const BREATH_NOISE_EVERY := 1.5
const STEP_STRIDE_WALK := 2.24  # 3.5 m/s -> a step every 0.64 s, the cadence of the recording
const STEP_STRIDE_SPRINT := 2.7  # 6 m/s -> every 0.45 s
const STEP_FIRST_AT := 1.4  # distance already "walked" when starting to move, so the first step comes quickly
const STEP_VOLUME_DB := -8.0
const VIEWMODEL_POS := Vector3(0.19, -0.12, -0.40)
const VIEWMODEL_ROT := Vector3.ZERO  # held straight, lens forward, no tilt
const VIEWMODEL_SCALE := 1.6

@onready var head: Node3D = $Head
@onready var camera: Camera3D = $Head/Camera3D
@onready var beep_player: AudioStreamPlayer = $BeepPlayer
@onready var squeeze_player: AudioStreamPlayer = $SqueezePlayer

var is_sprinting: bool = false
var is_digging: bool = false
var dig_tool: String = ""  # item needed by the dig target under the cursor ("" = none)
var dig_progress: float = 0.0  # 0..1
var tools: ToolViewmodel
## Light burst: a sharp jump of the dynamo light (the charge rises by >= BURST_RISE within
## BURST_WINDOW s, i.e. one hard R squeeze or switching the light on) that ends in the high range
## (>= BURST_HIGH) scares the shark if it is in the beam.
const BURST_RISE := 25.0
const BURST_HIGH := 60.0
const BURST_WINDOW := 0.5
const BURST_COOLDOWN := 2.0
signal light_burst(origin: Vector3, dir: Vector3)
var _charge_hist: Array[Vector2] = []  # (time, charge)
var _burst_cd: float = 0.0
var _burst_glow: float = 0.0
var beep_count: int = 0
var charge: float = 100.0
var light_on: bool = true
var flashlight: SpotLight3D
## 0..1 set by main.gd from the shark: the light stutters when it is near.
var interference: float = 0.0
## Beam reach multiplier (hallucination "beam_dim").
var beam_mult: float = 1.0
var viewmodel: Node3D
var squeeze_anim: AnimationPlayer
var squeeze_count: int = 0

var _lens_mat: StandardMaterial3D
var _glow_mat: StandardMaterial3D
var _model: Node3D
var _lever: MeshInstance3D
var _kick: float = 0.0
var _look_lag: Vector2 = Vector2.ZERO
var _dying_t: float = 0.0
var _was_alive: bool = true
var _last_squeeze: float = -10.0
var _bob_t: float = 0.0

var step_player: AudioStreamPlayer
var dig_player: AudioStreamPlayer
var chime_player: AudioStreamPlayer
var step_count: int = 0  # cave steps only (autotest checks there are none outdoors)
var grass_step_count: int = 0
## Stamina 0..1: sprint drains it, rest refills it. At 0 the player is winded: no sprint
## until STAMINA_RECOVER, and heavy breathing that the shark can hear in the cave.
var stamina: float = 1.0
var winded: bool = false
var breath_player: AudioStreamPlayer
var _breath_noise_t: float = 0.0
var grass_step_player: AudioStreamPlayer
var radar_lock_player: AudioStreamPlayer
var _step_dist: float = STEP_FIRST_AT

var _dig_t: float = 0.0
var _radar_timer: float = 0.0
## 0..1 how urgent the radar sounds (0 = silent / far, 1 = locked on). Sanity reads it.
var radar_intensity: float = 0.0
var _pitch: float = 0.0


func _ready() -> void:
	add_to_group("player")
	beep_player.stream = RADAR_BEEP_SFX
	beep_player.volume_db = -10.0
	beep_player.max_polyphony = 1  # a new beep cuts the previous tail
	radar_lock_player = AudioStreamPlayer.new()
	radar_lock_player.name = "RadarLock"
	var lock := load(RADAR_LOCK_SFX) as AudioStreamOggVorbis
	lock.loop = true
	radar_lock_player.stream = lock
	radar_lock_player.volume_db = -12.0
	add_child(radar_lock_player)
	breath_player = AudioStreamPlayer.new()
	breath_player.name = "BreathPlayer"
	var br := load(BREATH_SFX) as AudioStreamOggVorbis
	br.loop = true
	breath_player.stream = br
	breath_player.volume_db = -80.0
	add_child(breath_player)
	grass_step_player = AudioStreamPlayer.new()
	grass_step_player.name = "GrassStepPlayer"
	grass_step_player.stream = _make_randomizer(GRASS_STEP_SFX, 1.05)
	grass_step_player.max_polyphony = 2
	add_child(grass_step_player)
	camera.current = true
	squeeze_player.volume_db = SQUEEZE_VOLUME_DB
	step_player = AudioStreamPlayer.new()
	step_player.name = "StepPlayer"
	step_player.stream = _make_step_stream()
	step_player.max_polyphony = 2  # the echo tail of one step may overlap the next
	add_child(step_player)
	dig_player = AudioStreamPlayer.new()
	dig_player.name = "DigPlayer"
	dig_player.stream = Sfx.dig_scrape()
	dig_player.volume_db = -10.0
	add_child(dig_player)
	chime_player = AudioStreamPlayer.new()
	chime_player.name = "ChimePlayer"
	chime_player.stream = Sfx.chime()
	chime_player.volume_db = -6.0
	add_child(chime_player)
	_build_viewmodel()
	_update_light()
	GameState.location_changed.connect(_on_location_changed)


func teleport_to(pos: Vector3, yaw: float = 0.0) -> void:
	global_position = pos
	velocity = Vector3.ZERO
	rotation.y = yaw
	_pitch = 0.0
	head.rotation.x = 0.0
	_reset_dig()
	_step_dist = STEP_FIRST_AT
	stamina = 1.0
	winded = false


func _update_stamina(delta: float, playing: bool, moving: bool) -> void:
	if is_sprinting:
		stamina = maxf(stamina - delta / SPRINT_TIME, 0.0)
		if stamina <= 0.0:
			winded = true
			is_sprinting = false
	else:
		stamina = minf(stamina + delta * (STAMINA_REGEN_WALK if moving else STAMINA_REGEN_STILL), 1.0)
		if winded and stamina >= STAMINA_RECOVER:
			winded = false
	# Breathing: silent above BREATH_START, loudest at 0 / while winded. Fades, never cuts.
	var need := clampf((BREATH_START - stamina) / BREATH_START, 0.0, 1.0)
	if winded:
		need = maxf(need, 0.6)
	if not playing:
		need = 0.0
	var target := lerpf(BREATH_QUIET_DB, BREATH_LOUD_DB, need) if need > 0.0 else -80.0
	breath_player.volume_db = move_toward(breath_player.volume_db, target, 30.0 * delta)
	if breath_player.volume_db > -60.0:
		if not breath_player.playing:
			breath_player.play(randf() * 9.0)
		breath_player.pitch_scale = lerpf(0.95, 1.08, need)
	elif breath_player.playing:
		breath_player.stop()
	# Winded panting gives the player away to the shark nearby.
	_breath_noise_t -= delta
	if winded and playing and GameState.in_cave and _breath_noise_t <= 0.0:
		noise_made.emit(global_position, BREATH_NOISE_RADIUS)
		_breath_noise_t = BREATH_NOISE_EVERY


## Footsteps in the cave: one random single-step sample per stride, triggered by distance
## walked on the floor. Separate one-shots (no loop) so there are no audible seams.
func _update_steps(before: Vector3, was_on_floor: bool) -> void:
	var playing := GameState.phase == GameState.Phase.PLAYING
	var moved := Vector2(global_position.x - before.x, global_position.z - before.z).length()
	if not playing:
		_step_dist = STEP_FIRST_AT
		return
	if is_on_floor() and not was_on_floor and velocity.y < -4.0:
		_play_step(2.0)  # landing
		_step_dist = 0.0
		return
	if not is_on_floor():
		return
	if moved < 0.0005:
		_step_dist = STEP_FIRST_AT  # standing still: the next move starts with a step soon
		return
	_step_dist += moved
	var stride := STEP_STRIDE_SPRINT if is_sprinting else STEP_STRIDE_WALK
	if _step_dist >= stride:
		_step_dist -= stride
		_play_step(1.5 if is_sprinting else 0.0)


func _play_step(extra_db: float) -> void:
	if not GameState.in_cave:
		grass_step_player.volume_db = GRASS_STEP_VOLUME_DB + extra_db
		grass_step_player.play()
		grass_step_count += 1
		return
	step_player.volume_db = STEP_VOLUME_DB + extra_db
	step_player.play()
	step_count += 1


func _make_step_stream() -> AudioStreamRandomizer:
	return _make_randomizer(CAVE_STEP_SFX, 1.02)  # small pitch spread keeps the recording's character


func _make_randomizer(paths: Array[String], pitch: float) -> AudioStreamRandomizer:
	var r := AudioStreamRandomizer.new()
	r.playback_mode = AudioStreamRandomizer.PLAYBACK_RANDOM_NO_REPEATS
	r.random_pitch = pitch
	r.random_volume_offset_db = 1.0
	var i := 0
	for path in paths:
		r.add_stream(i, load(path))
		i += 1
	return r


func _unhandled_input(event: InputEvent) -> void:
	if GameState.phase != GameState.Phase.PLAYING:
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var motion := event as InputEventMouseMotion
		rotation.y -= motion.relative.x * Settings.look_sens()
		_pitch = clampf(_pitch - motion.relative.y * Settings.look_sens(), -1.5, 1.5)
		_look_lag += Vector2(motion.relative.x, motion.relative.y) * 0.0004
		_look_lag = _look_lag.limit_length(0.12)
		head.rotation.x = _pitch
	elif event.is_action_pressed("flashlight"):
		light_on = not light_on
		_update_light()
	elif event.is_action_pressed("squeeze"):  # echo (key repeat) is ignored by default
		squeeze()
	elif tools != null and event is InputEventKey and event.pressed and not event.echo:
		var key := (event as InputEventKey).physical_keycode
		if key == KEY_1:
			tools.select_slot(0)
		elif key == KEY_2:
			tools.select_slot(1)
	elif tools != null and event is InputEventMouseButton and event.pressed:
		var mb := (event as InputEventMouseButton).button_index
		if mb == MOUSE_BUTTON_WHEEL_UP:
			tools.cycle(-1)
		elif mb == MOUSE_BUTTON_WHEEL_DOWN:
			tools.cycle(1)


func _physics_process(delta: float) -> void:
	if GameState.phase == GameState.Phase.MENU:
		radar_lock_player.stop()
		breath_player.stop()
		return
	var playing := GameState.phase == GameState.Phase.PLAYING
	_update_flashlight(delta)
	var input := Vector2.ZERO
	if playing:
		input = Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var dir := (transform.basis * Vector3(input.x, 0.0, input.y)).normalized()
	is_sprinting = playing and Input.is_action_pressed("sprint") and input.length() > 0.1 and not winded
	_update_stamina(delta, playing, input.length() > 0.1)
	var speed := SPRINT_SPEED if is_sprinting else WALK_SPEED
	velocity.x = dir.x * speed
	velocity.z = dir.z * speed
	if is_on_floor():
		velocity.y = -0.5
	else:
		velocity.y -= GRAVITY * delta
	var was_on_floor := is_on_floor()
	var before := global_position
	move_and_slide()
	_update_steps(before, was_on_floor)
	_update_radar(delta)  # also stops the lock tone outside / on fail / in cutscenes
	if not playing:
		_reset_dig()
		return
	if GameState.in_cave:
		_update_dig(delta)
	else:
		_reset_dig()


func _spots() -> Array[Node]:
	return get_tree().get_nodes_in_group("dig_spots")


func _update_dig(delta: float) -> void:
	if not (Input.is_action_pressed("use_item") or Input.is_action_pressed("interact")):
		_reset_dig()
		return
	var target := dig_target()
	if target == null:
		_reset_dig()
		return
	if GameState.bag_full():
		GameState.hint_requested.emit("Сумка полна: отнеси находки в лагерь")
		_reset_dig()
		return
	dig_tool = ""
	if not is_digging:
		dig_player.play()
	is_digging = true
	_dig_t += delta
	dig_progress = clampf(_dig_t / DIG_TIME, 0.0, 1.0)
	dig_progress_changed.emit(_dig_t / DIG_TIME, true)
	if _dig_t >= DIG_TIME:
		target.extract()
		tooth_extracted.emit()
		chime_player.play()
		# Every find is a lump of raw rock with a tooth inside: washed out at the camp table.
		GameState.add_sample(target.spot_id)
		_reset_dig()


## The wall tooth in reach and roughly in front of the camera, or null.
func dig_target() -> DigSpot:
	var best: DigSpot = null
	var best_d := DIG_RANGE
	var fwd := -camera.global_basis.z
	for n in _spots():
		var s := n as DigSpot
		if s.extracted:
			continue
		var to := s.global_position - camera.global_position
		var d := to.length()
		if d < best_d and (d < 1.0 or rad_to_deg(fwd.angle_to(to)) < 50.0):
			best_d = d
			best = s
	return best


## Distance the radar reads: nearest tooth in this block or up to two graph steps away
## (it does not hear through rock into an unrelated tunnel). INF if none.
func radar_distance() -> float:
	var cave := get_tree().get_first_node_in_group("cave") as CaveBuilder
	var here := cave.block_at(global_position) if cave != null else -1
	var d := INF
	for n in _spots():
		var s := n as DigSpot
		if s.extracted:
			continue
		if cave != null and not cave.radar_hears(here, s.block):
			continue
		d = minf(d, s.global_position.distance_to(global_position))
	return d


## Light burst detection: remembers the last BURST_WINDOW s of charge; a jump from the low
## range into the high one (squeezing the dynamo hard) fires light_burst once per cooldown.
func _check_burst(delta: float) -> void:
	_burst_cd = maxf(_burst_cd - delta, 0.0)
	_burst_glow = maxf(_burst_glow - delta * 3.0, 0.0)
	var now := Time.get_ticks_msec() / 1000.0
	var c := charge if light_on else 0.0
	_charge_hist.append(Vector2(now, c))
	while not _charge_hist.is_empty() and now - _charge_hist[0].x > BURST_WINDOW:
		_charge_hist.pop_front()
	if _burst_cd > 0.0 or c < BURST_HIGH or not GameState.in_cave:
		return
	var low := INF
	for h in _charge_hist:
		low = minf(low, h.y)
	if c - low >= BURST_RISE:
		_burst_cd = BURST_COOLDOWN
		_burst_glow = 1.0
		_charge_hist.clear()
		light_burst.emit(camera.global_position, -camera.global_basis.z)


func _reset_dig() -> void:
	if is_digging or _dig_t > 0.0:
		dig_progress_changed.emit(0.0, false)
	if dig_player != null and dig_player.playing:
		dig_player.stop()
	is_digging = false
	_dig_t = 0.0
	dig_tool = ""
	dig_progress = 0.0


func _update_radar(delta: float) -> void:
	var on := GameState.has_item("radar") and GameState.in_cave and GameState.phase == GameState.Phase.PLAYING
	var d := radar_distance() if on else INF
	# Right on top of a tooth: the detector's steady tone instead of beeps.
	var locked := on and d < RADAR_LOCK_DIST
	if locked and not radar_lock_player.playing:
		beep_player.stop()
		radar_lock_player.play()
	elif not locked and radar_lock_player.playing:
		radar_lock_player.stop()
	radar_intensity = 0.0 if (not on or d > RADAR_MAX) else 1.0 - clampf((d - RADAR_MIN) / (RADAR_MAX - RADAR_MIN), 0.0, 1.0)
	if not on or d > RADAR_MAX:
		_radar_timer = 0.0
		return
	var interval := lerpf(RADAR_MIN_INTERVAL, 1.3, clampf((d - RADAR_MIN) / (RADAR_MAX - RADAR_MIN), 0.0, 1.0))
	_radar_timer -= delta
	if _radar_timer <= 0.0:
		if not locked:
			beep_player.play()
		beep_count += 1
		radar_beeped.emit()  # the viewmodel ring keeps pulsing while locked
		_radar_timer = interval


func _on_location_changed(in_cave: bool) -> void:
	if in_cave:
		charge = 100.0
		_was_alive = true
		charge_changed.emit(charge)


func squeeze() -> bool:
	var now := Time.get_ticks_msec() / 1000.0
	if now - _last_squeeze < SQUEEZE_INTERVAL:
		return false
	_last_squeeze = now
	squeeze_count += 1
	charge = minf(charge + SQUEEZE_GAIN, 100.0)
	if charge > 0.0:
		_was_alive = true
		_dying_t = 0.0
	if squeeze_anim:
		squeeze_anim.stop()
		squeeze_anim.play("squeeze")
	_kick = 1.0
	_play_squeeze_sfx()
	noise_made.emit(global_position, SQUEEZE_NOISE_RADIUS)
	charge_changed.emit(charge)
	_update_light()
	return true


## One squeeze sound per press; the take depends on where the player is.
func _play_squeeze_sfx() -> void:
	squeeze_player.stream = SQUEEZE_SFX_CAVE if GameState.in_cave else SQUEEZE_SFX_OUTDOOR
	squeeze_player.play()

func _update_flashlight(delta: float) -> void:
	# The dynamo only drains in the cave (the lobby is lit by the campfire).
	if GameState.phase == GameState.Phase.PLAYING and GameState.in_cave and light_on and charge > 0.0:
		charge = maxf(charge - DRAIN_PER_SEC * delta, 0.0)
		charge_changed.emit(charge)
		if charge <= 0.0 and _was_alive:
			_was_alive = false
			_dying_t = 0.7  # short dying flicker, then off
	_dying_t = maxf(_dying_t - delta, 0.0)
	_check_burst(delta)
	_update_light()
	_update_viewmodel(delta)


func _update_viewmodel(delta: float) -> void:
	if viewmodel == null:
		return
	var speed := Vector2(velocity.x, velocity.z).length()
	var amp := clampf(speed / WALK_SPEED, 0.0, 1.0)
	var sprint := 1.6 if is_sprinting else 1.0
	_bob_t += delta * (5.0 + speed * 1.4)
	var t := Time.get_ticks_msec() / 1000.0
	_kick = maxf(_kick - delta * 7.0, 0.0)
	_look_lag = _look_lag.move_toward(Vector2.ZERO, delta * 0.5)
	var bob := Vector3(sin(_bob_t * 0.5) * 0.012, -absf(sin(_bob_t * 0.5)) * 0.016, 0.0) * amp * sprint
	var breathe := Vector3(0.0, sin(t * 1.6) * 0.0025, sin(t * 0.9) * 0.0015)
	var k := _kick * _kick
	var pump := Vector3(-0.01, -0.035, 0.05) * k
	viewmodel.position = VIEWMODEL_POS + bob + breathe + pump
	viewmodel.rotation = Vector3(
		-_look_lag.y + k * 0.12 + amp * sprint * sin(_bob_t * 0.5) * 0.02,
		-_look_lag.x,
		k * 0.2)


func _update_light() -> void:
	if flashlight == null:
		return
	var c := charge / 100.0
	var on := light_on and (charge > 0.0 or _dying_t > 0.0)
	var energy := lerpf(0.3, 4.0, c)
	if on and charge <= 0.0:
		on = randf() < 0.5  # dying flicker
		energy = 1.0
	elif on and charge < 20.0 and randf() < 0.4:
		energy *= randf_range(0.1, 0.8)
	if on and interference > 0.0 and randf() < interference * 0.45:
		energy *= randf_range(0.05, 0.6)
		if interference > 0.85 and randf() < 0.2:
			on = false  # a blink
	if on and _burst_glow > 0.0:
		energy *= 1.0 + _burst_glow  # the burst flares the beam for a moment
	flashlight.visible = on
	flashlight.light_energy = energy
	flashlight.spot_range = lerpf(4.0, 30.0, c) * beam_mult
	if _glow_mat:
		_glow_mat.albedo_color.a = (0.25 + 0.6 * c) if on else 0.0
	if _lens_mat:
		_lens_mat.emission_energy_multiplier = (0.3 + 2.0 * c) if on else 0.0


func _build_viewmodel() -> void:
	viewmodel = Node3D.new()
	viewmodel.name = "Viewmodel"
	camera.add_child(viewmodel)
	viewmodel.position = VIEWMODEL_POS
	_model = (load(FLASHLIGHT_GLB) as PackedScene).instantiate() as Node3D
	viewmodel.add_child(_model)
	_model.rotation_degrees = VIEWMODEL_ROT
	_model.scale = Vector3.ONE * VIEWMODEL_SCALE
	squeeze_anim = _model.find_child("AnimationPlayer", true, false) as AnimationPlayer
	var body := _model.find_child("flashlight_body", true, false) as MeshInstance3D
	_lever = _model.find_child("flashlight_lever", true, false) as MeshInstance3D
	var lens := _model.find_child("flashlight_lens", true, false) as MeshInstance3D
	body.material_override = _plastic(Color(0.22, 0.27, 0.18), 0.8)
	_lever.material_override = _plastic(Color(0.75, 0.75, 0.7), 0.4)
	_lens_mat = StandardMaterial3D.new()
	_lens_mat.albedo_color = Color(1.0, 0.85, 0.5)
	_lens_mat.emission_enabled = true
	_lens_mat.emission = Color(1.0, 0.8, 0.4)
	_lens_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	lens.material_override = _lens_mat
	flashlight = SpotLight3D.new()
	flashlight.name = "Flashlight"
	flashlight.spot_angle = 35.0
	flashlight.spot_angle_attenuation = 0.7
	flashlight.light_color = Color(1.0, 0.92, 0.74)
	flashlight.light_energy = 4.0
	flashlight.spot_range = 30.0
	flashlight.position = Vector3(0.0, 0.0, -0.01)
	lens.add_child(flashlight)  # spot points along local -Z, same as the lens
	# Soft additive glow in front of the lens so the light source reads from behind.
	_glow_mat = StandardMaterial3D.new()
	_glow_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_glow_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_glow_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_glow_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	_glow_mat.albedo_color = Color(1.0, 0.85, 0.5, 0.8)
	_glow_mat.albedo_texture = _make_glow_texture()
	var glow := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(0.09, 0.09)
	glow.mesh = quad
	glow.material_override = _glow_mat
	glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	glow.position = Vector3(0.0, 0.0, -0.012)
	lens.add_child(glow)
	tools = ToolViewmodel.new()
	tools.name = "ToolViewmodel"
	camera.add_child(tools)
	tools.setup(self)


func _make_glow_texture() -> GradientTexture2D:
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(1.0, 0.5)
	t.width = 64
	t.height = 64
	return t


func _plastic(color: Color, rough: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = rough
	m.emission_enabled = true  # faint self-light so the viewmodel is readable in a dark cave
	m.emission = color
	m.emission_energy_multiplier = 0.3
	return m

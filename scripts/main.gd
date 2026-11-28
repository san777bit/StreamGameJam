extends Node3D
## Assembles the world (lobby + cave), player, shark and HUD, and wires gameplay events.

const PLAYER_SCENE := "res://scenes/player.tscn"
const HELMET_NAMES: Array[String] = ["Красная", "Жёлтая", "Синяя"]
const HELMET_FIND_DIST := 3.5
const ENDING_TIME := 8.0
const LIGHT_SCARE_RANGE := 15.0
const LIGHT_SCARE_ANGLE := 25.0  # the beam is 35 deg wide; a little slack
const LIGHT_SCARE_TIME := 3.0

var lobby: Lobby
var cave: CaveBuilder
var player: Player
var shark: Shark
var hud: HUD
var camp: CampLife
var vn: VnDialogue
var stage: Stage
var intro: Intro
var ending: Ending
var near: String = ""  # "", "equip", "jaw"

var _env: Environment
var _moon: DirectionalLight3D
var _tp_cooldown: float = 0.0
var _radio: AudioStreamPlayer
var _boom: AudioStreamPlayer
var _amb: Ambience
var sanity: Sanity
var halluc: Hallucinations


func _ready() -> void:
	_build_environment()
	lobby = Lobby.new()
	lobby.name = "Lobby"
	add_child(lobby)
	lobby.build()

	cave = CaveBuilder.new()
	cave.name = "Cave"
	add_child(cave)
	cave.build(GameState.friends_vanished, GameState.cave_seed)

	player = (load(PLAYER_SCENE) as PackedScene).instantiate() as Player
	add_child(player)
	player.teleport_to(lobby.spawn_pos, lobby.spawn_yaw)

	shark = Shark.new()
	shark.name = "GhostShark"
	add_child(shark)
	shark.setup_cave(cave, player)

	var post := PostFx.new()
	post.name = "PostFx"
	add_child(post)
	hud = HUD.new()
	add_child(hud)
	hud.bind_player(player)
	hud.map_view.player = player
	hud.map_view.setup(cave)

	camp = CampLife.new()
	camp.name = "CampLife"
	add_child(camp)
	camp.setup(lobby, hud, player)
	camp.vanish_cb = _apply_vanishes
	# Visual-novel layer + camera director for staged dialogue (fire, jaw, mornings, intro, ending).
	vn = VnDialogue.new()
	vn.name = "VnDialogue"
	add_child(vn)
	var voice := VoiceBank.new()
	voice.name = "VoiceBank"
	add_child(voice)
	vn.voice = voice
	camp.voice = voice
	stage = Stage.new()
	stage.name = "Stage"
	add_child(stage)
	stage.setup(lobby, player, camp, vn)
	camp.stage = stage
	intro = Intro.new()
	intro.name = "Intro"
	add_child(intro)
	intro.setup(self, lobby, camp, vn, player)
	ending = Ending.new()
	ending.name = "Ending"
	add_child(ending)

	lobby.cave_enter_area.body_entered.connect(_on_cave_enter)
	_connect_cave_exit()
	for pair in [[lobby.equip_area, "equip"], [lobby.jaw_area, "jaw"]]:
		var area: Area3D = pair[0]
		area.body_entered.connect(_on_table_entered.bind(str(pair[1])))
		area.body_exited.connect(_on_table_exited.bind(str(pair[1])))

	_radio = AudioStreamPlayer.new()
	_radio.name = "RadioStatic"
	_radio.stream = Sfx.radio_static()
	_radio.volume_db = -6.0
	add_child(_radio)
	_boom = AudioStreamPlayer.new()
	_boom.name = "EndingBoom"
	_boom.stream = Sfx.boom()
	add_child(_boom)
	_amb = Ambience.new()
	_amb.name = "Ambience"
	add_child(_amb)

	# No hunter any more (design/SANITY.md): the shark is only a vision; sanity 0 = fail.
	sanity = Sanity.new()
	sanity.name = "Sanity"
	add_child(sanity)
	sanity.bind(player)
	halluc = Hallucinations.new()
	halluc.name = "Hallucinations"
	add_child(halluc)
	halluc.bind(player, shark, sanity)
	sanity.director = halluc
	GameState.teeth_lost.connect(_on_teeth_lost)
	GameState.game_won.connect(_play_ending)
	player.noise_made.connect(shark.hear_noise)
	player.light_burst.connect(_on_light_burst)
	GameState.location_changed.connect(_on_location_changed)
	GameState.phase_changed.connect(_on_phase_changed)
	GameState.teeth_changed.connect(lobby.set_jaw_teeth)
	hud.start_pressed.connect(_on_start_pressed)
	hud.continue_pressed.connect(_on_continue_pressed)
	hud.new_game_pressed.connect(_on_new_game_pressed)
	camp.autosave_point.connect(save_game)
	hud.resume_pressed.connect(func() -> void: GameState.set_phase(GameState.Phase.PLAYING))
	hud.respawn_pressed.connect(_respawn)
	hud.restart_pressed.connect(_restart)
	lobby.set_jaw_teeth(GameState.deposited)
	_set_env(GameState.in_cave)
	GameState.night_changed.connect(func(_n: bool) -> void: _set_env(GameState.in_cave))

	if GameState.skip_menu:
		GameState.skip_menu = false
		GameState.set_phase(GameState.Phase.PLAYING)
	_on_phase_changed(GameState.phase)

	var args := OS.get_cmdline_args() + OS.get_cmdline_user_args()
	# Debug runs never touch the player's save (autotest switches to its own file).
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--") and a != "--autotest":
			SaveGame.enabled = false
	for mode in ["diag", "shots", "uishots", "jaw", "sky", "looks", "loop", "wash", "cave"]:
		if ("--" + mode) in args:
			var d := DebugShots.new()
			add_child(d)
			d.run(self, mode)
	for a: String in args:
		if a == "--shark" or a.begins_with("--shark="):
			_debug_shark_start.call_deferred(maxi(0, int(a.get_slice("=", 1))) if "=" in a else 0)
		elif a.begins_with("--sanity="):
			GameState.sanity = clampf(float(a.get_slice("=", 1)), 0.0, 100.0)
	var web_perf := OS.has_feature("web") and str(JavaScriptBridge.eval("location.search")).contains("perf")
	if "--perf" in args or web_perf:
		var pp := PerfProbe.new()
		add_child(pp)
		pp.run(self)
	if OS.has_feature("web") and str(JavaScriptBridge.eval("location.search")).contains("savetest"):
		SaveGame.web_selftest()
	if "--ending" in args:
		_debug_ending.call_deferred()
	if "--intro" in args:
		intro.shots = true
		GameState.intro_seen = true
		intro.play.call_deferred()
	if "--autotest" in args:
		var t := Autotest.new()
		t.name = "Autotest"
		add_child(t)
		t.run(self)


func _build_environment() -> void:
	_env = Environment.new()
	_env.background_mode = Environment.BG_COLOR
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	var we := WorldEnvironment.new()
	we.environment = _env
	add_child(we)
	_moon = DirectionalLight3D.new()
	_moon.name = "SunMoon"
	add_child(_moon)


## Start button: the intro plays once per launch (a restart reloads the scene with skip_menu).
func _on_start_pressed() -> void:
	# Only our own debug flags (after "--") skip the intro. The editor (F5) adds engine flags such as
	# --remote-debug to get_cmdline_args(), so those must not count.
	var debug := false
	for a in OS.get_cmdline_user_args():
		if str(a).begins_with("--") and str(a) != "--intro":
			debug = true
	if not GameState.intro_seen and not debug:
		GameState.intro_seen = true
		await intro.play()
		return
	GameState.set_phase(GameState.Phase.PLAYING)


## Main menu "Продолжить": load the autosave in place (the world is fresh in the menu).
func _on_continue_pressed() -> void:
	var data := SaveGame.read()
	if data.is_empty() or not load_game(data):
		_on_start_pressed()
		return
	GameState.set_phase(GameState.Phase.PLAYING)


## Main menu "Новая игра": the old save is gone, the drive to the camp plays again.
func _on_new_game_pressed() -> void:
	SaveGame.clear()
	GameState.intro_seen = false
	_on_start_pressed()


## Autosave at a calm camp moment (CampLife.autosave_point). Never in the cave or the ending.
func save_game() -> bool:
	if GameState.in_cave or GameState.phase in [GameState.Phase.ENDING, GameState.Phase.WON, GameState.Phase.DEAD, GameState.Phase.MENU]:
		return false
	var extracted: Array[String] = []
	for s in cave.dig_spots:
		if s.extracted:
			extracted.append(s.spot_id)
	var helmets_here: Array[int] = []
	for n in get_tree().get_nodes_in_group("helmets"):
		if cave.is_ancestor_of(n) and not (n as Node).is_queued_for_deletion():
			helmets_here.append(int(n.get_meta("friend", 0)))
	var found: Array[int] = []
	for k in cave.helmet_found:
		if cave.helmet_found[k]:
			found.append(int(k))
	return SaveGame.write({
		"cave": {
			"stage": cave.stage,
			"seed": cave.run_seed,
			"teeth": [cave.teeth_count.x, cave.teeth_count.y],
			"extracted": extracted,
			"helmets_found": found,
			"helmets_here": helmets_here,
		},
		"camp": camp.save_data(),
	})


## Restores a save into the running world: GameState, missing friends, the same cave with the
## same teeth (broken ones stay broken) and helmets, the jaw, camp scenes. Player at his tent.
func load_game(data: Dictionary) -> bool:
	if not data.get("state") is Dictionary:
		return false
	SaveGame.apply_state(data["state"])
	for i in GameState.friends_vanished:
		lobby.vanish_friend(i)
	var cv: Dictionary = data.get("cave", {}) if data.get("cave") is Dictionary else {}
	var found := SaveGame.ints(cv.get("helmets_found", []))
	var here := SaveGame.ints(cv.get("helmets_here", []))
	# Helmets found in an earlier cave are not laid again; the ones in this cave are, marked found.
	cave.helmet_found.clear()
	for idx in found:
		if not here.has(idx):
			cave.helmet_found[idx] = true
	var teeth := SaveGame.ints(cv.get("teeth", []))
	if teeth.size() == 2 and int(cv.get("stage", -1)) == GameState.friends_vanished:
		cave.teeth_override = Vector2i(teeth[0], teeth[1])
	cave.rebuild(GameState.friends_vanished, GameState.cave_seed)
	_connect_cave_exit()
	shark.reset()
	shark.setup_cave(cave, player)
	hud.map_view.setup(cave)
	var extracted := SaveGame._strings(cv.get("extracted", []))
	for s in cave.dig_spots:
		if s.spot_id in extracted:
			s.extract()
	for idx in found:
		cave.helmet_found[idx] = true
	for n in get_tree().get_nodes_in_group("helmets"):
		if cave.is_ancestor_of(n) and found.has(int(n.get_meta("friend", 0))):
			n.set_meta("found", true)
	lobby.set_jaw_teeth(GameState.deposited)
	if data.get("camp") is Dictionary:
		camp.load_data(data["camp"])
	near = ""
	player.charge = 100.0
	player.charge_changed.emit(player.charge)
	_set_env(false)
	print("[save] loaded: %d teeth, %d friends gone, cave stage %d variant %d" % [GameState.deposited, GameState.friends_vanished, cave.stage, cave.variant])
	return true


func _set_env(in_cave: bool) -> void:
	if in_cave:
		Lobby.configure_env(_env, true)
		if cave != null:
			cave.apply_fog(_env)
		_moon.visible = false
		return
	var fwd := Vector3(-sin(lobby.spawn_yaw), 0.0, -cos(lobby.spawn_yaw))
	TimeOfDay.aim_light(_moon, fwd, GameState.night)
	TimeOfDay.apply(_env, _moon, GameState.night, GameState.dread())
	lobby.set_daylight(not GameState.night)


func _process(delta: float) -> void:
	_tp_cooldown = maxf(_tp_cooldown - delta, 0.0)
	if player.global_position.y < -150.0:
		if GameState.in_cave:
			player.teleport_to(cave.arrival_pos, 0.0)
		else:
			player.teleport_to(lobby.spawn_pos, lobby.spawn_yaw)
	if GameState.phase == GameState.Phase.PLAYING:
		var t := _prompt_text()
		hud.set_prompt(t if not t.is_empty() else camp.prompt_text())
		if GameState.in_cave:
			_check_helmets()
	var near_shark := GameState.in_cave and GameState.phase == GameState.Phase.PLAYING
	player.interference = halluc.interference() if near_shark else 0.0
	player.beam_mult = halluc.beam_mult() if near_shark else 1.0
	_amb.duck_db = halluc.duck_db() if near_shark else 0.0


## A missing friend's helmet: first time the player walks up to it, say whose it is.
func _check_helmets() -> void:
	for n in get_tree().get_nodes_in_group("helmets"):
		var h := n as Node3D
		if bool(h.get_meta("found", false)):
			continue
		if h.global_position.distance_to(player.global_position) < HELMET_FIND_DIST:
			h.set_meta("found", true)
			cave.helmet_found[int(h.get_meta("friend", 0))] = true
			sanity.helmet_found()


## A sudden blaze of the dynamo light: a vision in the beam is gone (sanity +), no text.
func _on_light_burst(origin: Vector3, dir: Vector3) -> void:
	if not GameState.in_cave or not shark.apparition_visible():
		return
	# The shark is 4.5 m long: the beam counts if it hits the head, the middle or the tail.
	var fwd := -shark.global_basis.z.normalized()
	var hit := false
	var nearest := INF
	for k in [2.0, 0.0, -2.0]:
		var to := shark.global_position + fwd * float(k) - origin
		nearest = minf(nearest, to.length())
		if to.length() <= LIGHT_SCARE_RANGE and rad_to_deg(dir.angle_to(to)) <= LIGHT_SCARE_ANGLE:
			hit = true
	if hit:
		shark.dismiss_apparition()


func _on_teeth_lost(spot_ids: Array[String]) -> void:
	cave.restore_spots(spot_ids)


func _connect_cave_exit() -> void:
	cave.exit_area.body_entered.connect(_on_cave_exit)


## New stage (a friend is gone): a different cave, laid out while the screen is black.
func _regenerate_cave() -> void:
	if cave.stage == GameState.friends_vanished:
		return
	cave.rebuild(GameState.friends_vanished, GameState.cave_seed)
	_connect_cave_exit()
	shark.setup_cave(cave, player)
	hud.map_view.setup(cave)


func _prompt_text() -> String:
	if GameState.in_cave:
		return "ЛКМ / E (держать): выломать породу" if player.dig_target() != null and not player.is_digging else ""
	if camp.near_sieve_table():
		return ""  # the washing table talks through camp.prompt_text
	match near:
		"equip":
			if GameState.camp_step != GameState.CampStep.MORNING:
				return CampTexts.TABLE_CLOSED
			return "E: Стол снаряжения"
		"jaw":
			if GameState.carried > 0:
				return "E: Вставить зубы в челюсть (%d)" % GameState.carried
			if not GameState.samples.is_empty():
				return "Челюсть: сначала промой породу на столе"
			return "Челюсть: в сумке нет зубов"
	return ""


func _unhandled_input(event: InputEvent) -> void:
	var phase := GameState.phase
	if camp.handle_key(event):
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("interact"):
		if phase == GameState.Phase.PLAYING:
			_interact()
		elif phase == GameState.Phase.UI:
			GameState.set_phase(GameState.Phase.PLAYING)
	elif event is InputEventKey and (event as InputEventKey).pressed and not (event as InputEventKey).echo 			and (event as InputEventKey).keycode == KEY_F2:
		GameState.message_requested.emit("Картинка: " + PostFx.cycle())
	elif OS.is_debug_build() and event is InputEventKey and (event as InputEventKey).pressed 			and not (event as InputEventKey).echo and (event as InputEventKey).keycode == KEY_F9:
		_debug_shark_start(mini(GameState.friends_vanished + 1, 3))
	elif OS.is_debug_build() and event is InputEventKey and (event as InputEventKey).pressed \
			and not (event as InputEventKey).echo and (event as InputEventKey).keycode == KEY_F10:
		GameState.sanity = maxf(GameState.sanity - 20.0, 0.0)
		print("[debug] sanity %.0f, tier %d" % [GameState.sanity, sanity.tier()])
	elif event.is_action_pressed("map") and phase == GameState.Phase.PLAYING:
		_toggle_map()
	elif event is InputEventKey and (event as InputEventKey).pressed and not (event as InputEventKey).echo \
			and (event as InputEventKey).keycode == KEY_ESCAPE:
		if phase == GameState.Phase.PLAYING:
			GameState.set_phase(GameState.Phase.PAUSED)
		elif phase == GameState.Phase.PAUSED or phase == GameState.Phase.UI:
			GameState.set_phase(GameState.Phase.PLAYING)


func _interact() -> void:
	if camp.near_sieve_table() and camp.on_interact():
		return
	if near == "equip":
		if GameState.camp_step != GameState.CampStep.MORNING:
			GameState.message_requested.emit(CampTexts.TABLE_CLOSED)
		else:
			GameState.set_phase(GameState.Phase.UI)
	elif near == "jaw" and GameState.carried > 0:
		var n := GameState.deposit_teeth()
		if n > 0:
			camp.on_deposit(GameState.deposited)
	elif camp.on_interact():
		pass
	elif near == "jaw":
		pass


func _toggle_map() -> void:
	if hud.map_view.visible:
		hud.map_view.visible = false
	elif GameState.has_item("map"):
		hud.map_view.visible = true
	else:
		GameState.hint_requested.emit("Нужно: " + GameState.item_name("map"))


func _on_table_entered(body: Node3D, which: String) -> void:
	if body == player:
		near = which


func _on_table_exited(body: Node3D, which: String) -> void:
	if body == player and near == which:
		near = ""


func _on_cave_enter(body: Node3D) -> void:
	if body != player or _tp_cooldown > 0.0 or GameState.in_cave:
		return
	if GameState.phase != GameState.Phase.PLAYING:
		return
	_tp_cooldown = 0.6
	var blocked := ""
	if GameState.camp_step == GameState.CampStep.NEED_FIRE:
		blocked = CampTexts.CAVE_BLOCKED
	elif GameState.camp_step == GameState.CampStep.NEED_SLEEP:
		blocked = CampTexts.CAVE_NEED_SLEEP
	else:
		blocked = GameState.loadout_problem()
	if not blocked.is_empty():
		# Push back out of the cave mouth instead of teleporting.
		var back := lobby.return_pos - player.global_position
		back.y = 0.0
		player.global_position += back.normalized() * 1.0
		GameState.message_requested.emit(blocked)
		return
	GameState.last_loadout = GameState.equipped.duplicate()
	near = ""
	GameState.set_night(true)  # a trip always ends at night; sleeping in the tent brings the morning
	camp.on_cave_entered()
	player.teleport_to(cave.arrival_pos, 0.0)
	GameState.set_in_cave(true)


func _on_cave_exit(body: Node3D) -> void:
	if body != player or _tp_cooldown > 0.0 or not GameState.in_cave:
		return
	if GameState.phase != GameState.Phase.PLAYING:
		return
	_tp_cooldown = 0.6
	hud.map_view.visible = false
	player.teleport_to(lobby.return_pos, PI * 0.5)  # face east, away from the frame
	GameState.set_in_cave(false)
	camp.on_return(false)


func _on_location_changed(in_cave: bool) -> void:
	_set_env(in_cave)


## Called by CampLife while the screen is black during sleep: the doomed friend is gone by
## morning, his helmet waits in the cave, the shark gets one more loop.
func _apply_vanishes() -> Array:
	var vanished := GameState.consume_pending_vanishes()
	for idx in vanished:
		lobby.vanish_friend(idx)
	_regenerate_cave()  # also lays the missing friends' helmets into the new cave
	return vanished


func _on_phase_changed(phase: int) -> void:
	if phase in [GameState.Phase.PLAYING, GameState.Phase.ENDING, GameState.Phase.READING, GameState.Phase.RESTING]:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	else:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if phase != GameState.Phase.PLAYING:
		hud.map_view.visible = false
	if phase == GameState.Phase.WON:
		SaveGame.clear()  # the story is over: the menu offers a new game


func _respawn() -> void:
	sanity.clear_collapse()
	GameState.fail_reason = ""
	GameState.set_in_cave(false)
	shark.reset()
	player.teleport_to(lobby.spawn_pos, lobby.spawn_yaw)
	GameState.set_phase(GameState.Phase.PLAYING)
	camp.on_return(true)


func _restart() -> void:
	SaveGame.clear()  # "Заново" / "Играть заново" starts a new run
	GameState.reset()
	GameState.skip_menu = true
	get_tree().reload_current_scene()


# ------------------------------------------------------------------ ending

## 10/10: cut to the jaw, a red glow grows, the ghost shark swims out of the jaw at the camera,
## boom + white flash, fade to black, then the win screen.
func _play_ending() -> void:
	if ending != null:
		ending.setup(self)
		await ending.play()
		return
	_play_ending_old()


## The first ending (camera dolly + shark at the lens): fallback if the new one is missing.
func _play_ending_old() -> void:
	hud.map_view.visible = false
	hud.clear_subtitle()
	var xf := lobby.jaw_area.global_transform
	var fwd := xf.basis.z
	fwd.y = 0.0
	fwd = fwd.normalized() if fwd.length() > 0.01 else Vector3.BACK
	var right := fwd.cross(Vector3.UP).normalized()
	var focus := xf.origin + Vector3(0.0, 0.3, 0.0)
	var cam := Camera3D.new()
	cam.name = "EndingCamera"
	cam.fov = 60.0
	add_child(cam)
	var cam_from := focus + fwd * 7.0 + Vector3(0.0, 0.6, 0.0)
	var cam_to := focus + fwd * 3.4 + Vector3(0.0, 0.1, 0.0)
	cam.global_position = cam_from
	cam.look_at(focus, Vector3.UP)
	cam.current = true
	var glow := OmniLight3D.new()
	glow.light_color = Color(1.0, 0.15, 0.1)
	glow.light_energy = 0.0
	glow.omni_range = 9.0
	add_child(glow)
	glow.global_position = focus + fwd * 0.8
	var tw := create_tween().set_parallel(true)
	tw.tween_method(func(t: float) -> void:
		cam.global_position = cam_from.lerp(cam_to, t)
		cam.look_at(focus, Vector3.UP), 0.0, 1.0, ENDING_TIME - 1.5).set_trans(Tween.TRANS_SINE)
	tw.tween_property(glow, "light_energy", 4.0, 4.5)

	await get_tree().create_timer(2.5).timeout
	var ghost := Shark.new()
	ghost.name = "EndingShark"
	add_child(ghost)
	ghost.visible = true
	var g_from := focus - fwd * 5.0 + right * 3.0 + Vector3(0.0, 1.2, 0.0)
	var g_to := cam_to + fwd * 0.5
	ghost.global_position = g_from
	ghost.look_at(g_to, Vector3.UP)
	var gt := create_tween()
	gt.tween_property(ghost, "global_position", g_to, 2.8).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	await get_tree().create_timer(0.6).timeout
	ghost._sting.play()

	await get_tree().create_timer(2.2).timeout
	_boom.play()
	hud.flash()
	ghost.visible = false
	glow.light_energy = 0.0
	await get_tree().create_timer(0.4).timeout
	hud.fade_to_black(1.2)
	await get_tree().create_timer(1.6).timeout
	GameState.set_phase(GameState.Phase.WON)


## Debug `-- --ending`: night, all friends gone, 9 teeth set, deposit the 10th at once; screenshots
## of the key beats go to assets/screens/ending_*.png.
func _debug_ending() -> void:
	GameState.set_phase(GameState.Phase.PLAYING)
	GameState.set_night(true)
	if GameState.friends_vanished < 3:
		GameState.pending_vanish = 3 - GameState.friends_vanished
		_apply_vanishes()
	player.teleport_to(lobby.jaw_area.global_position + lobby.jaw_area.global_basis.z * 3.0, 0.0)
	GameState.deposited = 9
	lobby.set_jaw_teeth(9)
	await get_tree().create_timer(0.5).timeout
	_ending_shots()
	GameState.add_tooth("")
	GameState.deposit_teeth()


func _ending_shots() -> void:
	var times: Array[float] = [3.0, 12.0, 22.0, 34.0, 48.0, 62.0, 75.0, 88.0, 100.0]
	var last := 0.0
	for k in times.size():
		await get_tree().create_timer(times[k] - last).timeout
		last = times[k]
		get_viewport().get_texture().get_image().save_png("res://assets/screens/ending_%02d.png" % k)
		print("[ending] shot ", k)


## Debug (F9 in editor runs, or `-- --shark[=N]`): N friends gone, hunting shark, player at the
## cave entrance with map + radar. F9 again = one more friend gone (faster shark, more loops).
func _debug_shark_start(friends: int) -> void:
	friends = clampi(friends, 0, 3)
	if GameState.friends_vanished < friends:
		GameState.pending_vanish = friends - GameState.friends_vanished
		_apply_vanishes()
	GameState.equipped.assign(["map", "radar"])
	GameState.equipment_changed.emit(GameState.equipped)
	GameState.camp_step = GameState.CampStep.MORNING
	GameState.set_night(true)
	GameState.set_phase(GameState.Phase.PLAYING)
	near = ""
	if not GameState.in_cave:
		camp.on_cave_entered()
	player.teleport_to(cave.arrival_pos, 0.0)
	GameState.set_in_cave(true)
	print("[debug] cave start: friends %d, sanity %.0f (F9 = one more friend gone, F10 = sanity -20)" % [GameState.friends_vanished, GameState.sanity])

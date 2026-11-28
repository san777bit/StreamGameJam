class_name DebugShots
extends Node
## Debug helpers, run windowed: godot --path . -- --diag | --shots
## --diag: simulates the real flow (start menu -> play -> squeeze/flashlight keys) and logs state.
## --shots: saves screenshots into assets/screens/ and assets/props/.

var _m: Node3D


func run(main_node: Node3D, mode: String) -> void:
	_m = main_node
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://assets/screens"))
	await _frames(10)
	if mode == "diag":
		await _diag()
	elif mode == "uishots":
		await _ui_shots()
	elif mode == "jaw":
		await _jaw_shots()
	elif mode == "sky":
		await _sky_shots()
	elif mode == "looks":
		await _look_shots()
	elif mode == "loop":
		await _loop_shots()
	elif mode == "wash":
		await _wash_shots()
	elif mode == "cave":
		await _cave_shots()

	else:
		await _shots()
	get_tree().quit()


## --uishots: main menu, pause, equipment table and a diary spread.
func _ui_shots() -> void:
	GameState.set_phase(GameState.Phase.MENU)
	await _frames(5)
	_save("res://assets/screens/ui_menu.png")
	var hud: Node = _m.get("hud")
	var pair: Array = hud.get("_settings_pages")[0]
	hud.call("_toggle_settings", pair[0], pair[1])
	await _frames(5)
	_save("res://assets/screens/ui_settings.png")
	GameState.set_phase(GameState.Phase.PLAYING)
	await _frames(5)
	GameState.set_phase(GameState.Phase.PAUSED)
	await _frames(5)
	_save("res://assets/screens/ui_pause.png")
	GameState.set_phase(GameState.Phase.UI)
	await _frames(5)
	_save("res://assets/screens/ui_equip.png")
	GameState.set_phase(GameState.Phase.PLAYING)
	var camp: Node = _m.get("camp")
	camp.call("open_diary", 0)
	await _frames(5)
	_save("res://assets/screens/ui_diary.png")
	camp.call("close_diary")
	var mv: Control = _m.get("hud").get("map_view")
	mv.visible = true
	await _frames(5)
	_save("res://assets/screens/ui_map.png")
	mv.visible = false
	var hud2: Node = _m.get("hud")
	hud2.call("show_subtitle", CampTexts.NAMES[1], Color(0.9, 0.5, 0.4), "Ты слышал? Там, в пещере. Будто кто-то скребётся по камню...", 5.0)
	await _frames(5)
	_save("res://assets/screens/ui_dialogue.png")
	hud2.call("show_subtitle", CampTexts.NAMES[2], Color(0.5, 0.7, 1.0), "Ха-ха, профессор опять разговаривает с челюстью!", 5.0)
	await _frames(5)
	_save("res://assets/screens/ui_dialogue2.png")
	hud2.call("clear_subtitle")


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _key(code: Key, pressed: bool) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = code
	e.keycode = code
	e.pressed = pressed
	Input.parse_input_event(e)


func _start_game_via_button() -> void:
	var btn: Button = null
	for n in _m.hud.get_children():
		btn = _find_button(n)
		if btn:
			break
	print("[diag] start button found: ", btn != null, " phase=", GameState.phase)
	if btn:
		btn.pressed.emit()
	await _frames(3)
	print("[diag] phase after start: ", GameState.phase, " (1 = PLAYING) mouse_mode=", Input.mouse_mode)


func _find_button(n: Node) -> Button:
	if n is Button and (n as Button).is_visible_in_tree():
		return n as Button
	for c in n.get_children():
		var r := _find_button(c)
		if r:
			return r
	return null


func _lever_deg(p: Player) -> float:
	return rad_to_deg(p._lever.rotation.x)


func _diag() -> void:
	var p: Player = _m.player
	await _start_game_via_button()
	print("[diag] light_on=", p.light_on, " visible=", p.flashlight.visible, " charge=", p.charge, " in_cave=", GameState.in_cave)
	_key(KEY_R, true)
	_key(KEY_R, false)
	for i in 30:
		await get_tree().process_frame
		if i % 3 == 0:
			print("[diag] f%d lever=%.1f deg anim=%s squeezes=%d charge=%.1f light=%s" % [i, _lever_deg(p), p.squeeze_anim.current_animation, p.squeeze_count, p.charge, p.flashlight.visible])
	_key(KEY_F, true)
	_key(KEY_F, false)
	await _frames(3)
	print("[diag] after F: light_on=", p.light_on, " visible=", p.flashlight.visible)
	_key(KEY_F, true)
	_key(KEY_F, false)
	await _frames(3)
	print("[diag] after F again: light_on=", p.light_on, " visible=", p.flashlight.visible)


func _look(p: Player, from: Vector3, target: Vector3, pitch: float = 0.0) -> void:
	var d := target - from
	p.teleport_to(from, atan2(-d.x, -d.z))
	p.head.rotation.x = pitch


func _save(path: String) -> void:
	get_viewport().get_texture().get_image().save_png(path)
	print("[shots] saved ", path)


func _shots() -> void:
	var p: Player = _m.player
	var lobby: Lobby = _m.lobby
	GameState.set_phase(GameState.Phase.PLAYING)
	# Viewmodel (first person, lobby at night).
	_look(p, lobby.spawn_pos, lobby.spawn_pos + Vector3(0, 0, -10), -0.15)
	await _frames(40)
	_save("res://assets/props/viewmodel_open.png")
	p.squeeze()
	await _frames(6)
	_save("res://assets/props/viewmodel_pressed.png")
	await _frames(40)
	# Same in the cave (beam on the walls).
	GameState.set_in_cave(true)
	_look(p, _m.cave.arrival_pos, _m.cave.arrival_pos + Vector3(-1, 0, -10), 0.0)
	await _frames(40)
	_save("res://assets/props/viewmodel_cave_open.png")
	p.squeeze()
	await _frames(6)
	_save("res://assets/props/viewmodel_cave_pressed.png")
	await _frames(30)
	GameState.set_in_cave(false)
	# Lobby overview shots.
	var jaw := lobby.jaw_area.global_position
	_look(p, lobby.spawn_pos, jaw, -0.05)
	await _frames(40)
	_save("res://assets/screens/lobby_overview.png")
	var fire := lobby.fire_position
	_look(p, fire + Vector3(6, 1.0, 6), fire, -0.05)
	await _frames(40)
	_save("res://assets/screens/lobby_campfire.png")
	# Ghost shark model: side and front views in the dark next to the camp.
	var gs := Shark.new()
	add_child(gs)
	gs.visible = true
	var spot := fire + Vector3(0, 2.0, -9.0)
	gs.global_position = spot
	gs.look_at(spot + Vector3(1, 0, 0), Vector3.UP)
	_look(p, spot + Vector3(0, -1.6, 6.0), spot, 0.05)
	await _frames(30)
	_save("res://assets/screens/shark_side.png")
	gs.look_at(spot + Vector3(0, 0, 1), Vector3.UP)
	await _frames(10)
	_save("res://assets/screens/shark_front.png")
	gs.queue_free()
	# Friends sitting on the logs (seats at 110-220 deg around the fire), seen across the fire.
	var a := deg_to_rad(345.0)
	_look(p, fire + Vector3(cos(a) * 5.0, 0.4, sin(a) * 5.0), fire + Vector3(-1.2, 0.2, 0.6), -0.05)
	await _frames(40)
	_save("res://assets/screens/lobby_friends.png")
	# Close-up of each sitting friend, from the side (shows hips vs log top).
	for i in lobby.friends.size():
		var fp: Vector3 = lobby.friends[i].global_position
		var side := (fire - fp).cross(Vector3.UP).normalized()
		var dir := (fire - fp).normalized()
		_look(p, fp + side * 2.8 - dir * 0.8, fp, -0.3)
		await _frames(20)
		_save("res://assets/screens/lobby_friend_%d.png" % i)
	await _camp_shots(p, lobby)
	var eq := lobby.equip_area.global_position
	_look(p, eq + (lobby.spawn_pos - eq).normalized() * 3.2 + Vector3(0, -1.0, 0), eq + Vector3(0, -1.2, 0), -0.45)
	await _frames(40)
	_save("res://assets/screens/lobby_equip_table.png")
	lobby.set_jaw_teeth(6)
	var jp := jaw + (lobby.spawn_pos - jaw).normalized() * 3.0 + Vector3(0, -1.0, 0)
	_look(p, jp, jaw + Vector3(0, -1.2, 0), -0.4)
	await _frames(40)
	_save("res://assets/screens/lobby_jaw_table.png")
	var mouth := lobby.cave_enter_area.global_position
	_look(p, mouth + Vector3(9, -1.0, 0), mouth, 0.0)
	await _frames(40)
	_save("res://assets/screens/lobby_cave_mouth.png")
	_look(p, lobby.return_pos + Vector3(6, 0, 0), lobby.return_pos + Vector3(-30, 3, 0), 0.1)
	await _frames(40)
	_save("res://assets/screens/lobby_path_lanterns.png")
	var tent := lobby.get_node_or_null("Props/Prop_Tent_2") as Node3D
	if tent != null:
		var tb := tent.global_transform.basis
		_look(p, tent.global_position + tb * Vector3(0.3, 0.0, 2.2), tent.global_position + tb * Vector3(0.6, -0.2, -1.5), -0.2)
		await _frames(40)
		_save("res://assets/screens/lobby_tent_inside.png")
	# Height profiles across the camp edges (debug for ground seams).
	var bb: AABB = lobby._bounds
	var cc := bb.get_center()
	for dir: Vector2 in [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1)]:
		var line := "[profile] dir=%s:" % dir
		var half := (bb.size.x if dir.x != 0 else bb.size.z) * 0.5
		for k in range(-6, 16):
			var off := half + k * 1.5
			var px: float = cc.x + dir.x * off
			var pz: float = cc.z + dir.y * off
			line += " %.1f" % lobby._outer_y(px, pz)
		print(line)
	for e in 4:
		var line := "[edge] side %d:" % e
		for k in 12:
			var f := float(k) / 11.0
			var ex: float = [bb.position.x, bb.end.x, lerpf(bb.position.x, bb.end.x, f), lerpf(bb.position.x, bb.end.x, f)][e]
			var ez: float = [lerpf(bb.position.z, bb.end.z, f), lerpf(bb.position.z, bb.end.z, f), bb.position.z, bb.end.z][e]
			line += " %.1f" % lobby.ground_y(ex, ez)
		print(line)
	var pe := cc + Vector3(bb.size.x * 0.5 - 6.0, 0, 0)
	pe.y = lobby.ground_y(pe.x, pe.z)
	_look(p, pe, pe + Vector3(20, 0, 0), -0.05)
	await _frames(30)
	_save("res://assets/screens/lobby_edge_east.png")
	var ps := cc + Vector3(0, 0, bb.size.z * 0.5 - 6.0)
	ps.y = lobby.ground_y(ps.x, ps.z)
	_look(p, ps, ps + Vector3(0, 0, 20), -0.05)
	await _frames(30)
	_save("res://assets/screens/lobby_edge_south.png")
	for ti in range(1, 5):
		var tn := lobby.get_node_or_null("Props/Prop_Tent_%d" % ti) as Node3D
		if tn == null:
			continue
		var side := tn.global_transform.basis * Vector3(1.0, 0.0, 1.0).normalized()
		_look(p, tn.global_position + side * 8.0, tn.global_position + Vector3(0, 0.5, 0), -0.12)
		await _frames(30)
		_save("res://assets/screens/lobby_tent_out_%d.png" % ti)
	_look(p, fire + Vector3(-4, 1.0, -4), fire + Vector3(20, 2, 20), 0.05)
	await _frames(40)
	_save("res://assets/screens/lobby_forest.png")


## Camp life: greeter walking to the jaw, his reaction, a diary page, a rest line.
func _camp_shots(p: Player, lobby: Lobby) -> void:
	var camp: CampLife = _m.camp
	var jaw := lobby.jaw_area.global_position
	GameState.carried = 1
	camp.on_return(false)
	var g: Friend = camp._greeter
	_look(p, jaw + (lobby.spawn_pos - jaw).normalized() * 6.0 + Vector3(0, -1.0, 0), jaw, -0.15)
	await _frames(60)
	_save("res://assets/screens/camp_greeter_walk.png")
	for i in 600:
		if g == null or not g.is_walking():
			break
		await _frames(1)
	print("[camp] greeter=%s state=%d pos=%s spot=%s jaw=%s fire=%s" % [g.name if g else "-", g.state if g else -1, g.global_position if g else Vector3.ZERO, g.spot_id if g else "", jaw, lobby.fire_position])
	GameState.deposit_teeth()
	camp.on_deposit(GameState.deposited)
	await _frames(30)
	_save("res://assets/screens/camp_jaw_line.png")
	camp.open_diary(3)
	await _frames(10)
	_save("res://assets/screens/camp_diary.png")
	camp.close_diary()
	camp.rest_now()
	await _frames(70)
	_save("res://assets/screens/camp_rest.png")
	await get_tree().create_timer(9.0).timeout
	camp._wander_t = 0.0
	await _frames(120)
	_save("res://assets/screens/camp_wander.png")
	# Activities: send everyone to a busy spot and photograph each.
	var acts: Array[String] = ["prof_read", "dina_sieve", "gena_radio"]
	for i in 3:
		camp.go_activity(camp.friends[i], acts[i])
	for k in 4000:
		var any := false
		for f in camp.friends:
			any = any or f.is_walking()
		if not any:
			break
		await _frames(1)
	for f in camp.friends:
		print("[acts] ", f.debug_info())
	for i in 3:
		var f: Friend = camp.friends[i]
		var fwd := Basis(Vector3.UP, f.rotation.y) * Vector3.BACK
		var side := fwd.cross(Vector3.UP)
		_look(p, f.global_position + fwd * 2.6 + side * 1.2 + Vector3(0, -0.3, 0), f.global_position, -0.25)
		await _frames(20)
		_save("res://assets/screens/camp_act_%s.png" % acts[i])
	var more: Array[String] = ["fence_look", "dina_wash", "gena_kettle"]
	camp.go_activity(camp.friends[0], "fence_look")
	camp.go_activity(camp.friends[1], "dina_wash")
	camp.go_activity(camp.friends[2], "gena_kettle")
	for k in 4000:
		var any := false
		for f in camp.friends:
			any = any or f.is_walking()
		if not any:
			break
		await _frames(1)
	for f in camp.friends:
		print("[acts] ", f.debug_info())
	for i in 3:
		var f: Friend = camp.friends[i]
		var fwd := Basis(Vector3.UP, f.rotation.y) * Vector3.BACK
		var side := fwd.cross(Vector3.UP)
		_look(p, f.global_position + fwd * 2.6 + side * 1.2 + Vector3(0, -0.3, 0), f.global_position, -0.25)
		await _frames(20)
		_save("res://assets/screens/camp_act_%s.png" % more[i])
	for f in camp.friends:
		f.sit_now()


## --jaw: close shots of the jaw display (empty, half, full) from a free camera.
func _jaw_shots() -> void:
	var lobby: Lobby = _m.lobby
	GameState.set_phase(GameState.Phase.PLAYING)
	var cam := Camera3D.new()
	cam.fov = 50.0
	_m.add_child(cam)
	cam.current = true
	var o := lobby.jaw_xf.origin + Vector3(0, Lobby.TABLE_H + 1.2, 0)
	var f := lobby.jaw_xf.basis.z.normalized()
	var r := lobby.jaw_xf.basis.x.normalized()
	PostFx.preview(0)
	var views := {
		"front": o + f * 3.2 + Vector3(0, 0.2, 0),
		"side": o + f * 1.6 + r * 2.6 + Vector3(0, 0.3, 0),
		"top": o + f * 0.6 + Vector3(0, 2.6, 0),
		"low": o + f * 2.4 + Vector3(0, -0.6, 0),
		"profile": o + r * 3.2,
		"close": o + f * 1.5 + r * 0.6 + Vector3(0, -0.35, 0),
	}
	# Orthographic views of the full jaw: front, top, right side.
	lobby.set_jaw_teeth(10)
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 3.2
	var oc := lobby.jaw_xf.origin + Vector3(0, Lobby.TABLE_H + 1.25, 0)
	var ortho := {"ofront": [oc + f * 4.0, Vector3.UP], "otop": [oc + Vector3(0, 4.0, 0), -f], "oside": [oc + r * 4.0, Vector3.UP]}
	for k in ortho:
		var v: Array = ortho[k]
		cam.global_position = v[0]
		cam.look_at(oc, v[1])
		await _frames(8)
		_save("res://assets/screens/jaw_%s.png" % k)
	cam.projection = Camera3D.PROJECTION_PERSPECTIVE
	for count in [0, 10]:
		lobby.set_jaw_teeth(count)
		for k in views:
			cam.global_position = views[k]
			cam.look_at(o, Vector3.UP)
			await _frames(8)
			_save("res://assets/screens/jaw_%s_%d.png" % [k, count])


## --sky: the camp by day, at night, and at night with all friends gone (dread 1).
func _sky_shots() -> void:
	var p: Player = _m.player
	var lobby: Lobby = _m.lobby
	GameState.set_phase(GameState.Phase.PLAYING)
	var fwd := Vector3(-sin(lobby.spawn_yaw), 0.0, -cos(lobby.spawn_yaw))
	var views := {
		"spawn": [lobby.spawn_pos, lobby.spawn_pos + fwd * 10.0, 0.0],
		"up": [lobby.spawn_pos, lobby.spawn_pos + fwd.rotated(Vector3.UP, 0.5) * 10.0, 0.45],
		"fire": [lobby.fire_position + (lobby.spawn_pos - lobby.fire_position).normalized() * 6.0 + Vector3(0, 1.0, 0), lobby.fire_position, -0.2],
	}
	for state in ["day", "night", "dread"]:
		if state != "day":
			GameState.set_night(true)
		if state == "dread":
			GameState.friends_vanished = 3
			_m.call("_set_env", false)
		for k in views:
			var v: Array = views[k]
			_look(p, v[0], v[1], float(v[2]))
			await _frames(20)
			_save("res://assets/screens/sky_%s_%s.png" % [state, k])
	GameState.friends_vanished = 0


## --looks: every PostFx preset, by day at the spawn and at night by the fire.
func _look_shots() -> void:
	var p: Player = _m.player
	var lobby: Lobby = _m.lobby
	GameState.set_phase(GameState.Phase.PLAYING)
	var saved := Settings.look
	var fwd := Vector3(-sin(lobby.spawn_yaw), 0.0, -cos(lobby.spawn_yaw))
	for state in ["day", "night"]:
		if state == "night":
			GameState.set_night(true)
			var fp := lobby.fire_position
			_look(p, fp + (lobby.spawn_pos - fp).normalized() * 6.0 + Vector3(0, 1.0, 0), fp, -0.2)
		else:
			_look(p, lobby.spawn_pos, lobby.spawn_pos + fwd * 10.0, 0.0)
		for i in PostFx.NAMES.size():
			PostFx.set_look(i)
			await _frames(12)
			_save("res://assets/screens/look_%s_%d.png" % [state, i])
	PostFx.set_look(saved)


## --loop: dream screen, waking in the tent, mornings for dread 0 and 3.
func _loop_shots() -> void:
	var p: Player = _m.player
	var lobby: Lobby = _m.lobby
	var camp: CampLife = _m.camp
	GameState.set_phase(GameState.Phase.PLAYING)
	GameState.set_night(true)
	GameState.camp_step = GameState.CampStep.NEED_SLEEP
	p.teleport_to(lobby.tent_cots[3] + Vector3(0.0, 0.3, 0.0), 0.0)
	await _frames(5)
	print("[loop] cot prompt: ", camp.prompt_text())
	camp.sleep_now()
	await get_tree().create_timer(1.8).timeout
	_save("res://assets/screens/loop_dream.png")
	await get_tree().create_timer(4.0).timeout
	_save("res://assets/screens/loop_wake.png")
	await get_tree().create_timer(3.0).timeout
	_save("res://assets/screens/loop_hint.png")
	var fwd := Vector3(-sin(lobby.spawn_yaw), 0.0, -cos(lobby.spawn_yaw))
	for d in [0, 3]:
		GameState.friends_vanished = d
		_m.call("_set_env", false)
		_look(p, lobby.spawn_pos, lobby.spawn_pos + fwd * 10.0, 0.05)
		await _frames(15)
		_save("res://assets/screens/loop_morning_d%d.png" % d)
	GameState.friends_vanished = 0


## --wash: camp from above and the washing table from the spawn / the equipment table.
func _wash_shots() -> void:
	var p: Player = _m.player
	var lobby: Lobby = _m.lobby
	var camp: CampLife = _m.camp
	PostFx.preview(0)
	GameState.set_phase(GameState.Phase.PLAYING)
	print("[wash] spawn=%s equip=%s jaw=%s fire=%s table=%s cave=%s" % [lobby.spawn_pos, lobby.equip_xf.origin, lobby.jaw_xf.origin, lobby.fire_position, camp.sieve_table_pos, lobby.cave_enter_area.global_position])
	var cam := Camera3D.new()
	_m.add_child(cam)
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 34.0
	var c := (lobby.equip_xf.origin + lobby.jaw_xf.origin + lobby.fire_position) / 3.0
	cam.global_position = c + Vector3(0, 40, 0)
	cam.look_at(c, Vector3.FORWARD)
	cam.current = true
	await _frames(10)
	_save("res://assets/screens/wash_top.png")
	cam.current = false
	cam.queue_free()
	_look(p, lobby.spawn_pos, camp.sieve_table_pos, -0.1)
	await _frames(15)
	_save("res://assets/screens/wash_from_spawn.png")
	var e := lobby.equip_xf.origin
	_look(p, e + lobby.equip_xf.basis.z * 4.0 + Vector3(0, 0.3, 0), e, -0.1)
	await _frames(15)
	_save("res://assets/screens/wash_from_equip.png")
	_look(p, lobby.return_pos, lobby.jaw_xf.origin, -0.1)
	await _frames(15)
	_save("res://assets/screens/wash_from_cave.png")
	var t := camp.sieve_table_pos + camp.sieve_table_basis.z * 3.0 + Vector3(0, 0.3, 0)
	_look(p, t, camp.sieve_table_pos, -0.25)
	await _frames(15)
	_save("res://assets/screens/wash_close.png")


## --cave: procedural cave (design/PROC_CAVE.md): entrance, chamber landmarks, a wall tooth in
## the beam, the map after a walk, then a regenerated cave (stage 1) with its clean map.
## Saves assets/screens/cave_*.png.
func _cave_shots() -> void:
	var cave: CaveBuilder = _m.get("cave")
	var player: Player = _m.get("player")
	var hud: Node = _m.get("hud")
	var mv: MapView = hud.get("map_view")
	_m.call("_debug_shark_start", 0)
	await _frames(30)
	_save("res://assets/screens/cave_entrance.png")
	# The way out: from the hall centre, looking back at the exit frame, then with the lamp off.
	var ex: Vector3 = cave.exit_area.global_position
	var ent_c: Vector3 = cave.chambers["entrance"]["pos"]
	var ex_from := Vector3(ent_c.x, ex.y - 1.5 + 0.2, ent_c.z - 2.0)
	_look(player, ex_from, Vector3(ex.x, ex_from.y, ex.z), 0.05)
	await _frames(20)
	_save("res://assets/screens/cave_exit.png")
	_key(KEY_F, true)
	_key(KEY_F, false)
	await _frames(10)
	_save("res://assets/screens/cave_exit_dark.png")
	_key(KEY_F, true)
	_key(KEY_F, false)
	await _frames(3)
	# Walk to the farthest chamber (reveals the map along the way).
	var ids: Array = cave.chambers.keys()
	ids.sort_custom(func(a: String, b: String) -> bool:
		return float(cave.blocks[int(cave.chambers[a]["block"])]["dist"]) > float(cave.blocks[int(cave.chambers[b]["block"])]["dist"]))
	Engine.time_scale = 3.0
	await CaveWalkTest.new().walk_to(get_tree(), player, cave, str(ids[0]))
	Engine.time_scale = 1.0
	GameState.sanity = 100.0
	player.charge = 100.0
	mv.visible = true
	await _frames(5)
	_save("res://assets/screens/cave_map.png")
	mv.visible = false
	# Landmarks: from the chamber centre toward the landmark.
	var shot := 0
	for bi in cave.blocks.size():
		var b: Dictionary = cave.blocks[bi]
		if shot >= 4 or b["id"] == "entrance":
			continue
		var lp: Vector3 = b["landmark_pos"]
		var c: Vector3 = b["center"]
		var from := c
		if b["kind"] == "tunnel":
			continue
		var d := lp - from
		d.y = 0.0
		if d.length() < 2.0:
			from = lp - Vector3(0.0, 0.0, 4.0)
			d = lp - from
		else:
			from = lp - d.normalized() * minf(d.length() + 1.0, 5.5)
		from.y = cave.floor_y_at(from.x, from.z, c.y) + 0.1
		player.teleport_to(from, atan2(-d.x, -d.z))
		player.charge = 100.0
		player.light_on = true
		await _frames(20)
		_save("res://assets/screens/cave_landmark_%d.png" % shot)
		shot += 1
	# A tunnel sign.
	for bi in cave.blocks.size():
		var b: Dictionary = cave.blocks[bi]
		if b["kind"] != "tunnel":
			continue
		var lp: Vector3 = b["landmark_pos"]
		var pair: Array = cave.tunnels[bi - cave.chambers.size()]
		var pts := cave.tunnel_points(str(pair[0]), str(pair[1]))
		var from := pts[1]
		var d := lp - from
		from.y = cave.floor_y_at(from.x, from.z, from.y) + 0.1
		player.teleport_to(from, atan2(-d.x, -d.z))
		player.charge = 100.0
		await _frames(20)
		_save("res://assets/screens/cave_tunnel_sign.png")
		break
	# A visible wall tooth in the beam.
	for s in cave.dig_spots:
		if s.deep:
			continue
		var n := s.global_basis.z
		var stand := s.global_position + Vector3(n.x, 0.0, n.z).normalized() * 2.2
		stand.y = cave.floor_y_at(stand.x, stand.z, s.global_position.y - 1.2) + 0.1
		var face := s.global_position - stand
		player.teleport_to(stand, atan2(-face.x, -face.z))
		player.charge = 100.0
		await _frames(20)
		_save("res://assets/screens/cave_tooth.png")
		break
	# Regenerated cave: next stage, clean sheet.
	_m.call("_debug_shark_start", 1)
	await _frames(40)
	_save("res://assets/screens/cave_stage1_entrance.png")
	Engine.time_scale = 3.0
	var ids1: Array = cave.chambers.keys()
	await CaveWalkTest.new().walk_to(get_tree(), player, cave, str(ids1[3]))
	Engine.time_scale = 1.0
	GameState.sanity = 100.0
	mv.visible = true
	await _frames(5)
	_save("res://assets/screens/cave_map_stage1.png")
	mv.visible = false

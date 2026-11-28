class_name Autotest
extends Node
## Debug end-to-end test (run with: godot --headless --path . -- --autotest).
## Lobby -> cave -> dig a floor tooth with radar -> exit -> deposit -> assert 1/10.

var _main: Node3D
var _failed: bool = false


func run(main_node: Node3D) -> void:
	_main = main_node
	SaveGame.path = "user://save_autotest.json"  # never the player's save
	SaveGame.enabled = true
	SaveGame.clear()
	_run_async()
	await get_tree().create_timer(240.0).timeout
	_fail("timeout")


func _frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func _check(cond: bool, msg: String) -> void:
	print("[autotest] %s: %s" % ["ok  " if cond else "FAIL", msg])
	if not cond:
		_fail(msg)


func _fail(msg: String) -> void:
	if _failed:
		return
	_failed = true
	print("AUTOTEST FAIL: " + msg)
	get_tree().quit(1)


## Chamber ids, farthest from the entrance (by path) first.
func _far_chambers(cave: CaveBuilder) -> Array:
	var ids: Array = cave.chambers.keys()
	ids.sort_custom(func(a: String, b: String) -> bool:
		return float(cave.blocks[int(cave.chambers[a]["block"])]["dist"]) > float(cave.blocks[int(cave.chambers[b]["block"])]["dist"]))
	return ids


## Teeth only in walls (rock right behind, 0.6-2.4 m above the floor in front, not by the
## entrance, one per block), the expected count, and a unique landmark in every block.
func _check_cave_layout(cave: CaveBuilder, label: String) -> void:
	await _frames(3)
	var want := cave.teeth_wanted()
	var space := cave.get_world_3d().direct_space_state
	var bad: Array = []
	var blocks_used := {}
	var ent: int = cave.chambers["entrance"]["block"]
	for s in cave.dig_spots:
		var n := s.global_basis.z
		var q := PhysicsRayQueryParameters3D.create(s.global_position + n * 0.6, s.global_position - n * 0.6, CaveBuilder.FLOOR_RAY_MASK)
		var wall_hit := not space.intersect_ray(q).is_empty()
		var fy := cave.floor_y_at(s.global_position.x + n.x * 1.0, s.global_position.z + n.z * 1.0, -999.0)
		var h := s.global_position.y - fy
		if not wall_hit or h < 0.6 or h > 2.4 or absf(n.y) > 0.4:
			bad.append("%s wall=%s h=%.2f ny=%.2f" % [s.spot_id, wall_hit, h, n.y])
		if blocks_used.has(s.block) or s.block == ent or (cave.blocks[ent]["adj"] as Array).has(s.block):
			bad.append("%s block %d" % [s.spot_id, s.block])
		blocks_used[s.block] = true
	_check(cave.dig_spots.size() == want.x and bad.is_empty(), "%s: %d wall teeth (want %d) %s" % [label, cave.dig_spots.size(), want.x, str(bad)])
	var kinds := {}
	var empty := 0
	for b in cave.blocks:
		var k := str(b["landmark"])
		if k.is_empty():
			empty += 1
		kinds[k] = true
	_check(empty == 0 and kinds.size() == cave.blocks.size(), "%s: unique landmark in each of %d blocks" % [label, cave.blocks.size()])


## Autosave in the morning, then save -> scramble the world -> load: the same state comes back.
func _check_save_load(cave: CaveBuilder) -> void:
	var camp: CampLife = _main.camp
	var auto := SaveGame.read()
	_check(not auto.is_empty() and int(auto["state"]["friends_vanished"]) == 1 \
			and int(auto["state"]["camp_step"]) == GameState.CampStep.MORNING, "morning autosave written")
	var broken_id := cave.dig_spots[0].spot_id
	cave.dig_spots[0].extract()
	GameState.in_cave = true
	_check(not _main.save_game(), "no save in the cave")
	GameState.in_cave = false
	_check(_main.save_game(), "save written")
	var want := {"deposited": GameState.deposited, "sanity": GameState.sanity, "stage": cave.stage,
		"variant": cave.variant, "seed": GameState.cave_seed, "scenes": camp._scenes_played.duplicate(),
		"used": camp._used.duplicate(true), "loadout": GameState.last_loadout.duplicate()}
	var spots := {}
	for s in cave.dig_spots:
		spots[s.spot_id] = s.global_position
	# Scramble: other cave, empty jaw, night, scenes forgotten, low sanity, player far away.
	GameState.deposited = 0
	_main.lobby.set_jaw_teeth(0)
	GameState.sanity = 20.0
	GameState.set_night(true)
	GameState.camp_step = GameState.CampStep.NEED_FIRE
	GameState.last_loadout.clear()
	camp._scenes_played.clear()
	camp._used.clear()
	cave.rebuild(0, GameState.cave_seed + 1)
	_main.player.teleport_to(_main.lobby.fire_position + Vector3(0.0, 1.0, 0.0), 0.0)
	await _frames(3)
	_check(_main.load_game(SaveGame.read()), "save loaded")
	await _frames(3)
	_check(GameState.deposited == int(want["deposited"]) and absf(GameState.sanity - float(want["sanity"])) < 1.5 \
			and GameState.camp_step == GameState.CampStep.MORNING and not GameState.night \
			and GameState.last_loadout == want["loadout"], "GameState restored (%d teeth, sanity %.1f vs %.1f, step %d, night %s, loadout %s)" % [GameState.deposited, GameState.sanity, float(want["sanity"]), GameState.camp_step, GameState.night, str(GameState.last_loadout)])
	var same := cave.stage == int(want["stage"]) and cave.variant == int(want["variant"]) \
			and GameState.cave_seed == int(want["seed"]) and cave.dig_spots.size() == spots.size()
	for s in cave.dig_spots:
		if not spots.has(s.spot_id) or (spots[s.spot_id] as Vector3).distance_to(s.global_position) > 0.01:
			same = false
		if s.extracted != (s.spot_id == broken_id):
			same = false
	_check(same, "same cave (stage %d, variant %d, %d teeth, %s stays broken)" % [cave.stage, cave.variant, cave.dig_spots.size(), broken_id])
	_check(camp._scenes_played == want["scenes"] and camp._used.size() == (want["used"] as Dictionary).size() \
			and not camp._scenes_played.is_empty(), "played camp scenes restored (%d)" % camp._scenes_played.size())
	_check(not camp.friends[0].is_present() and camp.friends[1].is_present() \
			and cave.find_child("Helmet_0", true, false) != null, "missing friend and his helmet restored")
	var door: Vector3 = _main.lobby.tent_doors[3].origin
	_check(_main.player.global_position.distance_to(door) < 4.0, "player at his tent after loading (%.1f m)" % _main.player.global_position.distance_to(door))
	for s in cave.dig_spots:
		if s.spot_id == broken_id:
			s.restore()  # the rest of the test expects an untouched cave


func _run_async() -> void:
	var player: Player = _main.player
	var lobby: Lobby = _main.lobby
	var cave: CaveBuilder = _main.cave
	await _frames(20)
	GameState.set_phase(GameState.Phase.PLAYING)
	await _check_cave_layout(cave, "stage 0")
	_check(player.global_position.y > -20.0, "player starts in lobby (y=%.2f)" % player.global_position.y)
	await _frames(30)
	_check(player.is_on_floor(), "player stands on lobby terrain")
	Input.action_press("move_forward")
	await _frames(60)
	Input.action_release("move_forward")
	_check(player.step_count == 0, "no cave steps outdoors")

	# Dynamo flashlight: drain, squeeze, rate limit.
	var c0 := player.charge
	await _frames(60)
	_check(is_equal_approx(player.charge, c0), "no drain in lobby (%.2f -> %.2f)" % [c0, player.charge])
	var c1 := player.charge
	await get_tree().create_timer(0.3).timeout
	player.charge = 50.0
	var c1b := player.charge
	_check(player.squeeze(), "squeeze accepted")
	_check(player.charge > c1b + 7.0, "squeeze adds charge (%.2f -> %.2f)" % [c1b, player.charge])
	_check(player.squeeze_anim.current_animation == "squeeze", "squeeze animation playing")
	_check(not player.squeeze(), "squeeze rate-limited")
	_check(player.squeeze_player.playing and player.squeeze_player.stream == Player.SQUEEZE_SFX_OUTDOOR, "dry squeeze sound plays in lobby")
	_check(player.flashlight.visible and player.flashlight.light_energy > 0.0, "flashlight on")
	player.charge = 100.0

	GameState.toggle_item("radar")
	_check(GameState.has_item("radar"), "radar equipped")
	_check(GameState.loadout_problem() == "Возьми второй предмет.", "one item is not enough")
	player.global_position = lobby.cave_enter_area.global_position
	await _frames(10)
	_check(not GameState.in_cave, "cave blocked with one item")
	player.global_position = lobby.spawn_pos
	await _frames(60)  # teleport cooldown, leave the cave mouth area
	GameState.toggle_item("map")
	_check(GameState.loadout_problem().is_empty(), "radar + map is a valid loadout")

	# Walk into the cave frame area -> teleport.
	player.global_position = lobby.cave_enter_area.global_position
	await _frames(10)
	_check(GameState.in_cave, "teleported into cave")
	_check(player.global_position.y < -50.0, "player is underground (y=%.2f)" % player.global_position.y)
	var grounded := false
	for i in 120:
		await get_tree().physics_frame
		if player.is_on_floor():
			grounded = true
			break
	_check(grounded, "cave CSG collision holds the player")
	_check(player.global_position.y > -61.0, "player stands on cave floor (y=%.2f)" % player.global_position.y)
	_check(is_equal_approx(player.charge, 100.0) or player.charge > 85.0, "cave starts at full charge (%.2f)" % player.charge)
	var cc := player.charge
	await _frames(60)
	_check(player.charge < cc - 1.0, "charge drains in cave (%.2f -> %.2f)" % [cc, player.charge])
	player.light_on = false
	cc = player.charge
	await _frames(30)
	_check(is_equal_approx(player.charge, cc), "no drain while light is off")
	player.light_on = true
	player.charge = 0.0
	await get_tree().create_timer(1.0).timeout
	_check(not player.flashlight.visible, "light off after dying flicker at zero charge")
	player.charge = 100.0

	# Cave walk: entrance -> 3 far chambers along the tunnels with the real player (CaveWalkTest).
	Engine.time_scale = 2.0
	var walker := CaveWalkTest.new()
	var targets := _far_chambers(cave)
	for target in [targets[0], targets[1]]:
		var steps0 := player.step_count
		var r: Dictionary = await walker.walk_to(get_tree(), player, cave, target)
		_check(bool(r["ok"]), "walk entrance -> %s: %d chambers, %.0f m, %.0f s, max floor step/tick %.2f m %s" % [target, r["chambers"], r["length"], r["time"], r["max_step"], r["reason"]])
		var expected := float(r["length"]) / Player.STEP_STRIDE_WALK
		var steps := player.step_count - steps0
		_check(steps > expected * 0.6 and steps < expected * 1.4, "footsteps while walking to %s: %d (expected ~%.0f)" % [target, steps, expected])
	Engine.time_scale = 1.0
	_check(player.winded or player.stamina < 0.99, "long sprint used up stamina (%.2f, winded %s)" % [player.stamina, player.winded])
	player.charge = 100.0

	# Map: walked chambers and tunnels are drawn, the rest is still blank.
	var mv: MapView = _main.hud.map_view
	var path_ids := CaveWalkTest.chamber_path(cave, "entrance", str(targets[0]))
	var unseen := 0
	for cid in cave.chambers:
		if not mv.seen_chambers.has(cid):
			unseen += 1
	var walked_ok := true
	for k in path_ids.size() - 1:
		for ti in cave.tunnels.size():
			var t: Array = cave.tunnels[ti]
			if (t[0] == path_ids[k] and t[1] == path_ids[k + 1]) or (t[1] == path_ids[k] and t[0] == path_ids[k + 1]):
				walked_ok = walked_ok and mv.tunnel_seen_fraction(ti) > 0.6
	_check(mv.seen_chambers.has(str(targets[0])) and mv.seen_chambers.has("entrance") and walked_ok and unseen > 0,
		"map reveals walked chambers/tunnels only (%d seen, %d blank)" % [mv.seen_chambers.size(), unseen])

	# A wall tooth: radar hears it, E (held) breaks out the rock.
	var spot: DigSpot = cave.dig_spots[0]
	var nrm := spot.global_basis.z
	var stand := spot.global_position + Vector3(nrm.x, 0.0, nrm.z).normalized() * 1.3
	stand.y = cave.floor_y_at(stand.x, stand.z, spot.global_position.y - 1.2) + 0.1
	var face := spot.global_position - stand
	player.teleport_to(stand, atan2(-face.x, -face.z))
	await _frames(30)
	_check(player.beep_count > 0, "radar beeped near a wall tooth (%d beeps)" % player.beep_count)
	var cam_d := player.camera.global_position.distance_to(spot.global_position)
	_check(player.dig_target() == spot, "wall tooth %s in reach (camera %.2f m, stand %s -> %s)" % [spot.spot_id, cam_d, stand, player.global_position])
	Input.action_press("interact")
	var got := false
	for i in 400:
		await get_tree().physics_frame
		if GameState.bag_count() == 1:
			got = true
			break
	Input.action_release("interact")
	_check(got and spot.extracted and GameState.samples.size() == 1, "E: raw rock with a tooth from %s" % spot.spot_id)

	# Back through the exit pad.
	player.global_position = cave.exit_area.global_position
	await _frames(10)
	_check(not GameState.in_cave, "teleported back to lobby")
	_check(player.global_position.y > -20.0, "player is in lobby (y=%.2f)" % player.global_position.y)

	# Wash the rock at the camp table (the mini-game is UI; here the result only).
	_check(GameState.sample_to_tooth() and GameState.carried == 1, "washed rock -> tooth")
	# Deposit at the jaw table.
	player.global_position = lobby.jaw_area.global_position
	await _frames(15)
	_check(_main.near == "jaw", "near jaw table")
	var ev := InputEventAction.new()
	ev.action = "interact"
	ev.pressed = true
	Input.parse_input_event(ev)
	await _frames(5)
	_check(GameState.deposited == 1, "deposited == 1 (got %d)" % GameState.deposited)
	_check(GameState.carried == 0, "carried == 0")
	var camp: CampLife = _main.camp
	_check(camp.friends.size() == 3 and camp.friends[0].has_walk(), "3 friends with a walk clip")
	var vn_on: bool = _main.vn != null and _main.vn.active
	_check(vn_on or not _main.hud.subtitle_text().is_empty(), "jaw reaction (staged VN %s / subtitle '%s')" % [vn_on, _main.hud.subtitle_text()])
	for k in 600:
		if _main.vn == null or not _main.vn.active:
			break
		await _frames(1)
	_check(_main.vn == null or not _main.vn.active, "staged jaw exchange finishes")

	# Camp life: the cave is closed until the player rests by the fire.
	_check(GameState.needs_rest, "needs rest after a trip")
	await _frames(60)
	player.global_position = lobby.cave_enter_area.global_position
	await _frames(10)
	_check(not GameState.in_cave, "cave blocked while tired")
	# Diaries: the professor's is locked while he is here, the 1961 journal is open.
	player.global_position = lobby.tent_books[0]
	await _frames(3)
	_check(camp.prompt_text() == CampTexts.DIARY_LOCKED[0], "professor's diary locked: %s" % camp.prompt_text())
	player.global_position = lobby.tent_books[3]
	await _frames(3)
	_check(camp.on_interact() and GameState.phase == GameState.Phase.READING, "1961 journal opens")
	camp.close_diary()
	# Rest: hold E by the fire.
	player.teleport_to(lobby.fire_position + Vector3(1.5, 0.3, 1.5), 0.0)
	await _frames(5)
	_check(camp.prompt_text() == CampTexts.REST_PROMPT, "rest prompt by the fire")
	await camp.rest_now()
	_check(GameState.camp_step == GameState.CampStep.NEED_SLEEP and GameState.phase == GameState.Phase.PLAYING, "fire done -> need sleep")
	_check(GameState.needs_rest and GameState.night, "still night, cave still closed")
	player.teleport_to(lobby.tent_cots[3] + Vector3(0.0, 0.3, 0.0), 0.0)
	await _frames(3)
	_check(camp.prompt_text() == CampTexts.COT_PROMPT, "sleep prompt at own cot: %s" % camp.prompt_text())
	await camp.sleep_now()
	_check(GameState.camp_step == GameState.CampStep.MORNING and not GameState.needs_rest, "slept -> morning")
	for k in 600:  # the morning talk is staged (locks control while it plays)
		if _main.stage == null or not _main.stage.playing:
			break
		await _frames(1)
	_check(not GameState.night and GameState.phase == GameState.Phase.PLAYING, "morning is day")
	_check(GameState.equip_last() and GameState.has_item("radar") and GameState.has_item("map"), "same loadout as yesterday")
	# Wander: force ticks and make sure someone walks. The activity is random and "fire_sit"
	# keeps a seated friend in place, so allow a few ticks.
	var walking := false
	for attempt in 6:
		for f in camp.friends:
			f.stay = 0.0
		camp._wander_t = 0.0
		await _frames(3)
		for f in camp.friends:
			walking = walking or f.is_walking()
		if walking:
			break
	var winfo := ""
	if not walking:
		for f in camp.friends:
			winfo += " | " + f.debug_info()
		winfo += " | wander_t=%.2f greeter=%s phase=%d in_cave=%s" % [camp._wander_t, camp._greeter, GameState.phase, GameState.in_cave]
	_check(walking, "a friend starts walking on a wander tick" + winfo)
	# Every activity of every friend has its spot and a reachable path.
	var act_bad: Array[String] = []
	for f in camp.friends:
		for key in CampLife.ACT_WEIGHTS:
			if not str(key).begins_with(str(f.index)):
				continue
			for act in CampLife.ACT_WEIGHTS[key]:
				var aspot: String = CampLife.ACTS[act]["spot"]
				if aspot == "jaw" or aspot == "seat":
					continue
				if not camp._spots.has(aspot) and not camp._seats.has(aspot):
					act_bad.append("%s: no spot %s" % [act, aspot])
	_check(act_bad.is_empty(), "activity spots exist %s" % str(act_bad))
	_check(CampDialogue.SCENES.size() >= 20 and CampDialogue.BARKS.size() == 3, "dialogue data loaded")
	# Navmesh: every seat reaches every spot, and no path segment goes through a collider.
	var bad: Array[String] = []
	for i in lobby.seat_walk_points.size():
		for id in camp._spots:
			var to: Vector3 = (camp._spots[id] as Transform3D).origin
			var path := camp._nav_path(lobby.seat_walk_points[i], to)
			if path.is_empty():
				bad.append("%d->%s no path" % [i, id])
				continue
			var prev := lobby.seat_walk_points[i]
			for q in path:
				if camp._blocked(prev, q):
					bad.append("%d->%s blocked" % [i, id])
					break
				prev = q
	if not bad.is_empty():
		var map: RID = camp._nav_region.get_navigation_map()
		var f0 := lobby.seat_walk_points[0]
		var t0: Vector3 = (camp._spots["table"] as Transform3D).origin
		print("[nav] from=%s closest=%s | to=%s closest=%s | raw=%s" % [f0, NavigationServer3D.map_get_closest_point(map, f0), t0, NavigationServer3D.map_get_closest_point(map, t0), NavigationServer3D.map_get_path(map, f0, t0, true)])
	_check(bad.is_empty(), "navmesh paths seat->spot clear %s" % str(bad))

	# Friend vanishing + ghost shark.
	await _frames(60)  # let the teleport cooldown expire
	GameState.pending_vanish = 1
	await _main.camp.sleep_now()
	for k in 900:  # the "gone" morning scene is staged
		if _main.stage == null or not _main.stage.playing:
			break
		await _frames(1)
	_check(GameState.friends_vanished == 1, "friend vanished during sleep")
	await _check_save_load(cave)
	player.global_position = lobby.cave_enter_area.global_position
	await _frames(10)
	_check(GameState.in_cave, "entered the cave in the morning")
	_check(not _main.camp.friends[0].is_present() and not _main.camp.friends[0].visible, "professor gone from camp")
	var shark: Shark = _main.shark
	var san: Sanity = _main.sanity
	var hal: Hallucinations = _main.halluc
	_check(not shark.active, "no hunter: the shark stays a vision after the first friend")
	_check(is_equal_approx(GameState.sanity_ceiling(), 90.0), "one friend gone -> sanity ceiling 90")
	_check(cave.stage == 1 and cave.variant in [2, 3], "new cave after the vanish (stage %d, variant %d)" % [cave.stage, cave.variant])
	await _check_cave_layout(cave, "stage 1")
	_check(cave.find_child("Helmet_0", true, false) != null, "helmet laid in the new cave")
	_check(_main.hud.map_view.seen_chambers.size() <= 1, "clean map sheet for the new cave")
	await get_tree().create_timer(0.5).timeout
	player.squeeze()
	_check(player.squeeze_player.stream == Player.SQUEEZE_SFX_CAVE, "echo squeeze sound plays in cave")
	await _frames(60)
	# Graph: every chamber reachable, paths follow the tunnels (longer than straight lines).
	var g0 := shark._astar.get_closest_point(cave.chamber_floor("entrance"))
	var unreachable: Array = []
	for cid in cave.chambers:
		var gi := shark._astar.get_closest_point(cave.chamber_floor(str(cid)))
		if gi != g0 and shark._astar.get_id_path(g0, gi).is_empty():
			unreachable.append(cid)
	_check(unreachable.is_empty() and shark.graph_point_count() > 20, "shark graph %d nodes, unreachable %s" % [shark.graph_point_count(), str(unreachable)])
	var far_id := str(_far_chambers(cave)[0])
	var g_far := shark._astar.get_closest_point(cave.chamber_floor(far_id))
	var straight := cave.chamber_floor("entrance").distance_to(cave.chamber_floor(far_id))
	var by_path := shark._path_len(shark._astar.get_id_path(g0, g_far))
	_check(by_path > straight, "shark path follows tunnels (%.0f m vs %.0f m straight)" % [by_path, straight])
	var hub := "entrance"
	for b in cave.blocks:
		if b["kind"] == "chamber" and b["id"] != "entrance" and (b["adj"] as Array).size() >= 2:
			hub = str(b["id"])
			break
	var spot_pos: Vector3 = cave.chamber_floor(hub)
	player.teleport_to(spot_pos + Vector3(0, 0.2, 0), 0.0)
	await _frames(20)
	# Phase A: a silhouette can cross a tunnel ahead and never catches.
	shark.active = false
	var sil := false
	for k in 8:
		player.teleport_to(spot_pos + Vector3(0, 0.2, 0), TAU * k / 8.0)
		await _frames(2)
		if shark.spawn_silhouette():
			sil = true
			break
	_check(sil, "silhouette found a tunnel crossing the view")
	var sil_caught := false
	for i in 120:
		await get_tree().physics_frame
		sil_caught = sil_caught or GameState.phase == GameState.Phase.DEAD
	_check(not sil_caught, "silhouette never catches")
	# Sanity drains in the cave, faster in the dark.
	await _frames(30)
	player.light_on = true
	player.charge = 100.0
	GameState.sanity = 80.0
	await get_tree().create_timer(1.0).timeout
	var lit_loss := 80.0 - GameState.sanity
	GameState.sanity = 80.0
	player.light_on = false
	await get_tree().create_timer(3.5).timeout  # 2 s before it counts as dark
	var dark_loss := 80.0 - GameState.sanity
	player.light_on = true
	_check(lit_loss > 0.0 and dark_loss > lit_loss * 2.0, "sanity drains in the cave (%.2f lit /1 s, %.2f dark /3.5 s)" % [lit_loss, dark_loss])
	# A light burst into a vision: gone, sanity +.
	await get_tree().create_timer(2.2).timeout  # burst cooldown
	# Stand in the chamber centre facing its most open direction (often down a tunnel).
	var open_dir := Vector3.FORWARD
	var open_len := 0.0
	var sp := cave.get_world_3d().direct_space_state
	for k in 16:
		var dir := Vector3(sin(TAU * k / 16.0), 0.0, cos(TAU * k / 16.0))
		var o := spot_pos + Vector3(0, 1.6, 0)
		var hit := sp.intersect_ray(PhysicsRayQueryParameters3D.create(o, o + dir * 12.0, CaveBuilder.FLOOR_RAY_MASK))
		var l := 12.0 if hit.is_empty() else o.distance_to(hit["position"])
		if l > open_len:
			open_len = l
			open_dir = dir
	player.teleport_to(spot_pos + Vector3(0, 0.2, 0), atan2(-open_dir.x, -open_dir.z))
	await _frames(5)
	# Visions fade within 5 m, so it goes 6-8 m ahead along the most open line.
	var front := player.global_position + player.camera.global_basis.z * -clampf(open_len - 1.5, 6.0, 8.0)
	var side := player.camera.global_basis.x
	shark.show_apparition(PackedVector3Array([front - side * 1.0 + Vector3(0, -0.6, 0), front + side * 1.5 + Vector3(0, -0.6, 0)]), 0.6, 6.0)
	GameState.sanity = 50.0
	player.charge = 45.0
	# Squeeze before the steady beam melts it on its own (lit after 0.25 s).
	await get_tree().create_timer(0.12).timeout
	var before := GameState.sanity
	player.squeeze()
	await _frames(3)
	_check(not shark.apparition_visible() and GameState.sanity > before + 3.0, "light burst on a vision -> gone, sanity +%.1f" % (GameState.sanity - before))
	# A missing friend's silhouette: finds a place ahead, shows up, then fades away by itself.
	var ghost_ok := false
	var here := player.global_position
	for k in 8:
		player.teleport_to(here, TAU * k / 8.0)
		await _frames(2)
		if hal._run_vision("friend_ghost", false):
			ghost_ok = true
			break
	var ghost_shown := false
	for i in 70:  # up to 7 s: life 2.5-4.5 s + fade
		await get_tree().create_timer(0.1).timeout
		if hal._ghost != null and hal._ghost_fade > 0.5:
			ghost_shown = true
		if ghost_shown and hal._ghost == null:
			break
	_check(ghost_ok and ghost_shown and hal._ghost == null, "friend silhouette appears and fades (placed %s, shown %s)" % [ghost_ok, ghost_shown])
	# Director: no event repeats while it is in memory.
	GameState.sanity = 10.0
	hal._last.clear()
	hal._cd.clear()
	var ids: Array[String] = []
	for i in 6:
		var id := hal._pick(Hallucinations.MINOR)
		if id != "":
			hal._remember(id, "sound", 0.0)
			ids.append(id)
	var rep := false
	for i in range(1, ids.size()):
		rep = rep or ids[i] in ids.slice(maxi(0, i - 4), i)
	_check(ids.size() >= 5 and not rep, "director picks without repeats: %s" % str(ids))
	# Breakdown at 0: one rescue by a squeeze with the light on.
	await get_tree().create_timer(2.2).timeout
	player.light_on = true
	player.charge = 30.0
	# Let Sanity see the new charge first: a jump from a near-empty dynamo counts as a squeeze (+1.5)
	# and would lift sanity off 0 before the breakdown starts.
	await _frames(3)
	GameState.sanity = 0.0
	await get_tree().create_timer(0.5).timeout
	player.squeeze()
	await _frames(5)
	var san_dbg: Node = _main.sanity
	_check(GameState.phase == GameState.Phase.PLAYING and GameState.sanity >= 9.0, "breakdown rescued by a squeeze (sanity %.0f, phase %d, in_cave %s, rescue_used %s, collapse_t %.2f, light %s, charge %.0f)" % [GameState.sanity, GameState.phase, GameState.in_cave, san_dbg._rescue_used, san_dbg._collapse_t, player.light_on, player.charge])
	# Second time no rescue: black, then fail with the bag lost.
	player.light_on = false
	GameState.sanity = 0.0
	var dead := false
	for i in 600:
		await get_tree().physics_frame
		if GameState.phase == GameState.Phase.DEAD:
			dead = true
			break
	_check(dead and GameState.fail_reason == "sanity", "sanity 0 -> breakdown -> fail (%s)" % GameState.fail_reason)
	player.light_on = true

	# Fail returns the carried teeth to their mounds, so 10/10 stays reachable.
	_main._respawn()
	await _frames(5)
	var lost_spot: DigSpot = null
	for s in cave.dig_spots:
		if not s.extracted:
			lost_spot = s
			break
	lost_spot.extract()
	GameState.add_tooth(lost_spot.spot_id)
	GameState.fail()
	await _frames(2)
	_check(not lost_spot.extracted and GameState.carried == 0, "tooth %s returned to its spot on fail" % lost_spot.spot_id)
	_main._respawn()
	await _frames(5)
	_check(GameState.needs_rest and GameState.last_trip_failed, "fail -> needs rest, fail lines")
	player.global_position = lobby.tent_books[0]
	await _frames(3)
	_check(_main.camp.prompt_text() == CampTexts.DIARY_OPEN[0], "professor's diary unlocked after he vanished")

	# The camp heals sanity up to the ceiling.
	GameState.sanity = 50.0
	await get_tree().create_timer(1.0).timeout
	_check(GameState.sanity > 51.0 and GameState.sanity <= GameState.sanity_ceiling(), "camp restores sanity (%.1f)" % GameState.sanity)

	# A raw rock sample: washing it makes a tooth; a fail with a sample in the bag puts it back
	# into its wall.
	var lake: DigSpot = null
	for s in cave.dig_spots:
		if not s.extracted:
			lake = s
			break
	_check(lake != null, "an unbroken wall tooth exists")
	GameState.carried = 0
	GameState.carried_spots.clear()
	lake.extract()
	_check(GameState.add_sample(lake.spot_id) and GameState.bag_count() == 1 and GameState.carried == 0, "sample in the bag, not a tooth yet")
	_check(GameState.sample_to_tooth() and GameState.carried == 1 and GameState.samples.is_empty(), "washed sample -> tooth")
	GameState.carried = 0
	GameState.carried_spots.clear()
	GameState.add_sample(lake.spot_id)
	GameState.fail()
	await _frames(2)
	_check(not lake.extracted and GameState.samples.is_empty(), "fail returns the sample to its wall")
	_main._respawn()
	await _frames(5)
	_check(_main.camp.sieve_table_pos != Vector3.INF, "washing table placed")

	# Ending: the 10th tooth plays the cutscene, then the win screen.
	GameState.deposited = 9
	GameState.add_tooth("")
	GameState.deposit_teeth()
	_check(GameState.phase == GameState.Phase.ENDING, "10/10 -> ending phase")
	await get_tree().create_timer(1.0).timeout
	var end_cam := _main.find_child("EndingCamera", true, false) as Camera3D
	_check(end_cam != null and end_cam.current, "ending camera active")
	for k in 60:  # the ending plays ~20 s in fast mode (lines auto-advance, photo auto, cards skip)
		if GameState.phase == GameState.Phase.WON:
			break
		await get_tree().create_timer(1.0).timeout
	_check(GameState.phase == GameState.Phase.WON, "ending -> win screen")
	_check(not SaveGame.has_save(), "save deleted after the ending")
	if _failed:
		return
	print("AUTOTEST PASS")
	get_tree().quit(0)

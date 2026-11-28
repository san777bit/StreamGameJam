extends Node
## Windowed landmark screenshots: godot --path . tools/landmark_shots.tscn [-- <stage> <seed>]
## Saves _previews/landmark_<kind>.png (+ contact sheets landmark_sheet_N.png and landmark_icons.png).

var main: Node3D
var shots: Array[Image] = []
var names: Array[String] = []
var light: OmniLight3D


class IconSheet extends Control:
	var kinds: Array[String] = []

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.95, 0.94, 0.9))
		var cols := 8
		for i in kinds.size():
			var c := Vector2(60.0 + (i % cols) * 120.0, 60.0 + (i / cols) * 120.0)
			MapIcons.draw(self, kinds[i], c, 22.0, Color("2A2F55"), ThemeDB.fallback_font)
			MapIcons.draw(self, kinds[i], c + Vector2(0, 50), 56.0, Color("2A2F55"), ThemeDB.fallback_font)


func _ready() -> void:
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate() as Node3D
	add_child(main)
	_run()


func _frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func _shot(name: String, pos: Vector3, target: Vector3) -> void:
	var player: Player = main.player
	var d := target - pos
	var flat := Vector2(d.x, d.z)
	var yaw := atan2(-d.x, -d.z)
	var pitch := atan2(target.y - (pos.y + 1.6), flat.length())
	player.teleport_to(pos + Vector3(0.0, 0.3, 0.0), yaw)
	player.head.rotation.x = pitch
	light.global_position = pos + Vector3(0.0, 2.0, 0.0)
	await _frames(25)
	player.head.rotation.x = pitch
	await get_tree().process_frame
	await get_tree().process_frame
	var img := get_viewport().get_texture().get_image()
	img.save_png("res://_previews/landmark_%s.png" % name)
	img.resize(640, 360)
	img.convert(Image.FORMAT_RGB8)
	shots.append(img)
	names.append(name)
	print("saved ", name)


func _stand(cave: CaveBuilder, lp: Vector3, toward: Vector3, dist: float) -> Vector3:
	var dir := toward - lp
	dir.y = 0.0
	dir = dir.normalized()
	var p := lp + dir * dist
	p.y = cave.floor_y_at(p.x, p.z, lp.y)
	return p


func _sheets() -> void:
	var per := 9
	for s in ceili(float(shots.size()) / per):
		var sheet := Image.create_empty(1920, 1080, false, Image.FORMAT_RGB8)
		for k in per:
			var i := s * per + k
			if i >= shots.size():
				break
			sheet.blit_rect(shots[i], Rect2i(0, 0, 640, 360), Vector2i((k % 3) * 640, (k / 3) * 360))
		sheet.save_png("res://_previews/landmark_sheet_%d.png" % s)


func _icons() -> void:
	var kinds: Array[String] = ["timber_arch"]
	kinds.append_array(CaveLandmarks.CHAMBER_KINDS)
	for s in ["sign:7", "sign:12", "sign:Ш", "sign:sym_circle_dot", "sign:sym_triangle", "sign:sym_cross", "sign:sym_arrow", "sign:sym_wave", "sign:sym_two_bars", "sign:К"]:
		kinds.append(s)
	var vp := SubViewport.new()
	vp.size = Vector2i(960, 120 * ceili(kinds.size() / 8.0))
	vp.transparent_bg = false
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var sheet := IconSheet.new()
	sheet.kinds = kinds
	sheet.size = Vector2(vp.size)
	vp.add_child(sheet)
	add_child(vp)
	await get_tree().process_frame
	await get_tree().process_frame
	await get_tree().process_frame
	vp.get_texture().get_image().save_png("res://_previews/landmark_icons.png")
	vp.queue_free()


func _run() -> void:
	await _frames(30)
	var args := OS.get_cmdline_user_args()
	var stage := int(args[0]) if args.size() > 0 else 3
	var sd := int(args[1]) if args.size() > 1 else 0
	var gs := get_node("/root/GameState")
	gs.set_phase(1)
	gs.set_in_cave(true)
	var cave: CaveBuilder = main.cave
	cave.rebuild(stage, sd)
	await _frames(10)
	await _icons()
	light = OmniLight3D.new()
	light.omni_range = 14.0
	light.light_energy = 1.4
	light.shadow_enabled = false
	main.add_child(light)
	var only: String = args[2] if args.size() > 2 else ""
	var tun := 0
	for bi in cave.blocks.size():
		var b: Dictionary = cave.blocks[bi]
		var kind: String = b["landmark"]
		if only != "" and not kind.contains(only):
			continue
		var lp: Vector3 = b["landmark_pos"]
		if b["kind"] == "chamber":
			var c: Vector3 = b["center"]
			await _shot(kind, _stand(cave, lp, c, 5.0), lp)
		else:
			if tun >= 8:
				continue
			tun += 1
			var key: String = b["id"]
			var ids := key.split("|")
			var pts := cave.tunnel_points(ids[0], ids[1])
			var bi_n := 0
			var bd := INF
			for i in pts.size():
				var d := pts[i].distance_to(lp)
				if d < bd:
					bd = d
					bi_n = i
			var t := (pts[mini(bi_n + 1, pts.size() - 1)] - pts[maxi(bi_n - 1, 0)]).normalized()
			var p := pts[bi_n] - t * 2.8
			p.y = cave.floor_y_at(p.x, p.z, lp.y)
			await _shot(kind.replace(":", "_"), p, lp)
	_sheets()
	get_tree().quit()

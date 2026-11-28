extends SceneTree
## Draws generated layouts to _previews/cavegen_<seed>.png (debug).
func _init() -> void:
	for s in [1001, 1002, 1003, 1004, 1005, 1006]:
		var d := CaveGen.generate(s, 14, 2, 7)
		var img := Image.create(600, 600, false, Image.FORMAT_RGB8)
		img.fill(Color.WHITE)
		var ids := {}
		for c in d["chambers"]:
			ids[c["id"]] = c
		var tf := func(p: Array) -> Vector2: return Vector2(300 + float(p[0]) * 3.0, 560 + float(p[1]) * 3.0)
		for t in d["tunnels"]:
			var a: Vector2 = tf.call(ids[t[0]]["px"])
			var b: Vector2 = tf.call(ids[t[1]]["px"])
			for k in 60:
				var q := a.lerp(b, k / 60.0)
				img.fill_rect(Rect2i(int(q.x) - 2, int(q.y) - 2, 5, 5), Color.GRAY)
		for c in d["chambers"]:
			var p: Vector2 = tf.call(c["px"])
			var r := float(c["radius_m"]) * 3.0
			for yy in range(-int(r), int(r) + 1):
				for xx in range(-int(r), int(r) + 1):
					if xx * xx + yy * yy <= r * r:
						var col := Color.BLUE if c["lake"] else (Color.GREEN if c["id"] == "entrance" else Color.BLACK)
						var px := int(p.x) + xx
						var py := int(p.y) + yy
						if px >= 0 and py >= 0 and px < 600 and py < 600:
							img.set_pixel(px, py, col)
		img.save_png("res://_previews/cavegen_%d.png" % s)
		print("seed %d: %d chambers, %d tunnels" % [s, d["chambers"].size(), d["tunnels"].size()])
	quit(0)

extends SceneTree
## godot --headless --path . -s tools/landmark_check.gd
## Builds variants 0..5 and checks the landmarks (design/PROC_CAVE.md 3).

var fails: Array[String] = []


func _initialize() -> void:
	_run()


func _fail(msg: String) -> void:
	fails.append(msg)
	print("  FAIL: ", msg)


func _run() -> void:
	# Loaded at runtime: the autoloads (GameState) are not registered yet while this script compiles.
	var LM: GDScript = load("res://scripts/cave_landmarks.gd")
	var cave = (load("res://scripts/cave_builder.gd") as GDScript).new()
	cave.name = "Cave"
	root.add_child(cave)
	# stage -> seeds giving each variant (pick_variant: |seed| % 2 picks within the pool; stage 2 flips)
	var runs: Array = [[0, 0], [0, 1], [1, 0], [1, 1], [3, 0], [3, 1], [0, 7], [1, 12], [3, 5]]
	var first := true
	var kinds_seen: Dictionary = {}
	for r: Array in runs:
		var stage: int = r[0]
		var sd: int = r[1]
		if first:
			cave.build(stage, sd)
			first = false
		else:
			cave.rebuild(stage, sd)
		for i in 4:
			await physics_frame
		var lm = cave.content().get_node("Landmarks")
		var nodes: int = lm.find_children("*", "", true, false).size()
		var chambers := 0
		var tunnels := 0
		var seen: Dictionary = {}
		var space = cave.get_world_3d().direct_space_state
		var bad_ray := 0
		print("variant %d (stage %d seed %d): %d blocks, %d nodes" % [cave.variant, stage, sd, cave.blocks.size(), nodes])
		for bi in cave.blocks.size():
			var b: Dictionary = cave.blocks[bi]
			var kind: String = b["landmark"]
			if kind == "":
				_fail("v%d block %d (%s) has no landmark" % [cave.variant, bi, b["id"]])
				continue
			if seen.has(kind):
				_fail("v%d duplicate landmark %s" % [cave.variant, kind])
			seen[kind] = bi
			kinds_seen[kind] = true
			if b["kind"] == "chamber":
				chambers += 1
				if b["id"] == "entrance" and kind != LM.ENTRANCE_KIND:
					_fail("entrance kind %s" % kind)
				for t: int in b["adj"]:
					for o: int in cave.blocks[t]["adj"]:
						if o != bi and LM.category(kind) == LM.category(str(cave.blocks[o]["landmark"])):
							_fail("v%d chambers %s/%s share category %s" % [cave.variant, kind, cave.blocks[o]["landmark"], LM.category(kind)])
			else:
				tunnels += 1
				if not kind.begins_with("sign:"):
					_fail("tunnel kind %s" % kind)
			var lp: Vector3 = b["landmark_pos"]
			var q := PhysicsRayQueryParameters3D.create(lp + Vector3(0, 0.3, 0), lp - Vector3(0, 3.0, 0), 1)
			var hit: Dictionary = space.intersect_ray(q)
			if hit.is_empty():
				bad_ray += 1
				print("  no rock below %s %s at %s" % [b["id"], kind, lp])
		if bad_ray > 0:
			_fail("v%d: %d landmark(s) with no rock within 3 m" % [cave.variant, bad_ray])
		if nodes > LM.MAX_NODES:
			_fail("v%d node count %d > %d" % [cave.variant, nodes, LM.MAX_NODES])
		print("  %d chambers, %d tunnels, %d distinct kinds" % [chambers, tunnels, seen.size()])
	var unused: Array[String] = []
	for k in LM.CHAMBER_KINDS:
		if not kinds_seen.has(k):
			unused.append(k)
	print("chamber kinds never used: ", unused)
	print("LANDMARK CHECK ", "PASS" if fails.is_empty() else "FAIL (%d)" % fails.size())
	quit(0 if fails.is_empty() else 1)

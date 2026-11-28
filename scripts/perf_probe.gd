class_name PerfProbe
extends Node
## Performance probe, run windowed: godot --path . -- --perf
## Visits fixed views (camp day/night, cave), samples frame time, GPU time, draw calls and
## primitives with vsync off, then A/B tests at the heaviest camp view (lights, grass,
## forest, post fx, 3D scale). Prints a table and writes user://perf.txt.

const WARM := 45
const SAMPLE := 150

var _m: Node3D
var _lines: PackedStringArray = []


func run(main_node: Node3D) -> void:
	_m = main_node
	_out("startup_ms=%d (engine start -> main ready)" % Time.get_ticks_msec())
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	var vp_rid := get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp_rid, true)
	await _frames(20)
	var p: Player = _m.player
	var lobby: Lobby = _m.lobby
	GameState.set_phase(GameState.Phase.PLAYING)
	_out("renderer=%s gpu=%s size=%s" % [RenderingServer.get_current_rendering_method(),
		RenderingServer.get_video_adapter_name(), get_viewport().get_visible_rect().size])
	_out("%-26s %7s %7s %7s %7s %6s %9s %5s" % ["view", "fps", "cpu_ms", "gpu_ms", "proc_ms", "draws", "prims", "objs"])
	_dump_heavy()
	var fwd := Vector3(-sin(lobby.spawn_yaw), 0.0, -cos(lobby.spawn_yaw))
	var fp := lobby.fire_position
	var fire_view := [fp + (lobby.spawn_pos - fp).normalized() * 6.0 + Vector3(0, 1.0, 0), fp, -0.15]
	var jaw := lobby.jaw_area.global_position
	var views := {
		"camp_day_spawn": [lobby.spawn_pos, lobby.spawn_pos + fwd * 10.0, 0.0],
		"camp_day_fire": fire_view,
		"camp_day_jaw": [lobby.spawn_pos, jaw, -0.05],
	}
	for k in views:
		await _measure(k, p, views[k])
	GameState.set_night(true)
	await _frames(10)
	for k in views:
		await _measure(k.replace("day", "night"), p, views[k])

	# A/B at the night fire view.
	_look(p, fire_view[0], fire_view[1], fire_view[2])
	var lights: Array[Node] = _find_all(_m, "OmniLight3D")
	_out("-- A/B at camp_night_fire (omni lights in scene: %d)" % lights.size())
	await _measure("ab_baseline", p, fire_view)
	_set_vis(lights, false)
	await _measure("ab_no_omni", p, fire_view)
	_set_vis(lights, true)
	var grass := lobby.get_node_or_null("Grass")
	if grass:
		grass.visible = false
		await _measure("ab_no_grass", p, fire_view)
		grass.visible = true
	var forest := lobby.get_node_or_null("Forest")
	if forest:
		forest.visible = false
		await _measure("ab_no_forest", p, fire_view)
		forest.visible = true
	var post := _m.find_child("PostFx", true, false) as PostFx
	if post:
		_out("-- current look=%d" % Settings.look)
		post.apply(0)
		await _measure("ab_postfx_off", p, fire_view)
		post.apply(3)
		await _measure("ab_postfx_vhs", p, fire_view)
		post.apply(Settings.look)
	get_viewport().scaling_3d_scale = 0.75
	await _measure("ab_scale_0.75", p, fire_view)
	get_viewport().scaling_3d_scale = 1.0

	# Cave.
	GameState.set_in_cave(true)
	var cave: Node = _m.cave
	var arr: Vector3 = cave.arrival_pos
	await _measure("cave_arrival", p, [arr, arr + Vector3(-1, 0, -10), 0.0])
	var chambers: Dictionary = cave.chambers
	var ids := chambers.keys()
	ids.sort_custom(func(a, b): return float(chambers[a]["radius"]) > float(chambers[b]["radius"]))
	for i in mini(3, ids.size()):
		var id: String = str(ids[i])
		var floor_pos: Vector3 = cave.chamber_floor(id)
		var r: float = float(chambers[id]["radius"])
		await _measure("cave_" + id, p, [floor_pos + Vector3(r * 0.6, 0.2, 0), floor_pos - Vector3(r, 0, 0), 0.0])
	p.flashlight.visible = false
	await _measure("cave_" + str(ids[0]) + "_nolight", p, [chambers[ids[0]]["pos"], chambers[ids[0]]["pos"] + Vector3(-5, 0, 0), 0.0])
	p.flashlight.visible = true

	_out("-- done")
	if OS.has_feature("web"):
		return
	var f := FileAccess.open("user://perf.txt", FileAccess.WRITE)
	f.store_string("\n".join(_lines))
	print("[perf] written ", ProjectSettings.globalize_path("user://perf.txt"))
	get_tree().quit()


func _measure(label: String, p: Player, v: Array) -> void:
	_look(p, v[0], v[1], v[2])
	await _frames(WARM)
	var vp_rid := get_viewport().get_viewport_rid()
	var t0 := Time.get_ticks_usec()
	var cpu := 0.0
	var gpu := 0.0
	var proc := 0.0
	var draws := 0.0
	var prims := 0.0
	var objs := 0.0
	for i in SAMPLE:
		await get_tree().process_frame
		cpu += RenderingServer.viewport_get_measured_render_time_cpu(vp_rid)
		gpu += RenderingServer.viewport_get_measured_render_time_gpu(vp_rid)
		proc += Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
		draws += Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
		prims += Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
		objs += Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)
	var dt := float(Time.get_ticks_usec() - t0) / 1000000.0
	var n := float(SAMPLE)
	_out("%-26s %7.1f %7.2f %7.2f %7.2f %6d %9d %5d" % [label, n / dt, cpu / n, gpu / n, proc / n,
		int(draws / n), int(prims / n), int(objs / n)])


## Lists SubViewports and the heaviest visible meshes (triangles x instances).
func _dump_heavy() -> void:
	for sv in get_tree().root.find_children("*", "SubViewport", true, false):
		var s := sv as SubViewport
		_out("subviewport %s size=%s update=%d own_world=%s path=%s" % [s.name, s.size, s.render_target_update_mode, s.own_world_3d, s.get_path()])
	var rows: Array = []
	for n in get_tree().root.find_children("*", "GeometryInstance3D", true, false):
		var gi := n as GeometryInstance3D
		if not gi.is_visible_in_tree():
			continue
		var tris := 0
		var inst := 1
		var mesh: Mesh = null
		if gi is MeshInstance3D:
			mesh = (gi as MeshInstance3D).mesh
		elif gi is MultiMeshInstance3D and (gi as MultiMeshInstance3D).multimesh:
			var mm := (gi as MultiMeshInstance3D).multimesh
			mesh = mm.mesh
			inst = mm.visible_instance_count if mm.visible_instance_count >= 0 else mm.instance_count
		elif gi is CPUParticles3D:
			mesh = (gi as CPUParticles3D).mesh
			inst = (gi as CPUParticles3D).amount
		if mesh:
			for si in mesh.get_surface_count():
				var arr := mesh.surface_get_arrays(si)
				var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX] if arr[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
				var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
				tris += (idx.size() if idx.size() > 0 else verts.size()) / 3
		rows.append([tris * inst, tris, inst, gi.visibility_range_end, str(gi.get_path()).trim_prefix("/root/")])
	rows.sort_custom(func(a, b): return a[0] > b[0])
	var total := 0
	for r in rows:
		total += int(r[0])
	_out("visible geometry: %d nodes, %d tris total" % [rows.size(), total])
	for i in mini(20, rows.size()):
		var r: Array = rows[i]
		_out("  %8d = %6d x %4d  vis_end=%.0f  %s" % [r[0], r[1], r[2], r[3], r[4]])


func _look(p: Player, from: Vector3, target: Vector3, pitch: float) -> void:
	var d := target - from
	p.teleport_to(from, atan2(-d.x, -d.z))
	p.head.rotation.x = pitch


func _find_all(root: Node, cls: String) -> Array[Node]:
	var out: Array[Node] = []
	for n in root.find_children("*", cls, true, false):
		out.append(n)
	return out


func _set_vis(nodes: Array[Node], v: bool) -> void:
	for n in nodes:
		(n as Node3D).visible = v


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _out(s: String) -> void:
	print("[perf] ", s)
	_lines.append(s)

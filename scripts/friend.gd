class_name Friend
extends Node3D
## One expedition member in camp: SIT on his log, STAND at a spot, WALK in a straight line
## (optionally through one waypoint), GONE after vanishing. Meshy rig, model faces +Z.

enum State { SIT, STAND, WALK, GONE }

const WALK_SPEED := 1.2
const TURN_SPEED := 6.0
const BLEND := 0.25
const PLAYER_CLEAR := 0.8
## Bought Meshy activity clips (<name>_acts.glb) -> generic clip names used by CampLife.ACTS.
const ACT_CLIPS := {
	"Sit_and_Drink": "sit_drink",
	"Long_Breathe_and_Look_Around": "look_around",
	"Short_Breathe_and_Look_Around": "arms_crossed",
	"Talk_with_Hands_Open": "stand_work",
	"Female_Bend_Over_Pick_Up_Inspect": "stand_work",
	"Sitting_Answering_Questions": "sit_type",
}

signal arrived(friend: Friend)

var index: int = 0
var state: int = State.STAND
var spot_id: String = ""  # spot he stands/sits at, or is walking to
var activity: String = "fire_sit"
var stay: float = 0.0  # seconds left before he may pick a new activity
## Hips data of the sit clip (see Lobby.FRIEND_MODELS) to place him on any seat.
var hips_y: float = 0.6
var hips_z: float = 0.4
var seat_pos: Vector3 = Vector3.ZERO  # model origin while sitting
var seat_yaw: float = 0.0
var player: Node3D
var ground: Callable  # func(x, z) -> float

var _ap: AnimationPlayer
var _sit_clip: String = ""
var _path: Array[Vector3] = []
var _end_yaw: float = 0.0
var _end_sit: bool = false
var _end_sit_xf: Transform3D
var _end_clip: String = ""
var _face_target: Variant = null  # Vector3 to turn toward while standing
var _skel: Skeleton3D
var _head_bone: int = -1
var _sit_origin: Transform3D  # last seat transform (for leaning on stools/stumps)


func setup(i: int, idle_sit_glb: String, walk_glb: String, sit_clip: String) -> void:
	index = i
	_sit_clip = sit_clip
	var model := (load(idle_sit_glb) as PackedScene).instantiate() as Node3D
	add_child(model)
	_ap = model.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if _ap == null:
		return
	for clip in [sit_clip, "Idle"]:
		if _ap.has_animation(clip):
			_ap.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
	# The walking clip lives in its own glb with the same rig: copy it into this player.
	if ResourceLoader.exists(walk_glb):
		var w := (load(walk_glb) as PackedScene).instantiate()
		var wap := w.find_child("AnimationPlayer", true, false) as AnimationPlayer
		if wap != null and not wap.get_animation_list().is_empty():
			var anim := wap.get_animation(wap.get_animation_list()[0]).duplicate() as Animation
			anim.loop_mode = Animation.LOOP_LINEAR
			_ap.get_animation_library("").add_animation("walk", anim)
		w.free()
	var acts_glb := idle_sit_glb.replace("_idle_sit.glb", "_acts.glb")
	if ResourceLoader.exists(acts_glb):
		var a := (load(acts_glb) as PackedScene).instantiate()
		var aap := a.find_child("AnimationPlayer", true, false) as AnimationPlayer
		if aap != null:
			for clip in aap.get_animation_list():
				if ACT_CLIPS.has(str(clip)):
					var anim := aap.get_animation(clip).duplicate() as Animation
					anim.loop_mode = Animation.LOOP_LINEAR
					_ap.get_animation_library("").add_animation(StringName(ACT_CLIPS[str(clip)]), anim)
		a.free()


func debug_info() -> String:
	return "%s state=%d act=%s spot=%s pos=%s path=%s" % [name, state, activity, spot_id, global_position, str(_path)]


func has_walk() -> bool:
	return _ap != null and _ap.has_animation("walk")


func is_present() -> bool:
	return state != State.GONE


func is_walking() -> bool:
	return state == State.WALK


func _play(clip: String, blend: float = BLEND) -> void:
	if _ap == null or not _ap.has_animation(clip):
		return
	if _ap.current_animation == clip:
		return
	_ap.play(clip, blend)


## Snap onto the log, sitting.
func sit_now() -> void:
	if state == State.GONE:
		return
	activity = "fire_sit"
	_sit_xf(Transform3D(Basis(Vector3.UP, seat_yaw), seat_pos), "seat", "", 0.0)


## Origin transform for sitting on a seat whose top centre is `seat_top` (global) facing `yaw`.
func seat_origin(seat_top: Vector3, yaw: float, hip_to_seat: float = 0.1) -> Transform3D:
	var fwd := Basis(Vector3.UP, yaw) * Vector3.BACK
	var p := seat_top + fwd * hips_z
	p.y = seat_top.y - (hips_y - hip_to_seat)
	return Transform3D(Basis(Vector3.UP, yaw), p)


func _sit_xf(xf: Transform3D, id: String, clip: String, blend: float) -> void:
	_path.clear()
	state = State.SIT
	spot_id = id
	_sit_origin = xf
	global_position = xf.origin
	rotation.y = xf.basis.get_euler().y
	_face_target = null
	var c := clip if not clip.is_empty() and _ap != null and _ap.has_animation(clip) else _sit_clip
	_play(c, blend)
	if _ap and blend == 0.0:
		_ap.seek(randf() * maxf(_ap.current_animation_length, 0.1), true)


## Eye point for cameras: the rig's "Head" bone (Meshy rigs have it), else a height guess.
func eye() -> Vector3:
	if _skel == null:
		for n in find_children("*", "Skeleton3D", true, false):
			_skel = n as Skeleton3D
			break
		if _skel != null:
			_head_bone = _skel.find_bone("Head")
	if _skel != null and _head_bone >= 0:
		return (_skel.global_transform * _skel.get_bone_global_pose(_head_bone)).origin + Vector3.UP * 0.06
	return global_position + Vector3.UP * (1.1 if state == State.SIT else 1.6)


## Sitting: turn the body around the hips (stays on the seat) toward a point, at most max_deg.
func lean_to(point: Vector3, max_deg: float, secs: float = 0.4) -> void:
	if state != State.SIT:
		face(point)
		return
	var base_yaw := seat_yaw if spot_id == "seat" else _lean_base_yaw()
	var base_pos := seat_pos if spot_id == "seat" else _lean_base_pos()
	var fwd := Basis(Vector3.UP, base_yaw) * Vector3.BACK
	var hips := base_pos - fwd * hips_z
	var d := point - hips
	var want := atan2(d.x, d.z)
	var dyaw := clampf(wrapf(want - base_yaw, -PI, PI), -deg_to_rad(max_deg), deg_to_rad(max_deg))
	var pos := hips + Basis(Vector3.UP, dyaw) * (base_pos - hips)
	var tw := create_tween().set_parallel(true)
	tw.tween_property(self, "global_position", pos, secs).set_trans(Tween.TRANS_SINE)
	tw.tween_property(self, "rotation:y", base_yaw + dyaw, secs).set_trans(Tween.TRANS_SINE)


func reset_lean(secs: float = 0.4) -> void:
	if state != State.SIT:
		stop_facing()
		return
	var tw := create_tween().set_parallel(true)
	tw.tween_property(self, "global_position", _lean_base_pos(), secs).set_trans(Tween.TRANS_SINE)
	tw.tween_property(self, "rotation:y", _lean_base_yaw(), secs).set_trans(Tween.TRANS_SINE)


func _lean_base_pos() -> Vector3:
	return seat_pos if spot_id == "seat" else _sit_origin.origin


func _lean_base_yaw() -> float:
	return seat_yaw if spot_id == "seat" else _sit_origin.basis.get_euler().y


func has_clip(clip: String) -> bool:
	return _ap != null and _ap.has_animation(clip)


func stand_at(pos: Vector3, yaw: float, id: String) -> void:
	_path.clear()
	state = State.STAND
	spot_id = id
	global_position = pos
	rotation.y = yaw
	_play("Idle", 0.0)


## Walk to a spot. Ends sitting if `sit` (the spot must be his seat), else standing facing `yaw`.
## `sit_xf`: origin transform to sit at on arrival (null = stand facing `yaw`). `clip` overrides the
## idle/sit clip at the spot when the rig has it (bought activity animations).
func walk_to(points: Array[Vector3], yaw: float, id: String, sit_xf: Variant = null, clip: String = "") -> void:
	if state == State.GONE or points.is_empty():
		return
	var sit := sit_xf != null
	_end_sit_xf = sit_xf if sit else Transform3D()
	_end_clip = clip
	if not has_walk():
		if sit:
			_sit_xf(_end_sit_xf, id, clip, 0.0)
		else:
			stand_at(points[-1], yaw, id)
		arrived.emit(self)
		return
	if state == State.SIT:
		# Stand up in place: step forward off the log to the ground.
		var fwd := Basis(Vector3.UP, rotation.y) * Vector3.BACK
		var p := global_position + fwd * 0.35
		p.y = _ground(p)
		global_position = p
	_path = points.duplicate()
	_end_yaw = yaw
	_end_sit = sit
	spot_id = id
	state = State.WALK
	_face_target = null
	_play("walk")


## Turn (while standing) toward a point, e.g. the player he talks to.
func face(point: Vector3) -> void:
	if state == State.STAND:
		_face_target = point


func stop_facing() -> void:
	_face_target = null


func vanish() -> void:
	state = State.GONE
	_path.clear()
	visible = false
	set_process(false)
	if _ap:
		_ap.stop()


func _ground(p: Vector3) -> float:
	return float(ground.call(p.x, p.z)) if ground.is_valid() else p.y


func _process(delta: float) -> void:
	if state == State.STAND and _face_target != null:
		var d: Vector3 = (_face_target as Vector3) - global_position
		_turn_toward(atan2(d.x, d.z), delta)
		return
	if state != State.WALK or _path.is_empty():
		return
	if player != null and player.global_position.distance_to(global_position) < PLAYER_CLEAR:
		_play("Idle")
		return
	_play("walk")
	var target := _path[0]
	var to := target - global_position
	to.y = 0.0
	var dist := to.length()
	if dist > 0.05:
		_turn_toward(atan2(to.x, to.z), delta)
	var step := WALK_SPEED * delta
	if dist <= step:
		global_position = Vector3(target.x, _ground(target), target.z)
		_path.remove_at(0)
		if _path.is_empty():
			_arrive()
		return
	var np := global_position + to / dist * step
	np.y = _ground(np)
	global_position = np


func _turn_toward(yaw: float, delta: float) -> void:
	var diff := wrapf(yaw - rotation.y, -PI, PI)
	rotation.y += clampf(diff, -TURN_SPEED * delta, TURN_SPEED * delta)


func _arrive() -> void:
	if _end_sit:
		_sit_xf(_end_sit_xf, spot_id, _end_clip, 0.3)
	else:
		state = State.STAND
		rotation.y = _end_yaw
		_play(_end_clip if has_clip(_end_clip) else "Idle", 0.3)
	arrived.emit(self)

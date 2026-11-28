class_name DigSpot
extends Node3D
## A fossil tooth stuck in the cave wall (design/PROC_CAVE.md 2). Placed by CaveBuilder only while
## the screen is black, never in view. Visible teeth show a pale tip that glints in the beam;
## deep ones are only a dark lump of rock (radar finds both). Taken by holding LMB or E.
## Node origin = on the wall surface, basis z = wall normal (out of the rock).

const GLINT_RANGE := 8.0
const GLINT_CONE := 30.0

var spot_id: String = ""
var spot_type: String = "wall"
var chamber_id: String = ""  # block id (chamber id or tunnel key)
var block: int = -1
var deep: bool = false
var extracted: bool = false
var revealed: bool = true  # kept for old callers (map marks): wall teeth need no reveal

var _lump: MeshInstance3D
var _tip: Node3D
var _glint: MeshInstance3D
var _glint_mat: StandardMaterial3D
var _hole: MeshInstance3D
var _player: Node3D


func setup(id: String, block_id: String, block_index: int, is_deep: bool, rock_mat: Material) -> void:
	spot_id = id
	chamber_id = block_id
	block = block_index
	deep = is_deep
	name = id
	add_to_group("dig_spots")
	var h := absi(hash(id))
	# Lump of harder rock around the tooth: a squashed sphere half sunk into the wall.
	_lump = MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.32
	sm.height = 0.5
	sm.radial_segments = 10
	sm.rings = 5
	_lump.mesh = sm
	_lump.scale = Vector3(1.15, 1.05, 0.3)
	if rock_mat != null:
		var m := rock_mat.duplicate() as ShaderMaterial
		if m != null:
			m.set_shader_parameter("tint", Vector3(0.55, 0.5, 0.44) if deep else Vector3(0.75, 0.68, 0.58))
			_lump.material_override = m
	add_child(_lump)
	if not deep:
		var variants: Array[String] = ["tooth_a", "tooth_b", "tooth_c", "tooth_d"]
		_tip = ModelLib.instance(variants[h % variants.size()])
		if _tip == null:
			var mi := MeshInstance3D.new()
			var pm := PrismMesh.new()
			pm.size = Vector3(0.1, 0.16, 0.03)
			mi.mesh = pm
			var tm := StandardMaterial3D.new()
			tm.albedo_color = Color(0.86, 0.8, 0.66)
			mi.material_override = tm
			_tip = mi
		add_child(_tip)
		# Fossil in the rock: the glb (1 m tall, tip +Y, flat face +Z) lies flat on the wall, face
		# out, half sunk, tip turned by the id so no two look the same.
		var roll := deg_to_rad(float(h % 120) - 60.0)
		var b := Basis(Vector3.BACK, roll)
		_tip.transform = Transform3D(b.scaled(Vector3.ONE * 0.5), b * Vector3(0.0, -0.24, 0.0) + Vector3(0.0, 0.0, 0.035))
		# Glint: a tiny additive spark that only shows in the beam.
		_glint = MeshInstance3D.new()
		var q := QuadMesh.new()
		q.size = Vector2(0.22, 0.22)
		_glint.mesh = q
		_glint_mat = StandardMaterial3D.new()
		_glint_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_glint_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_glint_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		_glint_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		_glint_mat.albedo_texture = _spark_tex()
		_glint_mat.albedo_color = Color(1.0, 0.95, 0.8, 0.0)
		_glint.material_override = _glint_mat
		_glint.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_glint.position = Vector3(0.0, 0.05, 0.12)
		add_child(_glint)
	# Dark pit left in the wall once the rock is broken out.
	_hole = MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.top_radius = 0.26
	disc.bottom_radius = 0.26
	disc.height = 0.01
	disc.radial_segments = 12
	_hole.mesh = disc
	_hole.rotation = Vector3(PI * 0.5, 0.0, 0.0)
	_hole.position = Vector3(0.0, 0.0, 0.02)
	var hm := StandardMaterial3D.new()
	hm.albedo_color = Color(0.05, 0.04, 0.035)
	hm.roughness = 1.0
	_hole.material_override = hm
	_hole.visible = false
	add_child(_hole)


static var _spark: Texture2D

static func _spark_tex() -> Texture2D:
	if _spark != null:
		return _spark
	var img := Image.create(32, 32, false, Image.FORMAT_RGBA8)
	for y in 32:
		for x in 32:
			var p := Vector2(x - 15.5, y - 15.5) / 15.5
			var star := maxf(1.0 - absf(p.x) * 6.0 - absf(p.y) * 0.9, 0.0) + maxf(1.0 - absf(p.y) * 6.0 - absf(p.x) * 0.9, 0.0)
			var core := maxf(1.0 - p.length() * 2.2, 0.0)
			var a := clampf(star * 0.8 + core, 0.0, 1.0)
			img.set_pixel(x, y, Color(1, 1, 1, a))
	_spark = ImageTexture.create_from_image(img)
	return _spark


func _process(_delta: float) -> void:
	if _glint == null or extracted:
		return
	if _player == null:
		_player = get_tree().get_first_node_in_group("player") as Node3D
	var a := 0.0
	var cam := get_viewport().get_camera_3d()
	if cam != null and _player != null and bool(_player.get("light_on")) and GameState.in_cave:
		var to := global_position - cam.global_position
		var d := to.length()
		if d < GLINT_RANGE:
			var ang := rad_to_deg((-cam.global_basis.z).angle_to(to))
			if ang < GLINT_CONE:
				var t := Time.get_ticks_msec() * 0.001
				var flick := 0.6 + 0.4 * sin(t * 7.0 + float(absi(hash(spot_id)) % 100))
				a = (1.0 - d / GLINT_RANGE) * (1.0 - ang / GLINT_CONE) * flick * 1.6
	_glint_mat.albedo_color.a = clampf(a, 0.0, 1.0)


func required_item() -> String:
	return ""


func reveal() -> void:
	pass


func extract() -> void:
	extracted = true
	_set_present(false)


## Puts the tooth back (the player broke down while carrying it). Only called under a black screen.
func restore() -> void:
	extracted = false
	_set_present(true)


func _set_present(on: bool) -> void:
	_lump.visible = on
	if _tip != null:
		_tip.visible = on
	if _glint != null:
		_glint.visible = on
	_hole.visible = not on

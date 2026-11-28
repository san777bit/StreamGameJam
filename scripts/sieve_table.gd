class_name SieveTable
extends CanvasLayer
## Camp processing table mini-game "Промывка и выбор", played in the 3D world: the camera
## flies over the washing table, the player washes a sieve of silt (hold LMB and move the
## mouse), then clicks the megalodon tooth among pebbles, shells and dark decoy chips.
## This node owns only the small 2D caption/progress/button overlay; the caller sets the
## game phase / mouse mode and awaits finished.

signal finished(found: bool)

const HAND_FONT := "res://assets/fonts/Caveat.ttf"
const INK := Color("#2A2F55")
const INK_RED := Color("#7A1E14")
const PAPER := Color("#EAD9B5")

const K_PEBBLE := 0
const K_SHELL := 1
const K_DECOY := 2
const K_TOOTH := 3

const SIEVE_DIAMETER := 0.55
const MESH_R := 0.215  # wire mesh radius (inside the rim)
const MESH_Y := 0.05  # wire mesh height above the table top
const FILL_R := 0.185  # contents scatter radius
const WASH_PER_PX := 1.0 / 9000.0
const PICK_AT := 75.0
const PICK_PX := 22.0
const FOUND_HOLD := 1.0
const CAM_TIME := 0.5
const CAM_OFFSET := Vector3(0.0, 0.64, 0.22)  # above and toward the player, in table space
const CAM_FOV := 55.0

const CAP_WASH := "Промой пробу: зажми ЛКМ и води мышью"
const CAP_PICK := "Найди зуб среди камней и кликни по нему"

class Item:
	var kind: int = 0
	var node: Node3D
	var base_pos: Vector3
	var base_basis: Basis
	var meshes: Array[MeshInstance3D] = []
	var phase: float = 0.0
	var hop: float = 0.0
	var lift: float = 0.0
	var scl := Vector3.ONE

var _root: Control
var _caption_panel: PanelContainer
var _caption: Label
var _prog_panel: PanelContainer
var _prog: Label
var _btn: Button
var _scrape: AudioStreamPlayer
var _chime: AudioStreamPlayer
var _font: Font

var _open := false
var _closing := false
var _found := false
var _pick_phase := false
var _lmb := false
var _fake_mouse := false
var _mouse := Vector2.ZERO
var _last_m := Vector2.ZERO
var _have_last := false
var _mvel := Vector2.ZERO
var _fs := 1.0
var _time := 0.0
var _energy := 0.0
var _moving_t := 0.0
var _note_t := 0.0
var _found_t := 0.0
var _wash := 0.0

var _xf := Transform3D.IDENTITY
var _scene: Node3D  # in-world root, placed at the table top
var _shaker: Node3D  # sieve + contents + silt, shakes while washing
var _cam: Camera3D
var _prev_cam: Camera3D
var _prev_cam_xf := Transform3D.IDENTITY
var _prev_fov := 75.0
var _cam_tween: Tween
var _light: OmniLight3D
var _silt: MeshInstance3D
var _silt_mat: ShaderMaterial
var _silt_rim: MeshInstance3D
var _drips: CPUParticles3D
var _splash: CPUParticles3D
var _hover_mat: StandardMaterial3D
var _glow_mat: StandardMaterial3D
var _items: Array[Item] = []
var _tooth: Item
var _hover: Item
var _tooth_glow: OmniLight3D

var _sh_off := Vector3.ZERO
var _sh_vel := Vector3.ZERO
var _tilt := Vector2.ZERO
var _tilt_vel := Vector2.ZERO


func _ready() -> void:
	layer = 12
	visible = false
	_font = _hand_font()
	_build_ui()
	get_viewport().size_changed.connect(_on_resized)


func open(sample_seed: int, top_xf: Transform3D) -> void:
	_free_scene()
	_open = true
	_closing = false
	_found = false
	_pick_phase = false
	_lmb = false
	_have_last = false
	_hover = null
	_mvel = Vector2.ZERO
	_energy = 0.0
	_moving_t = 0.0
	_note_t = 0.0
	_found_t = 0.0
	_wash = 0.0
	_sh_off = Vector3.ZERO
	_sh_vel = Vector3.ZERO
	_tilt = Vector2.ZERO
	_tilt_vel = Vector2.ZERO
	_fake_mouse = false
	_xf = top_xf
	visible = true
	_layout()
	_build_world(sample_seed)
	_start_camera()
	_set_caption(CAP_WASH, false)
	_update_prog()


func is_open() -> bool:
	return _open


func _exit_tree() -> void:
	_free_scene()


# ---------------------------------------------------------------- UI

func _hand_font() -> Font:
	if ResourceLoader.exists(HAND_FONT):
		var fv := FontVariation.new()
		fv.base_font = load(HAND_FONT) as Font
		fv.variation_opentype = {"wght": 600}
		return fv
	return ThemeDB.fallback_font


func _paper_style() -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = PAPER
	sb.border_color = INK
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(4)
	sb.content_margin_left = 14
	sb.content_margin_right = 14
	sb.content_margin_top = 4
	sb.content_margin_bottom = 4
	sb.shadow_color = Color(0, 0, 0, 0.35)
	sb.shadow_size = 6
	sb.shadow_offset = Vector2(3, 4)
	return sb


func _mk_label(parent: Control, align: HorizontalAlignment) -> Label:
	var l := Label.new()
	l.add_theme_font_override("font", _font)
	l.add_theme_color_override("font_color", INK)
	l.horizontal_alignment = align
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l


func _build_ui() -> void:
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)

	_prog_panel = PanelContainer.new()
	_prog_panel.add_theme_stylebox_override("panel", _paper_style())
	_prog_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_prog_panel)
	_prog = _mk_label(_prog_panel, HORIZONTAL_ALIGNMENT_LEFT)

	_caption_panel = PanelContainer.new()
	_caption_panel.add_theme_stylebox_override("panel", _paper_style())
	_caption_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_caption_panel)
	_caption = _mk_label(_caption_panel, HORIZONTAL_ALIGNMENT_CENTER)

	_btn = Button.new()
	_btn.text = "Отложить"
	_btn.focus_mode = Control.FOCUS_NONE
	_btn.add_theme_font_override("font", _font)
	for c in ["font_color", "font_hover_color", "font_pressed_color"]:
		_btn.add_theme_color_override(c, INK)
	var nb := _paper_style()
	var hb := _paper_style()
	hb.bg_color = PAPER.lightened(0.25)
	_btn.add_theme_stylebox_override("normal", nb)
	_btn.add_theme_stylebox_override("hover", hb)
	_btn.add_theme_stylebox_override("pressed", hb)
	_btn.pressed.connect(func() -> void: _close(false))
	_root.add_child(_btn)

	_scrape = AudioStreamPlayer.new()
	_scrape.stream = Sfx.dig_scrape()
	_scrape.volume_db = -10.0
	add_child(_scrape)
	_chime = AudioStreamPlayer.new()
	_chime.stream = Sfx.chime()
	add_child(_chime)


func _on_resized() -> void:
	if _open:
		_layout()


func _layout() -> void:
	var vp := get_viewport().get_visible_rect().size
	_fs = vp.y / 720.0
	_caption.add_theme_font_size_override("font_size", int(round(30.0 * _fs)))
	_prog.add_theme_font_size_override("font_size", int(round(28.0 * _fs)))
	_btn.add_theme_font_size_override("font_size", int(round(28.0 * _fs)))
	var cw := minf(vp.x * 0.7, 760.0 * _fs)
	var ch := 52.0 * _fs
	_caption_panel.size = Vector2(cw, ch)
	_caption_panel.position = Vector2((vp.x - cw) * 0.5, vp.y - ch - 28.0 * _fs)
	_prog_panel.size = Vector2.ZERO
	_prog_panel.position = Vector2(24.0 * _fs, 22.0 * _fs)
	_btn.size = Vector2.ZERO
	_btn.custom_minimum_size = Vector2(150.0 * _fs, 44.0 * _fs)
	_btn.position = Vector2(vp.x - 190.0 * _fs, vp.y - 70.0 * _fs)


func _set_caption(t: String, red: bool) -> void:
	_caption.text = t
	_caption.add_theme_color_override("font_color", INK_RED if red else INK)


func _update_prog() -> void:
	_prog.text = "Промыто: %d%%" % int(round(minf(_wash, 1.0) * 100.0))
	_prog_panel.size = Vector2.ZERO


# ---------------------------------------------------------------- 3D world

func _free_scene() -> void:
	if _cam_tween != null and _cam_tween.is_valid():
		_cam_tween.kill()
	if _scene != null and is_instance_valid(_scene):
		_scene.queue_free()
	_scene = null
	_cam = null
	_items.clear()
	_tooth = null
	_hover = null


func _mat(c: Color, rough: float = 0.9) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	return m


func _collect_meshes(n: Node, out: Array[MeshInstance3D]) -> void:
	if n is MeshInstance3D:
		out.append(n as MeshInstance3D)
	for c in n.get_children():
		_collect_meshes(c, out)


## Model scaled so its largest dimension is `size`, centred on its bounds; null-safe (sphere fallback).
func _fit(model: String, size: float) -> Node3D:
	var wrap := Node3D.new()
	var inst := ModelLib.instance(model)
	if inst == null:
		var mi := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = size * 0.5
		sm.height = size
		mi.mesh = sm
		mi.material_override = _mat(Color(0.5, 0.47, 0.42))
		wrap.add_child(mi)
		wrap.set_meta("dims", Vector3(size, size, size))
		return wrap
	var b := ModelLib.bounds(inst)
	var s := size / maxf(0.001, maxf(b.size.x, maxf(b.size.y, b.size.z)))
	inst.scale = Vector3.ONE * s
	inst.position = -(b.position + b.size * 0.5) * s
	wrap.add_child(inst)
	wrap.set_meta("dims", b.size * s)
	return wrap


func _build_world(sample_seed: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = sample_seed
	_scene = Node3D.new()
	_scene.name = "SieveTable3D"
	get_tree().current_scene.add_child(_scene)
	_scene.global_transform = _xf

	_hover_mat = StandardMaterial3D.new()
	_hover_mat.albedo_color = Color(1.0, 0.92, 0.55, 0.30)
	_hover_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_hover_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_glow_mat = StandardMaterial3D.new()
	_glow_mat.albedo_color = Color(1.0, 0.85, 0.4, 0.35)
	_glow_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_glow_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	_light = OmniLight3D.new()
	_light.light_color = Color(1.0, 0.82, 0.58)
	_light.light_energy = 1.2
	_light.omni_range = 2.5
	_light.position = Vector3(0.0, 0.95, 0.2)
	_scene.add_child(_light)

	_shaker = Node3D.new()
	_scene.add_child(_shaker)
	_build_sieve()
	_build_contents(rng)
	_build_silt(sample_seed)
	_build_particles()


func _build_sieve() -> void:
	var sv := ModelLib.instance("sieve_user")
	if sv != null:
		var b := ModelLib.bounds(sv)
		var s := SIEVE_DIAMETER / maxf(0.001, maxf(b.size.x, b.size.z))
		sv.scale = Vector3.ONE * s
		sv.position = Vector3(-(b.position.x + b.size.x * 0.5) * s, -b.position.y * s,
			-(b.position.z + b.size.z * 0.5) * s)
		_shaker.add_child(sv)
	else:
		var rim := MeshInstance3D.new()
		var tm := TorusMesh.new()
		tm.inner_radius = SIEVE_DIAMETER * 0.5 - 0.02
		tm.outer_radius = SIEVE_DIAMETER * 0.5
		rim.mesh = tm
		rim.position.y = 0.05
		rim.material_override = _mat(Color(0.45, 0.32, 0.2))
		_shaker.add_child(rim)
	# wire mesh: a disc with a grid alpha-scissor texture
	var disc := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = MESH_R
	cm.bottom_radius = MESH_R
	cm.height = 0.002
	cm.radial_segments = 40
	cm.rings = 1
	disc.mesh = cm
	var gm := StandardMaterial3D.new()
	gm.albedo_texture = _make_grid_texture()
	gm.albedo_color = Color(0.34, 0.33, 0.32)
	gm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	gm.alpha_scissor_threshold = 0.5
	gm.cull_mode = BaseMaterial3D.CULL_DISABLED
	gm.uv1_scale = Vector3(44.0, 44.0, 1.0)
	gm.uv1_offset = Vector3(-22.0, -22.0, 0.0)
	gm.metallic = 0.6
	gm.roughness = 0.45
	disc.material_override = gm
	disc.position.y = MESH_Y
	disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_shaker.add_child(disc)


func _make_grid_texture() -> ImageTexture:
	var img := Image.create(16, 16, false, Image.FORMAT_RGBA8)
	img.fill(Color(1, 1, 1, 0))
	for i in 16:
		for k in [0, 1]:
			img.set_pixel(i, k, Color.WHITE)
			img.set_pixel(k, i, Color.WHITE)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


func _add_item(kind: int, node: Node3D, pos: Vector3, basis: Basis, rng: RandomNumberGenerator) -> Item:
	var it := Item.new()
	it.kind = kind
	it.node = node
	it.base_pos = pos
	it.base_basis = basis
	it.phase = rng.randf() * TAU
	it.scl = node.scale
	node.transform = Transform3D(basis * Basis.from_scale(it.scl), pos)
	_shaker.add_child(node)
	_collect_meshes(node, it.meshes)
	_items.append(it)
	return it


func _build_contents(rng: RandomNumberGenerator) -> void:
	_items.clear()
	# spec: [kind, size] ; tooth first so it gets a free spot
	var specs: Array[Vector2] = [Vector2(K_TOOTH, 0.06)]
	for i in 3:
		specs.append(Vector2(K_DECOY, rng.randf_range(0.03, 0.045)))
	for i in 4:
		specs.append(Vector2(K_SHELL, rng.randf_range(0.03, 0.045)))
	var n_peb := rng.randi_range(20, 24)
	for i in n_peb:
		specs.append(Vector2(K_PEBBLE, rng.randf_range(0.02, 0.05)))
	var placed: Array[Vector3] = []  # x,z,radius
	var order: Array[Item] = []
	for sp in specs:
		var kind := int(sp.x)
		var sz := sp.y
		var rad := sz * 0.5
		var best := Vector2.ZERO
		for t in 50:
			var a := rng.randf() * TAU
			var d := sqrt(rng.randf()) * (FILL_R - rad)
			best = Vector2(cos(a), sin(a)) * d
			var ok := true
			for o in placed:
				var k := 0.55 if kind == K_PEBBLE else 0.8
				if best.distance_to(Vector2(o.x, o.y)) < (rad + o.z) * k:
					ok = false
					break
			if ok:
				break
		placed.append(Vector3(best.x, best.y, rad))
		var yaw := rng.randf() * TAU
		var node: Node3D
		var basis := Basis.IDENTITY
		var y := MESH_Y
		match kind:
			K_TOOTH:
				var tn: String = "tooth_" + ["a", "b", "c", "d"][rng.randi() % 4]
				node = _fit(tn, sz)
				var dims: Vector3 = node.get_meta("dims")
				# lying flat: flat face (+Z) up, tip along -Z, then yawed; small roll for naturalness
				basis = Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, deg_to_rad(-90.0 + rng.randf_range(-6.0, 6.0)))
				y += dims.z * 0.18
			K_SHELL:
				node = Node3D.new()
				var mi := MeshInstance3D.new()
				var sm := SphereMesh.new()
				sm.radius = sz * 0.5
				sm.height = sz
				sm.radial_segments = 12
				sm.rings = 6
				mi.mesh = sm
				mi.scale = Vector3(1.0, 0.22, rng.randf_range(0.55, 0.85))
				var sc := Color(0.74, 0.69, 0.57).darkened(rng.randf_range(0.0, 0.15))
				mi.material_override = _mat(sc, 0.55)
				node.add_child(mi)
				basis = Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, deg_to_rad(rng.randf_range(-15.0, 15.0)))
				y += sz * 0.07
			K_DECOY:
				node = _fit("rock_b" if rng.randf() < 0.5 else "rock_a", sz)
				node.scale = Vector3(1.15, 0.5, 0.8)
				var dm := _mat(Color(0.12, 0.11, 0.11).lightened(rng.randf_range(0.0, 0.08)), 0.85)
				var ms: Array[MeshInstance3D] = []
				_collect_meshes(node, ms)
				for m in ms:
					m.material_override = dm
				basis = Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, deg_to_rad(rng.randf_range(-12.0, 12.0)))
				y += sz * 0.12
			_:
				node = _fit("rock_a" if rng.randf() < 0.5 else "rock_b", sz)
				node.scale = Vector3(rng.randf_range(0.9, 1.25), rng.randf_range(0.6, 0.9), rng.randf_range(0.9, 1.2))
				basis = Basis.from_euler(Vector3(rng.randf_range(-0.4, 0.4), yaw, rng.randf_range(-0.4, 0.4)))
				y += sz * 0.22
		var it := _add_item(kind, node, Vector3(best.x, y, best.y), basis, rng)
		order.append(it)
	_tooth = order[0]


func _build_silt(sample_seed: int) -> void:
	var nz := FastNoiseLite.new()
	nz.seed = sample_seed
	nz.frequency = 0.035
	nz.fractal_octaves = 3
	var img := Image.create(128, 128, false, Image.FORMAT_L8)
	for y in 128:
		for x in 128:
			var v := nz.get_noise_2d(x, y) * 0.5 + 0.5
			v = clampf((v - 0.5) * 2.4 + 0.5, 0.0, 1.0)
			img.set_pixel(x, y, Color(v, v, v))
	var tex := ImageTexture.create_from_image(img)
	var sh := Shader.new()
	sh.code = """shader_type spatial;
render_mode blend_mix, cull_disabled, depth_draw_never;
uniform sampler2D noise_tex : repeat_enable, filter_linear;
uniform float wash = 0.0;
uniform vec4 tint : source_color = vec4(0.36, 0.26, 0.17, 1.0);
varying vec2 lp;
void vertex() { lp = VERTEX.xz; }
void fragment() {
	float n = texture(noise_tex, lp * 5.0).r;
	float n2 = texture(noise_tex, lp * 9.0 + 0.37).r;
	float a = clamp((n + 0.14 - wash * 1.3) / 0.14, 0.0, 1.0);
	ALBEDO = tint.rgb * (0.85 + 0.3 * n2) * mix(0.65, 1.0, a);
	ALPHA = a * 0.97;
	ROUGHNESS = 0.35;
	SPECULAR = 0.5;
}
"""
	_silt_mat = ShaderMaterial.new()
	_silt_mat.shader = sh
	_silt_mat.set_shader_parameter("noise_tex", tex)
	_silt = MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = MESH_R
	sm.height = MESH_R
	sm.is_hemisphere = true
	sm.radial_segments = 40
	sm.rings = 8
	_silt.mesh = sm
	_silt.material_override = _silt_mat
	_silt.position.y = MESH_Y
	_silt.scale = Vector3(1.0, 0.16, 1.0)
	_silt_rim = MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = MESH_R
	cyl.bottom_radius = MESH_R
	cyl.height = 0.014
	cyl.radial_segments = 40
	cyl.rings = 1
	_silt_rim.mesh = cyl
	_silt_rim.material_override = _silt_mat
	_silt_rim.position.y = MESH_Y + 0.007
	_silt_rim.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_shaker.add_child(_silt_rim)
	_silt.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_shaker.add_child(_silt)


func _particle_mesh(r: float, col: Color) -> SphereMesh:
	var m := SphereMesh.new()
	m.radius = r
	m.height = r * 2.0
	m.radial_segments = 6
	m.rings = 3
	var mt := StandardMaterial3D.new()
	mt.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mt.albedo_color = col
	m.material = mt
	return m


func _build_particles() -> void:
	_drips = CPUParticles3D.new()
	_drips.emitting = false
	_drips.amount = 36
	_drips.lifetime = 0.2
	_drips.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	_drips.emission_ring_axis = Vector3.UP
	_drips.emission_ring_radius = SIEVE_DIAMETER * 0.5
	_drips.emission_ring_inner_radius = SIEVE_DIAMETER * 0.5 - 0.01
	_drips.emission_ring_height = 0.0
	_drips.direction = Vector3(0, -1, 0)
	_drips.spread = 20.0
	_drips.initial_velocity_min = 0.1
	_drips.initial_velocity_max = 0.3
	_drips.gravity = Vector3(0, -9.8, 0)
	_drips.mesh = _particle_mesh(0.006, Color(0.36, 0.26, 0.16))
	_drips.position = Vector3(0, 0.07, 0)
	_scene.add_child(_drips)
	_splash = CPUParticles3D.new()
	_splash.emitting = false
	_splash.amount = 24
	_splash.lifetime = 0.5
	_splash.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	_splash.emission_sphere_radius = 0.17
	_splash.direction = Vector3(0, 1, 0)
	_splash.spread = 45.0
	_splash.initial_velocity_min = 0.2
	_splash.initial_velocity_max = 0.5
	_splash.gravity = Vector3(0, -3.5, 0)
	_splash.mesh = _particle_mesh(0.0035, Color(0.7, 0.8, 0.88))
	_splash.position = Vector3(0, MESH_Y + 0.03, 0)
	_scene.add_child(_splash)


# ---------------------------------------------------------------- camera

func _start_camera() -> void:
	_prev_cam = get_viewport().get_camera_3d()
	_cam = Camera3D.new()
	_cam.fov = CAM_FOV
	_cam.near = 0.03
	_scene.add_child(_cam)
	var from := _xf
	_prev_fov = 75.0
	if _prev_cam != null:
		from = _prev_cam.global_transform
		_prev_fov = _prev_cam.fov
		_prev_cam_xf = from
	_cam.global_transform = from
	_cam.fov = _prev_fov
	_cam.make_current()
	var target := _cam_target()
	_tween_cam(target, CAM_FOV, null)


func _cam_target() -> Transform3D:
	var pos := _xf * CAM_OFFSET
	var look := _xf * Vector3(0, MESH_Y, 0)
	var t := Transform3D(Basis.IDENTITY, pos)
	t = t.looking_at(look, Vector3.UP)
	return t


func _tween_cam(to: Transform3D, fov: float, done: Variant) -> void:
	if _cam_tween != null and _cam_tween.is_valid():
		_cam_tween.kill()
	var from := _cam.global_transform
	var f0 := _cam.fov
	_cam_tween = create_tween()
	_cam_tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_cam_tween.tween_method(func(k: float) -> void:
		if _cam != null and is_instance_valid(_cam):
			_cam.global_transform = from.interpolate_with(to, k)
			_cam.fov = lerpf(f0, fov, k), 0.0, 1.0, CAM_TIME)
	if done is Callable:
		_cam_tween.tween_callback(done as Callable)


# ---------------------------------------------------------------- washing / picking

## Adds wash progress (1.0 = fully clean); also used by the preview tool.
func _add_wash(amount: float) -> void:
	if _found:
		return
	_wash = minf(1.0, _wash + amount)
	_update_prog()
	if _silt_mat != null:
		_silt_mat.set_shader_parameter("wash", _wash)
		_silt.scale.y = lerpf(0.16, 0.05, _wash)
		_silt.visible = _wash < 0.995
		_silt_rim.visible = _silt.visible
		_silt_rim.scale.y = lerpf(1.0, 0.3, _wash)
		_silt_rim.position.y = MESH_Y + 0.007 * _silt_rim.scale.y
	if not _pick_phase and _wash * 100.0 >= PICK_AT:
		_pick_phase = true
		_set_caption(CAP_PICK, false)
		_note_t = 0.0


func _sieve_screen() -> Vector2:
	# screen centre and radius (px) of the sieve
	var cam := _cam
	var c := cam.unproject_position(_scene.global_transform * Vector3(0, MESH_Y, 0))
	var e := cam.unproject_position(_scene.global_transform * Vector3(SIEVE_DIAMETER * 0.5, MESH_Y, 0))
	return Vector2(c.distance_to(e), 0.0)


func _item_at(px: Vector2) -> Item:
	if _cam == null:
		return null
	var best: Item = null
	var best_d := PICK_PX * _fs
	for it in _items:
		var wp := it.node.global_position
		if _cam.is_position_behind(wp):
			continue
		var d := _cam.unproject_position(wp).distance_to(px)
		if d < best_d:
			best_d = d
			best = it
	return best


func _try_pick(px: Vector2) -> void:
	var it := _item_at(px)
	if it == null:
		return
	if it == _tooth:
		_found = true
		_found_t = 0.0
		_hover = null
		_set_hover(_tooth, false)
		for m in _tooth.meshes:
			m.material_overlay = _glow_mat
		_tooth_glow = OmniLight3D.new()
		_tooth_glow.light_color = Color(1.0, 0.85, 0.45)
		_tooth_glow.light_energy = 0.0
		_tooth_glow.omni_range = 0.6
		_tooth.node.add_child(_tooth_glow)
		_set_caption("Зуб! Целый.", false)
		_chime.play()
		_scrape.stop()
		_drips.emitting = false
		_splash.emitting = false
	else:
		it.hop = 0.001
		var t := "Камень."
		if it.kind == K_SHELL:
			t = "Обломок раковины."
		elif it.kind == K_DECOY:
			t = "Просто осколок."
		_set_caption(t, true)
		_note_t = 1.6


func _set_hover(it: Item, on: bool) -> void:
	if it == null or it == _tooth and _found:
		return
	for m in it.meshes:
		m.material_overlay = _hover_mat if on else null


# ---------------------------------------------------------------- input

func _btn_hit(px: Vector2) -> bool:
	return _btn.get_global_rect().has_point(px)


func _input(event: InputEvent) -> void:
	if not _open:
		return
	if event is InputEventKey:
		var k := event as InputEventKey
		if k.pressed and not k.echo and k.keycode == KEY_ESCAPE:
			get_viewport().set_input_as_handled()
			_close(false)
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index != MOUSE_BUTTON_LEFT:
			return
		if mb.pressed:
			if _btn_hit(mb.position):
				return
			_lmb = true
			_have_last = false
			if _pick_phase and not _found:
				_try_pick(mb.position)
		else:
			_lmb = false


func _process(delta: float) -> void:
	if not _open or _cam == null or _scene == null:
		return
	_time += delta
	if not _fake_mouse:
		_mouse = get_viewport().get_mouse_position()
	var washing := false
	var raw_vel := Vector2.ZERO
	if _lmb and not _found and not _closing:
		if _have_last:
			var d := _mouse - _last_m
			raw_vel = d / maxf(delta, 0.0001)
			var sv := _sieve_screen()
			var c := _cam.unproject_position(_scene.global_transform * Vector3(0, MESH_Y, 0))
			if d.length() > 0.5 and _mouse.distance_to(c) < sv.x * 1.25:
				washing = true
				if not _pick_phase or _wash < 1.0:
					_add_wash(minf(d.length(), 160.0 * _fs) / _fs * WASH_PER_PX)
				_energy = minf(1.0, _energy + d.length() * 0.01)
		_last_m = _mouse
		_have_last = true
	else:
		_have_last = false
	_energy = maxf(0.0, _energy - delta * 1.6)
	_moving_t = 0.15 if washing else maxf(0.0, _moving_t - delta)
	var active := _moving_t > 0.0 and not _found
	_drips.emitting = active and _wash < 0.97
	_splash.emitting = active
	if active:
		if not _scrape.playing:
			_scrape.play()
	elif _scrape.playing:
		_scrape.stop()
	_update_shake(delta, raw_vel / _fs if washing else Vector2.ZERO)
	_update_items(delta)
	if _note_t > 0.0:
		_note_t -= delta
		if _note_t <= 0.0 and not _found:
			_set_caption(CAP_PICK if _pick_phase else CAP_WASH, false)
	var h: Item = null
	if _pick_phase and not _found and not _closing and not _btn_hit(_mouse):
		h = _item_at(_mouse)
	if h != _hover:
		_set_hover(_hover, false)
		_set_hover(h, true)
		_hover = h
	if _found:
		_found_t += delta
		if _found_t >= FOUND_HOLD and not _closing:
			_close(true)


func _update_shake(delta: float, vel: Vector2) -> void:
	_mvel = _mvel.lerp(vel, 1.0 - exp(-delta * 16.0))
	var tgt := Vector3(_mvel.x, 0.0, _mvel.y) * 0.00003
	if tgt.length() > 0.03:
		tgt = tgt.normalized() * 0.03
	var acc := (tgt - _sh_off) * 320.0 - _sh_vel * 20.0
	_sh_vel += acc * delta
	_sh_off += _sh_vel * delta
	var ttilt := Vector2(_mvel.y, -_mvel.x) * 0.00014
	var lim := deg_to_rad(8.0)
	ttilt = Vector2(clampf(ttilt.x, -lim, lim), clampf(ttilt.y, -lim, lim))
	var tacc := (ttilt - _tilt) * 260.0 - _tilt_vel * 18.0
	_tilt_vel += tacc * delta
	_tilt += _tilt_vel * delta
	_shaker.transform = Transform3D(Basis.from_euler(Vector3(_tilt.x, 0.0, _tilt.y)), _sh_off)


func _update_items(delta: float) -> void:
	for it in _items:
		var pos := it.base_pos
		var bas := it.base_basis
		if it == _tooth and _found:
			it.lift = minf(1.0, it.lift + delta / 0.4)
			var e := it.lift * it.lift * (3.0 - 2.0 * it.lift)
			pos += Vector3(0.0, 0.08 * e, 0.0)
			var up_q := Basis(Vector3.RIGHT, deg_to_rad(-50.0)).get_rotation_quaternion()
			var cur := it.base_basis.get_rotation_quaternion()
			bas = Basis(cur.slerp(up_q, e))
			bas = Basis(Vector3.UP, sin(_time * 1.5) * 0.15 * e) * bas
			if _tooth_glow != null:
				_tooth_glow.light_energy = 0.5 * e
				_tooth_glow.position = Vector3(0, 0, 0.04)
				_glow_mat.albedo_color.a = 0.12 + 0.06 * sin(_time * 4.0)
		else:
			if _energy > 0.0:
				var j := Vector3(sin(_time * 23.0 + it.phase), 0.0, cos(_time * 19.0 + it.phase * 1.3))
				pos += j * 0.0025 * _energy
				pos.y += absf(sin(_time * 31.0 + it.phase)) * 0.004 * _energy
				bas = Basis(Vector3.UP, sin(_time * 17.0 + it.phase) * 0.12 * _energy) * bas
			if it.hop > 0.0:
				it.hop += delta
				if it.hop > 0.3:
					it.hop = 0.0
				else:
					pos.y += sin(it.hop / 0.3 * PI) * 0.018
			var target := 0.01 if it == _hover else 0.0
			it.lift = lerpf(it.lift, target, 1.0 - exp(-delta * 14.0))
			pos.y += it.lift
		it.node.transform = Transform3D(bas * Basis.from_scale(it.scl), pos)


func _close(found: bool) -> void:
	if not _open or _closing:
		return
	_closing = true
	_open = false
	_lmb = false
	_scrape.stop()
	if _drips != null:
		_drips.emitting = false
		_splash.emitting = false
	visible = false
	if _cam != null and _prev_cam != null and is_instance_valid(_prev_cam):
		var back := _prev_cam.global_transform
		_tween_cam(back, _prev_fov, func() -> void: _finish_close(found))
	else:
		_finish_close(found)


func _finish_close(found: bool) -> void:
	if _prev_cam != null and is_instance_valid(_prev_cam):
		_prev_cam.make_current()
	_free_scene()
	finished.emit(found)

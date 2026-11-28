class_name ToolViewmodel
extends Node3D
## First-person item viewmodels (no hands) for radar, sieve and camera, bottom left of the screen.
## Child of the player's camera, next to the flashlight viewmodel. Driven by Player state/signals.

const BASE_POS := Vector3(-0.28, -0.26, -0.55)
const EYE_POS := Vector3(0.14, -0.13, -0.36)  # raised a little, stays on the right
const RIGHT_POS := Vector3(0.2, -0.2, -0.45)  # the camera replaces the flashlight in the right hand
const FLASH_ENERGY := 7.0  # lights the scene ahead without whiting out a near wall
const MANUAL_HOLD := 8.0  # after 1/2 or the wheel, no auto tool choice for this long
const FIT := 0.29  # max horizontal size of the glb models, metres
const SWAP_TIME := 0.2
const SWAP_DROP := 0.2
const RADAR_RANGE := 14.0
const RADAR_IDLE_PITCH := 58.0  # tablet leans back toward the player
const RADAR_DIG_TILT := 30.0
const SIEVE_IDLE_PITCH := 20.0
const FLASH_RAISE := 0.12
const FLASH_HOLD := 0.04
const FLASH_RETURN := 0.25
const FLASH_RECOIL := 0.25
const EXTRACT_TIME := 0.4
const RING_TIME := 0.35

var player: Player
var selected: String = ""  # item id the player wants in hand
var shown: String = ""  # item id currently displayed

var _t: float = 0.0
var _bob_t: float = 0.0
var _swap_t: float = -1.0
var _kick: float = 0.0
var _bar_flash: float = 0.0
var _ring_t: float = -1.0
var _ring_dig_timer: float = 0.0
var _dig_blend: float = 0.0
var _extract_t: float = -1.0
var _fl_t: float = -1.0
var _fl_fired: bool = false
var _flash_alpha: float = 0.0
var _burst_t: float = -1.0
var _lit: int = 0
var _bar_timer: float = 0.0

var _radar: Node3D
var _sieve: Node3D
var _cam: Node3D
var _bars: Array[MeshInstance3D] = []
var _bar_mats: Array[StandardMaterial3D] = []
var _ring: MeshInstance3D
var _ring_mat: StandardMaterial3D
var _sand: CPUParticles3D
var _tooth: Node3D
var _heap: MeshInstance3D
var _lamp_mat: StandardMaterial3D
var _flash_rect: ColorRect
var _burst: SpotLight3D
var _manual_t: float = 0.0


func setup(p: Player) -> void:
	player = p
	name = "ToolViewmodel"
	_build_radar()
	_build_sieve()
	selected = _default_selection()
	shown = selected
	GameState.equipment_changed.connect(_on_equipment_changed)
	player.radar_beeped.connect(_on_beep)
	player.tooth_extracted.connect(_on_tooth_extracted)
	_apply_visibility()


# ---------------------------------------------------------------- selection

func _default_selection() -> String:
	for id in GameState.equipped:
		if id == "radar" or id == "sieve":
			return id
	return ""


func _on_equipment_changed(_items: Array) -> void:
	selected = _default_selection()


func select_slot(i: int) -> void:
	if player.dig_tool != "" or i >= GameState.equipped.size():
		return
	var id := GameState.equipped[i]
	if id == "radar" or id == "sieve":
		selected = id
		_manual_t = MANUAL_HOLD


func cycle(dir: int) -> void:
	var n := GameState.equipped.size()
	if player.dig_tool != "" or n < 2:
		return
	var i := GameState.equipped.find(selected)
	if i < 0:
		i = 0
	selected = GameState.equipped[posmod(i + dir, n)]
	if selected != "radar" and selected != "sieve":
		selected = _default_selection()
	_manual_t = MANUAL_HOLD


# ---------------------------------------------------------------- build

func _mat(color: Color, rough: float = 0.7, glow: float = 0.3) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = rough
	m.emission_enabled = true  # faint self-light so the viewmodel reads in the dark cave
	m.emission = color
	m.emission_energy_multiplier = glow
	return m


func _glow_mat(color: Color, energy: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = energy
	return m


func _box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	mi.mesh = b
	mi.material_override = mat
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


## Loads a glb, centres it on its AABB and scales its widest horizontal side to `fit` metres.
## Returns [node, scale, size_in_metres] or an empty array when the model is missing.
func _fit_model(model: String, fit: float, parent: Node3D) -> Array:
	var m := ModelLib.instance(model)
	if m == null:
		return []
	var bb := ModelLib.bounds(m)
	var s := fit / maxf(maxf(bb.size.x, bb.size.z), 0.001)
	var holder := Node3D.new()
	holder.name = "Fit_" + model
	parent.add_child(holder)
	holder.add_child(m)
	m.scale = Vector3.ONE * s
	m.position = -(bb.position + bb.size * 0.5) * s
	_no_shadow(m)
	return [holder, s, bb.size * s]


func _no_shadow(n: Node) -> void:
	if n is GeometryInstance3D:
		(n as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for c in n.get_children():
		_no_shadow(c)


func _build_radar() -> void:
	_radar = Node3D.new()
	_radar.name = "Radar"
	add_child(_radar)
	var size := Vector3(FIT, 0.048, 0.236)
	var fit := _fit_model("radar_user", FIT, _radar)
	if fit.is_empty():
		_box(_radar, size, Vector3.ZERO, _mat(Color(0.18, 0.2, 0.18), 0.6))
	else:
		size = fit[2]
	# The glb has a raised portrait phone screen on its left half (model units: x -1.0..-0.2,
	# z -0.6..0.6, top at 0.9 of the height); the bars sit on it.
	var u := size.x / 2.457
	var screen := Node3D.new()
	screen.name = "Screen"
	var top := size.y * 0.5 + 0.002
	if not fit.is_empty():
		top = (0.9 - 0.5) * size.y + 0.002
	screen.position = Vector3(-0.6 * u, top, 0.0)
	_radar.add_child(screen)
	var bw := 0.012
	for i in 5:
		var h := 0.02 + 0.02 * i
		var m := _glow_mat(Color(0.2, 1.0, 0.35), 0.1)
		var bar := _box(screen, Vector3(bw, 0.003, h), Vector3((i - 2) * bw * 1.4, 0.0, 0.055 - h * 0.5), m)
		_bars.append(bar)
		_bar_mats.append(m)
	_ring_mat = StandardMaterial3D.new()
	_ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ring_mat.albedo_texture = _make_ring_texture()
	_ring_mat.albedo_color = Color(0.4, 1.0, 0.5, 0.0)
	_ring_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_ring = MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(0.13, 0.13)
	_ring.mesh = q
	_ring.material_override = _ring_mat
	_ring.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
	_ring.position = Vector3(0.0, 0.003, 0.0)
	_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ring.visible = false
	screen.add_child(_ring)


func _make_ring_texture() -> GradientTexture2D:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.7, 0.85, 1.0])
	g.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 0), Color(1, 1, 1, 1), Color(1, 1, 1, 0)])
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(1.0, 0.5)
	t.width = 128
	t.height = 128
	return t


func _build_sieve() -> void:
	_sieve = Node3D.new()
	_sieve.name = "Sieve"
	add_child(_sieve)
	var fit := _fit_model("sieve_user", FIT, _sieve)
	var h := 0.1
	if fit.is_empty():
		var mi := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = FIT * 0.5
		cyl.bottom_radius = FIT * 0.45
		cyl.height = 0.06
		mi.mesh = cyl
		mi.material_override = _mat(Color(0.45, 0.32, 0.18), 0.9)
		_sieve.add_child(mi)
	else:
		h = (fit[2] as Vector3).y
	# Wire mesh inside the rim (the glb is only the rim): a see-through grid disc.
	var r := FIT * 0.46
	var mesh_disc := MeshInstance3D.new()
	var dm := CylinderMesh.new()
	dm.top_radius = r
	dm.bottom_radius = r
	dm.height = 0.002
	dm.radial_segments = 24
	mesh_disc.mesh = dm
	var gm := StandardMaterial3D.new()
	gm.albedo_texture = _make_grid_texture()
	gm.albedo_color = Color(0.62, 0.6, 0.55)
	gm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	gm.alpha_scissor_threshold = 0.5
	gm.cull_mode = BaseMaterial3D.CULL_DISABLED
	gm.uv1_scale = Vector3(2.0, 2.0, 1.0)
	gm.emission_enabled = true
	gm.emission = Color(0.62, 0.6, 0.55)
	gm.emission_energy_multiplier = 0.3
	mesh_disc.material_override = gm
	mesh_disc.position = Vector3(0, -h * 0.25, 0)
	mesh_disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_sieve.add_child(mesh_disc)
	# A little heap of rock on the mesh that shrinks while sifting.
	_heap = MeshInstance3D.new()
	var hm := SphereMesh.new()
	hm.radius = r * 0.55
	hm.height = r * 0.35
	_heap.mesh = hm
	_heap.material_override = _mat(Color(0.42, 0.36, 0.3), 1.0, 0.35)
	_heap.position = Vector3(0.01, -h * 0.25 + r * 0.08, 0.0)
	_heap.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_sieve.add_child(_heap)
	_sand = CPUParticles3D.new()
	_sand.name = "Sand"
	_sand.emitting = false
	_sand.amount = 11  # ~18/s at 0.6 s life
	_sand.lifetime = 0.6
	_sand.local_coords = false
	_sand.direction = Vector3(0, -1, 0)
	_sand.spread = 12.0
	_sand.initial_velocity_min = 0.05
	_sand.initial_velocity_max = 0.2
	_sand.gravity = Vector3(0, -3.0, 0)
	_sand.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	_sand.emission_sphere_radius = FIT * 0.3
	var bm := BoxMesh.new()
	bm.size = Vector3.ONE * 0.01
	_sand.mesh = bm
	_sand.material_override = _mat(Color(0.5, 0.43, 0.34), 1.0, 0.4)
	_sand.position = Vector3(0, -h * 0.5, 0)
	_sieve.add_child(_sand)
	var t := ModelLib.instance("tooth_a")
	if t != null:
		var bb := ModelLib.bounds(t)
		var s := 0.15 / maxf(maxf(bb.size.x, bb.size.y), maxf(bb.size.z, 0.001))
		_tooth = Node3D.new()
		_tooth.add_child(t)
		t.scale = Vector3.ONE * s
		t.position = -(bb.position + bb.size * 0.5) * s
		_tooth.position = Vector3(0, h * 0.5 + 0.03, 0)
		_no_shadow(t)
		_tooth.visible = false
		_sieve.add_child(_tooth)


func _make_grid_texture() -> ImageTexture:
	var img := Image.create(32, 32, false, Image.FORMAT_RGBA8)
	img.fill(Color(1, 1, 1, 0))
	for i in 32:
		for k in range(0, 32, 4):
			img.set_pixel(i, k, Color.WHITE)
			img.set_pixel(k, i, Color.WHITE)
	return ImageTexture.create_from_image(img)


# ---------------------------------------------------------------- events

func _on_beep() -> void:
	_bar_flash = 1.0
	_ring_t = 0.0
	_kick = 1.0


func _on_tooth_extracted() -> void:
	if shown == "sieve":
		_extract_t = 0.0  # lift with a full scoop of silt (the tooth is washed out at camp)


# ---------------------------------------------------------------- frame

func _process(delta: float) -> void:
	if player == null:
		return
	_t += delta
	var speed := Vector2(player.velocity.x, player.velocity.z).length()
	var amp := clampf(speed / Player.WALK_SPEED, 0.0, 1.0) * (1.5 if player.is_sprinting else 1.0)
	_bob_t += delta * (5.0 + speed * 1.4)
	_update_selection(delta)
	var bob := Vector3(sin(_bob_t * 0.5) * 0.010, -absf(sin(_bob_t * 0.5)) * 0.014, 0.0) * amp
	var swap_off := _swap_offset()
	var q_b := 0.0
	var digging := player.is_digging and player.dig_tool == shown
	_dig_blend = move_toward(_dig_blend, 1.0 if digging else 0.0, delta * 6.0)
	_kick = maxf(_kick - delta / 0.08, 0.0)
	_apply_visibility()
	if shown == "radar":
		_pose_radar(delta, bob, swap_off - SWAP_DROP * q_b, digging)
	elif shown == "sieve":
		_pose_sieve(delta, bob, swap_off - SWAP_DROP * q_b, digging, amp)


func _update_selection(delta: float) -> void:
	_manual_t = maxf(_manual_t - delta, 0.0)
	if player.dig_tool != "" and GameState.has_item(player.dig_tool):
		selected = player.dig_tool  # holding LMB on a spot: the right tool comes into hand

	if _swap_t < 0.0:
		if shown != selected:
			_swap_t = 0.0
		return
	var before := _swap_t
	_swap_t += delta
	if before < SWAP_TIME * 0.5 and _swap_t >= SWAP_TIME * 0.5:
		shown = selected
		_extract_t = -1.0
		if _tooth != null:
			_tooth.visible = false
	if _swap_t >= SWAP_TIME:
		_swap_t = -1.0


func _swap_offset() -> float:
	if _swap_t < 0.0:
		return 0.0
	var u := _swap_t / SWAP_TIME
	var k := u * 2.0 if u < 0.5 else (1.0 - u) * 2.0
	return -SWAP_DROP * k


func _apply_visibility() -> void:
	_radar.visible = shown == "radar"
	_sieve.visible = shown == "sieve"
	var vm := player.viewmodel
	if vm != null:
		visible = vm.visible


func _pose_radar(delta: float, bob: Vector3, off: float, digging: bool) -> void:
	_bar_timer -= delta
	if _bar_timer <= 0.0:
		_bar_timer = 0.15
		_lit = _radar_lit()
	if digging:
		_ring_dig_timer -= delta
		if _ring_dig_timer <= 0.0:
			_ring_dig_timer = 0.25
			_ring_t = 0.0
	else:
		_ring_dig_timer = 0.0
	_bar_flash = maxf(_bar_flash - delta / 0.12, 0.0)
	for i in 5:
		var on := i < _lit
		var dot := _lit == 0 and i == 0
		var e := 0.05
		if on:
			e = 0.6 + 1.9 * _bar_flash
		elif dot:
			e = 0.25
		_bar_mats[i].emission_energy_multiplier = e
		_bar_mats[i].albedo_color = Color(0.2, 1.0, 0.35) * (1.0 if (on or dot) else 0.15)
		_bar_mats[i].emission = _bar_mats[i].albedo_color
	if _ring_t >= 0.0:
		_ring_t += delta
		var u := _ring_t / RING_TIME
		_ring.visible = u < 1.0
		_ring.scale = Vector3.ONE * lerpf(0.2, 1.0, clampf(u, 0.0, 1.0))
		_ring_mat.albedo_color.a = 1.0 - clampf(u, 0.0, 1.0)
		if u >= 1.0:
			_ring_t = -1.0
	var sway := sin(_t * TAU * 0.3) * 0.5
	var shake := Vector3(0.0, sin(_t * TAU * 12.0) * 0.002, 0.0) * _dig_blend
	_radar.position = BASE_POS + Vector3(0.02, 0.045, 0.0) + bob + shake + Vector3(0.0, off, _kick * 0.02)
	_radar.rotation_degrees = Vector3(RADAR_IDLE_PITCH - RADAR_DIG_TILT * _dig_blend + sway, 25.0, sway * 0.5)


func _radar_lit() -> int:
	if not GameState.in_cave:
		return 0
	var d: float = player.radar_distance() if player.has_method("radar_distance") else INF
	if d >= RADAR_RANGE:
		return 0
	return clampi(ceili(5.0 * (1.0 - d / RADAR_RANGE)), 1, 5)


func _pose_sieve(delta: float, bob: Vector3, off: float, digging: bool, amp: float) -> void:
	var lift := 0.0
	if _extract_t >= 0.0:
		_extract_t += delta
		lift = 0.1 * sin(PI * clampf(_extract_t / EXTRACT_TIME, 0.0, 1.0))
		if _extract_t >= EXTRACT_TIME:
			_extract_t = -1.0
			if _tooth != null:
				_tooth.visible = false
	var strength := lerpf(0.6, 1.0, player.dig_progress) * _dig_blend
	var shake_x := sin(_t * 14.0) * 0.05 * strength
	var roll := sin(_t * 14.0 + 1.3) * deg_to_rad(7.0) * strength
	_sand.emitting = digging
	if _heap != null:
		# The heap of rock shrinks while sifting, back to full for the next tooth.
		var left := 1.0 - player.dig_progress if digging else 1.0
		_heap.scale = Vector3(lerpf(0.35, 1.0, left), lerpf(0.2, 1.0, left), lerpf(0.35, 1.0, left))
	_sieve.position = BASE_POS + Vector3(0.0, 0.03, 0.0) + bob * 1.6 + Vector3(shake_x, off + lift, 0.0)
	_sieve.rotation = Vector3(deg_to_rad(SIEVE_IDLE_PITCH), 0.0, roll + sin(_bob_t * 0.5) * 0.03 * amp)



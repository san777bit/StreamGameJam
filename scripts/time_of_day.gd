class_name TimeOfDay
extends RefCounted
## Camp lighting: day in the morning (before each expedition), night after a trip until the
## player sleeps in his tent (design/CAMP_LOOP_3.md). One DirectionalLight3D is the sun by day and the moon by night;
## shaders/sky.gdshader draws both. "dread" (missing friends / 3) tints the night sky red.

const SKY_SHADER := "res://shaders/sky.gdshader"
const SUN_ELEVATION := 48.0
const MOON_ELEVATION := 24.0  # low, so the moon is in view from the camp

static var _sky_mat: ShaderMaterial


## Points the light so the sun / moon sits roughly in front of `view_fwd` (spawn view).
static func aim_light(light: DirectionalLight3D, view_fwd: Vector3, night: bool) -> void:
	var f := Vector3(view_fwd.x, 0.0, view_fwd.z)
	f = f.normalized() if f.length() > 0.01 else Vector3.FORWARD
	# Moon a bit to the left of the view, sun high over the right shoulder.
	var yaw := deg_to_rad(28.0 if night else -60.0)
	var el := deg_to_rad(MOON_ELEVATION if night else SUN_ELEVATION)
	var h := f.rotated(Vector3.UP, yaw)
	var to_light := (h * cos(el) + Vector3.UP * sin(el)).normalized()
	# A DirectionalLight3D shines along its -Z: point -Z away from the light.
	light.global_basis = Basis.looking_at(-to_light, Vector3.UP)


static func apply(env: Environment, light: DirectionalLight3D, night: bool, dread: float) -> void:
	if _sky_mat == null:
		_sky_mat = ShaderMaterial.new()
		_sky_mat.shader = load(SKY_SHADER) as Shader
	if env.sky == null or env.sky.sky_material != _sky_mat:
		var sky := Sky.new()
		sky.sky_material = _sky_mat
		env.sky = sky
	_sky_mat.set_shader_parameter("day", 0.0 if night else 1.0)
	_sky_mat.set_shader_parameter("dread", clampf(dread, 0.0, 1.0))
	_sky_mat.set_shader_parameter("cloud_cover", 0.35 if night else 0.45)
	env.background_mode = Environment.BG_SKY
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	env.fog_enabled = true
	light.visible = true
	if night:
		env.ambient_light_color = Color(0.3, 0.36, 0.55).lerp(Color(0.42, 0.3, 0.38), dread * 0.5)
		env.ambient_light_energy = 0.7
		env.fog_light_color = Color(0.05, 0.065, 0.12).lerp(Color(0.1, 0.04, 0.05), dread * 0.6)
		env.fog_density = 0.012 + dread * 0.006
		env.fog_sky_affect = 0.15
		light.light_color = Color(0.55, 0.65, 1.0).lerp(Color(1.0, 0.6, 0.5), dread * 0.5)
		light.light_energy = 0.28
	else:
		# Mornings get worse with every missing friend: clear -> hazy -> grey tin -> thick fog.
		var d := clampi(roundi(dread * 3.0), 0, 3)
		var cover: Array[float] = [0.2, 0.45, 0.75, 1.0]
		var fog_d: Array[float] = [0.003, 0.006, 0.011, 0.017]
		var fog_c: Array[Color] = [Color("#c9d3dc"), Color("#cdc3a8"), Color("#9a9d94"), Color("#7d8582")]
		var sun: Array[float] = [1.15, 0.9, 0.55, 0.32]
		var amb: Array[Color] = [Color(0.62, 0.68, 0.8), Color(0.64, 0.64, 0.66), Color(0.55, 0.57, 0.58), Color(0.48, 0.51, 0.52)]
		_sky_mat.set_shader_parameter("cloud_cover", cover[d])
		_sky_mat.set_shader_parameter("dread", 0.0)
		env.ambient_light_color = amb[d]
		env.ambient_light_energy = 0.85
		env.fog_light_color = fog_c[d]
		env.fog_density = fog_d[d]
		env.fog_sky_affect = 0.25 + 0.2 * float(d)
		light.light_color = Color(1.0, 0.93, 0.8).lerp(Color(0.85, 0.88, 0.9), float(d) / 3.0)
		light.light_energy = sun[d]

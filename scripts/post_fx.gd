class_name PostFx
extends CanvasLayer
## Full-screen look presets (shaders/post_fx.gdshader), drawn over the 3D view and under the HUD.
## Chosen in Settings ("Картинка") or cycled with F2; saved in user://settings.cfg.

const SHADER := "res://shaders/post_fx.gdshader"
const NAMES: Array[String] = ["Обычная", "PSX", "PSX + ЭЛТ", "VHS-камера", "Плёнка 16 мм", "Пиксельный хоррор"]

static var _inst: PostFx

var _rect: ColorRect
var _mat: ShaderMaterial


func _ready() -> void:
	_inst = self
	layer = 5  # HUD is on layer 10
	_mat = ShaderMaterial.new()
	_mat.shader = load(SHADER) as Shader
	_rect = ColorRect.new()
	_rect.material = _mat
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_rect)
	Settings.ensure_loaded()
	apply(Settings.look)


func apply(look: int) -> void:
	_mat.set_shader_parameter("mode", look)
	_rect.visible = look > 0


static func look_name(look: int) -> String:
	return NAMES[clampi(look, 0, NAMES.size() - 1)]


## Sets and saves the look. Works from anywhere (settings page, hotkey).
static func set_look(look: int) -> void:
	Settings.look = posmod(look, NAMES.size())
	Settings.save()
	if is_instance_valid(_inst):
		_inst.apply(Settings.look)


static func cycle() -> String:
	set_look(Settings.look + 1)
	return look_name(Settings.look)


## Applies a look without saving it (debug screenshots).
static func preview(look: int) -> void:
	if is_instance_valid(_inst):
		_inst.apply(look)

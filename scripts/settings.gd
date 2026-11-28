class_name Settings
extends RefCounted
## Player options (volume, mouse sensitivity, fullscreen, picture look), saved to user://settings.cfg.

const PATH := "user://settings.cfg"
const BASE_SENS := 0.0025

static var volume: float = 0.8        # 0..1, master bus
static var mouse_sens: float = 1.0    # multiplier of BASE_SENS, 0.3..2.5
static var fullscreen: bool = false
static var look: int = 1              # PostFx preset index (0 = clean, 1 = PSX, the default)
static var _loaded := false


static func ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	var cfg := ConfigFile.new()
	if cfg.load(PATH) == OK:
		volume = clampf(float(cfg.get_value("audio", "volume", volume)), 0.0, 1.0)
		mouse_sens = clampf(float(cfg.get_value("input", "mouse_sens", mouse_sens)), 0.3, 2.5)
		fullscreen = bool(cfg.get_value("video", "fullscreen", fullscreen))
		look = int(cfg.get_value("video", "look_v2", look))  # v2: PSX became the default
	apply_audio()
	if fullscreen and not OS.has_feature("web"):
		apply_fullscreen()


static func save() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("audio", "volume", volume)
	cfg.set_value("input", "mouse_sens", mouse_sens)
	cfg.set_value("video", "fullscreen", fullscreen)
	cfg.set_value("video", "look_v2", look)
	cfg.save(PATH)


static func look_sens() -> float:
	return BASE_SENS * mouse_sens


static func apply_audio() -> void:
	var bus := AudioServer.get_bus_index("Master")
	AudioServer.set_bus_volume_db(bus, linear_to_db(maxf(volume, 0.0001)))
	AudioServer.set_bus_mute(bus, volume <= 0.001)


static func apply_fullscreen() -> void:
	var mode := DisplayServer.WINDOW_MODE_FULLSCREEN if fullscreen else DisplayServer.WINDOW_MODE_WINDOWED
	if DisplayServer.window_get_mode() != mode:
		DisplayServer.window_set_mode(mode)

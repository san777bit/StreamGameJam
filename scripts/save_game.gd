extends Node
## Autosave (autoload "SaveGame"): one slot in user://save.json (IndexedDB in the web build).
## main.gd collects the scene part (cave, camp) and applies it on "Продолжить"; this file owns
## the GameState part and the file I/O. Saved only at calm camp moments (morning, after the fire).

const DEFAULT_PATH := "user://save.json"
const VERSION := 1

## Autotest points this at its own file so it never touches the player's save.
var path: String = DEFAULT_PATH
## Off for debug runs (screenshots, --shark...), so they do not overwrite the player's save.
var enabled: bool = true


func has_save() -> bool:
	return FileAccess.file_exists(path)


## Writes GameState + `extra` (scene data from main). False if it could not be written.
func write(extra: Dictionary) -> bool:
	if not enabled:
		return false
	var data := extra.duplicate()
	data["version"] = VERSION
	data["state"] = state_dict()
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		push_warning("[save] cannot write %s: %s" % [path, error_string(FileAccess.get_open_error())])
		return false
	f.store_string(JSON.stringify(data, "\t"))
	f.close()  # on the web this also flushes user:// to IndexedDB
	print("[save] saved: %d teeth, %d friends gone, step %d" % [GameState.deposited, GameState.friends_vanished, GameState.camp_step])
	return true


## Saved data or {} if there is none / it is broken / from another version.
func read() -> Dictionary:
	if not has_save():
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not parsed is Dictionary:
		push_warning("[save] broken save file %s" % path)
		return {}
	var data: Dictionary = parsed
	if int(data.get("version", 0)) != VERSION or not data.get("state") is Dictionary:
		push_warning("[save] unsupported save version %s" % str(data.get("version")))
		return {}
	return data


func clear() -> void:
	if has_save():
		var err := DirAccess.remove_absolute(path)
		print("[save] deleted (%s)" % error_string(err))


## Web check (index.html?savetest): writes and reads a test file in user:// (IndexedDB) and
## prints the result to the browser console. Reload the page: "existed true" = it persisted.
func web_selftest() -> void:
	var test := "user://save_webtest.json"
	var existed := FileAccess.file_exists(test)
	var f := FileAccess.open(test, FileAccess.WRITE)
	if f == null:
		print("[save] web test FAIL: open error %s" % error_string(FileAccess.get_open_error()))
		return
	f.store_string(JSON.stringify({"t": Time.get_unix_time_from_system()}))
	f.close()
	var back: Variant = JSON.parse_string(FileAccess.get_file_as_string(test))
	print("[save] web test %s: existed %s, real save %s" % ["OK" if back is Dictionary else "FAIL", existed, has_save()])


func state_dict() -> Dictionary:
	var gs := GameState
	return {
		"deposited": gs.deposited,
		"carried": gs.carried,
		"carried_spots": Array(gs.carried_spots),
		"samples": Array(gs.samples),
		"equipped": Array(gs.equipped),
		"last_loadout": Array(gs.last_loadout),
		"friends_vanished": gs.friends_vanished,
		"pending_vanish": gs.pending_vanish,
		"camp_step": gs.camp_step,
		"last_trip_failed": gs.last_trip_failed,
		"night": gs.night,
		"sanity": gs.sanity,
		"cave_seed": gs.cave_seed,
		"intro_seen": gs.intro_seen,
	}


## Puts saved values into GameState and tells the HUD / jaw about them.
func apply_state(s: Dictionary) -> void:
	var gs := GameState
	gs.deposited = clampi(int(s.get("deposited", 0)), 0, GameState.MAX_TEETH)
	gs.carried = int(s.get("carried", 0))
	gs.carried_spots.assign(_strings(s.get("carried_spots", [])))
	gs.samples.assign(_strings(s.get("samples", [])))
	gs.equipped.assign(_strings(s.get("equipped", [])))
	gs.last_loadout.assign(_strings(s.get("last_loadout", [])))
	gs.friends_vanished = clampi(int(s.get("friends_vanished", 0)), 0, 3)
	gs.pending_vanish = int(s.get("pending_vanish", 0))
	gs.camp_step = int(s.get("camp_step", GameState.CampStep.MORNING))
	gs.last_trip_failed = bool(s.get("last_trip_failed", false))
	gs.sanity = float(s.get("sanity", 100.0))
	gs.cave_seed = int(s.get("cave_seed", gs.cave_seed))
	gs.intro_seen = bool(s.get("intro_seen", true))
	gs.fail_reason = ""
	gs.set_in_cave(false)
	gs.set_night(bool(s.get("night", false)))
	gs.equipment_changed.emit(gs.equipped)
	gs.carried_changed.emit(gs.carried, gs.capacity())
	# No teeth_changed: Sanity treats it as a deposit (+8). main sets the jaw directly.


static func _strings(v: Variant) -> Array[String]:
	var out: Array[String] = []
	if v is Array:
		for x in v:
			out.append(str(x))
	return out


## JSON turns ints into floats: helper for int arrays.
static func ints(v: Variant) -> Array[int]:
	var out: Array[int] = []
	if v is Array:
		for x in v:
			out.append(int(x))
	return out

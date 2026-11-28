extends Node
## Global game state (autoload): teeth, equipment, friends, game phase.

signal teeth_changed(deposited: int)
signal carried_changed(carried: int, capacity: int)
signal equipment_changed(items: Array)
signal location_changed(in_cave: bool)
signal message_requested(text: String)
signal hint_requested(text: String)
signal friend_vanished(index: int)
signal player_failed
signal game_won
signal phase_changed(phase: int)
signal teeth_lost(spot_ids: Array[String])
signal night_changed(night: bool)
signal tooth_washed

## READING: a diary is open; RESTING: rest by the fire (player frozen, mouse captured).
enum Phase { MENU, PLAYING, UI, PAUSED, DEAD, WON, ENDING, READING, RESTING, PROCESSING }

const MAX_TEETH := 10
const MAX_SLOTS := 2
## No sieve or camera any more: every find is washed at the camp table, the shark fears light.
const ITEM_ORDER: Array[String] = ["map", "radar", "bag"]
const ITEM_NAMES := {
	"map": "Карта",
	"radar": "Георадар",
	"sieve": "Сито",
	"camera": "Камера со вспышкой",
	"bag": "Сумка для находок",
}
const VANISH_AT: Array[int] = [3, 6, 9]

var phase: int = Phase.MENU
var deposited: int = 0
var carried: int = 0
var carried_spots: Array[String] = []  # spot ids of the teeth in the bag (returned on fail)
## Raw lake-silt samples in the bag (spot ids). Washed at the camp table into teeth.
var samples: Array[String] = []
var equipped: Array[String] = []
var friends_vanished: int = 0
var pending_vanish: int = 0
var in_cave: bool = false
## The opening drive played this launch (not reset by a restart).
var intro_seen: bool = false
var skip_menu: bool = false  # set before scene reload on restart
## Camp cycle (design/CAMP_LOOP_3.md): MORNING -> cave trip -> NEED_FIRE -> NEED_SLEEP -> MORNING.
enum CampStep { MORNING, NEED_FIRE, NEED_SLEEP }
var camp_step: int = CampStep.MORNING
## Old name kept for callers: true while the night chores (fire, sleep) are not done.
var needs_rest: bool:
	get:
		return camp_step != CampStep.MORNING
	set(value):
		camp_step = CampStep.NEED_FIRE if value else CampStep.MORNING
## Loadout of the last trip, for the "как вчера" button at the table.
var last_loadout: Array[String] = []
var last_trip_failed: bool = false
## Day until the first expedition; after it the camp stays at night.
var night: bool = false
## Sanity 0..100 (scripts/sanity.gd drains / restores it; 0 = breakdown -> fail()).
var sanity: float = 100.0
var fail_reason: String = ""
## Seed of this run's caves (variant order, teeth, landmarks). New on every restart.
var cave_seed: int = RandomNumberGenerator.new().randi()


func reset() -> void:
	phase = Phase.MENU
	deposited = 0
	carried = 0
	carried_spots.clear()
	samples.clear()
	equipped.clear()
	friends_vanished = 0
	pending_vanish = 0
	in_cave = false
	camp_step = CampStep.MORNING
	last_loadout.clear()
	last_trip_failed = false
	night = false
	sanity = 100.0
	fail_reason = ""
	cave_seed = RandomNumberGenerator.new().randi()


func set_phase(p: int) -> void:
	if phase == p:
		return
	phase = p
	phase_changed.emit(p)


func has_item(id: String) -> bool:
	return id in equipped


func capacity() -> int:
	return 3 if has_item("bag") else 1


func item_name(id: String) -> String:
	return str(ITEM_NAMES.get(id, id))


func toggle_item(id: String) -> bool:
	if id in equipped:
		if id == "bag" and bag_count() > 1:
			message_requested.emit("Сначала выложи зубы из сумки")
			return false
		equipped.erase(id)
	elif equipped.size() < MAX_SLOTS:
		equipped.append(id)
	else:
		message_requested.emit("Только 2 предмета за одну вылазку")
		return false
	equipment_changed.emit(equipped)
	carried_changed.emit(carried, capacity())
	return true


## Teeth + samples in the bag.
func bag_count() -> int:
	return carried + samples.size()


func bag_full() -> bool:
	return bag_count() >= capacity()


func add_sample(spot_id: String) -> bool:
	if bag_full():
		return false
	samples.append(spot_id)
	carried_changed.emit(carried, capacity())
	return true


## Washed at the table: the sample becomes a tooth in the bag.
func sample_to_tooth() -> bool:
	if samples.is_empty():
		return false
	var id: String = samples.pop_front()
	carried += 1
	carried_spots.append(id)
	carried_changed.emit(carried, capacity())
	tooth_washed.emit()
	return true


func add_tooth(spot_id: String = "") -> bool:
	if bag_full():
		return false
	carried += 1
	if spot_id != "":
		carried_spots.append(spot_id)
	carried_changed.emit(carried, capacity())
	return true


## Sanity ceiling after sleep: every missing friend leaves a scar.
func sanity_ceiling() -> float:
	return 100.0 - 10.0 * friends_vanished


## Moves carried teeth into the jaw. Returns how many were deposited.
func deposit_teeth() -> int:
	var n := carried
	if n == 0:
		return 0
	var old := deposited
	carried = 0
	carried_spots.clear()
	deposited = mini(deposited + n, MAX_TEETH)
	for threshold in VANISH_AT:
		if old < threshold and deposited >= threshold:
			pending_vanish += 1
	carried_changed.emit(carried, capacity())
	teeth_changed.emit(deposited)
	if deposited >= MAX_TEETH:
		set_phase(Phase.ENDING)  # main plays the ending, then switches to WON
		game_won.emit()
	return n


## Cave mouth check: both slots filled and at least one digger. Returns "" if ok, else the reason.
func loadout_problem() -> String:
	if equipped.is_empty():
		return "Без снаряжения в пещеру нельзя."
	if equipped.size() < MAX_SLOTS:
		return "Возьми второй предмет."
	return ""


## Equips the last trip's loadout (empties the slots first). False if there is none.
func equip_last() -> bool:
	if last_loadout.is_empty():
		return false
	equipped.clear()
	for id in last_loadout:
		if equipped.size() < MAX_SLOTS and id in ITEM_ORDER:
			equipped.append(id)
	equipment_changed.emit(equipped)
	carried_changed.emit(carried, capacity())
	return true


func set_night(value: bool) -> void:
	if night == value:
		return
	night = value
	night_changed.emit(value)


## 0 with all friends in camp, 1 when all three are gone.
func dread() -> float:
	return clampf(float(friends_vanished) / 3.0, 0.0, 1.0)


func set_in_cave(value: bool) -> void:
	if in_cave == value:
		return
	in_cave = value
	location_changed.emit(value)


## Returns indices of friends that vanish now (called on cave entry).
func consume_pending_vanishes() -> Array[int]:
	var out: Array[int] = []
	while pending_vanish > 0 and friends_vanished < 3:
		pending_vanish -= 1
		out.append(friends_vanished)
		friends_vanished += 1
		friend_vanished.emit(friends_vanished - 1)
	pending_vanish = 0
	return out


func fail() -> void:
	if phase == Phase.DEAD:
		return
	# Teeth in the bag drop back into their mounds, so 10/10 stays reachable.
	var lost: Array[String] = carried_spots.duplicate()
	lost.append_array(samples)
	carried_spots.clear()
	samples.clear()
	carried = 0
	if not lost.is_empty():
		teeth_lost.emit(lost)
	carried_changed.emit(carried, capacity())
	set_phase(Phase.DEAD)
	player_failed.emit()

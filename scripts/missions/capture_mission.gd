class_name CaptureMission
extends Mission
## Travel to another colony's structure (extractor, conveyor belt, command
## point, Supply Depot or FOB), spend CAPTURE_TURNS turns on it, and it
## becomes ours. Supply networks update by themselves: a captured extractor
## feeds our hub if our belts reach it, and stops feeding theirs.
## Foundations and bridges belong to nobody, and hubs can't be captured.
##
## An FOB or Supply Depot is stormed instead (is_stormed()): the unit waits
## CAPTURE_TURNS turns on a tile next to it, then is ready to go in
## (is_ready_to_storm()) - and that turn, after the work step, every one of
## our Infantry next to it goes in and fights everyone inside (see
## Assaults). If they win, it's ours and this mission is done.

## Turns spent on (or next to) the structure, once there, to take it over.
const CAPTURE_TURNS := 3

var target: Vector2i
var _turns_worked := 0
## What we went to capture, for messages (e.g. "Pink colony's Extractor").
var _what := ""
## Where the unit waits, next to an FOB or depot (see is_stormed()), once
## it's set out; null before, or for anything else (it stands on those).
var _site: Variant = null


func _init(p_target: Vector2i) -> void:
	target = p_target


static func kind_name() -> String:
	return "capture"


static func create(_player: Player, _kind: String, p_target: Vector2i) -> Mission:
	return CaptureMission.new(p_target)


static func menu_choices(_player: Player, _unit: Unit) -> Array:
	return [["capture", "Capture",
		"Take over another colony's extractor, conveyor belt or command point (%d turns on the spot) - or storm an FOB or Supply Depot: wait %d turns next to it, then every one of your Infantry next to it goes in and fights everyone inside, who never break. Win and it's yours." % [CAPTURE_TURNS, CAPTURE_TURNS], true]]


static func needs_target(_player: Player, _kind: String) -> bool:
	return true


static func target_hint(_player: Player, _kind: String) -> String:
	return "another colony's structure to capture"


## Whether a structure of `type` is stormed from next door (an FOB or
## Supply Depot) rather than captured by standing on it.
static func is_stormed(type: Structure.Type) -> bool:
	return type == Structure.Type.FOB or type == Structure.Type.SUPPLY_DEPOT


func get_display_name() -> String:
	return "Capture"


func get_kind() -> String:
	return "capture"


func get_description() -> String:
	return "Capture %s at (%d, %d)" % [_what if _what != "" else "structure", target.x, target.y]


func get_progress_text() -> String:
	if is_ready_to_storm():
		return "Storming %s at (%d, %d) this turn" % [_what, target.x, target.y]
	if is_working():
		return "%s %s at (%d, %d) (%d turn(s) left)" % [
			"Getting ready to storm" if _storms() else "Capturing", _what, target.x, target.y, CAPTURE_TURNS - _turns_worked]
	return "Heading to capture %s at (%d, %d) (%d turn(s) to arrive)" % [
		_what, target.x, target.y, unit.estimate_turns(unit.get_remaining_path())]


func get_completion_text() -> String:
	return "captured %s at (%d, %d)" % [_what, target.x, target.y]


func get_target_hex() -> Variant:
	return target


## An FOB or depot is waited by from next door (see _site).
func get_travel_hex() -> Variant:
	if _site != null:
		return _site
	if unit and _storms():
		return _find_site(unit.map, unit.hex, unit.player.id)
	return target


func get_work_turns() -> int:
	return CAPTURE_TURNS


func get_invalid_reason(u: Unit) -> String:
	var reason := _get_target_invalid_reason(u.map, u.player.id)
	if reason != "":
		return reason
	if _storms_on(u.map):
		return "" if _find_site(u.map, u.hex, u.player.id) != null else "unreachable"
	if u.map.find_path(u.hex, target, u.player.id).is_empty():
		return "unreachable"
	return ""


func begin() -> void:
	if _storms():
		_site = _find_site(unit.map, unit.hex, unit.player.id)
		if _site == null:
			fail("no route to (%d, %d)" % [target.x, target.y])
			return
	super()


func work() -> void:
	# It may have been demolished, or captured by someone else, on the way.
	var reason := _get_target_invalid_reason(unit.map, unit.player.id)
	if reason != "":
		fail(reason)
		return
	if _turns_worked >= CAPTURE_TURNS:
		return  # Ready to storm: waiting on the assault (see Assaults).
	_turns_worked += 1
	if _turns_worked >= CAPTURE_TURNS and not _storms():
		var tile := unit.map.get_tile(target)
		unit.map.set_structure(target, tile.structure, unit.player.id)
		complete()


## Waited long enough next to an FOB or depot: goes in this turn (see
## Assaults).
func is_ready_to_storm() -> bool:
	return phase == Phase.WORKING and result == Result.IN_PROGRESS and _turns_worked >= CAPTURE_TURNS \
		and unit != null and _storms() and unit.hex == _site


## What we're capturing, for messages (e.g. "Pink colony's FOB").
func get_what() -> String:
	return _what


func _storms() -> bool:
	return unit != null and _storms_on(unit.map)


func _storms_on(map: HexMap) -> bool:
	var tile := map.get_tile(target)
	return tile != null and is_stormed(tile.structure)


## The tile next to the target to wait on, starting from `from`: the
## passable neighbour with the cheapest route, or null if none can be
## reached.
func _find_site(map: HexMap, from: Vector2i, faction: int) -> Variant:
	var best: Variant = null
	var best_cost := 0
	for n in Hex.neighbors(target):
		if not map.is_passable(n) or map.get_player_at(n) != null:
			continue
		var cost := 0
		if n != from:
			var path := map.find_path(from, n, faction)
			if path.is_empty():
				continue
			cost = map.get_path_cost(path)
		if best == null or cost < best_cost:
			best = n
			best_cost = cost
	return best


## Why the target isn't something `faction` could capture, or "" if it is.
## Also remembers what's there, for messages.
func _get_target_invalid_reason(map: HexMap, faction: int) -> String:
	var tile := map.get_tile(target)
	if tile == null or tile.structure == Structure.Type.NONE:
		return "nothing to capture there"
	if not Structure.get_buildable(tile.structure).can_be_captured:
		return "%ss can't be captured (demolish it instead)" % Structure.get_display_name(tile.structure)
	if tile.structure_owner == faction:
		return "it's already ours"
	if map.are_allied(tile.structure_owner, faction):
		return "it belongs to an ally"
	_what = "%s's %s" % [Faction.get_colony_name(tile.structure_owner),  # Saved: the same on every computer.
		Structure.get_display_name(tile.structure)]
	return ""


func to_dict() -> Dictionary:
	var data := super()
	data["turns_worked"] = _turns_worked
	data["what"] = _what
	data["site"] = SaveGame.hex_to_data(_site) if _site != null else null
	return data


func load_dict(data: Dictionary) -> void:
	super(data)
	_turns_worked = int(data["turns_worked"])
	_what = data["what"]
	_site = SaveGame.hex_from_data(data["site"]) if data["site"] != null else null

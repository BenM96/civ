class_name DemolishMission
extends BuildMission
## Travel to a tile (or, for a bridge or an enemy hub, a tile beside it),
## spend DemolitionBuildable's build turns (3) tearing down everything
## man-made on it (leaving Rubble, or the Chasm for a bridge), then return
## home. Not hubs, FOBs or Supply Depots: those are besieged (SiegeMission).
## Free; Infantry only.

## What was on the tile when the order was given, for messages.
var _what := ""


func _init(p_target: Vector2i) -> void:
	super(p_target, DemolitionBuildable.new())


static func kind_name() -> String:
	return "demolish"


static func create(_player: Player, _kind: String, p_target: Vector2i) -> Mission:
	return DemolishMission.new(p_target)


static func menu_choices(_player: Player, _unit: Unit) -> Array:
	return [["demolish", "Demolish",
		"Tear down foundations, bridges, extractors, conveyors or command points on a tile, leaving rubble. Takes %d turns on the spot. (Hubs, FOBs and Supply Depots are taken with Siege.)" % DemolitionBuildable.new().build_turns, true]]


static func needs_target(_player: Player, _kind: String) -> bool:
	return true


static func target_hint(_player: Player, _kind: String) -> String:
	return "something man-made to demolish"


func get_display_name() -> String:
	return "Demolish"


func get_kind() -> String:
	return "demolish"


func to_dict() -> Dictionary:
	var data := super()
	data["what"] = _what
	return data


func load_dict(data: Dictionary) -> void:
	super(data)
	_what = data["what"]


func get_description() -> String:
	return "Demolish %s at (%d, %d)" % [_what if _what != "" else "structures", target.x, target.y]


func get_progress_text() -> String:
	if is_working():
		return "Demolishing %s at (%d, %d) (%d turn(s) left)" % [
			_what, target.x, target.y, buildable.build_turns - _turns_worked]
	return "Heading to demolish %s at (%d, %d) (%d turn(s) to arrive)" % [
		_what, target.x, target.y, unit.estimate_turns(unit.get_remaining_path())]


func get_completion_text() -> String:
	var base := DemolitionBuildable.get_damaged_base(unit.map, target, unit.player.id) if unit else {}
	if not base.is_empty() and base["hub"]:
		return "damaged %s (%d/%d health left)" % [_what, base["health"], base["max"]]
	if not base.is_empty():
		return "damaged the %s at (%d, %d) (%d/%d health left)" % [base["name"], target.x, target.y, base["health"], base["max"]]
	return "demolished the %s at (%d, %d)" % [_what, target.x, target.y]


## A hit on a hub, FOB or depot is kept for the replay (StructureStrikes),
## and so is blowing up another colony's belt or extractor (the map shows
## it until its replay has played).
## A turn it fought in a battle (see Combat) doesn't count: demolition
## needs its build turns uncontested.
func work() -> void:
	if unit.fought_this_turn:
		return
	var line := StructureStrikes.is_line_target(unit.map, target, unit.player.id)
	var before := StructureStrikes.snapshot_line(unit.map, target) if line \
		else StructureStrikes.snapshot(unit.map, target)
	var held := line and not unit.map.renderer.is_shown_before(target)
	if held:
		unit.map.show_as_before(target)
	super()
	if is_complete():
		StructureStrikes.record(unit.map, "demolish", target, unit, before)
	elif held:
		unit.map.show_now(target)


func get_invalid_reason(u: Unit) -> String:
	var own_base := u.map.get_player_at(target) == null and u.map.get_tile(target) != null \
		and u.map.get_tile(target).structure_owner == u.player.id  # Our own FOB or depot: torn down in one go.
	if SiegeMission.is_siege_target(u.map, target) and not own_base:
		return "enemy hubs, FOBs and Supply Depots can't be demolished - use Siege to take them"
	var tile := u.map.get_tile(target)
	if tile:
		_what = DemolitionBuildable.describe(tile)
		if tile.structure_owner != u.player.id and u.map.are_allied(tile.structure_owner, u.player.id):
			return "that belongs to an ally"
	return super(u)

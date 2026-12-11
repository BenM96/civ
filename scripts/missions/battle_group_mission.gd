class_name BattleGroupMission
extends Mission
## What a Battle Group unit (BattleGroupUnit) does while its group is out on
## a mission: it goes along with the units doing the group's mission (its
## "main" units - see BattleGroups), heading each turn wherever the first of
## them (lowest id) is going - so they all walk in step, and the group's
## other units, which escort it, walk with them too.
##
## Done once none of its main units is still on the mission: it comes home,
## and its escorts with it. (If they all broke or died instead, the group
## breaks - see BattleGroups.on_member_dropped().)
##
## A group on QRF duty doesn't use this: its unit gets the QRF mission itself
## (see QrfMission).
##
## Kind: "battle_group:<the group's mission kind>", e.g.
## "battle_group:capture". The target is the group's mission's target.

## The group's mission kind, e.g. "capture" or "escort:12".
var group_kind := ""
var target: Vector2i
## Where we're heading this turn: where the lead unit is going.
var _destination: Vector2i


func _init(p_group_kind: String, p_target: Vector2i) -> void:
	group_kind = p_group_kind
	target = p_target
	_destination = p_target


static func kind_name() -> String:
	return "battle_group"


static func create(_player: Player, kind: String, p_target: Vector2i) -> Mission:
	return BattleGroupMission.new(kind.trim_prefix("battle_group:"), p_target)


## Never offered in Mission Briefing: it's given with the group's mission.
static func menu_choices(_player: Player, _unit: Unit) -> Array:
	return []


static func needs_target(_player: Player, _kind: String) -> bool:
	return false


static func target_hint(_player: Player, _kind: String) -> String:
	return ""


func get_kind() -> String:
	return "battle_group:" + group_kind


func get_display_name() -> String:
	var lead := _lead()
	return lead.mission.get_display_name() if lead and lead.mission else "Battle group"


func get_description() -> String:
	var lead := _lead()
	if lead and lead.mission:
		return lead.mission.get_description()
	return "Out with its units"


func get_progress_text() -> String:
	var main := _main_units().size()
	var lead := _lead()
	var doing := lead.mission.get_progress_text() if lead and lead.mission else "Out with its units"
	return "%s (%d unit(s) on the mission)" % [doing, main]


func get_completion_text() -> String:
	return "is done and heading home"


func get_deploying_text() -> String:
	return "Sets out with its units at the end of the turn"


## Where its lead unit is aiming (an escort's target moves), else the
## group's target.
func get_target_hex() -> Variant:
	var lead := _lead()
	if lead and lead.mission and lead.mission.get_target_hex() != null:
		return lead.mission.get_target_hex()
	return target


func get_travel_hex() -> Variant:
	return _destination


## After its main units (so it sees their routes this turn), before its
## escorts. Main units on an escort job follow someone themselves, so this
## is one after the latest of them.
func get_set_out_order() -> int:
	var order := 1
	for u in _main_units():
		order = maxi(order, follow_order(u))
	return order


## The units doing the group's mission (not done, broken, recalled or dead),
## not counting reinforcements still on their way to its siege.
func _main_units() -> Array[Unit]:
	var result: Array[Unit] = []
	if unit == null:
		return result
	for u in unit.player.battle_groups.get_members(unit as BattleGroupUnit):
		if BattleGroups.is_main_unit(u, group_kind):
			result.append(u)
	return result


## The main unit it moves with: the lowest id one out on the map (or, if
## none has left yet, the lowest id one).
func get_lead() -> Unit:
	return _lead()


func _lead() -> Unit:
	var best: Unit = null
	for u in _main_units():
		if best == null or (u.is_in_world() and not best.is_in_world()) \
				or (u.is_in_world() == best.is_in_world() and u.id < best.id):
			best = u
	return best


func begin() -> void:
	_follow()


func prepare() -> void:
	_follow()


## Heads wherever the lead unit is going this turn; done once none of the
## main units is still on the mission.
func _follow() -> void:
	var lead := _lead()
	if lead == null:
		complete()
		return
	var path := lead.get_remaining_path()
	_destination = path.back() if lead.is_in_world() and not path.is_empty() else lead.hex
	if unit.hex == _destination:
		unit.set_destination(unit.hex)  # Stop here.
		phase = Phase.WORKING
	else:
		phase = Phase.TRAVELLING
		unit.follow_route_of(lead)  # If unreachable, try again next turn.


## Got where the lead unit was going. If its units have all finished on the
## way (e.g. a Move, done the moment they arrive), it sets off home with them
## straight away, using the movement it has left.
func on_arrived() -> void:
	phase = Phase.WORKING
	if _main_units().is_empty():
		complete()


## Being with its units is the whole job: it never finishes by working.
func work() -> void:
	pass


func to_dict() -> Dictionary:
	var data := super()
	data["destination"] = SaveGame.hex_to_data(_destination)
	return data


func load_dict(data: Dictionary) -> void:
	super(data)
	_destination = SaveGame.hex_from_data(data["destination"])


## Moves when its lead unit does - e.g. after everyone else, like QRF, while
## its units are patrolling - so the group moves as one (see
## Movement._keep_groups_together()).
func get_move_phase() -> MovePhase:
	var lead := _lead()
	if lead and lead.mission and not lead.mission is BattleGroupMission:
		return lead.mission.get_move_phase()
	return MovePhase.NORMAL

class_name EscortMission
extends Mission
## Follow another unit of our colony (the "escortee") wherever it goes, so a
## fighter can guard a Builder or the Miner. The escortee must be at the hub when the order
## is given - either still waiting for orders or about to set out.
##
## Each turn the escort heads for wherever the escortee is going this turn
## (the end of its path, or where it stands). Escorts set out after the
## escortee (see get_set_out_order()), so they see its fresh route;
## with the same speed and the same start they walk in step, tile by tile,
## and fight alongside it. While the escortee is still at home the escort
## waits at the hub (and can be called off).
##
## Done as soon as the escortee's mission is over - it's heading home (or
## already home, or off on a new order): the escort heads home too. If the
## escortee has no more repeats of its order, nor do we. Fails if the
## escortee is lost.
##
## Kind: "escort:<unit id>". The target hex is ignored (it's saved as where
## the escort is heading).

var escortee_id: int
## Where we're heading this turn: the escortee's destination.
var _destination: Vector2i
## The escortee has left the hub at least once (so being home means done).
var _escortee_left := false
## For messages once it's gone.
var _escortee_name := ""


func _init(p_escortee_id: int) -> void:
	escortee_id = p_escortee_id


static func kind_name() -> String:
	return "escort"


static func create(_player: Player, kind: String, _target: Vector2i) -> Mission:
	return EscortMission.new(int(kind.trim_prefix("escort:")))


## One entry for each unit `unit` could escort right now.
static func menu_choices(player: Player, unit: Unit) -> Array:
	var choices := []
	for other in player.units:
		var m := EscortMission.new(other.id)
		if m.get_invalid_reason(unit) == "":
			var plans := "" if other.mission == null else " (%s)" % other.mission.get_description()
			choices.append(["escort:%d" % other.id, "Escort %s%s" % [other.display_name, plans],
				"Follow %s wherever it goes and fight beside it, then come home with it. Sets off as soon as %s does - no target to pick." % [
					other.display_name, other.display_name], true])
	return choices


## Escorts follow their escortee: there's no tile to pick.
static func needs_target(_player: Player, _kind: String) -> bool:
	return false


static func target_hint(_player: Player, _kind: String) -> String:
	return ""


func get_display_name() -> String:
	return "Escort"


func get_kind() -> String:
	return "escort:%d" % escortee_id


func _escortee() -> Unit:
	return unit.player.get_unit(escortee_id) if unit else null


func _who() -> String:
	var e := _escortee()
	if e:
		_escortee_name = e.display_name
	return _escortee_name if _escortee_name != "" else "unit %d" % escortee_id


func get_description() -> String:
	return "Escort %s" % _who()


func get_progress_text() -> String:
	if not _escortee_left:
		return "Waiting at the hub to escort %s when it sets out" % _who()
	var e := _escortee()
	if is_working() or (e and e.hex == unit.hex):
		return "Escorting %s" % _who()
	return "Heading to escort %s (%d turn(s) to catch up)" % [_who(), unit.estimate_turns(unit.get_remaining_path())]


func get_completion_text() -> String:
	return "escorted %s until its mission ended" % _who()


func get_target_hex() -> Variant:
	return _destination


func get_invalid_reason(u: Unit) -> String:
	var e := u.player.get_unit(escortee_id)
	if e == null:
		return "no such unit to escort"
	if e == u:
		return "can't escort itself"
	if e.state != Unit.State.IN_HUB and e.state != Unit.State.DEPLOYING:
		return "%s has already left the hub" % e.display_name
	if e.mission is EscortMission:
		return "can't escort an escort"
	if e.battle_group_id != 0:
		return "%s moves with its battle group" % e.display_name
	if e.flies:
		return "can't escort an aircraft"
	if e.mission and e.mission.get_move_phase() != MovePhase.NORMAL:
		return "can't escort a unit on QRF duty"
	return ""


## Sets out after the escortee (which may itself follow someone, e.g. a
## Battle Group unit), so it has planned its route this turn before we copy
## it.
func get_set_out_order() -> int:
	return follow_order(_escortee())


## Whenever the escort is back at the hub (waiting for the escortee to set
## out, or there with it between jobs) it can be called off.
func can_cancel_at_hub() -> bool:
	return true


func begin() -> void:
	_destination = unit.hex  # Its hub or FOB.
	_follow()


func prepare() -> void:
	_follow()


## Heads for wherever the escortee is going this turn.
func _follow() -> void:
	var e := _escortee()
	if e == null:
		fail("%s was lost" % _who())
		return
	_who()  # Remember its name in case it's lost later.
	if e.is_in_world() and e.state == Unit.State.ON_MISSION:
		_escortee_left = true
	elif _escortee_left:
		# Its mission's over (heading home, home, or off again): so is ours.
		if e.repeats_left == 0 and e.mission == null:
			unit.stop_repeats()
		complete()
		return
	var path := e.get_remaining_path()
	_destination = path.back() if e.is_in_world() and not path.is_empty() else e.hex
	if unit.hex == _destination:
		unit.set_destination(unit.hex)  # Stop here.
		phase = Phase.WORKING
	else:
		phase = Phase.TRAVELLING
		unit.follow_route_of(e)  # If unreachable, try again next turn.


func on_arrived() -> void:
	phase = Phase.WORKING


## Escorting is just staying with the escortee; it never finishes by working.
func work() -> void:
	pass


func to_dict() -> Dictionary:
	var data := super()
	data["escortee_left"] = _escortee_left
	data["escortee_name"] = _escortee_name
	return data


func load_dict(data: Dictionary) -> void:
	super(data)
	_destination = SaveGame.hex_from_data(data["target"])
	_escortee_left = bool(data["escortee_left"])
	_escortee_name = str(data["escortee_name"])


## Escorting a battle group's star: moves when the star does (its lead
## unit's phase - see BattleGroupMission.get_move_phase()), so the group
## moves as one.
func get_move_phase() -> MovePhase:
	var e := _escortee()
	if e is BattleGroupUnit and e.mission:
		return e.mission.get_move_phase()
	return MovePhase.NORMAL

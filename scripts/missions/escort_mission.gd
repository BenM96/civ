class_name EscortMission
extends Mission
## Follow another unit of our colony (the "escortee") wherever it goes, so a
## fighter can guard a Builder or the Miner. The escortee must be at the hub when the order
## is given - either still waiting for orders or about to set out - except
## a battle group's star, which its own units can go out and join while it's
## out on the group's mission (see BattleGroups._join_mission()).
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
## Nobody escorts a unit on a duty inside a base (a Miner on Research, a
## Builder on Medic or Mechanic duty - see works_in_base()), nor a Guard: the
## order is refused, and an escort whose escortee takes up such a duty ends.
##
## Escorting a battle group's star while the group besieges a target (its
## lead's SiegeMission has begun), it doesn't stand with the star but takes
## a post of its own round the target, spreading out with the besiegers (see
## SiegeMission.count_posted()).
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
## Its post round a target its battle group besieges (siege_target), or
## null when it's just following.
var siege_post: Variant = null
var siege_target: Variant = null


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
	if e is BattleGroupUnit and u.battle_group_id == e.id:
		# Its own group's star, out on (or setting out on) the group's
		# mission - the escorts of BattleGroups.give_mission(), which leave
		# with it, or one joining later (see BattleGroups._join_mission()) -
		# but not as the group's own order, which would have the group
		# following itself.
		var own_order := e.mission is BattleGroupMission and (e.mission as BattleGroupMission).group_kind == "escort:%d" % e.id
		var going := e.state == Unit.State.ON_MISSION or (e.state == Unit.State.DEPLOYING and e.mission is BattleGroupMission)
		return "" if going and not own_order else "a battle group can't escort its own star"
	if e.state != Unit.State.IN_HUB and e.state != Unit.State.DEPLOYING:
		return "%s has already left the hub" % e.display_name
	if e.mission is EscortMission or (e.mission is BattleGroupMission and (e.mission as BattleGroupMission).group_kind.begins_with("escort:")):
		return "can't escort an escort"  # (Two battle groups escorting each other would follow each other round for ever.)
	if e.battle_group_id != 0:
		return "%s moves with its battle group" % e.display_name
	if e.flies:
		return "can't escort an aircraft"
	if e is GuardUnit:
		return "Guards keep to their own duty at their base - there's nowhere to escort them"
	if works_in_base(e):
		return "%s is on %s, working inside a base - there's nothing to escort" % [e.display_name, e.mission.get_display_name()]
	if e.mission and e.mission.get_move_phase() != MovePhase.NORMAL:
		return "can't escort a unit on QRF duty"
	return ""


## Whether `e` is on a duty it does inside a base - a Miner on Research, a
## Builder on Medic or Mechanic duty - so there's no reason to escort it.
static func works_in_base(e: Unit) -> bool:
	return e.mission is ResearchMission or e.mission is MedicMission  # (MechanicMission is a MedicMission.)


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
	var e := _escortee()
	if e and e.state != Unit.State.IN_HUB and e.state != Unit.State.DEPLOYING:
		# Already out (a battle group's star, joined late): if it's heading
		# home already, so are we.
		_escortee_left = true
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
	if works_in_base(e):
		# Put on a duty inside a base since we set out: nothing to escort.
		unit.stop_repeats()
		complete()
		return
	if e.is_in_world() and e.state == Unit.State.ON_MISSION:
		_escortee_left = true
	elif _escortee_left:
		# Its mission's over (heading home, home, or off again): so is ours.
		if e.repeats_left == 0 and e.mission == null:
			unit.stop_repeats()
		complete()
		return
	var siege := _group_siege(e)
	if siege:
		_take_siege_post(siege)
		return
	siege_post = null
	siege_target = null
	var path := e.get_remaining_path()
	_destination = path.back() if e.is_in_world() and not path.is_empty() else e.hex
	if unit.hex == _destination:
		unit.set_destination(unit.hex)  # Stop here.
		phase = Phase.WORKING
	else:
		phase = Phase.TRAVELLING
		unit.follow_route_of(e)  # If unreachable, try again next turn.


## The siege `e` (a battle group's star) is on, if its lead has begun one
## (see SiegeMission.has_begun()) - else null.
func _group_siege(e: Unit) -> SiegeMission:
	if not e is BattleGroupUnit:
		return null
	var lead := (e as BattleGroupUnit).get_group_lead()
	if lead == null or not lead.mission is SiegeMission or not (lead.mission as SiegeMission).has_begun():
		return null
	return lead.mission as SiegeMission


## Spreads round `siege`'s target with the besiegers: keeps its post while
## it can stand there, else claims the ring tile the fewest of ours are
## posted at (the nearest of those), and goes there.
func _take_siege_post(siege: SiegeMission) -> void:
	var ring := SiegeMission.get_ring(unit.map, siege.target, unit.player.id)
	if siege_target != siege.target or siege_post == null or not siege_post in ring:
		siege_target = siege.target
		siege_post = null
		var best_count := 0
		for h in ring:
			var count := SiegeMission.count_posted(unit.player, siege.target, h, unit)
			if siege_post == null or count < best_count \
					or (count == best_count and Hex.distance(unit.hex, h) < Hex.distance(unit.hex, siege_post)):
				siege_post = h
				best_count = count
	if siege_post == null:
		return
	_destination = siege_post
	if unit.hex == siege_post:
		unit.set_destination(unit.hex)  # Stays at its post.
		phase = Phase.WORKING
	elif not unit.has_destination() or unit.get_remaining_path().back() != siege_post:
		phase = Phase.TRAVELLING
		unit.set_destination(siege_post)


func on_arrived() -> void:
	phase = Phase.WORKING


## Escorting is just staying with the escortee; it never finishes by working.
func work() -> void:
	pass


func to_dict() -> Dictionary:
	var data := super()
	data["escortee_left"] = _escortee_left
	data["escortee_name"] = _escortee_name
	data["siege_post"] = SaveGame.hex_to_data(siege_post) if siege_post != null else null
	data["siege_target"] = SaveGame.hex_to_data(siege_target) if siege_target != null else null
	return data


func load_dict(data: Dictionary) -> void:
	super(data)
	_destination = SaveGame.hex_from_data(data["target"])
	_escortee_left = bool(data["escortee_left"])
	_escortee_name = str(data["escortee_name"])
	siege_post = SaveGame.hex_from_data(data["siege_post"]) if data["siege_post"] != null else null
	siege_target = SaveGame.hex_from_data(data["siege_target"]) if data["siege_target"] != null else null


## Escorting a battle group's star: moves when the star does (its lead
## unit's phase - see BattleGroupMission.get_move_phase()), so the group
## moves as one.
func get_move_phase() -> MovePhase:
	var e := _escortee()
	if e is BattleGroupUnit and e.mission:
		return e.mission.get_move_phase()
	return MovePhase.NORMAL

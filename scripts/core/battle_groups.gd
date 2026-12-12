class_name BattleGroups
extends RefCounted
## A colony's battle groups (Player.battle_groups): up to
## BattleGroupUnit.MAX_GROUPS groups of ground military units that get their
## orders together. Each group is a BattleGroupUnit (its "star") plus the
## units whose Unit.battle_group_id is the star's id. The rules:
##
## Joining and leaving (the Battle Groups panel, via Orders): any ground
## military unit can be put in a group, or taken out, at any time (see
## get_join_refusal(), get_leave_refusal()):
##   - a new group is always based at the hub (the player can rebase it
##     from its HUD straight away);
##   - at home, joining calls off whatever it was about to do (refunded) and
##     it goes to the group's base (rebasing there if it's based elsewhere)
##     to wait in its quarters; if the group is out on a mission, once it's
##     there it goes out to escort the star for the rest of the mission (or,
##     if the group is besieging and it can, joins the siege straight away),
##     then comes home with it - see _join_mission();
##   - out on a mission of its own, it's called back to the group's base -
##     the group waits for it before taking orders (it's one of the units
##     its regroup waits for) - and from there joins it as above;
##   - leaving a group, whatever it's doing is called off and it's based at
##     the hub: out on the map it heads back there, inside an FOB it walks
##     there, and at the hub it goes to Mission Briefing (if it was the last
##     unit on the group's mission, the group breaks - see _after_leaving()).
## A group's star appears with its first unit and goes with its last.
##
## Orders: units in a group never go to Mission Briefing - they wait in their
## quarters (the Barracks or Garage), and can only be moved to be healed and
## back. The star goes to Mission Briefing instead, once every unit in the
## group is home and healed, and gets the group's orders there. It can take any mission one of its units
## can (BattleGroupUnit.can_take()); giving it one (give_mission()) gives
## that mission to every unit that can do it - the group's "main" units -
## and has the rest escort the star. The star goes out with the main units
## (BattleGroupMission), never fighting. QRF works the same, except that the
## star gets the QRF mission too and picks which intruder they all go after
## (QrfMission.react()), so the group moves as one.
##
## Out on the map the group moves as one (Movement._keep_groups_together()):
## everyone with the star walks its lead's route at the slowest one's pace.
## The escorts set out with the main units, the same turn.
##
## Coming home: when the main units are done the star comes home, its
## escorts with it, and the group regroups - the same Regroup as the whole
## army's (see Player's Regroup section), just for its own units: they stand
## by in the QRF room defending the hub, hurt ones go off to heal and come
## back, and the star waits in its quarters (the Barracks, or the Garage if
## there's none). Once everyone is home and healed the units go to their
## quarters and the star to Mission Briefing (or it takes up its repeat
## order). Hurt units at home always go off to heal, whatever the group is
## doing. On QRF duty, a unit that's healed joins the group's QRF straight
## away. Out on any other mission, a unit that joins the group or is healed
## (home, with nothing to do) goes out to escort the star, or to join the
## siege; if the siege is over before it gets there, it turns back (see
## _join_mission(), SiegeMission.reinforcing).
## Skip regroup (skip_regroup()): the player needn't wait - the star goes to
## Mission Briefing as long as one unit is home, healed and free, and its
## next order goes only to those units; the others join it once free.
##
## Breaking: if every main unit on the mission breaks or dies, the group
## breaks - the star goes straight home (on_member_dropped()). If every unit
## in the group dies, the star goes too.

var player: Player


func _init(p_player: Player) -> void:
	player = p_player


# --- Looking groups up -------------------------------------------------------

## Every group's star, in group number order.
func get_all() -> Array[BattleGroupUnit]:
	var result: Array[BattleGroupUnit] = []
	for u in player.units:
		if u is BattleGroupUnit:
			result.append(u)
	result.sort_custom(func(a: BattleGroupUnit, b: BattleGroupUnit) -> bool:
		return a.group_number < b.group_number)
	return result


## Group `number`'s star, or null if it has no units.
func get_group(number: int) -> BattleGroupUnit:
	for u in player.units:
		if u is BattleGroupUnit and (u as BattleGroupUnit).group_number == number:
			return u
	return null


## The star of the group `unit` is in, or null.
func get_group_of(unit: Unit) -> BattleGroupUnit:
	if unit.battle_group_id == 0:
		return null
	return player.get_unit(unit.battle_group_id) as BattleGroupUnit


## The units in `group`, in id order.
func get_members(group: BattleGroupUnit) -> Array[Unit]:
	var result: Array[Unit] = []
	if group == null:
		return result
	for u in player.units:
		if u.battle_group_id == group.id:
			result.append(u)
	return result


## The units in `group` its next order goes to: all of them - or, after a
## skipped regroup (see skip_regroup()), only those home, healed and free.
func get_ready_members(group: BattleGroupUnit) -> Array[Unit]:
	var members := get_members(group)
	if group == null or not group.regroup_skipped:
		return members
	var result: Array[Unit] = []
	for u in members:
		if _is_ready_now(u):
			result.append(u)
	return result


## Whether group member `u` is home, healed and free for an order: waiting in
## its quarters, or on its group's Regroup.
func _is_ready_now(u: Unit) -> bool:
	if u.joining_group or not player.is_regrouped(u):
		return false
	if u.mission == null:
		return u.state == Unit.State.IN_HUB
	# On Regroup it stands by at its base (on a mission there).
	return u.mission is RegroupMission and (u.mission as RegroupMission).group_id == u.battle_group_id


## Why `group` can't skip its regroup now, or "".
func get_skip_regroup_refusal(group: BattleGroupUnit) -> String:
	if group == null:
		return "no such battle group"
	if group.state != Unit.State.IN_HUB or group.mission != null or not group.regrouping:
		return "%s isn't regrouping" % group.display_name
	if player.is_regrouping():
		return "the whole army is regrouping (Regroup button) - that decides when everyone's ready"
	if not get_members(group).any(_is_ready_now):
		return "none of %s's units is home, healed and free yet" % group.display_name
	return ""


## Skip regroup (the Battle Groups panel): `group` stops waiting for
## everyone to be home and healed. Its units that are come off Regroup to
## their quarters, and its star goes to Mission Briefing for orders - which
## go only to those units (get_ready_members()): it can take only what they
## can do. The rest carry on coming home or healing, and once free join the
## group's mission as escorts (see _join_mission()) or its QRF. Returns ""
## or why not.
func skip_regroup(group: BattleGroupUnit) -> String:
	var reason := get_skip_regroup_refusal(group)
	if reason != "":
		return reason
	for u in get_members(group):
		if u.mission is RegroupMission and _is_ready_now(u) and u.can_cancel_mission():
			player.cancel_mission(u)
			u.set_room(player.get_ready_room(u))
	group.regrouping = false
	group.regroup_skipped = true
	group.set_room(MissionBriefingRoom.ID)
	player.unit_event.emit("%s skipped its regroup and is ready for orders in Mission Briefing (%d unit(s) ready)" % [
		group.display_name, get_ready_members(group).size()])
	return ""


## Units that could join a group: ground military units.
static func can_be_grouped(unit: Unit) -> bool:
	return not unit is BattleGroupUnit and not unit is GuardUnit and unit.unit_type != Unit.UnitType.CIVILIAN and not unit.flies


## Whether `group`'s units can be changed now: it's at home with no orders.
func is_editable(group: BattleGroupUnit) -> bool:
	return group == null or (group.state == Unit.State.IN_HUB and group.mission == null)


## Whether `group` is out on the map (or on its way home), rather than at
## home - new units can join it then (and go out to join it - see
## _join_mission()).
func is_away(group: BattleGroupUnit) -> bool:
	return group != null and group.is_in_world() and not group.is_in_hub()


## Whether `group` is on QRF duty and standing by at its base (the hub's QRF
## room, or inside its FOB) - units can join and leave it then, as if it had
## no orders: a unit that joins goes on its QRF once home and healed, one
## that leaves comes off it.
func is_on_qrf_standby(group: BattleGroupUnit) -> bool:
	return group != null and group.mission is QrfMission and group.is_garrisoned()


## Why `group` can't be changed now, or "".
func get_edit_refusal(group: BattleGroupUnit) -> String:
	if is_editable(group) or is_on_qrf_standby(group):
		return ""
	if group.state == Unit.State.DEPLOYING or group.is_in_hub():
		return "%s has orders - call them off first (drag its star to Mission Briefing)" % group.display_name
	return "%s is out - its units can only be moved out once it's home" % group.display_name


## The units in `group` doing its mission (its main units, see the top) -
## not reinforcements still on their way to its siege.
func get_main_units(group: BattleGroupUnit) -> Array[Unit]:
	var result: Array[Unit] = []
	var kind := get_group_kind(group)
	if kind == "":
		return result
	for u in get_members(group):
		if is_main_unit(u, kind):
			result.append(u)
	return result


## Whether `u` is doing its group's mission of kind `kind` (a main unit) -
## not a reinforcement still on its way to the group's siege
## (SiegeMission.reinforcing).
static func is_main_unit(u: Unit, kind: String) -> bool:
	return u.mission != null and u.mission.get_kind() == kind and not SiegeMission.is_reinforcing(u)


## The target `group` is out besieging (or on its way to), or null if it
## isn't on a siege.
func get_siege_target(group: BattleGroupUnit) -> Variant:
	if group == null or group.state != Unit.State.ON_MISSION or not group.mission is BattleGroupMission:
		return null
	var m := group.mission as BattleGroupMission
	if m.group_kind != SiegeMission.kind_name() or m.result != Mission.Result.IN_PROGRESS:
		return null
	return m.target


## The kind of mission `group` is on ("capture", "qrf"...), or "" if none.
func get_group_kind(group: BattleGroupUnit) -> String:
	if group.mission is BattleGroupMission:
		return (group.mission as BattleGroupMission).group_kind
	return group.mission.get_kind() if group.mission else ""


## Whether every unit in `group` is home and healed (Player.is_regrouped()).
func is_everyone_home(group: BattleGroupUnit) -> bool:
	var progress := player.get_regroup_progress(group)
	return progress[0] >= progress[1]


## How far `group`'s regroup has got, e.g. "Regrouping: 2/3 unit(s) home and
## healed".
func get_waiting_text(group: BattleGroupUnit) -> String:
	var progress := player.get_regroup_progress(group)
	return "Regrouping: %d/%d unit(s) home and healed" % [progress[0], progress[1]]


# --- Joining and leaving -----------------------------------------------------

## Why `unit` can't join group `number` now, or "" if it can.
func get_join_refusal(unit: Unit, number: int) -> String:
	if unit.player != player:
		return "not one of our units"
	if number < 1 or number > BattleGroupUnit.MAX_GROUPS:
		return "no such battle group"
	if not can_be_grouped(unit):
		return "only ground military units go in battle groups (not Guards)"
	var group := get_group(number)
	if group != null and unit.battle_group_id == group.id:
		return "%s is already in %s" % [unit.display_name, group.display_name]
	if player.fobs.is_locked_in(unit) and (group == null or group.base != unit.base):
		return "its base is under siege - nobody can leave (Sally out to fight)"
	return ""


## Puts `unit` in group `number` (out of any other), calling off whatever it
## was doing or about to do: out on the map, it drops its mission and heads
## back to base, joining the group there. Returns "" or why not.
func join(unit: Unit, number: int) -> String:
	var refusal := get_join_refusal(unit, number)
	if refusal != "":
		return refusal
	_call_off_mission(unit)
	var out := unit.state == Unit.State.RETURNING  # Joins it once it's home.
	unit.joining_group = out
	var old := get_group_of(unit)
	var group := get_group(number)
	if group == null:
		group = BattleGroupUnit.new()
		group.set_group_number(number)
		group.room_id = MissionBriefingRoom.ID
		player.add_unit(group)
		# A new group is always based at the hub (it can be rebased from its HUD).
		group.base = null
		group.hex = group.home_hex()
		group.global_position = player.map.hex_to_world(group.hex)
	unit.battle_group_id = group.id
	unit.base = group.base  # Walks there when it's free (see UnitDuties.return_to_bases()).
	unit.stop_repeats()
	unit.wait_turns_left = 0
	if not out and unit.is_garrisoned():
		if not unit.is_injured() or player.get_healing_room_for(unit) == null:
			unit.set_room(player.get_ready_room(unit))
		elif unit.room_id != player.get_healing_room_for(unit).id:
			unit.set_room(player.get_healing_room_for(unit).id)
	player.unit_event.emit("%s joined %s%s" % [unit.display_name, group.display_name,
		" - it's heading back to base to join it" if out else ""])
	if old != null:
		_after_leaving(old)
	update_group(group)
	player.units_changed.emit()
	return ""


## Why `unit` can't leave its group now, or "" if it can.
func get_leave_refusal(unit: Unit) -> String:
	if get_group_of(unit) == null:
		return "%s isn't in a battle group" % unit.display_name
	return ""


## Takes `unit` out of its group, calling off its mission: at home it goes to
## Mission Briefing for orders of its own (unless it's healing), off whatever
## group duty it was on (its regroup, or QRF standby). Out on the map, it
## drops its mission and heads straight back. Either way it's based at the
## hub from now on (one inside an FOB walks there). Returns "" or why not.
func leave(unit: Unit) -> String:
	var refusal := get_leave_refusal(unit)
	if refusal != "":
		return refusal
	var group := get_group_of(unit)
	var quarters := player.get_quarters_for(unit)
	unit.battle_group_id = 0
	unit.joining_group = false
	_call_off_mission(unit)
	# Based at the hub from now on: out on the map it heads back there; inside
	# an FOB it walks there once it's free (UnitDuties.return_to_bases()).
	unit.base = null
	unit.then_duty = ""
	if unit.state == Unit.State.RETURNING:
		unit.set_destination(unit.return_hex())
	var out := unit.state == Unit.State.RETURNING
	if quarters and unit.room_id == quarters.id:
		unit.set_room(MissionBriefingRoom.ID)
	player.unit_event.emit("%s left %s%s" % [unit.display_name, group.display_name,
		" and is heading back to the hub" if out else (" and is heading to the hub" if unit.hex != player.hex else "")])
	_after_leaving(group)
	player.units_changed.emit()
	return ""


## `unit` is joining or leaving a group: whatever it's doing is called off,
## repeats too. Not set out yet (or on standby at home): stood down there,
## getting back what it was given. Out on the map: heads back to base.
func _call_off_mission(unit: Unit) -> void:
	unit.stop_repeats()
	if unit.mission == null:
		return
	var called_off := unit.mission.get_description()
	if unit.can_cancel_mission():
		player.cancel_mission(unit)
	elif unit.state == Unit.State.ON_MISSION:
		unit.recall()
	else:
		return
	player.unit_event.emit("%s's mission was called off (%s)" % [unit.display_name, called_off])


## A unit has just left `group`: the group goes if it's empty, has its orders
## called off if nobody left can carry them out (before setting out), breaks
## if nobody's left on its mission, and comes off QRF if nobody left can do it.
func _after_leaving(group: BattleGroupUnit) -> void:
	if _dissolve_if_empty(group):
		return
	if group.state == Unit.State.DEPLOYING and group.mission != null and group.can_cancel_mission() \
			and get_group_kind(group) != "regroup" and not group.can_take(get_group_kind(group)):
		# Its orders were for the unit that just left: nobody left can do them.
		var called_off := group.mission.get_description()
		player.cancel_mission(group)
		player.unit_event.emit("%s has no units left that can carry out its orders (%s) - they were called off" % [group.display_name, called_off])
		update_group(group)
		return
	if group.mission != null and not group.mission is QrfMission and get_main_units(group).is_empty():
		_break(group)
		return
	_end_qrf_if_nobody_on_it(group)
	update_group(group)


## A unit has just left `group`: if it's on QRF standby and none of the units
## left can do QRF, the QRF is called off and the star goes to Mission
## Briefing (see Player.cancel_mission()).
func _end_qrf_if_nobody_on_it(group: BattleGroupUnit) -> void:
	if not is_on_qrf_standby(group) or not group.can_cancel_mission():
		return
	if get_members(group).any(func(u: Unit) -> bool: return u.can_take(QrfMission.kind_name())):
		return
	player.cancel_mission(group)
	player.unit_event.emit("%s has no units left that can do QRF - its QRF duty was called off" % group.display_name)


## Removes `group`'s star once it has no units. Returns true if it went.
func _dissolve_if_empty(group: BattleGroupUnit) -> bool:
	if not get_members(group).is_empty() or not player.units.has(group):
		return false
	player.remove_unit(group)
	player.unit_event.emit("%s has no units left and was disbanded" % group.display_name)
	return true


# --- Orders ------------------------------------------------------------------

## Why `group` can't be given mission `kind` at `target`, or "" if it can.
## Every unit that can do it must be able to right now (Orders checks the
## star is in Mission Briefing).
## `then_duty` is the duty a Rebase is for (see Postings).
func get_mission_refusal(group: BattleGroupUnit, kind: String, target: Vector2i, then_duty := "") -> String:
	var total := {}
	var main := 0
	for u in get_ready_members(group):
		if not u.can_take(kind) or u.joining_group:
			continue
		main += 1
		if _already_based(u, kind, target):
			continue  # Nothing to do (e.g. joined the group while based there).
		var m := MissionRegistry.create(player, kind, target)
		if m == null:
			return "unknown mission"
		if m is RebaseMission:
			(m as RebaseMission).then_duty = then_duty
		m.unit = u
		var reason := m.get_invalid_reason(u)
		if reason != "":
			return "%s: %s" % [u.display_name, reason]
		for type in m.get_cost():
			total[type] = total.get(type, 0) + m.get_cost()[type]
	if main == 0:
		return "none of %s's units can do that" % group.display_name
	if not player.can_afford(total):
		return "need %s" % Cost.format(total)
	return ""


## Whether `u` is already based at `target`, and there, so a Rebase there
## has nothing for it to do.
func _already_based(u: Unit, kind: String, target: Vector2i) -> bool:
	return kind == RebaseMission.kind_name() and u.home_hex() == target and u.hex == target


## Gets member `u` ready for its group's new order: a Regroup, or a Rebase
## it hasn't set out on, is called off. One walking to its old base when the
## group is rebased is based at the new one instead and turns round (see
## rebase_group()) - returns false then (it gets no order of its own).
func _free_for_order(u: Unit, kind: String, target: Vector2i) -> bool:
	if not _is_moving_base(u):
		return true
	if u.can_cancel_mission():
		player.cancel_mission(u)
		return true
	if kind == RebaseMission.kind_name() and u.state == Unit.State.ON_MISSION:
		u.base = target if target != player.hex else null
		u.recall()
		return false
	return true


## Gives `group` mission `kind` at `target`: its units that can do it get it,
## the rest escort the star. `repeats` as in the "mission" order (QRF has
## no time limit and doesn't repeat). Check get_mission_refusal() first. Returns "" or why
## not.
## Garrison: the star goes on Garrison at `target` too, waiting with its
## units in the Billet there; each comes home when its turns are up (see
## GuardMission), and the group regroups at home. `then_duty` is the duty a
## Rebase is for (see Postings).
func give_mission(group: BattleGroupUnit, kind: String, target: Vector2i, repeats: int, then_duty := "") -> String:
	var is_qrf := kind == QrfMission.kind_name()
	var standing := is_qrf or kind == GuardMission.kind_name()  # Standing duties: no repeats.
	var turns := Unit.REPEAT_FOREVER  # QRF has no time limit.
	var own: Mission
	if is_qrf:
		own = MissionRegistry.create(player, kind, target)
		(own as QrfMission).turns_left = turns
	elif standing:
		own = GuardMission.new(target)
	else:
		own = BattleGroupMission.new(kind, target)
	if not group.can_accept_mission(own):
		return "%s can't take that order now" % group.display_name
	# The main units first (so the star's order reads as theirs), then the
	# star, then the escorts (who need the star's order to follow it).
	var escorts: Array[Unit] = []
	for u in get_ready_members(group):
		if u.joining_group:
			continue  # Finishing a mission of its own first.
		if not _free_for_order(u, kind, target):
			continue  # Turned round on its way to its old base: it meets the group there.
		if not u.can_take(kind):
			escorts.append(u)
			continue
		if _already_based(u, kind, target):
			continue  # Already there: it waits for the group.
		var m := MissionRegistry.create(player, kind, target)
		if is_qrf:
			(m as QrfMission).turns_left = turns
		if m is RebaseMission:
			(m as RebaseMission).then_duty = then_duty
		if not player.assign_mission(u, m):
			player.unit_event.emit("%s couldn't go with %s" % [u.display_name, group.display_name])
	group.regrouping = false  # (A Rebase starts a new one, below.)
	group.regroup_skipped = false  # The order is given: the rest join it as escorts once free (see _join_mission()).
	if kind == RebaseMission.kind_name():
		# The star needn't walk: it's at the new base at once, and the group
		# regroups there as its units arrive.
		group.base = target if target != player.hex else null
		_move_star_home(group)
		start_regroup(group)
	else:
		player.assign_mission(group, own)
	for u in escorts:
		if not player.assign_mission(u, EscortMission.new(group.id)):
			player.unit_event.emit("%s couldn't go with %s" % [u.display_name, group.display_name])
	if standing:
		group.set_repeats(target, 0)
	else:
		group.set_repeats(target, repeats - 1 if repeats > 0 else Unit.REPEAT_FOREVER)
	return ""


## Why `group` can't be based at `at` straight away (see rebase_group()), or "".
func get_rebase_refusal(group: BattleGroupUnit, at: Vector2i) -> String:
	if not player.fobs.is_valid_base(at) or player.fobs.is_depot(at):
		return "pick your hub or one of your FOBs"
	if player.fobs.is_locked_in(group):
		return "its base is under siege - nobody can leave (Sally out to fight)"
	if group.mission != null and not _is_moving_base(group):
		return "%s is busy (%s) - call that off first" % [group.display_name, group.mission.get_display_name()]
	var units: Array[Unit] = [group]
	units.append_array(get_members(group))
	if units.all(func(u: Unit) -> bool: return u.home_hex() == at and not _is_moving_base(u)):
		return "already based there"
	return ""


## Whether `u` is on its way to (or waiting to set out for) a new base, or
## regrouping - what rebase_group() replaces.
func _is_moving_base(u: Unit) -> bool:
	return u.mission is RebaseMission or u.mission is RegroupMission \
		or (u.mission is BattleGroupMission and (u.mission as BattleGroupMission).group_kind == RebaseMission.kind_name())


## Bases `group` - its star and every member - at `at` (the hub or an FOB)
## straight away, wherever they are: rebases already given or under way are
## dropped (those walking come back to the new base). Units at home with
## nothing to do set off there now; ones healing, or out on a mission of
## their own, go once they're done (see UnitDuties.return_to_bases()). Check
## get_rebase_refusal() first. Returns "" or why not.
func rebase_group(group: BattleGroupUnit, at: Vector2i) -> String:
	var refusal := get_rebase_refusal(group, at)
	if refusal != "":
		return refusal
	var new_base: Variant = null if at == player.hex else at
	var units: Array[Unit] = [group]
	units.append_array(get_members(group))
	group.repeats_left = 0
	for u in units:
		if _is_moving_base(u):
			if u.can_cancel_mission():
				player.cancel_mission(u)
			elif u.state == Unit.State.ON_MISSION:
				u.recall()
	for u in units:
		u.base = new_base
		u.then_duty = ""
	# The star needn't walk: it's there at once (its units still walk).
	if group.state == Unit.State.IN_HUB and group.mission == null and group.hex != at:
		var room := group.room_id
		_move_star_home(group)
		group.set_room(room)
	for u in units:
		if u.state == Unit.State.IN_HUB and u.mission == null and u.hex != at and not player.needs_healing(u) \
				and u.refit_turns_left <= 0:
			u.leave_for_home()  # Straight there, no Airlock.
	player.unit_event.emit("%s is now based at %s" % [group.display_name, player.fobs.place_name(at)])
	return ""


## Puts `group`'s star at its base (Unit.base) straight away, without
## walking - stars aren't units that fight, just the group's marker.
func _move_star_home(group: BattleGroupUnit) -> void:
	group.send_home()
	group.global_position = player.map.hex_to_world(group.hex)
	group.refresh_visibility()


## Calls off `group`'s orders and its units' (it hasn't left yet, or is at
## the hub on QRF standby): everyone gets back what they were given.
func cancel(group: BattleGroupUnit) -> void:
	for u in get_members(group):
		if u.mission and u.can_cancel_mission():
			player.cancel_mission(u)


## Recalls `group` and every one of its units out on the map (orders not
## set out on yet are called off). A group on QRF comes off it: units on
## standby are stood down where they are, ones out after enemies come home.
func recall(group: BattleGroupUnit) -> void:
	group.repeats_left = 0
	if group.can_cancel_mission():
		player.cancel_mission(group)  # Its units' orders too.
	for u in get_members(group):
		u.stop_repeats()
		if u.mission and u.can_cancel_mission():
			player.cancel_mission(u)
		elif u.state == Unit.State.ON_MISSION:
			u.recall()
	if group.state == Unit.State.ON_MISSION:
		group.recall()


# --- Each turn ---------------------------------------------------------------

## A unit in a group has just broken in battle (Unit.break_off()) or died
## (Player.remove_unit()). If it was the last unit doing the group's
## mission, the group breaks. If the group has no units left, the star goes.
## (Units that finish, or are recalled, just leave the mission: the star
## comes home with the rest - see BattleGroupMission.)
func on_member_dropped(unit: Unit) -> void:
	var group := player.get_unit(unit.battle_group_id) as BattleGroupUnit
	if group == null:
		return
	if _dissolve_if_empty(group):
		return
	if group.mission != null and get_main_units(group).is_empty():
		_break(group)


## Every unit on the group's mission broke (or died): the star drops the
## mission and goes straight home, where the group regroups. Its escorts
## head home too (their escortee is home).
func _break(group: BattleGroupUnit) -> void:
	group.mission = null
	group.repeats_left = 0
	group.send_home()
	start_regroup(group)
	player.unit_event.emit("%s broke: all of its units on the mission broke or were lost - it's back at the hub to regroup" % group.display_name)


## The Hub step (see Player.run_hub()): sorts out every group at home (see
## update_group()).
func update() -> void:
	for group in get_all():
		update_group(group)


## Starts `group`'s regroup (see the top): it's home from an order, or
## broke, or the army is regrouping. Its star waits in its quarters until
## everyone is home and healed.
func start_regroup(group: BattleGroupUnit) -> void:
	group.regrouping = true
	group.regroup_skipped = false
	group.wait_turns_left = 0
	if group.state == Unit.State.IN_HUB and group.mission == null:
		var quarters := player.get_quarters_for(group)
		if quarters and group.room_id != quarters.id:
			group.set_room(quarters.id)


## Sorts out `group` at home: hurt units go off to heal; a star that's home
## from an order (in Mission Briefing with its units not all home and
## healed) starts the group's regroup; while it regroups, units at home go on
## its Regroup, and once everyone is home and healed it's over - units to
## their quarters, the star to Mission Briefing.
func update_group(group: BattleGroupUnit) -> void:
	for u in get_members(group):
		if u.get_rejoin_kind() != "regroup":
			u.rejoin_mission = null  # The group decides what they do next.
		if u.base != group.base:
			# Always based with its group - e.g. one whose own Rebase to the
			# group's new base was called off, or that broke and ran home on
			# the way: it walks there once it's free (see
			# UnitDuties.return_to_bases()).
			u.base = group.base
		_drop_stale_escort(group, u)
		_send_to_heal(u)
	if group.mission is QrfMission and group.state == Unit.State.ON_MISSION:
		_join_qrf(group)
	_join_mission(group)
	if group.state != Unit.State.IN_HUB or group.mission != null:
		return
	if not group.regrouping:
		# Home from an order - or a star left waiting outside Mission Briefing
		# with no regroup going (once, a Rebase did that): regroup.
		# (Its regroup skipped, it waits there for orders all the same.)
		if group.room_id != MissionBriefingRoom.ID or (not is_everyone_home(group) and not group.regroup_skipped):
			start_regroup(group)
		else:
			return
	var quarters := player.get_quarters_for(group)
	if quarters and group.room_id != quarters.id:
		group.set_room(quarters.id)  # e.g. just home from an order.
	if player.is_regrouping():
		return  # The army's regroup runs things; its end finishes ours.
	for u in get_members(group):
		if u.state == Unit.State.IN_HUB and u.mission == null and u.refit_turns_left <= 0 \
				and player.is_regrouped(u) and u.can_take("regroup") and not is_everyone_home(group):
			player.assign_mission(u, RegroupMission.new(group.id))
	if is_everyone_home(group):
		player.finish_regroup(group)
		group.regrouping = false
		group.set_room(MissionBriefingRoom.ID)
		if not Postings.take_up_duty(player, group):  # Posted here for Guard or QRF.
			player.unit_event.emit("%s is home, healed and ready for orders in Mission Briefing" % group.display_name)


## A unit sent out to escort its star (it joined while the group was out - see
## _join_mission()) that hasn't left by the time the group is home with no
## orders has nothing to escort: it's called off and the unit stays home.
func _drop_stale_escort(group: BattleGroupUnit, u: Unit) -> void:
	if group.state != Unit.State.IN_HUB or group.mission != null:
		return
	if not u.mission is EscortMission or (u.mission as EscortMission).escortee_id != group.id or not u.can_cancel_mission():
		return
	if player.cancel_mission(u):
		player.unit_event.emit("%s stays home: %s is back already" % [u.display_name, group.display_name])


## A hurt unit of a group waiting at home (with nothing to do) goes off to be
## healed: in the hub, to its healing room; inside the group's FOB, to the
## FOB's Med Bay while a Medic is there (armour: its Workshop, while a
## Mechanic is) - otherwise to the hub to heal (see
## Fobs._send_untreated_to_hub()).
func _send_to_heal(unit: Unit) -> void:
	if unit.state != Unit.State.IN_HUB or unit.mission != null or not unit.is_injured():
		return
	if unit.is_inside_fob():
		var room := Fobs.treatment_room(unit)
		if player.fobs.heals(unit) and unit.room_id != room:
			unit.set_room(room)
			player.unit_event.emit("%s is hurt and went to the %s at %s" % [unit.display_name, Fobs.get_room_name(room), player.fobs.place_name(unit.hex)])
		return
	if unit.hex != player.hex:
		return  # Waiting somewhere that isn't its base (its base just changed): it walks home first (see UnitDuties.return_to_bases()).
	var healer := player.get_healing_room_for(unit)
	if healer and unit.room_id != healer.id:
		unit.set_room(healer.id)
		player.unit_event.emit("%s is hurt and went to the %s" % [unit.display_name, healer.display_name])


## On QRF duty: units home, healed and with nothing to do go back on the
## group's QRF.
func _join_qrf(group: BattleGroupUnit) -> void:
	var qrf := group.mission as QrfMission
	for u in get_members(group):
		if not u.is_garrisoned() or u.mission != null or u.state != Unit.State.IN_HUB:
			continue
		if player.needs_healing(u):
			continue
		if not u.can_take(QrfMission.kind_name()):
			continue
		var m := QrfMission.new(qrf.turns_left)
		if player.assign_mission(u, m):
			player.unit_event.emit("%s is back on QRF duty with %s" % [u.display_name, group.display_name])


## Out on a mission: units home, healed and with nothing to do - just
## joined, or just healed - go out to join it. Out besieging (see
## get_siege_target()), units that can besiege join the siege wherever
## they're based, as reinforcements (SiegeMission.reinforcing): they turn
## back if the siege is over before they get there. Otherwise, once at the
## group's base (a unit that just joined rebases there first), they go out
## and escort the star for the rest of the mission, then come home with it.
## Not on QRF (see _join_qrf()), Garrison, a Rebase or a Regroup.
func _join_mission(group: BattleGroupUnit) -> void:
	if group.state != Unit.State.ON_MISSION or not group.mission is BattleGroupMission or player.is_regrouping():
		return
	var kind := (group.mission as BattleGroupMission).group_kind
	if kind == RebaseMission.kind_name() or kind == "regroup" or group.mission.result != Mission.Result.IN_PROGRESS:
		return
	var target: Variant = get_siege_target(group)
	for u in get_members(group):
		if u.state != Unit.State.IN_HUB or u.mission != null or u.refit_turns_left > 0 or player.needs_healing(u):
			continue
		if u.joining_group or player.fobs.is_locked_in(u):
			continue
		if target != null and u.can_take(SiegeMission.kind_name()):
			var m := SiegeMission.new(target)
			m.reinforcing = true
			if player.assign_mission(u, m):
				player.unit_event.emit("%s is heading out to join %s's siege" % [u.display_name, group.display_name])
			continue
		if u.hex != u.home_hex():
			continue  # Rebasing to the group's base first (see UnitDuties.return_to_bases()).
		if player.assign_mission(u, EscortMission.new(group.id)):
			player.unit_event.emit("%s is heading out to escort %s" % [u.display_name, group.display_name])

class_name BattleGroups
extends RefCounted
## A colony's battle groups (Player.battle_groups): up to
## BattleGroupUnit.MAX_GROUPS groups of ground military units that get their
## orders together. Each group is a BattleGroupUnit (its "star") plus the
## units whose Unit.battle_group_id is the star's id. The rules:
##
## Joining and leaving (the Battle Groups panel, via Orders): any ground
## military unit in the hub can be put in a group, or taken out, while the
## group is at home without orders (see get_join_refusal()). Joining calls
## off whatever it was about to do (refunded). A group's star appears with
## its first unit and goes with its last.
##
## Orders: units in a group never go to Mission Briefing - they wait in the
## Battle Groups room (BattleGroupRoom). The star goes to Mission Briefing
## instead, once every unit in the group is home and healed (update()), and
## gets the group's orders there. It can take any mission one of its units
## can (BattleGroupUnit.can_take()); giving it one (give_mission()) gives
## that mission to every unit that can do it - the group's "main" units -
## and has the rest escort the star. The star goes out with the main units
## (BattleGroupMission), never fighting. QRF works the same, except that the
## star gets the QRF mission too and picks which intruder they all go after
## (QrfMission.react()), so the group moves as one.
##
## Coming home: when the main units are done the star comes home, its
## escorts with it, and waits in the Battle Groups room until everyone is
## home and healed before going to Mission Briefing again (or taking up its
## repeat order). On QRF duty, a unit that's healed joins the group's QRF
## straight away.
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


## Units that could join a group: ground military units.
static func can_be_grouped(unit: Unit) -> bool:
	return not unit is BattleGroupUnit and unit.unit_type != Unit.UnitType.CIVILIAN and not unit.flies


## Whether `group`'s units can be changed now: it's at home with no orders.
func is_editable(group: BattleGroupUnit) -> bool:
	return group == null or (group.state == Unit.State.IN_HUB and group.mission == null)


## Why `group` can't be changed now, or "".
func get_edit_refusal(group: BattleGroupUnit) -> String:
	if is_editable(group):
		return ""
	if group.state == Unit.State.DEPLOYING or group.is_in_hub():
		return "%s has orders - call them off first (drag its star to Mission Briefing)" % group.display_name
	return "%s is out - units can only be moved once it's home" % group.display_name


## The units in `group` doing its mission (its main units, see the top).
func get_main_units(group: BattleGroupUnit) -> Array[Unit]:
	var result: Array[Unit] = []
	var kind := get_group_kind(group)
	if kind == "":
		return result
	for u in get_members(group):
		if u.mission and u.mission.get_kind() == kind:
			result.append(u)
	return result


## The kind of mission `group` is on ("capture", "qrf"...), or "" if none.
func get_group_kind(group: BattleGroupUnit) -> String:
	if group.mission is BattleGroupMission:
		return (group.mission as BattleGroupMission).group_kind
	return group.mission.get_kind() if group.mission else ""


## Whether every unit in `group` is in the hub, at full health (or with
## nowhere to heal) and has nothing to do.
func is_everyone_home(group: BattleGroupUnit) -> bool:
	for u in get_members(group):
		if not u.is_in_hub() or u.mission != null or u.refit_turns_left > 0:
			return false
		if u.is_injured() and player.get_healing_room_for(u) != null:
			return false
	return true


## What the star is doing while it waits in the Battle Groups room.
func get_waiting_text(group: BattleGroupUnit) -> String:
	var members := get_members(group)
	var home := 0
	for u in members:
		if u.is_in_hub() and u.mission == null and not (u.is_injured() and player.get_healing_room_for(u) != null):
			home += 1
	if group.standing_by:
		var timer := " for %d more turn(s)" % group.wait_turns_left if group.wait_turns_left > 0 else ""
		return "Standing by%s (%d/%d unit(s) home and healed)" % [timer, home, members.size()]
	return "Regrouping: %d/%d unit(s) home and healed" % [home, members.size()]


# --- Joining and leaving -----------------------------------------------------

## Why `unit` can't join group `number` now, or "" if it can.
func get_join_refusal(unit: Unit, number: int) -> String:
	if unit.player != player:
		return "not one of our units"
	if number < 1 or number > BattleGroupUnit.MAX_GROUPS:
		return "no such battle group"
	if not can_be_grouped(unit):
		return "only ground military units go in battle groups"
	var group := get_group(number)
	if group != null and unit.battle_group_id == group.id:
		return "%s is already in %s" % [unit.display_name, group.display_name]
	if not unit.is_in_hub():
		return "%s isn't in the hub" % unit.display_name
	if unit.mission and not unit.can_cancel_mission():
		return "%s can't be called off its mission right now" % unit.display_name
	var refusal := get_edit_refusal(group)
	if refusal == "":
		refusal = get_edit_refusal(get_group_of(unit))
	return refusal


## Puts `unit` in group `number` (out of any other), calling off whatever it
## was about to do. Returns "" or why not.
func join(unit: Unit, number: int) -> String:
	var refusal := get_join_refusal(unit, number)
	if refusal != "":
		return refusal
	if unit.mission:
		var called_off := unit.mission.get_description()
		player.cancel_mission(unit)
		player.unit_event.emit("%s's mission was called off (%s)" % [unit.display_name, called_off])
	var old := get_group_of(unit)
	var group := get_group(number)
	if group == null:
		group = BattleGroupUnit.new()
		group.set_group_number(number)
		group.room_id = BattleGroupRoom.ID
		player.add_unit(group)
	unit.battle_group_id = group.id
	unit.stop_repeats()
	unit.wait_turns_left = 0
	if player.get_room(unit.room_id) == null or not player.get_room(unit.room_id).heals_unit(unit) or not unit.is_injured():
		unit.set_room(BattleGroupRoom.ID)
	player.unit_event.emit("%s joined %s" % [unit.display_name, group.display_name])
	if old != null:
		_dissolve_if_empty(old)
	update_group(group)
	player.units_changed.emit()
	return ""


## Why `unit` can't leave its group now, or "" if it can.
func get_leave_refusal(unit: Unit) -> String:
	var group := get_group_of(unit)
	if group == null:
		return "%s isn't in a battle group" % unit.display_name
	if not unit.is_in_hub():
		return "%s isn't in the hub" % unit.display_name
	return get_edit_refusal(group)


## Takes `unit` out of its group: it goes to Mission Briefing for orders of
## its own (unless it's healing). Returns "" or why not.
func leave(unit: Unit) -> String:
	var refusal := get_leave_refusal(unit)
	if refusal != "":
		return refusal
	var group := get_group_of(unit)
	unit.battle_group_id = 0
	if unit.room_id == BattleGroupRoom.ID:
		unit.set_room(MissionBriefingRoom.ID)
	player.unit_event.emit("%s left %s" % [unit.display_name, group.display_name])
	if not _dissolve_if_empty(group):
		update_group(group)
	player.units_changed.emit()
	return ""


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
func get_mission_refusal(group: BattleGroupUnit, kind: String, target: Vector2i) -> String:
	var total := {}
	var main := 0
	for u in get_members(group):
		if not u.can_take(kind):
			continue
		main += 1
		var m := MissionRegistry.create(player, kind, target)
		if m == null:
			return "unknown mission"
		m.unit = u
		var reason := m.get_invalid_reason(u)
		if reason != "":
			return "%s: %s" % [u.display_name, reason]
		for type in m.get_cost():
			total[type] = total.get(type, 0) + m.get_cost()[type]
	if main == 0:
		return "none of %s's units can do that" % group.display_name
	if not player.can_afford(total):
		return "need %s" % ResourceDeposit.format_cost(total)
	return ""


## Gives `group` mission `kind` at `target`: its units that can do it get it,
## the rest escort the star. `repeats` as in the "mission" order (for QRF,
## the turns of duty). Check get_mission_refusal() first. Returns "" or why
## not.
func give_mission(group: BattleGroupUnit, kind: String, target: Vector2i, repeats: int) -> String:
	var is_qrf := kind == QrfMission.kind_name()
	var turns := repeats if repeats > 0 else Unit.REPEAT_FOREVER
	var own: Mission
	if is_qrf:
		own = MissionRegistry.create(player, kind, target)
		(own as QrfMission).turns_left = turns
	else:
		own = BattleGroupMission.new(kind, target)
	if not group.can_accept_mission(own):
		return "%s can't take that order now" % group.display_name
	# The main units first (so the star's order reads as theirs), then the
	# star, then the escorts (who need the star's order to follow it).
	var base: Variant = (own as QrfMission).base if is_qrf else null
	var escorts: Array[Unit] = []
	for u in get_members(group):
		if not u.can_take(kind):
			escorts.append(u)
			continue
		var m := MissionRegistry.create(player, kind, target)
		if is_qrf:
			(m as QrfMission).turns_left = turns
			(m as QrfMission).base = base
		if not player.assign_mission(u, m):
			player.unit_event.emit("%s couldn't go with %s" % [u.display_name, group.display_name])
	player.assign_mission(group, own)
	for u in escorts:
		if not player.assign_mission(u, EscortMission.new(group.id)):
			player.unit_event.emit("%s couldn't go with %s" % [u.display_name, group.display_name])
	if is_qrf:
		group.set_repeats(target, 0)
	else:
		group.set_repeats(target, repeats - 1 if repeats > 0 else Unit.REPEAT_FOREVER)
	group.standing_by = false
	return ""


## Calls off `group`'s orders and its units' (it hasn't left yet, or is at
## the hub on QRF standby): everyone gets back what they were given.
func cancel(group: BattleGroupUnit) -> void:
	for u in get_members(group):
		if u.mission and u.can_cancel_mission():
			player.cancel_mission(u)


## Recalls `group` and every one of its units out on the map (orders not
## set out on yet are called off).
func recall(group: BattleGroupUnit) -> void:
	group.repeats_left = 0
	if group.can_cancel_mission():
		player.cancel_mission(group)  # Its units' orders too.
		return
	for u in get_members(group):
		if u.mission and u.can_cancel_mission():
			player.cancel_mission(u)
		elif u.state == Unit.State.ON_MISSION:
			u.recall()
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
	group.standing_by = false
	group.send_home()
	player.unit_event.emit("%s broke: all of its units on the mission broke or were lost - it's back at the hub to regroup" % group.display_name)


## The Hub step (see Player.run_hub()): every group's star goes to Mission
## Briefing once everyone is home and healed (or back to waiting if not),
## stand-by timers count down, and on QRF duty healed units join in.
func update() -> void:
	for group in get_all():
		if group.standing_by and group.wait_turns_left > 0 and group.state == Unit.State.IN_HUB:
			group.wait_turns_left -= 1
			if group.wait_turns_left == 0:
				group.standing_by = false
		update_group(group)


## Sorts out `group` at home: who waits where, and whether the star is ready
## for orders.
func update_group(group: BattleGroupUnit) -> void:
	for u in get_members(group):
		u.rejoin_kind = ""  # The group decides what they do next.
		if u.is_in_hub() and u.mission == null and u.room_id == MissionBriefingRoom.ID:
			u.set_room(BattleGroupRoom.ID)
	if group.mission is QrfMission and group.state == Unit.State.ON_MISSION:
		_join_qrf(group)
	if group.state != Unit.State.IN_HUB or group.mission != null:
		return
	if is_everyone_home(group) and not group.standing_by:
		if group.room_id != MissionBriefingRoom.ID:
			group.set_room(MissionBriefingRoom.ID)
			player.unit_event.emit("%s is home, healed and ready for orders in Mission Briefing" % group.display_name)
	elif group.room_id != BattleGroupRoom.ID:
		group.set_room(BattleGroupRoom.ID)


## On QRF duty: units home, healed and with nothing to do go back on the
## group's QRF.
func _join_qrf(group: BattleGroupUnit) -> void:
	var qrf := group.mission as QrfMission
	for u in get_members(group):
		if not u.is_in_hub() or u.mission != null or u.state != Unit.State.IN_HUB:
			continue
		if u.is_injured() and player.get_healing_room_for(u) != null:
			continue
		if not u.can_take(QrfMission.kind_name()):
			continue
		var m := QrfMission.new(qrf.turns_left, qrf.base)
		if player.assign_mission(u, m):
			player.unit_event.emit("%s is back on QRF duty with %s" % [u.display_name, group.display_name])

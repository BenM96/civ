class_name Postings
extends RefCounted
## Guard and QRF given with a target (picked in Mission Briefing): a base to
## do the duty at - for Guard one of the colony's FOBs or Supply Depots, for
## QRF the hub or one of its FOBs.
##
## If it's the base the unit (or battle group) is at, it takes the duty up
## there and then, as before. Otherwise it's "posted" there: it's given
## Rebase to it (see RebaseMission), with the duty saved as Unit.then_duty,
## and takes the duty up once it's home there (take_up_duty(), called when
## it gets back - Player._on_unit_returned() - and each turn from
## UnitDuties.repeat_orders()). A battle group rebases as a whole (a group
## can be based at a depot only to guard it) and its star gives the group
## the duty once everyone is home there.
##
## Orders.get_invalid_reason() checks a posting with get_refusal(); Orders
## sends it with send().

## The duties that can be posted.
const KINDS := ["guard", "qrf"]


static func is_duty(kind: String) -> bool:
	return kind in KINDS


## The base mission `m` (a Guard or QRF given with a target) is to be done
## at, or null if it isn't one.
static func get_post(m: Mission) -> Variant:
	if m is GuardMission:
		return (m as GuardMission).post
	if m is QrfMission and m.get_script() == QrfMission:  # Not Regroup or Intercept.
		return (m as QrfMission).post
	return null


## Whether doing a duty at `post` means `unit` moving there first.
static func needs_move(unit: Unit, post: Vector2i) -> bool:
	return post != unit.home_hex() or unit.hex != post


## Whether `h` is somewhere `kind` can be done: Guard at one of our FOBs or
## depots; QRF at our hub or one of our FOBs.
static func get_place_refusal(player: Player, kind: String, h: Vector2i) -> String:
	if kind == "guard":
		if h == player.hex or not player.fobs.is_valid_base(h):
			return "pick one of your FOBs or Supply Depots (the hub has no Guard Room)"
		return ""
	if h != player.hex and (not player.fobs.is_valid_base(h) or player.fobs.is_depot(h)):
		return "pick your hub or one of your FOBs (a depot's units are on Guard)"
	return ""


## Why `unit` can't be posted to do `kind` at `post`, which means moving
## there ("" if it can). Checks what the Rebase there would.
static func get_refusal(player: Player, unit: Unit, kind: String, post: Vector2i) -> String:
	var place := get_place_refusal(player, kind, post)
	if place != "":
		return place
	if unit is GuardUnit:
		return "Guards stay at the base they were recruited at"
	if not unit.can_take(kind):
		return "%s can't %s" % [unit.display_name, kind]
	if not unit.can_take(RebaseMission.kind_name()):
		return "%s can't move to another base" % unit.display_name
	if unit is BattleGroupUnit:
		return player.battle_groups.get_mission_refusal(unit as BattleGroupUnit,
			RebaseMission.kind_name(), post, kind)
	var m := RebaseMission.new(post, kind)
	m.unit = unit
	return m.get_invalid_reason(unit)


## Posts `unit` (or its battle group) to do `kind` at `post`: it rebases
## there and takes the duty up once home. Check get_refusal() first.
## Returns "" or why not.
static func send(player: Player, unit: Unit, kind: String, post: Vector2i) -> String:
	if unit is BattleGroupUnit:
		var group := unit as BattleGroupUnit
		var reason := player.battle_groups.give_mission(group, RebaseMission.kind_name(), post, 1, kind)
		if reason == "":
			group.then_duty = kind
		return reason
	if not player.assign_mission(unit, RebaseMission.new(post, kind)):
		return "can't do that"
	unit.set_repeats(post, 0)
	unit.then_duty = kind
	return ""


## `unit`, home at its base with nothing to do, takes up the duty it was
## posted there for (Unit.then_duty), if any. Units still away (e.g. healing
## at the hub) wait until they're back. Returns true if it took it up.
static func take_up_duty(player: Player, unit: Unit) -> bool:
	var kind := unit.then_duty
	if kind == "" or unit.state != Unit.State.IN_HUB or unit.mission != null or unit.hex != unit.home_hex():
		return false
	if unit is BattleGroupUnit:
		var group := unit as BattleGroupUnit
		if not group.needs_orders():
			return false  # Still regrouping.
		group.then_duty = ""
		var reason := player.battle_groups.get_mission_refusal(group, kind, group.home_hex())
		if reason == "":
			reason = player.battle_groups.give_mission(group, kind, group.home_hex(), 1)
		if reason != "":
			player.unit_event.emit("%s couldn't take up %s: %s" % [group.display_name, _duty_name(kind), reason])
		return reason == ""
	if unit.battle_group_id != 0:
		unit.then_duty = ""  # Its group gives its orders now.
		return false
	if not unit.room_id in [MissionBriefingRoom.ID, Fobs.GUARD_ROOM]:
		return false  # e.g. healing in the Med Bay first.
	unit.then_duty = ""
	var ok := false
	if kind == "guard":
		ok = player.fobs.put_on_guard(unit)
	else:
		unit.set_room(MissionBriefingRoom.ID)
		ok = player.assign_mission(unit, QrfMission.new(Unit.REPEAT_FOREVER))
	if ok:
		player.unit_event.emit("%s is on %s at %s" % [unit.display_name, _duty_name(kind), player.fobs.place_name(unit.hex)])
	else:
		player.unit_event.emit("%s couldn't take up %s at %s" % [unit.display_name, _duty_name(kind), player.fobs.place_name(unit.hex)])
	return ok


## Every unit (and group) home where it was posted takes up its duty. Once
## a turn (see UnitDuties.repeat_orders()).
static func take_up_duties(player: Player) -> void:
	for u in player.units.duplicate():
		if u.then_duty != "":
			take_up_duty(player, u)


static func _duty_name(kind: String) -> String:
	return "Guard" if kind == "guard" else "QRF duty"

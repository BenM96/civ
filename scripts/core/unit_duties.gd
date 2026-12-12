class_name UnitDuties
extends RefCounted
## What a colony's units do by themselves between orders (Player.duties):
## repeating orders, the Builders' shared line job, the army's Regroup,
## going back to a duty after healing, walking back to an FOB base after
## healing at the hub, and Recall / RTB.

var player: Player
## The line job every Builder joins (see start_builder_group()): {"kind",
## "target": [x, y], "repeats"}, or {} for none. Idle Builders - and any
## that come home or finish training later - are given it until it's done.
## Saved.
var builder_group_order: Dictionary = {}
## The Central Hub panel's Regroup button is on: military units coming
## home join the regroup (see start_regroup()). Part of the saved game.
var regroup_active := false


func _init(p_player: Player) -> void:
	player = p_player


## Makes the line job `kind` at `target` (e.g. "build:conveyor") the one all
## Builders work on: every idle Builder in Mission Briefing joins now, and
## any that come home or finish training join later (_join_builder_group())
## until it's done. `more` is how many more times each repeats it (see
## Unit.repeats_left). Only line jobs are shared - Builders split their tiles
## between them (see LineBuildMission).
func start_builder_group(kind: String, target: Vector2i, more: int) -> void:
	builder_group_order = {"kind": kind, "target": [target.x, target.y], "repeats": more}
	# A new group job is a fresh order for everyone waiting in Mission
	# Briefing - including Builders stood down earlier (e.g. taken off
	# Medic or Mechanic duty, or recalled from an earlier job).
	for u in player.units:
		if u is Builder and u.needs_orders() and u.repeats_left == 0:
			u.stood_down = false
	_join_builder_group()


## Gives the group job (builder_group_order) to idle Builders that aren't
## repeating something of their own, or recalled (Unit.stood_down) - but never more Builders than the job
## has tiles left to work on, so the rest stay free for other orders. Ends
## the group once there's nothing left to build, or the job can't be given
## any more.
func _join_builder_group() -> void:
	if builder_group_order.is_empty():
		return
	var kind: String = builder_group_order["kind"]
	var target := Vector2i(int(builder_group_order["target"][0]), int(builder_group_order["target"][1]))
	var plan := MissionRegistry.create(player, kind, target)
	if not plan is LineBuildMission or plan.get_next_jobs(player, player.map, player.hex).is_empty():
		builder_group_order = {}  # Done (or nothing to share).
		return
	var room_for: int = plan.get_next_jobs(player, player.map, player.hex).size()
	for u in player.units:
		if u.mission is LineBuildMission and u.mission.get_kind() == kind and u.mission.target == target:
			room_for -= 1
	for u in player.units:
		if not u is Builder or not u.needs_orders() or u.repeats_left != 0 or u.stood_down:
			continue
		if room_for <= 0:
			return  # Enough Builders on it already.
		var m := MissionRegistry.create(player, kind, target)
		var reason := Orders.get_invalid_reason(player, u, m)
		if reason == "" and player.assign_mission(u, m):
			u.set_repeats(target, int(builder_group_order["repeats"]))
			room_for -= 1
		elif reason != "":
			player.unit_event.emit("Builders stopped joining %s: %s" % [m.get_description(), reason])
			builder_group_order = {}
			return


## Recall (the Field panel): one unit out on the map drops its mission and
## any repeats and heads home, bringing back anything it carries. A unit in a
## battle group can't be recalled on its own: recalling its group's star
## brings the whole group home (and stops the group's repeats). Returns ""
## or why it can't.
## A unit already heading home (aircraft too) just has its repeats - and any
## duty it would take up again - called off, so it stays home. A unit at
## the hub partway through its mission (a Builder between jobs) stops there,
## or is stood down if it's waiting there (see Unit.can_cancel_mission()).
## Either way it then waits for new orders (Unit.stood_down).
func recall_unit(u: Unit) -> String:
	if u.battle_group_id != 0:
		return "%s is in %s - recall the group's star to bring the whole group home" % [
			u.display_name, player.battle_groups.get_group_of(u).display_name]
	if u is BattleGroupUnit and _group_on_qrf(u as BattleGroupUnit):
		player.battle_groups.recall(u as BattleGroupUnit)
		player.unit_event.emit("%s was taken off QRF - units out after enemies are coming home" % u.display_name)
		return ""
	if u is BattleGroupUnit and u.state == Unit.State.ON_MISSION and not u.is_in_hub():
		player.battle_groups.recall(u as BattleGroupUnit)
		player.unit_event.emit("%s and its units were recalled to the hub" % u.display_name)
		return ""
	if u is BattleGroupUnit:
		# The star's at home (or on its way): its units still out on missions
		# of their own (joining it) are recalled, wherever they are.
		var recalled := 0
		for m in player.battle_groups.get_members(u as BattleGroupUnit):
			if m.state == Unit.State.ON_MISSION and not m.is_in_hub() and not m.flies:
				m.stop_repeats()
				m.recall()
				recalled += 1
		if u.state == Unit.State.RETURNING:
			u.stop_repeats()
			u.stood_down = true
			recalled += 1
		if recalled == 0:
			return "%s has nobody out to recall" % u.display_name
		player.unit_event.emit("%s's units out were recalled" % u.display_name)
		return ""
	if u.state == Unit.State.RETURNING and not u.is_in_hub():
		if not u.will_go_out_again() and u.stood_down:
			return "it's already heading home"
		u.stop_repeats()
		u.stood_down = true
		player.unit_event.emit("%s will stand down when it gets home" % u.display_name)
		return ""
	if u.flies:
		return "aircraft come home by themselves"
	if u.state != Unit.State.ON_MISSION:
		return "it isn't out on a mission"
	_leave_builder_group(u)
	if u.can_cancel_mission():
		player.cancel_mission(u)  # Waiting at home (e.g. for resources).
		player.unit_event.emit("%s's mission was called off" % u.display_name)
		return ""
	# Out on the map - or back at the hub partway through (a Builder between
	# jobs), when it stops there and then.
	u.recall()
	player.unit_event.emit("%s was recalled to the hub" % u.display_name)
	return ""


## Whether `group` (or any of its units) is on QRF duty.
func _group_on_qrf(group: BattleGroupUnit) -> bool:
	if group.mission is QrfMission:
		return true
	return player.battle_groups.get_members(group).any(func(m: Unit) -> bool: return m.mission is QrfMission)


## `u` is being recalled: if it was the last Builder on the group job
## (builder_group_order), the job ends, so no Builder takes it up later.
func _leave_builder_group(u: Unit) -> void:
	if builder_group_order.is_empty() or not u.mission is LineBuildMission:
		return
	var kind: String = builder_group_order["kind"]
	var target := Vector2i(int(builder_group_order["target"][0]), int(builder_group_order["target"][1]))
	if u.mission.get_kind() != kind or u.mission.target != target:
		return
	for other in player.units:
		if other != u and other.mission is LineBuildMission and other.mission.get_kind() == kind and other.mission.target == target:
			return
	builder_group_order = {}


## RTB (return to base): every unit drops what it's doing and comes home.
## Units still waiting to set out (or waiting at the hub, like the QRF or a
## Builder short of resources) are stood down on the spot, getting back
## whatever they were given for the job; units out on the map turn for home,
## bringing back anything they carry. No repeats or group job carry on.
## Units off duty in their quarters stay there. Returns how many were
## recalled.
func recall_all() -> int:
	builder_group_order = {}
	var count := 0
	for u in player.units.duplicate():
		if u is GuardUnit:
			continue  # Guards stay on duty (they take no orders).
		u.repeats_left = 0
		if u.mission == null:
			continue
		if u.can_cancel_mission():
			player.cancel_mission(u)
		else:
			u.recall()
		count += 1
	if count > 0:
		player.unit_event.emit("RTB: %d unit(s) recalled to the hub" % count)
	return count


## Starts a regroup - the Central Hub panel's Regroup button, or any unit
## given Regroup in Mission Briefing (see Orders). Every ground military unit
## (get_regroup_units(); never aircraft) joins in: ones waiting in Mission
## Briefing go on Regroup now. Nobody's mission is called off: ones waiting
## to set out still go, and ones out on the map carry on, but none repeats
## its order - each joins when it's next home (see _join_regroup()). QRF
## units carry on with their QRF job.
## It lasts until the army is all home and healed (check_regroup()). Returns
## "" if it started, otherwise why not.
func start_regroup() -> String:
	var refusal := start_regroup_refusal()
	if refusal != "":
		return refusal
	regroup_active = true
	var out := 0
	for u in get_regroup_units():
		if u.mission == null or u.mission is QrfMission or u.mission is GuardMission:
			continue
		u.repeats_left = 0  # Home after this trip.
		out += 1
	# Battle groups regroup as a whole (a group on QRF carries on, like its
	# units). One out on an order finishes its trip without repeating; the
	# rest regroup with the army. When it's over their stars go to Mission
	# Briefing (see finish_regroup()).
	for group in player.battle_groups.get_all():
		if group.mission is QrfMission:
			continue
		player.battle_groups.start_regroup(group)
		if group.mission == null:
			continue
		group.repeats_left = 0
	player.unit_event.emit("Regroup: the army stands by at home until every unit is home and healed%s" % (
		" (%d still on a mission - they join when they're back)" % out if out > 0 else ""))
	_join_regroup()
	return ""


## Why the Regroup button can't start a regroup now, or "" if it can.
func start_regroup_refusal() -> String:
	if regroup_active:
		return "a regroup is already under way"
	if get_regroup_units().is_empty():
		return "no military units to regroup"
	return ""


## Units that take part in a regroup: for the whole army (`group` null),
## every military unit that can stand by; for one battle group, its units.
func get_regroup_units(group: BattleGroupUnit = null) -> Array[Unit]:
	var result: Array[Unit] = []
	for u in (player.battle_groups.get_members(group) if group else player.units):
		if u.can_take("regroup"):
			result.append(u)  # (A group waits for a unit joining it once its own mission's over, too.)
	return result


## Whether a regroup is on - for the whole army (`group` null): the button's,
## or any unit given Regroup (or away healing from one); for one battle
## group: while it's regrouping (BattleGroupUnit.regrouping).
func is_regrouping(group: BattleGroupUnit = null) -> bool:
	if group:
		return group.regrouping
	if regroup_active:
		return true
	for u in player.units:
		if (u.mission is RegroupMission and (u.mission as RegroupMission).group_id == 0) or u.get_rejoin_kind() == "regroup":
			return true
	return false


## Whether `unit` counts as regrouped: home at its base (the hub, or inside
## the FOB it's based at - see Unit.base) and at full health (a hurt unit
## with nowhere to heal - no Med Bay or Garage yet - counts as healed), and
## not refitting or out on some other job. Units just given an order
## (waiting to set out) count too, and so do ones waiting at home on an order
## they can be called off there (Unit.can_cancel_mission() - an escort whose
## escortee hasn't left, or works at home): otherwise the regroup could wait
## on them for ever. Not ones setting off to heal at the hub (HealAtHubMission).
func is_regrouped(unit: Unit) -> bool:
	if not unit.is_garrisoned() or unit.hex != unit.home_hex() or unit.refit_turns_left > 0:
		return false
	if unit.mission is HealAtHubMission:
		return false  # Off to the hub to heal: not back until it's done.
	if player.needs_healing(unit):
		return false  # Still to heal (hurt with nowhere to heal it counts as healed).
	return unit.mission == null or unit.mission is QrfMission or unit.mission is GuardMission \
		or unit.state == Unit.State.DEPLOYING or unit.can_cancel_mission()


## How many of the regrouping units (the army's, or one battle group's) are
## home and at full health, and how many there are: [home, total].
func get_regroup_progress(group: BattleGroupUnit = null) -> Array:
	var regrouping := get_regroup_units(group)
	var home := 0
	for u in regrouping:
		if is_regrouped(u):
			home += 1
	return [home, regrouping.size()]


## Ends the army's regroup once every military unit that can regroup is in
## the hub and at full health (see finish_regroup()). A battle group's own
## regroup is checked by BattleGroups.update_group().
func check_regroup() -> void:
	if not is_regrouping():
		return
	var progress := get_regroup_progress()
	if progress[0] < progress[1]:
		return
	regroup_active = false
	var ready := finish_regroup()
	player.unit_event.emit("Regroup complete: %d unit(s) home, healed and ready for orders" % ready)


## Ends a regroup (the whole army's, or `group`'s): its units come off
## whatever standby duty they were on (Regroup - and, for the army, QRF) and
## go where they wait for orders (get_ready_room(): Mission Briefing, or a
## grouped unit's quarters). Units just given some other order (waiting to
## set out) keep it. Returns how many units are ready.
func finish_regroup(group: BattleGroupUnit = null) -> int:
	var scope := group.id if group else 0
	var ready := 0
	for u in get_regroup_units(group):
		if group == null:
			u.rejoin_mission = null
		var ours := u.mission is RegroupMission and (u.mission as RegroupMission).group_id == scope
		if (u.state == Unit.State.DEPLOYING and not ours) or u.refit_turns_left > 0:
			continue  # Just given another order: keeps it.
		if u.mission:
			if u.mission is GuardMission:
				continue  # Stays on Guard at its base.
			var army_duty := group == null and u.mission is QrfMission
			if not (ours or army_duty) or not u.can_cancel_mission():
				continue
			player.cancel_mission(u)
		u.repeats_left = 0
		u.set_room(player.get_ready_room(u))
		ready += 1
	if group == null:
		# Groups on QRF standby are stood down too; every group's star goes to
		# Mission Briefing for its next orders (see BattleGroups.update_group()).
		for star in player.battle_groups.get_all():
			if star.mission and star.can_cancel_mission():
				player.cancel_mission(star)
			star.repeats_left = 0
			player.battle_groups.update_group(star)
	return ready


## While the Regroup button is on, puts every military unit waiting at home
## on Regroup (instead of any repeat order): those in Mission Briefing, and
## units in a battle group waiting in their quarters. (A battle group's own
## regroup is run by BattleGroups.update_group().)
func _join_regroup() -> void:
	if not regroup_active:
		return
	for u in player.units:
		var waiting := u.needs_orders() or (u.battle_group_id != 0 and u.state == Unit.State.IN_HUB \
			and u.mission == null and u.refit_turns_left <= 0 and not player.needs_healing(u))
		if u.hex != u.home_hex():
			continue  # Away from its base (healed at the hub, say): walks back first (return_to_bases()) - the regroup only counts it there.
		if waiting and u.can_take("regroup"):
			var m := RegroupMission.new()
			if u.can_accept_mission(m) and player.assign_mission(u, m):
				u.repeats_left = 0


## Gives a repeating unit (see Unit.repeats_left) its last mission again
## once it's back in Mission Briefing; it sets out next turn. If the hub
## can't pay for it yet, it waits and tries again next turn. If the order
## can't be given any more (e.g. an extractor was built on the deposit), the unit stops
## repeating and waits for new orders.
## Units back in Mission Briefing after healing take up the standby duty they
## left to heal or refit (Unit.rejoin_mission - QRF or Intercept with the
## turns it had left, or Regroup if the regroup is still on; see
## QrfMission.on_rejoin()).
func _rejoin_duties() -> void:
	for u in player.units:
		if u.rejoin_mission == null or not u.needs_orders():
			continue
		var m := u.rejoin_mission
		u.rejoin_mission = null
		if not (m as QrfMission).on_rejoin(player):
			continue  # e.g. the regroup ended while it was away.
		if u.can_accept_mission(m) and player.assign_mission(u, m):
			var how := "refitted" if u.flies else "healed"
			player.unit_event.emit("%s is %s and back on %s" % [u.display_name, how, m.get_display_name()])


## Before that: units back from healing take up the standby duty they left
## (Unit.rejoin_mission), and during a Regroup (button) military units join it.
func repeat_orders() -> void:
	Postings.take_up_duties(player)
	_rejoin_duties()
	_air_duties()
	_join_regroup()
	for u in player.units:
		if u.repeats_left == 0 or not u.needs_orders():
			continue
		if u is BattleGroupUnit:
			_repeat_group_order(u as BattleGroupUnit)
			continue
		var m := MissionRegistry.create(player, u.last_mission_kind, u.repeat_target)
		if m != null and m.is_valid_for(u) and not player.can_afford(m.get_cost()):
			continue  # Waits until it can afford it.
		if m is RepairMission and player.fobs.is_besieged((m as RepairMission).target):
			continue  # Waits until the siege is lifted.
		var reason := "it isn't a mission any more" if m == null else Orders.get_invalid_reason(player, u, m)
		var more := u.repeats_left
		if reason == "" and not player.assign_mission(u, m):
			reason = "it can't be given"
		if reason != "":
			u.repeats_left = 0
			player.unit_event.emit("%s stopped repeating its order: %s" % [u.display_name, reason])
			continue
		u.repeats_left = more - 1 if more > 0 else more
	_join_builder_group()
	player.fobs.send_repairers()
	player.fobs.guard_idle_units()
	return_to_bases()


## Units based at an FOB (see Unit.base) that are at home somewhere else
## with nothing to do - healed at the hub, or just put in a battle group
## based elsewhere - walk back to their base, setting off straight away
## (no mission, so no wait in the Airlock - see Unit.leave_for_home()). Last
## in repeat_orders(), so a duty they're taking up (QRF, Regroup), which
## stands by at their base anyway, comes first. Units waiting at an FOB or
## depot that isn't their base go whatever room they're in (nothing there
## treats them). And units walking home that are already standing there
## (their base just moved to where they are) are home (Unit.arrive_if_home()).
func return_to_bases() -> void:
	for u in player.units:
		if u.arrive_if_home():
			continue  # Walking home and already there: its home just changed to where it stands.
		if u.state != Unit.State.IN_HUB or u.mission != null or u.hex == u.home_hex():
			continue
		if u.rejoin_mission != null or u.repeats_left != 0 or u.refit_turns_left > 0:
			continue
		var at_hub := u.hex == player.hex
		if at_hub and (u.room_id != player.get_ready_room(u) or u.return_hex() != u.home_hex()):
			continue  # Healing, or off duty: not yet. (At an FOB or depot that isn't its base nothing treats it, whatever room it's in: it goes.)
		if u.is_injured() and u.hex == player.hex and player.get_healing_room_for(u) != null:
			continue  # Still being healed here: a battle group's armour waits in the Garage, which is also where it's repaired.
		if player.fobs.is_locked_in(u):
			continue  # Can't leave while enemies besiege where it is.
		u.leave_for_home()
		if u.state == Unit.State.RETURNING:
			player.unit_event.emit("%s is heading back to its base" % u.display_name)


## A battle group back in Mission Briefing with repeats left takes its last
## order again (see repeat_orders()).
func _repeat_group_order(group: BattleGroupUnit) -> void:
	var kind := group.last_mission_kind.trim_prefix("battle_group:")
	var reason := player.battle_groups.get_mission_refusal(group, kind, group.repeat_target)
	if reason.begins_with("need "):
		return  # Waits until it can afford it.
	var more := group.repeats_left
	if reason == "":
		reason = player.battle_groups.give_mission(group, kind, group.repeat_target, 1)
	if reason != "":
		group.repeats_left = 0
		player.unit_event.emit("%s stopped repeating its order: %s" % [group.display_name, reason])
		return
	group.repeats_left = more - 1 if more > 0 else more


# --- Air Command -------------------------------------------------------------

## Air Command's third place: refitting.
const REFIT := "refit"


## Air Command's three places for an aircraft (see AirCommandPanel):
## AirUnit.INTERCEPT, AirUnit.STANDBY (Unit.air_duty), or REFIT - sent to
## refit (and be repaired) now. Sets `u`'s duty, which it keeps going back
## to after each flight and refit: on Intercept it stands by in the Hangar
## to go after enemy aircraft (InterceptMission, see _air_duties()); on
## Standby it waits there for a Sortie. Returns "" or why it can't.
func set_air_duty(u: Unit, duty: String) -> String:
	var reason := get_air_duty_refusal(u, duty)
	if reason != "":
		return reason
	if u.mission is InterceptMission and u.can_cancel_mission():
		player.cancel_mission(u)  # Off intercept standby, waiting in the Hangar.
		u.stood_down = false
	if duty == REFIT:
		u.refit_turns_left = player.get_refit_turns(u)
		u.set_room(player.get_quarters_for(u).id)
		u.state_changed.emit(u)
		player.unit_event.emit("%s is refitting in the Hangar (%d turns)" % [u.display_name, u.refit_turns_left])
		return ""
	u.air_duty = duty
	_take_up_air_duty(u)
	u.state_changed.emit(u)
	player.unit_event.emit("%s is on %s" % [u.display_name, duty.capitalize()])
	return ""


## Why aircraft `u` can't be put on `duty` (see set_air_duty()), or "".
## Out flying (or waiting to), it can still change duty - it takes it up
## when it's back - but only refits once home.
func get_air_duty_refusal(u: Unit, duty: String) -> String:
	if u.player != player:
		return "not one of our units"
	if not u.flies:
		return "%s isn't an aircraft" % u.display_name
	if player.get_quarters_for(u) == null:
		return "build a Hangar first"
	match duty:
		AirUnit.INTERCEPT:
			if not u.can_take(InterceptMission.kind_name()):
				return "%ss can't intercept" % u.unit_name
			if u.air_duty == duty:
				return "%s is already on Intercept" % u.display_name
		AirUnit.STANDBY:
			if u.air_duty == duty:
				return "%s is already on Standby" % u.display_name
		REFIT:
			if u.refit_turns_left > 0:
				return "%s is already refitting" % u.display_name
			var on_standby := u.mission is InterceptMission and u.can_cancel_mission()
			if u.hex != player.hex or (u.state != Unit.State.IN_HUB and not on_standby):
				return "%s is busy - it refits anyway when it's back" % u.display_name
		_:
			return "unknown duty"
	return ""


## Puts `u` on intercept standby if that's its duty and it's free: at home
## in the Hangar, with nothing else to do and not refitting.
func _take_up_air_duty(u: Unit) -> void:
	if u.air_duty != AirUnit.INTERCEPT or not u.can_take(InterceptMission.kind_name()):
		return
	if u.state != Unit.State.IN_HUB or u.hex != player.hex or u.mission != null or u.refit_turns_left > 0:
		return
	var quarters := player.get_quarters_for(u)
	if quarters == null or u.room_id != quarters.id:
		return
	player.assign_mission(u, InterceptMission.new())


## Aircraft back in the Hangar (refitted, or new) on Intercept duty go back
## on intercept standby.
func _air_duties() -> void:
	for u in player.units:
		if u.flies:
			_take_up_air_duty(u)

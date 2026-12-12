class_name Orders
extends RefCounted
## The one way anyone - human or AI - changes the game between turns.
##
## An order is a plain Dictionary holding only numbers, strings, bools and
## arrays, so it can be saved, logged or sent over a network as-is. Units are
## named by their id, colonies by their faction. submit() checks the order
## and carries it out, so whoever runs submit() (later: the host of a
## multiplayer game) has the final say on what's allowed.
##
## Every order says what it is under "order". Build them with the helpers
## below rather than by hand:
##   {"order": "mission", "unit": id, "kind": kind, "target": [x, y], "repeats": n}
##       repeats: how many times to do it (default 1; REPEAT_FOREVER = forever;
##       only civilians repeat - military units must use 1). For QRF and
##       Intercept it's the turns of duty instead.
##       It's given again each time the unit is back in Mission Briefing
##       (see Player.repeat_orders()).
##       group: true (from the HUD) - a Builder's line job becomes the job all
##       Builders join (see Player.start_builder_group()).
##       kind: "move", "patrol", "guard", "harvest", "capture", "demolish", "repair", "qrf", "regroup", "sortie", "intercept", "carpet_bomb",
##       "escort:<unit id>" or "build:<buildable id>" (see MissionRegistry)
##       Given to a Battle Group unit, it's the group's order (see
##       BattleGroups.give_mission()); groups may repeat any order.
##   {"order": "start_regroup"}   Regroup button (see Player.start_regroup())
##   {"order": "join_battle_group", "unit": id, "group": n}   (1-9, see BattleGroups)
##   {"order": "leave_battle_group", "unit": id}
##   {"order": "cancel_mission", "unit": id}
##   {"order": "move_room", "unit": id, "room": room id, "turns": n}   (see Room)
##       turns: off duty in its quarters for that many turns, then back to
##       Mission Briefing (0 = until moved).
##   {"order": "recall_all"}   RTB: every unit drops its mission and comes home
##   {"order": "recall", "unit": id}   Recall (Field): that unit drops its mission and comes home
##   {"order": "heal_order", "unit": id, "index": i}   (healing queue, see Room)
##   {"order": "train", "unit_type": "Builder"}
##   {"order": "cancel_training", "index": i}
##   {"order": "build_building", "building": building id}   (see Building)
##   {"order": "cancel_building", "index": i}
##   {"order": "research", "tech": tech id}   (see Tech, TechTrees)
##   {"order": "cancel_research", "tech": tech id}
##   {"order": "repair_hub"}   1 health back for Player.HUB_REPAIR_COST, once a turn
##   {"order": "sally_out", "at": [x, y], "on": bool}   everyone in our besieged
##       hub, FOB or depot comes out to fight next turn - or not (see Sallies)
##   {"order": "request_repair", "at": [x, y], "on": bool}   idle Builders keep
##       our FOB or depot repaired - or stop (see Fobs.set_repair_request())
##   {"order": "heal_at_hub", "unit": id}   a hurt unit inside an FOB or depot goes
##       to the hub to be healed or repaired, then back; for a battle group's
##       star, its hurt units inside (see Player.send_to_heal_at_hub())
##   {"order": "rebase_group", "unit": id, "at": [x, y]}   bases a battle group (its
##       star and every member) at the hub or an FOB straight away, wherever
##       they are (see BattleGroups.rebase_group())
##   {"order": "skip_regroup", "unit": id}   a battle group (its star) stops
##       waiting for its regroup: ready for orders now, given to the units
##       that are home, healed and free (see BattleGroups.skip_regroup())
##   {"order": "skip_healing", "unit": id}   a hurt unit in a Med Bay or Garage
##       leaves it unhealed (see Player.skip_healing())
##   {"order": "debug_resources"}   TESTING ONLY - remove before release
##   {"order": "debug_all_techs"}   TESTING ONLY - remove before release
##
## To add a new kind of action: add an order here (a helper and a case in
## submit()) and have the HUD / AI send it. Never change game state from the
## HUD or AI directly.

## An order was carried out (submit() returned ""). In a network game,
## NetGame sends it on to the other computers from here.
signal carried_out(faction: int, order: Dictionary)

## A mission "repeats" value meaning forever.
const REPEAT_FOREVER := Unit.REPEAT_FOREVER

var map: HexMap
## Every colony, indexed by faction.
var players: Array[Player]


func _init(p_map: HexMap, p_players: Array[Player]) -> void:
	map = p_map
	players = p_players


# --- Making orders ---------------------------------------------------------

## `repeats` how many times in all; REPEAT_FOREVER to keep going.
## `group`: for a Builder's line job, every Builder joins it.
static func mission(unit: Unit, kind: String, target: Vector2i, repeats := 1, group := false) -> Dictionary:
	return {"order": "mission", "unit": unit.id, "kind": kind, "target": [target.x, target.y],
		"repeats": repeats, "group": group}


static func cancel_mission(unit: Unit) -> Dictionary:
	return {"order": "cancel_mission", "unit": unit.id}


## Moves a unit in the hub to another of the hub's rooms (see Room).
## `turns`: for a unit sent off duty, how long before it's back in Mission
## Briefing by itself (0 = until it's moved).
static func move_room(unit: Unit, room_id: String, turns := 0) -> Dictionary:
	return {"order": "move_room", "unit": unit.id, "room": room_id, "turns": turns}


static func recall_all() -> Dictionary:
	return {"order": "recall_all"}


static func recall(unit: Unit) -> Dictionary:
	return {"order": "recall", "unit": unit.id}


## The Central Hub panel's Regroup button (see Player.start_regroup()).
static func start_regroup() -> Dictionary:
	return {"order": "start_regroup"}


## Puts a unit in the hub into battle group `number` (1-9).
## Air Command: puts aircraft `unit` on `duty` (AirUnit.INTERCEPT,
## AirUnit.STANDBY, or UnitDuties.REFIT to refit now - see
## UnitDuties.set_air_duty()).
static func air_duty(unit: Unit, duty: String) -> Dictionary:
	return {"order": "air_duty", "unit": unit.id, "duty": duty}


static func join_battle_group(unit: Unit, number: int) -> Dictionary:
	return {"order": "join_battle_group", "unit": unit.id, "group": number}


## Takes a unit in the hub out of its battle group.
static func leave_battle_group(unit: Unit) -> Dictionary:
	return {"order": "leave_battle_group", "unit": unit.id}


static func train(unit_type: String) -> Dictionary:
	return {"order": "train", "unit_type": unit_type}


static func cancel_training(index: int) -> Dictionary:
	return {"order": "cancel_training", "index": index}


## Moves a unit to `index` (0 = first) in its room's healing queue.
static func heal_order(unit: Unit, index: int) -> Dictionary:
	return {"order": "heal_order", "unit": unit.id, "index": index}


## Pays for a hub building, finished at the end of the turn.
static func build_building(building_id: String) -> Dictionary:
	return {"order": "build_building", "building": building_id}


## Calls off a building still under construction (refunded).
static func cancel_building(index: int) -> Dictionary:
	return {"order": "cancel_building", "index": index}


## Pays for a tech, researched at the end of the turn (see Player.research_tech()).
static func research(tech_id: String) -> Dictionary:
	return {"order": "research", "tech": tech_id}


## Calls off research paid for this turn (refunded).
static func cancel_research(tech_id: String) -> Dictionary:
	return {"order": "cancel_research", "tech": tech_id}


## Repairs 1 of the hub's health (see Player.repair_hub()).
static func repair_hub() -> Dictionary:
	return {"order": "repair_hub"}


## Everyone inside our besieged hub, FOB or depot at `at` sallies out at the
## start of next turn (`on`), or that's called off.
static func sally_out(at: Vector2i, on: bool) -> Dictionary:
	return {"order": "sally_out", "at": [at.x, at.y], "on": on}


## Idle Builders repair our FOB or depot at `at` whenever it's damaged (`on`),
## or that's called off (see Fobs.set_repair_request()).
static func request_repair(at: Vector2i, on: bool) -> Dictionary:
	return {"order": "request_repair", "at": [at.x, at.y], "on": on}


## Takes hurt `unit` out of its Med Bay or Garage before it's healed.
static func skip_healing(unit: Unit) -> Dictionary:
	return {"order": "skip_healing", "unit": unit.id}


## Battle group `group` stops waiting for its regroup (see
## BattleGroups.skip_regroup()).
static func skip_regroup(group: Unit) -> Dictionary:
	return {"order": "skip_regroup", "unit": group.id}


## Bases battle group `group` at `at` (the hub or an FOB) straight away.
static func rebase_group(group: Unit, at: Vector2i) -> Dictionary:
	return {"order": "rebase_group", "unit": group.id, "at": [at.x, at.y]}


## Sends hurt `unit` from its FOB or depot to the hub to heal, then back.
static func heal_at_hub(unit: Unit) -> Dictionary:
	return {"order": "heal_at_hub", "unit": unit.id}


## TESTING ONLY - remove before release (with its case in submit() and the
## HUD's "+50 all" button). Gives the colony DEBUG_RESOURCE_AMOUNT of every
## resource.
static func debug_resources() -> Dictionary:
	return {"order": "debug_resources"}


## TESTING ONLY - remove before release.
static func debug_all_techs() -> Dictionary:
	return {"order": "debug_all_techs"}


const DEBUG_RESOURCE_AMOUNT := 50

## Why no order can be given to a Guard (see GuardUnit): the only say the
## player has over them is a Sally out from a besieged base.
const GUARD_REFUSAL := "Guards follow their own standing orders - the only order that reaches them is Sally out"


# --- Carrying them out -----------------------------------------------------

## Checks `order` from `faction` and, if it's allowed, carries it out.
## Returns "" on success, otherwise why it was refused.
func submit(faction: int, order: Dictionary) -> String:
	var reason := _carry_out(faction, order)
	if reason == "":
		var player := get_player(faction)
		if player and not player.collapsed:
			player.settle()  # What follows from it happens now, not at the end of the turn.
		carried_out.emit(faction, order)
	return reason


func _carry_out(faction: int, order: Dictionary) -> String:
	var player := get_player(faction)
	if player == null or player.collapsed:
		return "no such colony"
	if order.has("unit") and _own_unit(player, order) is GuardUnit:
		return GUARD_REFUSAL  # Guards look after themselves (see Fobs.settle_guard()).
	match order.get("order", ""):
		"mission":
			var unit := _own_unit(player, order)
			if unit == null:
				return "no such unit"
			var m := MissionRegistry.create(player, str(order.get("kind", "")), _to_hex(order.get("target")))
			if m == null:
				return "unknown mission"
			var reason := get_invalid_reason(player, unit, m)
			if reason != "":
				return reason
			var post: Variant = Postings.get_post(m)
			if post != null and Postings.needs_move(unit, post):
				# QRF at another base: rebase there first.
				return Postings.send(player, unit, m.get_kind(), post)
			if unit.mission is InterceptMission and m.get_kind() != InterceptMission.kind_name():
				player.cancel_mission(unit)  # Off intercept standby for a sortie; back on it after.
				unit.stood_down = false
			if unit is BattleGroupUnit:
				return player.battle_groups.give_mission(unit as BattleGroupUnit, m.get_kind(),
					_to_hex(order.get("target")), int(order.get("repeats", 1)))
			if unit.unit_type != Unit.UnitType.CIVILIAN and not m is QrfMission and int(order.get("repeats", 1)) != 1:
				return "military units can't repeat orders"
			# QRF and Regroup are standing duties, never repeated; QRF has no
			# time limit (it lasts until the unit is taken off it).
			if m is QrfMission:
				(m as QrfMission).turns_left = REPEAT_FOREVER
			if not player.assign_mission(unit, m):
				return "can't do that"
			# Regroup given to one unit regroups the whole army.
			if m is RegroupMission and not player.regroup_active:
				player.start_regroup()
			if m is QrfMission or m is ResearchMission or m is GuardMission:
				unit.set_repeats(_to_hex(order.get("target")), 0)  # Standing duties: no repeats.
				return ""
			var repeats := int(order.get("repeats", 1))
			unit.set_repeats(_to_hex(order.get("target")), repeats - 1 if repeats > 0 else Unit.REPEAT_FOREVER)
			if order.get("group", false) and unit is Builder and m is LineBuildMission:
				player.start_builder_group(m.get_kind(), _to_hex(order.get("target")), unit.repeats_left)
			return ""
		"cancel_mission":
			var unit := _own_unit(player, order)
			if unit == null:
				return "no such unit"
			if unit.battle_group_id != 0:
				return "%s goes with %s - call off the group's orders instead" % [
					unit.display_name, player.battle_groups.get_group_of(unit).display_name]
			return "" if player.cancel_mission(unit) else "it's out on its mission and can't be called back now"
		"move_room":
			var unit := _own_unit(player, order)
			if unit == null:
				return "no such unit"
			return player.move_unit_to_room(unit, str(order.get("room", "")), int(order.get("turns", 0)))
		"recall_all":
			player.recall_all()
			return ""
		"recall":
			var unit := _own_unit(player, order)
			if unit == null:
				return "no such unit"
			return player.recall_unit(unit)
		"air_duty":
			var unit := _own_unit(player, order)
			if unit == null:
				return "no such unit"
			return player.duties.set_air_duty(unit, str(order.get("duty", "")))
		"start_regroup":
			return player.start_regroup()
		"join_battle_group":
			var unit := _own_unit(player, order)
			if unit == null:
				return "no such unit"
			return player.battle_groups.join(unit, int(order.get("group", 0)))
		"leave_battle_group":
			var unit := _own_unit(player, order)
			if unit == null:
				return "no such unit"
			return player.battle_groups.leave(unit)
		"heal_order":
			var unit := _own_unit(player, order)
			if unit == null:
				return "no such unit"
			return player.move_in_healing_queue(unit, int(order.get("index", 0)))
		"build_building":
			return player.order_building(str(order.get("building", "")))
		"cancel_building":
			return "" if player.cancel_building(int(order.get("index", -1))) else "nothing to cancel"
		"research":
			return player.research_tech(str(order.get("tech", "")))
		"cancel_research":
			return "" if player.cancel_research(str(order.get("tech", ""))) else "not being researched"
		"repair_hub":
			return player.repair_hub()
		"sally_out":
			return player.fobs.set_sally(_to_hex(order.get("at")), bool(order.get("on")))
		"request_repair":
			return player.fobs.set_repair_request(_to_hex(order.get("at")), bool(order.get("on")))
		"skip_healing":
			var unit := _own_unit(player, order)
			if unit == null:
				return "no such unit"
			return player.skip_healing(unit)
		"skip_regroup":
			var group := _own_unit(player, order) as BattleGroupUnit
			if group == null:
				return "no such battle group"
			return player.battle_groups.skip_regroup(group)
		"rebase_group":
			var group := _own_unit(player, order) as BattleGroupUnit
			if group == null:
				return "no such battle group"
			return player.battle_groups.rebase_group(group, _to_hex(order.get("at")))
		"heal_at_hub":
			var unit := _own_unit(player, order)
			if unit == null:
				return "no such unit"
			return player.send_to_heal_at_hub(unit)
		"train":
			var bp := player.get_blueprint(str(order.get("unit_type", "")))
			if bp == null:
				return "unknown unit type"
			var needs := player.get_training_refusal(bp)
			if needs != "":
				return needs
			var cost := player.get_training_cost(bp)
			if not player.can_afford(cost):
				return "need %s" % Cost.format(cost)
			return "" if player.queue_training(bp) else "can't train that"
		"cancel_training":
			return "" if player.cancel_training(int(order.get("index", -1))) else "nothing to cancel"
		"debug_resources":  # TESTING ONLY - remove before release.
			for type in ResourceDeposit.Type.values():
				if ResourceDeposit.get_info(type).stored:
					player.change_resources({type: DEBUG_RESOURCE_AMOUNT}, 1)  # Past the Gold cap too.
			return ""
		"debug_all_techs":  # TESTING ONLY - remove before release.
			player.research.research_all()
			return ""
	return "unknown order"


func get_player(faction: int) -> Player:
	if faction < 0 or faction >= players.size():
		return null
	return players[faction]


## Why `unit` can't take `m` right now ("" if it can): everything the
## mission's own get_invalid_reason() checks, plus whether this unit may do
## that kind of mission at all, is at home, and can be paid for (or, for a
## mission that can wait for payment - a one-off build - waited for).
static func get_invalid_reason(player: Player, unit: Unit, m: Mission) -> String:
	if unit is GuardUnit:
		return GUARD_REFUSAL
	var intercepting := unit.mission is InterceptMission and unit.can_cancel_mission()
	if intercepting and m.get_kind() == InterceptMission.kind_name():
		return "%s is already on Intercept" % unit.display_name
	if unit.mission is GuardMission:
		return "%s is on Garrison - drag it to Mission Briefing (at its own FOB) or Recall it first" % unit.display_name
	if unit.state != Unit.State.IN_HUB and not intercepting:
		return "%s is already out" % unit.display_name
	if unit.refit_turns_left > 0:
		return "%s is refitting (%d turn(s) left)" % [unit.display_name, unit.refit_turns_left]
	var in_hangar := unit.flies and player.get_quarters_for(unit) != null and unit.room_id == player.get_quarters_for(unit).id
	if unit.room_id != MissionBriefingRoom.ID and not in_hangar:
		return "%s must be in Mission Briefing to get orders" % unit.display_name
	if player.fobs.is_locked_in(unit) and not m is QrfMission:
		return "its base is under siege - nobody can leave (Sally out to fight)"
	if not unit.can_take(m.get_kind()):
		return "%s can't %s" % [unit.display_name, m.get_kind().get_slice(":", 0)]
	var post: Variant = Postings.get_post(m)
	if post != null:
		var place := Postings.get_place_refusal(player, m.get_kind(), post)
		if place != "":
			return place
		if Postings.needs_move(unit, post):
			return Postings.get_refusal(player, unit, m.get_kind(), post)
	if unit is BattleGroupUnit:
		# Checked for each of its units that would do it.
		m.unit = unit
		var target: Variant = m.get_target_hex()
		return player.battle_groups.get_mission_refusal(unit as BattleGroupUnit, m.get_kind(),
			target if target != null else player.hex)
	if m.get_kind().begins_with("build:"):
		var locked := player.get_buildable_refusal(player.get_buildable(m.get_kind().trim_prefix("build:")))
		if locked != "":
			return locked
	m.unit = unit  # Lets the mission plan its route (e.g. a bridge's work site).
	var reason := m.get_invalid_reason(unit)
	if reason != "":
		return reason
	if not player.can_afford(m.get_cost()) and not m.can_wait_for_payment():
		return "need %s" % Cost.format(m.get_cost())
	return ""


## The order's unit, if it exists and belongs to `hub` (so nobody can order
## another colony's units about).
func _own_unit(player: Player, order: Dictionary) -> Unit:
	return player.get_unit(int(order.get("unit", 0)))


static func _to_hex(value: Variant) -> Vector2i:
	if value is Array and value.size() == 2:
		return Vector2i(int(value[0]), int(value[1]))
	return Vector2i.ZERO

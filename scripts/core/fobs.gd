class_name Fobs
extends RefCounted
## A colony's FOBs (forward operating bases - see FobBuildable) and Supply
## Depots, held by its Player as Player.fobs: the places besides the hub
## units can be based at (both kinds - "bases" here), their health
## (kept on each FOB's tile - HexTile.structure_health), damage and repair
## (Supply Depots' too, which have health the same way),
## and healing hurt infantry and repairing armour inside them (Builders on
## Medic or Mechanic duty there - see
## MedicMission, MechanicMission).

var player: Player
## FOB hex -> unit ids in the order its injured units heal (see
## get_healing_queue()). Part of the saved game.
var healing_order: Dictionary = {}
## The same for damaged armour being repaired by Mechanics.
var repair_order: Dictionary = {}
## Our besieged bases (or the hub) whose units sally out at the start of
## next turn: hex -> true (see Sallies). Part of the saved game.
var sallies: Dictionary = {}
## Our bases idle Builders repair whenever they're damaged (the FOB panel's
## Request repair): hex -> true (see send_repairers()). Part of the saved game.
var repair_requests: Dictionary = {}


func _init(p_player: Player) -> void:
	player = p_player


# --- Bases ---------------------------------------------------------------------

## Whether units can be based in a structure of this type: an FOB or a
## Supply Depot (neither needs to be linked to the hub).
static func is_base_type(type: Structure.Type) -> bool:
	return type == Structure.Type.FOB or type == Structure.Type.SUPPLY_DEPOT


## Our FOBs and Supply Depots - the places units can be based besides the
## hub (see Unit.base, RebaseMission), nearest the hub first.
func get_bases() -> Array[Vector2i]:
	return _bases_of(func(type: Structure.Type) -> bool: return is_base_type(type))


## Our FOBs only (no Supply Depots), nearest the hub first: the bases QRF
## units can stand by at.
func get_fob_bases() -> Array[Vector2i]:
	return _bases_of(func(type: Structure.Type) -> bool: return type == Structure.Type.FOB)


## Whether our base at `h` is a Supply Depot (where nobody is based but its
## Guards - others only come on Garrison).
func is_depot(h: Variant) -> bool:
	if h == null:
		return false
	var tile := player.map.get_tile(h)
	return tile != null and tile.structure == Structure.Type.SUPPLY_DEPOT


func _bases_of(accepts: Callable) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for h: Vector2i in player.map.tiles:
		var tile: HexTile = player.map.tiles[h]
		if tile.structure_owner == player.id and accepts.call(tile.structure):
			result.append(h)
	var hub := player.hex
	result.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return Hex.distance(a, hub) < Hex.distance(b, hub) or (Hex.distance(a, hub) == Hex.distance(b, hub) and Hex.less(a, b)))
	return result


## Our units based at the FOB at `h` (see Unit.base) - inside it, out on a
## mission or away healing - in unit id order.
func get_units(h: Vector2i) -> Array[Unit]:
	var result: Array[Unit] = []
	for u in player.units:
		if u.base == h:
			result.append(u)
	return result


## Our units based at our FOB or depot at `h` (see get_units()), and those
## on Garrison there (on their way, or inside - see GuardMission), in unit
## id order: everyone whose rooms, healing and treatment are its business.
func get_present(h: Vector2i) -> Array[Unit]:
	var result: Array[Unit] = []
	for u in player.units:
		if u.base == h or (u.mission is GuardMission and (u.mission as GuardMission).target == h):
			result.append(u)
	return result


## Everyone inside our FOB at `h` right now - on QRF standby, in Mission
## Briefing, in the Billet, on Garrison, and Medics on duty there - in unit
## id order.
## They're who defend it when it's stormed (see Assaults); units based here
## but out on a mission aren't inside.
func get_units_inside(h: Vector2i) -> Array[Unit]:
	var result: Array[Unit] = []
	for u in player.units:
		if u.hex != h or u.health <= 0:
			continue
		var medic := u.mission is MedicMission and (u.mission as MedicMission).target == h \
			and (u.mission as MedicMission).is_on_duty()
		var garrison := u.mission is GuardMission and (u.mission as GuardMission).target == h \
			and (u.mission as GuardMission).is_inside_base()
		if medic or garrison or (u.base == h and u.is_inside_fob()):
			result.append(u)
	return result


## Our territory: the hub, our FOBs and every tile next to them. QRF goes
## after enemies in it (see QrfMission). Rivals' territory can overlap ours
## (two FOBs 2 tiles apart): both sides' QRF then react there. Gives the
## hub and FOB tiles (fetch once, then test with is_territory()).
func get_territory_centers() -> Array[Vector2i]:
	var result: Array[Vector2i] = [player.hex]
	result.append_array(get_fob_bases())
	return result


## Whether `h` is in the territory around `centers` (see get_territory_centers()).
static func is_territory(h: Vector2i, centers: Array[Vector2i]) -> bool:
	return centers.any(func(c: Vector2i) -> bool: return Hex.distance(h, c) <= 1)


## Whether a unit can be based at `h`: the hub, or one of our FOBs or
## Supply Depots.
func is_valid_base(h: Vector2i) -> bool:
	return h == player.hex or h in get_bases()


## Units based at an FOB or depot that's gone (destroyed or captured) are
## based at the hub again: any waiting inside come out onto its tile and head home,
## and the rest come home to the hub when they're done. Its Guards are lost
## with it. Called whenever a tile changes (see Player).
func check_bases() -> void:
	var bases := get_bases()
	for u in player.units.duplicate():
		if u.base == null or u.base in bases:
			continue
		var lost: Vector2i = u.base
		if u is GuardUnit:
			player.unit_event.emit("%s was lost with the base at (%d, %d)" % [u.display_name, lost.x, lost.y])
			player.remove_unit(u)
			continue
		if u.mission is GuardMission:
			player.cancel_mission(u)  # Nothing left to guard.
		u.base = null
		player.unit_event.emit("%s: the base at (%d, %d) is gone - based at the hub again" % [
			u.display_name, lost.x, lost.y])
		u.leave_for_home()
		if not u.is_animating():
			u.refresh_visibility()


# --- Health ----------------------------------------------------------------------

## Whether any of our FOBs or Supply Depots is damaged (so Repair has
## something to do).
func has_damaged() -> bool:
	for h in player.map.tiles:
		var tile: HexTile = player.map.tiles[h]
		if tile.structure_owner == player.id and DemolitionBuildable.has_health(tile) \
				and tile.structure_health < FobBuildable.MAX_HEALTH:
			return true
	return false


## The health of our FOB or Supply Depot at `h` (FobBuildable.MAX_HEALTH
## unless damaged).
func get_health(h: Vector2i) -> int:
	return player.map.get_tile(h).structure_health


## Whether our hub (at `h` = our hub's hex) or our FOB or depot at `h` is
## on 0 health: nobody is healed or repaired there - Med Bay, Garage,
## Workshop, Guard Room, refits - until it's repaired.
func is_healing_off(h: Vector2i) -> bool:
	if h == player.hex:
		return player.hub_health <= 0
	var tile := player.map.get_tile(h)
	return tile != null and tile.structure_owner == player.id and DemolitionBuildable.has_health(tile) \
		and tile.structure_health <= 0


## Shown instead of a healing queue place while is_healing_off().
const HEALING_OFF_TEXT := "No healing - this base is on 0 health"


## `attacker` blasted (besieging) or bombed part of our FOB or Supply Depot
## at `h`: 1 health off, never below `floor_health`. At 0 it's still standing,
## but the besiegers storm it (see Assaults). Returns the health left.
func damage(h: Vector2i, attacker: Player, floor_health := 0) -> int:
	var health := get_health(h)
	if health <= floor_health:
		return health
	if attacker and attacker != player:
		attacker.structure_damage += 1
	health -= 1
	player.map.get_tile(h).structure_health = health
	player.map.mark_dirty(h)
	player.unit_event.emit("Our %s at (%d, %d) was damaged by the %s: %d/%d health left%s" % [
		Structure.get_display_name(player.map.get_tile(h).structure), h.x, h.y,
		Faction.get_display_name(attacker.id).to_lower() if attacker else "enemy", health, FobBuildable.MAX_HEALTH,
		" - they'll storm it" if health == 0 else ""])
	return health


## A Builder repaired our FOB or Supply Depot at `h` (see RepairMission): 1
## health back.
func repair(h: Vector2i) -> void:
	var tile := player.map.get_tile(h)
	tile.structure_health = mini(tile.structure_health + 1, FobBuildable.MAX_HEALTH)
	player.map.mark_dirty(h)


# --- Rooms -------------------------------------------------------------------------
# Units inside an FOB are in one of its rooms, like the hub's (and with the
# hub rooms' ids): QRF (standing by on QRF duty), Mission Briefing (waiting
# for orders), the Airlock (given a mission, waiting to set out at the end
# of the turn - drag one out to call it off), the Guard Room (Guards only -
# see GuardUnit - healing there), the Billet (the Med Bay's id: where
# Medics work and hurt infantry heal, and where units on Garrison wait) and
# the Workshop (where Mechanics work and armour is repaired, and armour on
# Garrison waits). A Supply Depot has only the Guard Room, the Airlock, the
# Billet and the Workshop: its units can't be given orders, only rebased
# (Garrison and QRF elsewhere are a rebase too - see Postings) or sent to
# heal at the hub. A battle group's units there all wait in the Billet.

## Where a base's Guards heal (Guards only - see GuardUnit). The same id as
## the hub's Guard Room (GuardRoom).
const GUARD_ROOM := GuardRoom.ID
## Where damaged armour is repaired, while a Mechanic is here (the Med
## Bay's twin for armour).
const WORKSHOP := "workshop"
## An FOB's rooms, in order (see get_rooms()).
const ROOMS := [QrfRoom.ID, MissionBriefingRoom.ID, AirlockRoom.ID, GUARD_ROOM, MedBayRoom.ID, WORKSHOP]
## A Supply Depot's.
const DEPOT_ROOMS := [GUARD_ROOM, AirlockRoom.ID, MedBayRoom.ID]


## The rooms of our base at `h`: an FOB's (ROOMS) or a depot's (DEPOT_ROOMS).
func get_rooms(h: Vector2i) -> Array:
	return DEPOT_ROOMS if is_depot(h) else ROOMS


static func get_room_name(room_id: String) -> String:
	match room_id:
		QrfRoom.ID:
			return "QRF"
		MissionBriefingRoom.ID:
			return "Mission Briefing"
		MedBayRoom.ID:
			return "Billet"
		AirlockRoom.ID:
			return "Airlock"
		GUARD_ROOM:
			return "Guard Room"
		WORKSHOP:
			return "Workshop"
	return room_id


static func get_room_description(room_id: String) -> String:
	match room_id:
		QrfRoom.ID:
			return "Units on QRF duty here stand by inside the FOB and set off after enemies on our structures within %d tiles, then come back." % QrfMission.RANGE
		MissionBriefingRoom.ID:
			return "Units based here wait for orders here. Give them orders in the Mission Briefing panel."
		MedBayRoom.ID:
			return "Units on Garrison here wait in the Billet (at an FOB, everyone but armour; at a Supply Depot, everyone). At an FOB, Builders on Medic duty (Field Medicine) work here too: each Medic heals one injured infantry unit at a time, %d HP a turn. With no Medic, nobody heals here." % MedicMission.HEAL_RATE
		AirlockRoom.ID:
			return "Units with a mission wait here to set out at the end of the turn. Drag one out to call its mission off."
		GUARD_ROOM:
			return "Only Guards come in here, by themselves: a hurt Guard comes off duty to heal, %s, one at a time, then goes back on duty. While nobody is healing here and there are fewer than %d Guards, a new one arrives here at 1 HP (not while it's under siege). Guards heal nowhere else, and can't be given orders." % [GUARD_HEAL_TEXT, MAX_GUARDS]
		WORKSHOP:
			return "Builders on Mechanic duty here (Field Medicine) work in the Workshop: each Mechanic repairs one damaged armour unit at a time, %d HP a turn. With no Mechanic, nothing is repaired here. Armour on Garrison here waits here too." % MedicMission.HEAL_RATE
	return ""


## Whether the Med Bay of our base at `h` is in use: a Medic is there.
func is_med_bay_open(h: Vector2i) -> bool:
	return get_heal_slots(h) > 0


## Whether the Workshop of our base at `h` is in use: a Mechanic is there.
func is_workshop_open(h: Vector2i) -> bool:
	return get_repair_slots(h) > 0


## The room `unit` is treated in at a base: the Med Bay for
## infantry, the Workshop for armour.
static func treatment_room(unit: Unit) -> String:
	return WORKSHOP if is_repaired(unit) else MedBayRoom.ID


## Our units inside the FOB at `h` in room `room_id` (see ROOMS): on QRF
## standby there for QRF; waiting for orders (or about to set out) for
## Mission Briefing; and so on. The Builders working here on Medic duty
## are in the Billet, and on Mechanic duty in the Workshop, wherever
## they're based.
func get_units_in_room(h: Vector2i, room_id: String) -> Array[Unit]:
	var result: Array[Unit] = []
	for u in get_present(h):
		if u.is_inside_fob() and get_room_of(u) == room_id:
			result.append(u)
	if room_id == MedBayRoom.ID or room_id == WORKSHOP:
		for c in _carers(h, room_id == WORKSHOP):
			if not c in result:
				result.append(c)
	return result


## The room `unit` (inside its FOB or depot) is in.
func get_room_of(unit: Unit) -> String:
	if unit is GuardUnit:
		return QrfRoom.ID if unit.mission is QrfMission else GUARD_ROOM
	if unit.mission is MedicMission:
		return WORKSHOP if unit.mission is MechanicMission else MedBayRoom.ID  # At work.
	if unit.mission is QrfMission:
		return QrfRoom.ID
	if unit.mission is GuardMission and unit.hex == (unit.mission as GuardMission).target:
		return waiting_room(unit)  # On Garrison here.
	if unit.state == Unit.State.DEPLOYING and unit.mission:
		return AirlockRoom.ID  # Given a mission, setting out at the end of the turn.
	if unit.room_id == MedBayRoom.ID:
		return MedBayRoom.ID
	if unit.room_id == WORKSHOP:
		return WORKSHOP
	return MissionBriefingRoom.ID


## Where `unit` waits on Garrison: at a Supply Depot (which has no
## Workshop) the Billet; at an FOB the Workshop for armour, the Billet for
## everyone else - and for every unit of a battle group, its star included.
static func waiting_room(unit: Unit) -> String:
	if unit.player and unit.player.fobs.is_depot(unit.hex):
		return MedBayRoom.ID
	if unit is BattleGroupUnit or unit.battle_group_id != 0:
		return MedBayRoom.ID
	return WORKSHOP if is_repaired(unit) else MedBayRoom.ID


## Why `unit` can't be moved to FOB room `room_id` ("" if it can).
func get_room_move_refusal(unit: Unit, room_id: String) -> String:
	if unit.player != player:
		return "not one of our units"
	if unit is GuardUnit:
		return "Guards follow their own standing orders - they can't be moved"
	if unit.mission is MedicMission:
		return "%s is at work here - Recall it to end its duty" % unit.display_name
	if unit.mission is GuardMission and unit.base != unit.hex:
		return "%s is on Garrison here - Recall it to send it home" % unit.display_name
	if room_id == GUARD_ROOM:
		return "only Guards go in the Guard Room"
	if not unit.is_inside_fob():
		return "%s isn't inside its FOB" % unit.display_name
	if not room_id in get_rooms(unit.hex):
		return "no such room"
	if get_room_of(unit) == room_id:
		return "%s is already in the %s" % [unit.display_name, get_room_name(room_id)]
	if unit.battle_group_id != 0:
		return "%s is in %s - its group gives its orders" % [unit.display_name, player.battle_groups.get_group_of(unit).display_name]
	if unit.mission and not unit.can_cancel_mission():
		return "%s can't be called off its mission right now" % unit.display_name
	match room_id:
		AirlockRoom.ID:
			return "units only go to the Airlock when given a mission"
		QrfRoom.ID:
			if not unit.can_take("qrf"):
				return "%s can't do QRF duty" % unit.display_name
		MedBayRoom.ID:
			if is_depot(unit.hex):
				return "nobody heals at a Supply Depot"
			if not is_med_bay_open(unit.hex):
				return "no Medic here - send a Builder on Medic duty to this FOB (Field Medicine)"
			if is_repaired(unit) or not heals(unit):
				return "only hurt infantry go in the Billet to heal (armour goes to the Workshop)"
			if not unit.is_injured():
				return "%s isn't hurt" % unit.display_name
		WORKSHOP:
			if not is_workshop_open(unit.hex):
				return "no Mechanic here - send a Builder on Mechanic duty to this base (Field Medicine)"
			if not is_repaired(unit) or not heals(unit):
				return "only armour goes in the Workshop (infantry heals in the Billet)"
			if not unit.is_injured():
				return "%s isn't damaged" % unit.display_name
	return ""


## Moves `unit` (inside its FOB) to FOB room `room_id`: calls off any
## mission it hasn't set out on (QRF duty), then puts it on QRF, in
## Mission Briefing, the Billet or the Workshop. Returns ""
## if it moved, otherwise why not.
func move_unit_to_room(unit: Unit, room_id: String) -> String:
	var reason := get_room_move_refusal(unit, room_id)
	if reason != "":
		return reason
	if unit.mission:
		var called_off := unit.mission.get_description()
		player.cancel_mission(unit)
		player.unit_event.emit("%s's mission was called off (%s)" % [unit.display_name, called_off])
	match room_id:
		QrfRoom.ID:
			unit.set_room(MissionBriefingRoom.ID)
			return "" if player.assign_mission(unit, QrfMission.new(QrfMission.DRAG_TURNS)) \
				else "%s can't join the QRF right now" % unit.display_name
	unit.set_room(room_id)
	player.unit_event.emit("%s moved to the %s" % [unit.display_name, get_room_name(room_id)])
	return ""


## Where `unit` goes when it gets back to (or is stood down at) its FOB or
## depot: the Billet if it's hurt and a Medic there treats it, else its
## ready room (Mission Briefing, its quarters in a battle group, or at a
## depot the Billet or Workshop - see Player.get_ready_room()) - or the
## Workshop, for damaged armour with a Mechanic there. A Guard: its Guard
## Room (see settle_guard()).
func room_for_arriving(unit: Unit) -> String:
	if unit is GuardUnit:
		return GUARD_ROOM
	if unit.is_injured() and heals(unit):
		return treatment_room(unit)
	return player.get_ready_room(unit)


# --- Under siege ---------------------------------------------------------------------

## Whether enemy units are besieging our hub, FOB or depot at `h` (see
## SiegeMission): nobody inside may leave until they're gone or it's been
## stormed - not even QRF (aircraft still fly) - though units can still
## come in, and everyone inside can Sally out (see Sallies).
func is_besieged(h: Variant) -> bool:
	return not get_besiegers(h).is_empty()


## The enemy units besieging our base (or hub) at `h`, at their posts next
## to it.
func get_besiegers(h: Variant) -> Array[Unit]:
	var result: Array[Unit] = []
	if h == null:
		return result
	for u in player.map.get_units_in_world():
		if u.player == player or u.state != Unit.State.ON_MISSION or not u.mission is SiegeMission:
			continue
		var m := u.mission as SiegeMission
		if m.target == h and m.is_besieging():
			result.append(u)
	return result


## Whether everyone inside our besieged base (or hub) at `h` is ordered to
## sally out next turn (see Sallies).
func is_sallying(h: Vector2i) -> bool:
	return sallies.has(h)


## Our units at home in the hub (at `h` = our hub's hex) or inside our base
## at `h` that come out to fight in a sally: everyone that fights but
## aircraft and battle group stars.
func get_sally_units(h: Vector2i) -> Array[Unit]:
	var inside: Array[Unit] = get_units_inside(h) if h != player.hex \
		else player.units.filter(func(u: Unit) -> bool: return u.is_in_hub())
	return inside.filter(func(u: Unit) -> bool:
		return u.fights and u.health > 0 and not u.flies and not u is BattleGroupUnit)


## Why our units at `h` (the hub or a base) can't sally out now, or "".
func get_sally_refusal(h: Vector2i) -> String:
	if not is_valid_base(h):
		return "not one of our bases"
	if not is_besieged(h):
		return "it isn't under siege"
	if get_sally_units(h).is_empty():
		return "nobody inside can fight"
	return ""


## Orders (or, `on` false, calls off) a sally from our besieged hub or base
## at `h`. Returns "" or why not.
func set_sally(h: Vector2i, on: bool) -> String:
	if not on:
		sallies.erase(h)
		return ""
	var refusal := get_sally_refusal(h)
	if refusal != "":
		return refusal
	sallies[h] = true
	player.unit_event.emit("Everyone in %s will sally out at the start of next turn" % place_name(h))
	return ""


# --- Repair requests ---------------------------------------------------------

## Turns on (or, `on` false, off) Request repair for our FOB or depot at `h`:
## while it's on, idle Builders repair it whenever it's damaged (see
## send_repairers()). Returns "" or why not.
func set_repair_request(h: Vector2i, on: bool) -> String:
	if not on:
		repair_requests.erase(h)
		return ""
	var refusal := get_repair_request_refusal(h)
	if refusal != "":
		return refusal
	repair_requests[h] = true
	return ""


## Why Request repair can't be turned on for `h` now ("" if it can): it
## isn't one of our bases, or it's at full health.
func get_repair_request_refusal(h: Vector2i) -> String:
	if not h in get_bases():
		return "that isn't one of our FOBs or depots"
	if get_health(h) >= FobBuildable.MAX_HEALTH:
		return "it's at full health"
	return ""


func is_repair_requested(h: Vector2i) -> bool:
	return repair_requests.has(h)


## Each turn (see UnitDuties.repeat_orders()): every base with Request
## repair on that's damaged and has no Builder repairing it gets the first
## idle Builder (waiting in Mission Briefing, with nothing of its own to
## repeat, not stood down) on Repair - which goes on until it's fully
## repaired (see RepairMission) - if we can pay. Requests for bases we've
## lost are dropped. Builders keep away from a besieged base: they go once
## the siege is lifted.
func send_repairers() -> void:
	var keys := repair_requests.keys()
	keys.sort_custom(Hex.less)
	for h: Vector2i in keys:
		if not h in get_bases():
			repair_requests.erase(h)
			continue
		if get_health(h) >= FobBuildable.MAX_HEALTH or _being_repaired(h) or is_besieged(h):
			continue
		if not player.can_afford(FobRepairBuildable.COST):
			return  # Waits until we can pay.
		for u in player.units:
			if not u is Builder or not u.needs_orders() or u.repeats_left != 0 or u.stood_down:
				continue
			var m := RepairMission.new(h)
			if Orders.get_invalid_reason(player, u, m) == "" and player.assign_mission(u, m):
				player.unit_event.emit("%s is off to repair %s (repair requested)" % [u.display_name, place_name(h)])
				break


## Whether one of our Builders is on Repair at `h`, or will go again.
func _being_repaired(h: Vector2i) -> bool:
	for u in player.units:
		if u.mission is RepairMission and (u.mission as RepairMission).target == h:
			return true
		if u.repeats_left != 0 and u.last_mission_kind == "repair" and u.repeat_target == h:
			return true
	return false


## Whether `unit` is at home (in the hub, or inside its FOB or depot)
## while it's besieged, so can't leave (see is_besieged()). Aircraft still
## fly.
func is_locked_in(unit: Unit) -> bool:
	return unit.is_garrisoned() and not unit.flies and is_besieged(unit.home_hex())


# --- Guards ----------------------------------------------------------------------------
# Guards (see GuardUnit) look after themselves - the player can't give them
# orders. At the hub or an FOB a Guard stands by on QRF there; at a Supply
# Depot it waits in the Guard Room. Hurt, it comes off QRF to its base's
# Guard Room, where the Guards heal 1 HP every GUARD_HEAL_TURNS turns, one
# at a time, and go back on duty once healed - they're healed nowhere else.
# While nobody is healing in a Guard Room and its base has fewer than
# MAX_GUARDS Guards, a new one arrives there at 1 HP (not while the base is
# besieged). Guards are lost with their FOB or depot (see check_bases()).

## How many Guards the hub and each FOB and depot have, at most.
const MAX_GUARDS := 3
## The Guard healing in a Guard Room gets 1 HP back every this many turns
## (half an HP a turn - see GuardUnit.heal_turns).
const GUARD_HEAL_TURNS := 2
const GUARD_HEAL_TEXT := "+1 HP every 2 turns"


## Our Guards based at `h` (the hub's hex for the hub's), alive.
func get_guards(h: Vector2i) -> Array[Unit]:
	var result: Array[Unit] = []
	for u in player.units:
		if u is GuardUnit and u.home_hex() == h and u.health > 0:
			result.append(u)
	return result


## The hurt Guards in the Guard Room at `h` (the hub, or one of our bases),
## in unit id order: the first is healing, the rest wait.
func get_guard_queue(h: Vector2i) -> Array[Unit]:
	var result: Array[Unit] = []
	for u in get_guards(h):
		if u.hex == h and u.is_garrisoned() and u.is_injured() and not u.mission is QrfMission:
			result.append(u)
	result.sort_custom(func(a: Unit, b: Unit) -> bool: return a.id < b.id)
	return result


## E.g. "Healing - HP 4/10 (+1 HP every 2 turns)" or "Waiting to heal - 1st in line"
## for a Guard in a Guard Room; "" if it isn't in one.
func get_guard_healing_text(unit: Unit) -> String:
	var position := get_guard_queue(unit.home_hex()).find(unit)
	if position < 0:
		return ""
	if position == 0:
		return "Healing - HP %d/%d (%s)" % [unit.health, unit.max_health, GUARD_HEAL_TEXT]
	return "Waiting to heal - %s in line" % Words.ordinal(position)


## Puts a new Guard in our base at `h` (or the hub) - with `health` HP, or
## full health if 0 - and sets it to work (see settle_guard()).
func add_guard(h: Vector2i, health := 0) -> Unit:
	var guard := GuardUnit.new()
	player.add_unit(guard)
	guard.base = null if h == player.hex else h
	guard.hex = h
	guard.global_position = player.map.hex_to_world(h)
	if health > 0:
		guard.health = mini(health, guard.max_health)
	guard.set_room(GUARD_ROOM)
	settle_guard(guard)
	guard.refresh_visibility()
	return guard


## A Guard at home with nothing to do (or standing by, hurt) goes where it
## belongs: hurt, to its base's Guard Room (off QRF); healed, back on QRF
## at the hub or an FOB, or on Guard in a depot's Guard Room.
func settle_guard(guard: Unit) -> void:
	if guard.health <= 0 or guard.hex != guard.home_hex() or not guard.is_garrisoned():
		return
	if guard.is_injured():
		if guard.mission is QrfMission and not guard.engaged and guard.can_cancel_mission():
			player.cancel_mission(guard)
		if guard.mission == null:
			guard.set_room(GUARD_ROOM)
		return
	if guard.mission != null or guard.state != Unit.State.IN_HUB:
		return
	if is_depot(guard.base):
		put_on_guard(guard)
	else:
		guard.set_room(MissionBriefingRoom.ID)
		if not player.assign_mission(guard, QrfMission.new()):
			guard.set_room(GUARD_ROOM)


## Puts Guard `unit` (inside the depot it's based at, with nothing to do)
## on Guard there (see GuardMission), in the Guard Room, with no time limit.
## Returns whether it is.
func put_on_guard(unit: Unit) -> bool:
	if unit.mission is GuardMission:
		return true
	unit.set_room(GUARD_ROOM)
	return unit.can_take(GuardMission.kind_name()) \
		and player.assign_mission(unit, GuardMission.new(unit.base, Unit.REPEAT_FOREVER))


## Every Guard at home with nothing to do goes where it belongs (see
## settle_guard()). Once a turn (see UnitDuties.repeat_orders()).
func guard_idle_units() -> void:
	for u in player.units.duplicate():
		if u is GuardUnit:
			settle_guard(u)


## "Hub" step: in every Guard Room (the hub's and each base's) the first
## hurt Guard heals (1 HP every GUARD_HEAL_TURNS turns), and goes back on duty once healed;
## where nobody was healing and there are fewer than MAX_GUARDS Guards, a
## new one arrives at 1 HP - unless the base is besieged.
func update_guards() -> void:
	var places: Array[Vector2i] = [player.hex]
	places.append_array(get_bases())
	for h in places:
		for g in get_guards(h):
			settle_guard(g)
		var queue := get_guard_queue(h)
		if not queue.is_empty() and is_healing_off(h):
			pass  # On 0 health: no healing (see is_healing_off()).
		elif not queue.is_empty():
			var guard := queue[0]
			guard.heal_turns += 1
			if guard.heal_turns >= GUARD_HEAL_TURNS:
				guard.heal_turns = 0
				guard.heal(1)
			if not guard.is_injured():
				settle_guard(guard)
				player.unit_event.emit("%s has healed in the Guard Room at %s and is back on duty" % [guard.display_name, place_name(h)])
		elif get_guards(h).size() < MAX_GUARDS and not is_besieged(h):
			var guard := add_guard(h, 1)
			player.unit_event.emit("A new Guard, %s, arrived in the Guard Room at %s (1 HP)" % [guard.display_name, place_name(h)])


## E.g. "the hub", "the FOB at (3, 4)" or "the Supply Depot at (3, 4)".
func place_name(h: Vector2i) -> String:
	if h == player.hex:
		return "the hub"
	return "the %s at (%d, %d)" % ["Supply Depot" if is_depot(h) else "FOB", h.x, h.y]


# --- Healing (Medics and Mechanics) ------------------------------------------------

## HP a turn each unit being healed (or repaired) at an FOB gets back.
func get_heal_rate() -> int:
	return MedicMission.HEAL_RATE


## Our Builders on Medic duty at `h` (one of our bases, or the hub), at their
## post (see MedicMission.is_on_duty()), in unit id order.
func get_medics(h: Vector2i) -> Array[Unit]:
	return _carers(h, false)


## Our Builders on Mechanic duty at `h` (see MechanicMission), as get_medics().
func get_mechanics(h: Vector2i) -> Array[Unit]:
	return _carers(h, true)


func _carers(h: Vector2i, mechanics: bool) -> Array[Unit]:
	var result: Array[Unit] = []
	for u in player.units:
		if u.mission is MedicMission and (u.mission is MechanicMission) == mechanics \
				and (u.mission as MedicMission).target == h and (u.mission as MedicMission).is_on_duty():
			result.append(u)
	return result


## How many units the base at `h` heals at once in its Med Bay: one per
## Medic there.
func get_heal_slots(h: Vector2i) -> int:
	return get_medics(h).size()


## How many armour units the base at `h` repairs at once: one per Mechanic.
func get_repair_slots(h: Vector2i) -> int:
	return get_mechanics(h).size()


## Whether `unit` is armour (repaired by Mechanics) rather than healed by
## Medics.
static func is_repaired(unit: Unit) -> bool:
	return unit.unit_type == Unit.UnitType.ARMOUR


## How many units like `unit` the base at `h` treats at once.
func _slots_for(unit: Unit, h: Vector2i) -> int:
	if is_repaired(unit):
		return get_repair_slots(h)
	if UnitTypeInfo.of(unit.unit_type).heals_at_fobs:
		return get_heal_slots(h)
	return 0


## Whether the base `unit` is in (on Garrison) or based at would heal it
## while it's inside: infantry while a Medic is there, armour while a
## Mechanic is.
func heals(unit: Unit) -> bool:
	var place: Variant = (unit.mission as GuardMission).target if unit.mission is GuardMission else unit.base
	return not unit is GuardUnit and not unit.skips_healing and place != null and _slots_for(unit, place) > 0


## The injured units inside the base at `h` it treats, in treating order:
## the first slots' worth are healed (get_heal_rate() HP a turn each), the
## rest wait. Infantry heal in the Med Bay, armour (`armour`, with
## Mechanics) is repaired in the Workshop - either also on QRF or Guard. Units
## that have arrived since last time join the end of the queue. Like
## Room.get_healing_queue(), with one place.
func get_healing_queue(h: Vector2i, armour := false) -> Array[Unit]:
	var orders := repair_order if armour else healing_order
	var waiting: Array[Unit] = []
	for u in get_present(h):
		if not u.is_inside_fob() or not u.is_injured() or not heals(u) or is_repaired(u) != armour:
			continue
		if u.room_id == treatment_room(u) or u.mission is QrfMission or u.mission is GuardMission:
			waiting.append(u)
	var order: Array[int] = []
	for unit_id: int in orders.get(h, []):
		if waiting.any(func(u: Unit) -> bool: return u.id == unit_id):
			order.append(unit_id)
	for u in waiting:
		if not u.id in order:
			order.append(u.id)
	if order.is_empty():
		orders.erase(h)
	else:
		orders[h] = order
	var queue: Array[Unit] = []
	for unit_id in order:
		queue.append(player.get_unit(unit_id))
	return queue


## Moves `unit` (inside one of our bases) to `index` (0 = first) in its
## base's healing (or repair) queue. Returns "" if it moved, otherwise why not.
func move_in_healing_queue(unit: Unit, index: int) -> String:
	var armour := is_repaired(unit)
	var queue := get_healing_queue(unit.hex, armour)
	if not unit in queue:
		return "%s isn't waiting to be %s at the FOB" % [unit.display_name, "repaired" if armour else "healed"]
	var order: Array = (repair_order if armour else healing_order)[unit.hex]
	order.erase(unit.id)
	order.insert(clampi(index, 0, order.size()), unit.id)
	return ""


## E.g. "Healing - HP 4/10 (+1 a turn)" or "Waiting to heal - 1st in line"
## for a unit in its base's healing (or repair) queue; "" if it isn't in one.
func get_healing_text(unit: Unit) -> String:
	if not unit.is_inside_fob():
		return ""
	var armour := is_repaired(unit)
	var position := get_healing_queue(unit.hex, armour).find(unit)
	if position < 0:
		return ""
	if is_healing_off(unit.hex):
		return HEALING_OFF_TEXT
	var slots := get_repair_slots(unit.hex) if armour else get_heal_slots(unit.hex)
	if position < slots:
		return "%s - HP %d/%d (+%d a turn)" % ["Being repaired" if armour else "Healing", unit.health, unit.max_health, get_heal_rate()]
	return "Waiting to be %s - %s in line" % ["repaired" if armour else "healed", Words.ordinal(position - slots + 1)]


## "Hub" step: each base heals the first get_heal_slots() units in its
## healing queue (the Med Bay), and repairs the first get_repair_slots() in
## its repair queue (the Workshop). Hurt units waiting inside with nothing to
## do go to the room that treats them while it's open. Units left in a room
## that has closed (its last Medic or Mechanic gone) go back to their ready
## room - or, hurt, home to the hub to heal if it can (see Unit.return_hex()).
## Hurt units the base can't treat at all go to the hub to heal (see
## _send_untreated_to_hub()).
func heal_all() -> void:
	var rate := get_heal_rate()
	for h in get_bases():
		for armour in [false, true]:
			var room := WORKSHOP if armour else MedBayRoom.ID
			var carer := "Mechanic" if armour else "Medic"
			if (get_repair_slots(h) if armour else get_heal_slots(h)) <= 0:
				for u in get_units_in_room(h, room):
					if u.mission is GuardMission:
						continue  # Waiting here on Garrison (see waiting_room(), GuardMission.prepare()).
					u.set_room(player.get_ready_room(u))
					if u.mission == null and u.return_hex() != h:
						player.unit_event.emit("%s: no %s at %s - heading to the hub to %s" % [u.display_name, carer,
							place_name(h), "be repaired" if armour else "heal"])
						u.leave_for_home()
				continue
			# Hurt units waiting inside with nothing to do (e.g. there before
			# the Medic or Mechanic came) go in to be treated.
			for u in get_present(h):
				if u.is_inside_fob() and u.is_injured() and heals(u) and is_repaired(u) == armour and u.mission == null \
						and u.state == Unit.State.IN_HUB and u.room_id != room:
					u.set_room(room)
		_send_untreated_to_hub(h)
		if is_healing_off(h):
			continue  # On 0 health: no healing here (see is_healing_off()).
		for armour in [false, true]:
			var queue := get_healing_queue(h, armour)
			var slots := get_repair_slots(h) if armour else get_heal_slots(h)
			for i in mini(slots, queue.size()):
				var unit := queue[i]
				unit.heal(rate)
				if not unit.is_injured():
					if unit.room_id == treatment_room(unit) and not unit.mission:
						unit.set_room(player.get_ready_room(unit))  # Healed: on to Mission Briefing.
					player.unit_event.emit("%s has been %s at %s" % [unit.display_name, "repaired" if armour else "healed", place_name(h)])


## Hurt units inside our base at `h` that it can't treat (no Medic or
## Mechanic for them) and that have nothing else to do - waiting, or on QRF
## standby there - go to the hub to heal on a Heal at hub mission, and walk
## back once healed. (Units on Garrison see to themselves - see
## GuardMission.prepare().) Not ones skipping healing, nor ones that can't
## get out or the hub can't treat (see Player.get_heal_at_hub_refusal()).
func _send_untreated_to_hub(h: Vector2i) -> void:
	for u in get_units(h):
		if u is GuardUnit or not u.is_inside_fob() or not u.is_injured() or u.skips_healing or heals(u) \
				or u.state != Unit.State.IN_HUB:
			continue
		if u.mission != null and not u.mission is QrfMission:
			continue
		if player.get_heal_at_hub_refusal(u) != "":
			continue
		if player.send_to_heal_at_hub(u) == "":
			player.unit_event.emit("%s is hurt with no %s at %s - heading to the hub to %s" % [u.display_name,
				"Mechanic" if is_repaired(u) else "Medic", place_name(h), "be repaired" if is_repaired(u) else "heal"])


# --- Saving ------------------------------------------------------------------------

## Our part of the Player's saved data (merged into Player.to_dict()).
func to_dict() -> Dictionary:
	return {
		"fob_healing_order": _orders_to_data(healing_order),
		"fob_repair_order": _orders_to_data(repair_order),
		"sallies": sallies.keys().map(func(h: Vector2i) -> Variant: return SaveGame.hex_to_data(h)),
		"repair_requests": repair_requests.keys().map(func(h: Vector2i) -> Variant: return SaveGame.hex_to_data(h)),
	}


static func _orders_to_data(orders: Dictionary) -> Array:
	return orders.keys().map(func(h: Vector2i) -> Array:
		return [SaveGame.hex_to_data(h), orders[h].duplicate()])


func load_dict(data: Dictionary) -> void:
	_orders_from_data(healing_order, data["fob_healing_order"])
	_orders_from_data(repair_order, data["fob_repair_order"])
	sallies.clear()
	for entry in data["sallies"]:
		sallies[SaveGame.hex_from_data(entry)] = true
	repair_requests.clear()
	for entry in data["repair_requests"]:
		repair_requests[SaveGame.hex_from_data(entry)] = true


static func _orders_from_data(orders: Dictionary, entries: Array) -> void:
	orders.clear()
	for entry: Array in entries:
		var ids: Array[int] = []
		for unit_id in entry[1]:
			ids.append(int(unit_id))
		orders[SaveGame.hex_from_data(entry[0])] = ids

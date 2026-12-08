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


## Whether our base at `h` is a Supply Depot (whose units can only wait in
## its Guard Room and rebase).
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


## Everyone inside our FOB at `h` right now - on QRF standby, in Mission
## Briefing, in the Med Bay, and Medics on duty there - in unit id order.
## They're who defend it when it's stormed (see Assaults); units based here
## but out on a mission aren't inside.
func get_units_inside(h: Vector2i) -> Array[Unit]:
	var result: Array[Unit] = []
	for u in player.units:
		if u.hex != h or u.health <= 0:
			continue
		var medic := u.mission is MedicMission and (u.mission as MedicMission).target == h \
			and (u.mission as MedicMission).is_on_duty()
		if medic or (u.base == h and u.is_inside_fob()):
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
## and the rest come home to the hub when they're done. Called whenever a
## tile changes (see Player).
func check_bases() -> void:
	var bases := get_bases()
	for u in player.units:
		if u.base == null or u.base in bases:
			continue
		var lost: Vector2i = u.base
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


## `attacker` demolished or bombed part of our FOB or Supply Depot at `h`: 1
## health off. At 0 it's destroyed like anything else demolished - flattened
## to Rubble - and any units inside an FOB come out (see check_bases()).
## Returns the health left.
func damage(h: Vector2i, attacker: Player) -> int:
	if attacker and attacker != player:
		attacker.structure_damage += 1
	var health := get_health(h) - 1
	if health > 0:
		player.map.get_tile(h).structure_health = health
		player.map.mark_dirty(h)
		player.unit_event.emit("Our %s at (%d, %d) was damaged by the %s: %d/%d health left" % [
			Structure.get_display_name(player.map.get_tile(h).structure), h.x, h.y,
			Faction.get_display_name(attacker.id).to_lower() if attacker else "enemy", health, FobBuildable.MAX_HEALTH])
		return health
	DemolitionBuildable.flatten(player.map, h, attacker.id if attacker else Faction.NONE)
	return 0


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
# of the turn - drag one out to call it off), the Guard Room (doing nothing
# - there to defend it if it's stormed, see Assaults) and the Med Bay
# (healing - only while a Medic is there, and only units it treats). A
# Supply Depot has only the Guard Room, the Airlock and the Med Bay: its
# units can't be given orders, only rebased (Guard and QRF elsewhere are
# a rebase too - see Postings) or sent to heal at the hub.

## Where units wait doing nothing but guard the FOB or depot.
const GUARD_ROOM := "guard_room"
## An FOB's rooms, in order (see get_rooms()).
const ROOMS := [QrfRoom.ID, MissionBriefingRoom.ID, AirlockRoom.ID, GUARD_ROOM, MedBayRoom.ID]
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
			return "Med Bay"
		AirlockRoom.ID:
			return "Airlock"
		GUARD_ROOM:
			return "Guard Room"
	return room_id


static func get_room_description(room_id: String) -> String:
	match room_id:
		QrfRoom.ID:
			return "Units on QRF duty here stand by inside the FOB and set off after enemies on our structures within %d tiles, then come back." % QrfMission.RANGE
		MissionBriefingRoom.ID:
			return "Units based here wait for orders here. Give them orders in the Mission Briefing panel."
		MedBayRoom.ID:
			return "Open while a Builder is here on Medic duty (Field Medicine): each Medic heals one injured infantry unit at a time, %d HP a turn. Healed units move on to Mission Briefing (the Guard Room at a Supply Depot)." % MedicMission.HEAL_RATE
		AirlockRoom.ID:
			return "Units with a mission wait here to set out at the end of the turn. Drag one out to call its mission off."
		GUARD_ROOM:
			return "Units here do nothing but guard it: they don't go out on QRF, but they all fight if enemy Infantry storm it. Their only orders are Rebase, Heal at hub, and Guard or QRF at another base."
	return ""


## Whether the Med Bay of our base at `h` is in use: a Medic is there.
func is_med_bay_open(h: Vector2i) -> bool:
	return get_heal_slots(h) > 0


## Our units inside the FOB at `h` in room `room_id` (see ROOMS): on QRF
## standby there for QRF; waiting for orders (or about to set out) for
## Mission Briefing; in the Med Bay.
func get_units_in_room(h: Vector2i, room_id: String) -> Array[Unit]:
	var result: Array[Unit] = []
	for u in get_units(h):
		if u.is_inside_fob() and get_room_of(u) == room_id:
			result.append(u)
	return result


## The room `unit` (inside its FOB or depot) is in.
func get_room_of(unit: Unit) -> String:
	if unit.mission is QrfMission:
		return QrfRoom.ID
	if unit.mission is GuardMission:
		return GUARD_ROOM
	if unit.state == Unit.State.DEPLOYING and unit.mission:
		return AirlockRoom.ID  # Given a mission, setting out at the end of the turn.
	if unit.room_id == MedBayRoom.ID:
		return MedBayRoom.ID
	if unit.room_id == GUARD_ROOM or is_depot(unit.base):
		return GUARD_ROOM
	return MissionBriefingRoom.ID


## Why `unit` can't be moved to FOB room `room_id` ("" if it can).
func get_room_move_refusal(unit: Unit, room_id: String) -> String:
	if unit.player != player:
		return "not one of our units"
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
		GUARD_ROOM:
			if not unit.can_take(GuardMission.kind_name()):
				return "%s can't go on Guard" % unit.display_name
		MedBayRoom.ID:
			if not is_med_bay_open(unit.hex):
				return "no Medic here - send a Builder on Medic duty to this FOB (Field Medicine)"
			if is_repaired(unit) or not heals(unit):
				return "only infantry go in the Med Bay (armour is repaired where it waits, by a Mechanic)"
			if not unit.is_injured():
				return "%s isn't hurt" % unit.display_name
	return ""


## Moves `unit` (inside its FOB) to FOB room `room_id`: calls off any
## mission it hasn't set out on (QRF duty), then puts it on QRF, in
## Mission Briefing or the Med Bay. Returns ""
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
		GUARD_ROOM:
			return "" if put_on_guard(unit) else "%s can't go on Guard right now" % unit.display_name
	unit.set_room(room_id)
	player.unit_event.emit("%s moved to the %s" % [unit.display_name, get_room_name(room_id)])
	return ""


## Where `unit` goes when it gets back to (or is stood down at) its FOB or
## depot: the Med Bay if it's hurt and a Medic there treats it, else its
## ready room (Mission Briefing, its quarters in a battle group, or a
## depot's Guard Room - see Player.get_ready_room()).
func room_for_arriving(unit: Unit) -> String:
	if unit.is_injured() and heals(unit) and not is_repaired(unit):  # Armour is repaired where it waits.
		return MedBayRoom.ID
	return player.get_ready_room(unit)


# --- Under siege ---------------------------------------------------------------------

## Whether enemy Infantry are waiting next to our FOB or depot at `h` to
## storm it (see CaptureMission): nobody inside may leave until they're
## gone or it's been stormed - QRF units stay in to defend it - though
## units can still come in.
func is_besieged(h: Variant) -> bool:
	return not get_besiegers(h).is_empty()


## The enemy units waiting next to our base at `h` to storm it.
func get_besiegers(h: Variant) -> Array[Unit]:
	var result: Array[Unit] = []
	if h == null:
		return result
	for u in player.map.get_units_in_world():
		if u.player == player or u.state != Unit.State.ON_MISSION or not u.mission is CaptureMission:
			continue
		var m := u.mission as CaptureMission
		if m.target == h and u.hex == m.get_travel_hex():
			result.append(u)
	return result


## Whether `unit` is inside its FOB or depot while enemies wait to storm
## it, so can't leave (see is_besieged()).
func is_locked_in(unit: Unit) -> bool:
	return unit.is_inside_fob() and is_besieged(unit.hex)


# --- Guards ----------------------------------------------------------------------------

## How many Guards the hub or each FOB and depot can have (see recruit_guard()).
const MAX_GUARDS := 3


## Our Guards based at `h` (the hub's hex for the hub's), alive.
func get_guards(h: Vector2i) -> Array[Unit]:
	var result: Array[Unit] = []
	for u in player.units:
		if u is GuardUnit and u.home_hex() == h and u.health > 0:
			result.append(u)
	return result


## What recruiting a Guard costs: Gold only - its share of a military
## unit's price, which goes up with every one trained (see
## PlayerTraining.get_training_cost()).
func get_guard_cost() -> Dictionary:
	return {ResourceDeposit.Type.GOLD: GuardUnit.GOLD_COST + player.military_trained}


## Why a Guard can't be recruited at `h` (the hub, or one of our FOBs or
## depots) now, or "".
func get_recruit_refusal(h: Vector2i) -> String:
	if not is_valid_base(h):
		return "not one of our bases"
	if get_guards(h).size() >= MAX_GUARDS:
		return "already has %d Guards" % MAX_GUARDS
	if not player.can_afford(get_guard_cost()):
		return "need %s" % Cost.format(get_guard_cost())
	return ""


## Recruits a Guard at `h` straight away: on QRF at the hub or an FOB, in
## the Guard Room at a depot. Returns "" or why not.
func recruit_guard(h: Vector2i) -> String:
	var refusal := get_recruit_refusal(h)
	if refusal != "":
		return refusal
	var cost := get_guard_cost()
	player.change_resources(cost, -1)
	player.military_trained += 1
	var guard := add_guard(h)
	player.unit_event.emit("Recruited %s at %s (%s)" % [guard.display_name, place_name(h), Cost.format(cost)])
	return ""


## Puts a new Guard in our base at `h` (or the hub): on QRF duty with no
## time limit at the hub or an FOB, waiting in a depot's Guard Room.
func add_guard(h: Vector2i) -> Unit:
	var guard := GuardUnit.new()
	player.add_unit(guard)
	guard.base = null if h == player.hex else h
	guard.hex = h
	guard.global_position = player.map.hex_to_world(h)
	if is_depot(h):
		put_on_guard(guard)
	else:
		player.assign_mission(guard, QrfMission.new())
	guard.refresh_visibility()
	return guard


## Puts `unit` (inside the FOB or depot it's based at, with nothing to do)
## on Guard (see GuardMission), in the Guard Room. Returns whether it is.
func put_on_guard(unit: Unit) -> bool:
	if unit.mission is GuardMission:
		return true
	unit.set_room(GUARD_ROOM)
	return unit.can_take(GuardMission.kind_name()) and player.assign_mission(unit, GuardMission.new())


## Units waiting in a Guard Room with nothing to do (e.g. just arrived at a
## depot, or taken off another duty there) go on Guard. Once a turn (see
## UnitDuties.repeat_orders()), and when one comes home. So do Guards (see
## GuardUnit) back at a depot; Guards back inside their FOB with nothing to
## do go on QRF there.
func guard_idle_units() -> void:
	for u in player.units:
		if u.state != Unit.State.IN_HUB or u.mission != null or u.battle_group_id != 0:
			continue
		if u is GuardUnit and u.base != null and u.is_inside_fob() and u.room_id != MedBayRoom.ID \
				and not u.is_injured():
			if is_depot(u.base):
				put_on_guard(u)
			elif u.can_take(QrfMission.kind_name()):
				player.assign_mission(u, QrfMission.new())
		elif u.room_id == GUARD_ROOM and u.is_inside_fob():
			put_on_guard(u)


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


## Whether the base `unit` is based at would heal it while it's inside:
## infantry while a Medic is there, armour while a Mechanic is.
func heals(unit: Unit) -> bool:
	return not unit.skips_healing and unit.base != null and _slots_for(unit, unit.base) > 0


## The injured units inside the base at `h` it treats, in treating order:
## the first slots' worth are healed (get_heal_rate() HP a turn each), the
## rest wait. Infantry heal in the Med Bay (or on QRF or Guard); armour
## (`armour`, with Mechanics) is repaired wherever it waits inside. Units
## that have arrived since last time join the end of the queue. Like
## Room.get_healing_queue(), with one place.
func get_healing_queue(h: Vector2i, armour := false) -> Array[Unit]:
	var orders := repair_order if armour else healing_order
	var waiting: Array[Unit] = []
	for u in get_units(h):
		if not u.is_inside_fob() or not u.is_injured() or not heals(u) or is_repaired(u) != armour:
			continue
		var room := get_room_of(u)
		if armour:
			if room != AirlockRoom.ID:
				waiting.append(u)
		elif u.room_id == MedBayRoom.ID or u.mission is QrfMission or room == GUARD_ROOM:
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
	var slots := get_repair_slots(unit.hex) if armour else get_heal_slots(unit.hex)
	if position < slots:
		return "%s - HP %d/%d (+%d a turn)" % ["Being repaired" if armour else "Healing", unit.health, unit.max_health, get_heal_rate()]
	return "Waiting to be %s - %s in line" % ["repaired" if armour else "healed", Words.ordinal(position - slots + 1)]


## "Hub" step: each base heals the first get_heal_slots() units in its
## healing queue, and repairs the first get_repair_slots() in its repair
## queue. Units left in the Med Bay of a base with no Medic any more go back
## to Mission Briefing - or, hurt, home to the hub to heal if it can (see
## Unit.return_hex()).
func heal_all() -> void:
	var rate := get_heal_rate()
	for h in get_bases():
		if not is_med_bay_open(h):
			for u in get_units_in_room(h, MedBayRoom.ID):
				u.set_room(player.get_ready_room(u))
				if u.mission == null and u.return_hex() != h:
					player.unit_event.emit("%s: no Medic at %s - heading to the hub to heal" % [u.display_name, place_name(h)])
					u.leave_for_home()
		else:
			# Hurt infantry waiting inside with nothing to do (e.g. there
			# before a Medic came) go to the Med Bay to be healed.
			for u in get_units(h):
				if u.is_inside_fob() and u.is_injured() and heals(u) and not is_repaired(u) and u.mission == null \
						and u.state == Unit.State.IN_HUB and u.room_id != MedBayRoom.ID and get_room_of(u) != GUARD_ROOM:
					u.set_room(MedBayRoom.ID)
		for armour in [false, true]:
			var queue := get_healing_queue(h, armour)
			var slots := get_repair_slots(h) if armour else get_heal_slots(h)
			for i in mini(slots, queue.size()):
				var unit := queue[i]
				unit.heal(rate)
				if not unit.is_injured():
					if unit.room_id == MedBayRoom.ID and not unit.mission:
						unit.set_room(player.get_ready_room(unit))  # Healed: on to Mission Briefing.
					player.unit_event.emit("%s has been %s at %s" % [unit.display_name, "repaired" if armour else "healed", place_name(h)])


# --- Saving ------------------------------------------------------------------------

## Our part of the Player's saved data (merged into Player.to_dict()).
func to_dict() -> Dictionary:
	return {
		"fob_healing_order": _orders_to_data(healing_order),
		"fob_repair_order": _orders_to_data(repair_order),
	}


static func _orders_to_data(orders: Dictionary) -> Array:
	return orders.keys().map(func(h: Vector2i) -> Array:
		return [SaveGame.hex_to_data(h), orders[h].duplicate()])


func load_dict(data: Dictionary) -> void:
	_orders_from_data(healing_order, data["fob_healing_order"])
	_orders_from_data(repair_order, data["fob_repair_order"])


static func _orders_from_data(orders: Dictionary, entries: Array) -> void:
	orders.clear()
	for entry: Array in entries:
		var ids: Array[int] = []
		for unit_id in entry[1]:
			ids.append(int(unit_id))
		orders[SaveGame.hex_from_data(entry[0])] = ids

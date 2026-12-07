class_name Fobs
extends RefCounted
## A colony's FOBs (forward operating bases - see FobBuildable), held by its
## Player as Player.fobs: which ones it can base QRF units at, their health
## (kept on each FOB's tile - HexTile.structure_health), damage and repair
## (Supply Depots' too, which have health the same way),
## and healing hurt infantry inside them (Builders on Medic duty there - see
## MedicMission).

var player: Player
## FOB hex -> unit ids in the order its injured units heal (see
## get_healing_queue()). Part of the saved game.
var healing_order: Dictionary = {}


func _init(p_player: Player) -> void:
	player = p_player


# --- Bases ---------------------------------------------------------------------

## Our FOBs linked to the hub by belts - the places units can be based
## besides the hub (see Unit.base, RebaseMission), nearest the hub first.
func get_bases() -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for h: Vector2i in player.get_network_tiles():
		var tile := player.map.get_tile(h)
		if tile.structure == Structure.Type.FOB and tile.structure_owner == player.id:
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


## Whether a unit can be based at `h`: the hub, or one of our FOBs linked to
## the hub by belts.
func is_valid_base(h: Vector2i) -> bool:
	return h == player.hex or h in get_bases()


## Units based at an FOB that's gone, or cut off from the hub, are based at
## the hub again: any waiting inside come out onto its tile and head home,
## and the rest come home to the hub when they're done. Called whenever a
## tile changes (see Player).
func check_bases() -> void:
	var bases := get_bases()
	for u in player.units:
		if u.base == null or u.base in bases:
			continue
		var lost: Vector2i = u.base
		u.base = null
		player.unit_event.emit("%s: the FOB at (%d, %d) is gone or cut off - based at the hub again" % [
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
# for orders) and the Med Bay (healing - only while a Medic is there, and
# only units it treats). Dropping a unit on Return to Hub
# rebases it back to the hub (RebaseMission).

## The pseudo-room that sends a unit back to be based at the hub.
const RETURN_TO_HUB := "return_to_hub"
## The FOB panel's rooms, in order.
const ROOMS := [QrfRoom.ID, MissionBriefingRoom.ID, MedBayRoom.ID, RETURN_TO_HUB]


static func get_room_name(room_id: String) -> String:
	match room_id:
		QrfRoom.ID:
			return "QRF"
		MissionBriefingRoom.ID:
			return "Mission Briefing"
		MedBayRoom.ID:
			return "Med Bay"
		RETURN_TO_HUB:
			return "Return to Hub"
	return room_id


static func get_room_description(room_id: String) -> String:
	match room_id:
		QrfRoom.ID:
			return "Units on QRF duty here stand by inside the FOB and set off after enemies on our structures within %d tiles, then come back." % QrfMission.RANGE
		MissionBriefingRoom.ID:
			return "Units based here wait for orders here. Give them orders in the Mission Briefing panel."
		MedBayRoom.ID:
			return "Open while a Builder is here on Medic duty (Field Medicine): each Medic heals one injured infantry unit at a time, %d HP a turn. Healed units move on to Mission Briefing." % MedicMission.HEAL_RATE
		RETURN_TO_HUB:
			return "Drop a unit here to rebase it to the hub: it walks home and is based there from then on."
	return ""


## Whether the FOB at `h`'s Med Bay is in use: a Medic is there.
func is_med_bay_open(h: Vector2i) -> bool:
	return get_heal_slots(h) > 0


## Our units inside the FOB at `h` in room `room_id` (see ROOMS): on QRF
## standby there for QRF; waiting for orders (or about to set out) for
## Mission Briefing; in the Med Bay. Return to Hub is always empty.
func get_units_in_room(h: Vector2i, room_id: String) -> Array[Unit]:
	var result: Array[Unit] = []
	for u in get_units(h):
		if not u.is_inside_fob():
			continue
		var in_room := false
		match room_id:
			QrfRoom.ID:
				in_room = u.mission is QrfMission
			MedBayRoom.ID:
				in_room = u.room_id == MedBayRoom.ID and not u.mission is QrfMission
			MissionBriefingRoom.ID:
				in_room = not u.mission is QrfMission and u.room_id != MedBayRoom.ID
		if in_room:
			result.append(u)
	return result


## The FOB room `unit` (inside its FOB) is in.
func get_room_of(unit: Unit) -> String:
	if unit.mission is QrfMission:
		return QrfRoom.ID
	return MedBayRoom.ID if unit.room_id == MedBayRoom.ID else MissionBriefingRoom.ID


## Why `unit` can't be moved to FOB room `room_id` ("" if it can).
func get_room_move_refusal(unit: Unit, room_id: String) -> String:
	if unit.player != player:
		return "not one of our units"
	if not unit.is_inside_fob():
		return "%s isn't inside its FOB" % unit.display_name
	if not room_id in ROOMS:
		return "no such room"
	if get_room_of(unit) == room_id:
		return "%s is already in the %s" % [unit.display_name, get_room_name(room_id)]
	if unit.battle_group_id != 0:
		return "%s is in %s - its group gives its orders" % [unit.display_name, player.battle_groups.get_group_of(unit).display_name]
	if unit.mission and not unit.can_cancel_mission():
		return "%s can't be called off its mission right now" % unit.display_name
	match room_id:
		QrfRoom.ID:
			if not unit.can_take("qrf"):
				return "%s can't do QRF duty" % unit.display_name
		MedBayRoom.ID:
			if not is_med_bay_open(unit.hex):
				return "no Medic here - send a Builder on Medic duty to this FOB (Field Medicine)"
			if not heals(unit):
				return "only infantry are treated at an FOB"
			if not unit.is_injured():
				return "%s isn't hurt" % unit.display_name
		RETURN_TO_HUB:
			if not unit.can_take(RebaseMission.kind_name()):
				return "%s can't be rebased" % unit.display_name
	return ""


## Moves `unit` (inside its FOB) to FOB room `room_id`: calls off any
## mission it hasn't set out on (QRF duty), then puts it on QRF, in
## Mission Briefing or the Med Bay - or rebases it to the hub. Returns ""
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
		RETURN_TO_HUB:
			unit.set_room(MissionBriefingRoom.ID)
			return "" if player.assign_mission(unit, RebaseMission.new(player.hex)) \
				else "%s can't head back to the hub right now" % unit.display_name
	unit.set_room(room_id)
	player.unit_event.emit("%s moved to the FOB's %s" % [unit.display_name, get_room_name(room_id)])
	return ""


## Where `unit` goes when it gets back to (or is stood down at) its FOB:
## the Med Bay if it's hurt and a Medic there treats it, else the hub's
## ready room (Mission Briefing, or its quarters in a battle group).
func room_for_arriving(unit: Unit) -> String:
	if unit.is_injured() and heals(unit):
		return MedBayRoom.ID
	return player.get_ready_room(unit)


# --- Healing (Medics) --------------------------------------------------------------

## HP a turn each unit being healed at an FOB gets back.
func get_heal_rate() -> int:
	return MedicMission.HEAL_RATE


## Our Builders on Medic duty at `h` (one of our FOBs, or the hub), at their
## post (see MedicMission.is_on_duty()), in unit id order.
func get_medics(h: Vector2i) -> Array[Unit]:
	var result: Array[Unit] = []
	for u in player.units:
		if u.mission is MedicMission and (u.mission as MedicMission).target == h \
				and (u.mission as MedicMission).is_on_duty():
			result.append(u)
	return result


## How many units the FOB at `h` heals at once: one per Medic there.
func get_heal_slots(h: Vector2i) -> int:
	return get_medics(h).size()


## Whether the FOB `unit` is based at would heal it while it's inside:
## infantry, while a Medic is there.
func heals(unit: Unit) -> bool:
	return UnitTypeInfo.of(unit.unit_type).heals_at_fobs and unit.base != null \
		and get_heal_slots(unit.base) > 0


## The injured units inside the FOB at `h` it heals, in healing order: the
## first get_heal_slots() are healed (get_heal_rate() HP a turn each), the
## rest wait. Units that
## have arrived since last time join the end of the queue. Like
## Room.get_healing_queue(), with one place.
func get_healing_queue(h: Vector2i) -> Array[Unit]:
	var waiting: Array[Unit] = []
	for u in get_units(h):
		if u.is_inside_fob() and u.is_injured() and heals(u) \
				and (u.room_id == MedBayRoom.ID or u.mission is QrfMission):
			waiting.append(u)
	var order: Array[int] = []
	for unit_id: int in healing_order.get(h, []):
		if waiting.any(func(u: Unit) -> bool: return u.id == unit_id):
			order.append(unit_id)
	for u in waiting:
		if not u.id in order:
			order.append(u.id)
	if order.is_empty():
		healing_order.erase(h)
	else:
		healing_order[h] = order
	var queue: Array[Unit] = []
	for unit_id in order:
		queue.append(player.get_unit(unit_id))
	return queue


## Moves `unit` (inside one of our FOBs) to `index` (0 = first) in its FOB's
## healing queue. Returns "" if it moved, otherwise why not.
func move_in_healing_queue(unit: Unit, index: int) -> String:
	var queue := get_healing_queue(unit.hex)
	if not unit in queue:
		return "%s isn't waiting to heal at the FOB" % unit.display_name
	var order: Array = healing_order[unit.hex]
	order.erase(unit.id)
	order.insert(clampi(index, 0, order.size()), unit.id)
	return ""


## E.g. "Healing - HP 4/10 (+1 a turn)" or "Waiting to heal - 1st in line"
## for a unit in its FOB's healing queue; "" if it isn't in one.
func get_healing_text(unit: Unit) -> String:
	if not unit.is_inside_fob():
		return ""
	var position := get_healing_queue(unit.hex).find(unit)
	if position < 0:
		return ""
	var slots := get_heal_slots(unit.hex)
	if position < slots:
		return "Healing - HP %d/%d (+%d a turn)" % [unit.health, unit.max_health, get_heal_rate()]
	return "Waiting to heal - %s in line" % Words.ordinal(position - slots + 1)


## "Hub" step: each FOB heals the first get_heal_slots() units in its
## healing queue. Units left in the Med Bay of an FOB with no Medic any
## more go back to Mission Briefing - or, hurt, home to the hub to heal if it
## can (see Unit.return_hex()).
func heal_all() -> void:
	var rate := get_heal_rate()
	for h in get_bases():
		if not is_med_bay_open(h):
			for u in get_units_in_room(h, MedBayRoom.ID):
				u.set_room(player.get_ready_room(u))
				if u.mission == null and u.return_hex() != h:
					player.unit_event.emit("%s: no Medic at the FOB at (%d, %d) - heading to the hub to heal" % [u.display_name, h.x, h.y])
					u.leave_for_home()
			continue
		var queue := get_healing_queue(h)
		for i in mini(get_heal_slots(h), queue.size()):
			var unit := queue[i]
			unit.heal(rate)
			if not unit.is_injured():
				if unit.room_id == MedBayRoom.ID and not unit.mission:
					unit.set_room(player.get_ready_room(unit))  # Healed: on to Mission Briefing.
				player.unit_event.emit("%s has healed at the FOB at (%d, %d)" % [unit.display_name, h.x, h.y])


# --- Saving ------------------------------------------------------------------------

## Our part of the Player's saved data (merged into Player.to_dict()).
func to_dict() -> Dictionary:
	return {
		"fob_healing_order": healing_order.keys().map(func(h: Vector2i) -> Array:
			return [SaveGame.hex_to_data(h), healing_order[h].duplicate()]),
	}


func load_dict(data: Dictionary) -> void:
	healing_order.clear()
	for entry: Array in data["fob_healing_order"]:
		var ids: Array[int] = []
		for unit_id in entry[1]:
			ids.append(int(unit_id))
		healing_order[SaveGame.hex_from_data(entry[0])] = ids

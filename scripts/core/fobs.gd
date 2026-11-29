class_name Fobs
extends RefCounted
## A colony's FOBs (forward operating bases - see FobBuildable), held by its
## Player as Player.fobs: which ones it can base QRF units at, their health
## (kept on each FOB's tile - HexTile.structure_health), damage and repair,
## and healing hurt infantry inside them (Field Medicine).

var player: Player
## How many FOBs this colony has ever built (each costs more - see
## FobBuildable.cost_after()). Part of the saved game.
var built := 0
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

## The health of our FOB at `h` (FobBuildable.MAX_HEALTH unless damaged).
func get_health(h: Vector2i) -> int:
	return player.map.get_tile(h).structure_health


## `attacker` demolished or bombed part of our FOB at `h`: 1 health off. At
## 0 it's destroyed like anything else demolished - flattened to Rubble -
## and any units inside come out (see check_bases()). Returns the health left.
func damage(h: Vector2i, attacker: Player) -> int:
	var health := get_health(h) - 1
	if health > 0:
		player.map.get_tile(h).structure_health = health
		player.map.mark_dirty(h)
		player.unit_event.emit("Our FOB at (%d, %d) was damaged by the %s: %d/%d health left" % [
			h.x, h.y, Faction.get_display_name(attacker.id).to_lower() if attacker else "enemy", health, FobBuildable.MAX_HEALTH])
		return health
	DemolitionBuildable.flatten(player.map, h, attacker.id if attacker else Faction.NONE)
	return 0


## A Builder repaired our FOB at `h` (see RepairMission): 1 health back.
func repair(h: Vector2i) -> void:
	var tile := player.map.get_tile(h)
	tile.structure_health = mini(tile.structure_health + 1, FobBuildable.MAX_HEALTH)
	player.map.mark_dirty(h)


# --- Healing (Field Medicine) ------------------------------------------------------

## HP a turn each FOB heals one injured unit inside it (0 until a tech like
## Field Medicine is researched).
func get_heal_rate() -> int:
	var rate := 0
	for tech in player.get_researched_techs():
		rate += tech.fob_heal_rate
	return rate


## Whether an FOB of ours would heal `unit` while it's inside: infantry,
## once we can heal at FOBs at all.
func heals(unit: Unit) -> bool:
	return UnitTypeInfo.of(unit.unit_type).heals_at_fobs and get_heal_rate() > 0


## The injured units inside the FOB at `h` it heals, in healing order: the
## first is healed (get_heal_rate() HP a turn), the rest wait. Units that
## have arrived since last time join the end of the queue. Like
## Room.get_healing_queue(), with one place.
func get_healing_queue(h: Vector2i) -> Array[Unit]:
	var waiting: Array[Unit] = []
	for u in get_units(h):
		if u.is_inside_fob() and u.is_injured() and heals(u):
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
	if position == 0:
		return "Healing - HP %d/%d (+%d a turn)" % [unit.health, unit.max_health, get_heal_rate()]
	return "Waiting to heal - %s in line" % Words.ordinal(position)


## "Hub" step: each FOB heals the first unit in its healing queue.
func heal_all() -> void:
	var rate := get_heal_rate()
	if rate <= 0:
		return
	for h in get_bases():
		var queue := get_healing_queue(h)
		if queue.is_empty():
			continue
		var unit := queue[0]
		unit.heal(rate)
		if not unit.is_injured():
			player.unit_event.emit("%s has healed at the FOB at (%d, %d)" % [unit.display_name, h.x, h.y])


# --- Saving ------------------------------------------------------------------------

## Our part of the Player's saved data (merged into Player.to_dict()).
func to_dict() -> Dictionary:
	return {
		"fobs_built": built,
		"fob_healing_order": healing_order.keys().map(func(h: Vector2i) -> Array:
			return [SaveGame.hex_to_data(h), healing_order[h].duplicate()]),
	}


func load_dict(data: Dictionary) -> void:
	built = int(data["fobs_built"])
	healing_order.clear()
	for entry: Array in data["fob_healing_order"]:
		var ids: Array[int] = []
		for unit_id in entry[1]:
			ids.append(int(unit_id))
		healing_order[SaveGame.hex_from_data(entry[0])] = ids

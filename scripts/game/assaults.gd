class_name Assaults
extends RefCounted
## Storming FOBs and Supply Depots (see CaptureMission.is_stormed()), once a
## turn after the work step (see TurnManager).
##
## When a colony's Infantry have waited CaptureMission.CAPTURE_TURNS turns
## next to an enemy FOB or depot (CaptureMission.is_ready_to_storm()), every
## one of that colony's Infantry next to it goes in - whatever they were
## doing - and fights everyone defending it:
##   - an FOB: every unit inside (Fobs.get_units_inside()), Medics too -
##     but not armour: it can't fight in there (it shelters inside; if the
##     FOB falls it breaks and heads home to the hub);
##   - a depot (nobody can be inside one): the owner's units, not armour,
##     standing next to it.
## The defenders are unbreakable (see Combat.resolve_assault()). If the
## attackers win - or there was nobody to fight - the structure is theirs
## (keeping its health), and the capture missions are done. There's always
## a winner: if not, every attacker died or broke (or withdrew), and it's
## held.
##
## Each assault comes back as a report for the replay (BattleView), with
## "kind": "assault".


## Fights this turn's assaults on `map`. Returns their reports, in a fixed
## order (the same on every computer).
static func resolve(map: HexMap, turn: int) -> Array[Dictionary]:
	var reports: Array[Dictionary] = []
	# target -> faction -> [capture missions ready to storm it]
	var ready := {}
	var factions: Array = map.players.keys()
	factions.sort()
	for faction: int in factions:
		var player: Player = map.players[faction]
		for u in player.units:
			if u.mission is CaptureMission and (u.mission as CaptureMission).is_ready_to_storm():
				var target: Vector2i = (u.mission as CaptureMission).target
				if not ready.has(target):
					ready[target] = {}
				if not ready[target].has(faction):
					ready[target][faction] = []
				ready[target][faction].append(u.mission)
	var targets: Array = ready.keys()
	targets.sort_custom(Hex.less)
	for target: Vector2i in targets:
		var stormers: Array = ready[target].keys()
		stormers.sort()
		for faction: int in stormers:
			var report := _storm(map, target, map.players[faction], ready[target][faction], turn)
			if not report.is_empty():
				reports.append(report)
	return reports


## `player`'s Infantry storm `target` (`missions`: their capture missions
## ready to go in). Returns the report, or {} if it didn't happen (taken by
## someone else first this turn, say).
static func _storm(map: HexMap, target: Vector2i, player: Player, missions: Array, turn: int) -> Dictionary:
	var tile := map.get_tile(target)
	if tile == null or not CaptureMission.is_stormed(tile.structure) or tile.structure_owner == player.id \
			or map.are_allied(tile.structure_owner, player.id):
		return {}
	var owner: Player = map.players.get(tile.structure_owner)
	var attackers := get_attackers(map, target, player)
	if attackers.is_empty():
		return {}
	var defenders: Array[Unit] = []
	var sheltering: Array[Unit] = []  # Armour inside: out of the fight.
	if owner:
		defenders = get_defenders(map, target, owner)
		if tile.structure == Structure.Type.FOB:
			sheltering = owner.fobs.get_units_inside(target).filter(func(u: Unit) -> bool: return not u in defenders)
	var what: String = (missions[0] as CaptureMission).get_what()
	var bystanders := get_bystanders(map, target, attackers, defenders)
	var report := Combat.resolve_assault(map, target, attackers, defenders, what, turn)
	# Everyone else standing round it watches (only seen from outside, at the
	# start of the replay).
	report["units"].merge(Combat.describe_units(bystanders))
	report["bystanders"] = bystanders.map(func(u: Unit) -> int: return u.id)
	report["units"].merge(Combat.describe_units(sheltering))
	report["sheltering"] = sheltering.map(func(u: Unit) -> int: return u.id)
	if report["won"]:
		map.set_structure(target, tile.structure, player.id)  # Keeps its health.
		# Armour that sheltered inside breaks and heads home to the hub (the
		# FOB's gone, so the base is too - see Fobs.check_bases()).
		for u in sheltering:
			if u.state == Unit.State.ON_MISSION:
				u.break_off()
		if not sheltering.is_empty():
			report["message"] += ". Broke and headed home: " + ", ".join(sheltering.map(
				func(u: Unit) -> String: return "%s (%s)" % [u.display_name, u.player.get_display_name()]))
		for m: CaptureMission in missions:
			if m.unit and m.unit.mission == m:
				m.complete()
				m.unit.check_mission_end()
	return report


## `player`'s Infantry (infantry-type units that fight) next to `target`,
## out on the map - they all go in.
static func get_attackers(map: HexMap, target: Vector2i, player: Player) -> Array[Unit]:
	var result: Array[Unit] = []
	for u in player.units:
		if u.unit_type != Unit.UnitType.INFANTRY or not u.fights or not u.is_in_world() or u.health <= 0:
			continue
		if u.is_inside_fob() or Hex.distance(u.hex, target) != 1 or map.get_player_at(u.hex) != null:
			continue
		result.append(u)
	return result


## Units out on the map next to `target` that aren't in the assault
## (`attackers`, `defenders`) - armour, say - for the replay.
static func get_bystanders(map: HexMap, target: Vector2i, attackers: Array[Unit], defenders: Array[Unit]) -> Array[Unit]:
	var result: Array[Unit] = []
	for u in map.get_units_in_world():
		if u in attackers or u in defenders or u.health <= 0 or u.is_inside_fob() or not u.fights:
			continue
		if Hex.distance(u.hex, target) == 1 and map.get_player_at(u.hex) == null:
			result.append(u)
	result.sort_custom(func(a: Unit, b: Unit) -> bool: return a.id < b.id)
	return result


## Who defends `owner`'s FOB or depot at `target` (see the top of this file).
static func get_defenders(map: HexMap, target: Vector2i, owner: Player) -> Array[Unit]:
	var tile := map.get_tile(target)
	if tile.structure == Structure.Type.FOB:
		return owner.fobs.get_units_inside(target).filter(
			func(u: Unit) -> bool: return u.unit_type != Unit.UnitType.ARMOUR)
	var result: Array[Unit] = []
	for u in owner.units:
		if not u.fights or not u.is_in_world() or u.health <= 0 or u.flies or u.is_inside_fob() \
				or u.unit_type == Unit.UnitType.ARMOUR:
			continue
		if Hex.distance(u.hex, target) <= 1 and map.get_player_at(u.hex) == null:
			result.append(u)
	return result

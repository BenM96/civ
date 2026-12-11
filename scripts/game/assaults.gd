class_name Assaults
extends RefCounted
## Storming besieged hubs, FOBs and Supply Depots (see SiegeMission), once a
## turn after the work step (see TurnManager).
##
## Once a besieged target's health is down to 0 (SiegeMission.is_ready_to_storm()),
## every one of the besieging colony's Infantry next to it goes in -
## whatever they were doing - and fights everyone inside: in an FOB or
## depot, Fobs.get_units_inside() (QRF, Mission Briefing, the Guard Room,
## the Med Bay and Medics); in a hub, everyone home in it. Not armour or
## aircraft, which can't fight in there (they shelter inside; if it falls,
## armour in an FOB breaks and heads home to the hub). The defenders are
## unbreakable (see Combat.resolve_assault()).
##
## If the attackers win - or there was nobody to fight:
##   - an FOB or depot is theirs, at 1 health (TAKEN_HEALTH);
##   - a hub falls: its colony is knocked out (Player.hub_taken - see
##     TurnManager) and the hub becomes the attacker's FOB, at 1 health.
## Either way the besiegers' Siege missions are done and they rebase into it
## (walking in from next door). There's always a winner: if not, every
## attacker died or broke (or withdrew), and it's held - still at 0 health,
## so the next besiegers storm it as soon as they're in place.
##
## Each assault comes back as a report for the replay (BattleView), with
## "kind": "assault".

## The health of a base just taken by storm.
const TAKEN_HEALTH := 1


## Fights this turn's assaults on `map`. Returns their reports, in a fixed
## order (the same on every computer).
static func resolve(map: HexMap, turn: int) -> Array[Dictionary]:
	var reports: Array[Dictionary] = []
	# target -> faction -> [siege missions ready to storm it]
	var ready := {}
	var factions: Array = map.players.keys()
	factions.sort()
	for faction: int in factions:
		var player: Player = map.players[faction]
		for u in player.units:
			if u.mission is SiegeMission and (u.mission as SiegeMission).is_ready_to_storm():
				var target: Vector2i = (u.mission as SiegeMission).target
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


## `player`'s Infantry storm `target` (`missions`: their siege missions
## ready to go in). Returns the report, or {} if it didn't happen (taken by
## someone else first this turn, say).
static func _storm(map: HexMap, target: Vector2i, player: Player, missions: Array, turn: int) -> Dictionary:
	if SiegeMission.get_target_refusal(map, target, player.id) != "":
		return {}
	var hub := map.get_player_at(target)
	var tile := map.get_tile(target)
	var owner: Player = hub if hub else map.players.get(tile.structure_owner)
	var attackers := get_attackers(map, target, player)
	if attackers.is_empty():
		return {}
	var defenders: Array[Unit] = []
	var sheltering: Array[Unit] = []  # Armour and aircraft inside: out of the fight.
	if owner:
		var inside := get_inside(map, target, owner)
		defenders = inside.filter(_fights_inside)
		sheltering = inside.filter(func(u: Unit) -> bool: return not u in defenders and not u is BattleGroupUnit)
	var what: String = (missions[0] as SiegeMission).get_what()
	var bystanders := get_bystanders(map, target, attackers, defenders)
	var report := Combat.resolve_assault(map, target, attackers, defenders, what, turn)
	# Everyone else standing round it watches (only seen from outside, at the
	# start of the replay).
	report["units"].merge(Combat.describe_units(bystanders))
	report["bystanders"] = bystanders.map(func(u: Unit) -> int: return u.id)
	report["units"].merge(Combat.describe_units(sheltering))
	report["sheltering"] = sheltering.map(func(u: Unit) -> int: return u.id)
	if report["won"]:
		map.show_as_before(target)  # The map shows it taken once the replay has played.
		if hub:
			_take_hub(map, hub, player)
		else:
			map.set_structure(target, tile.structure, player.id)
			# Armour that sheltered inside breaks and heads home to the hub (the
			# FOB's gone, so the base is too - see Fobs.check_bases()).
			for u in sheltering:
				if u.state == Unit.State.ON_MISSION:
					u.break_off()
			if not sheltering.is_empty():
				report["message"] += ". Broke and headed home: " + ", ".join(sheltering.map(
					func(u: Unit) -> String: return "%s (%s)" % [u.display_name, u.player.get_display_name()]))
		tile.structure_health = TAKEN_HEALTH
		map.mark_dirty(target)
		_move_in(player, target, missions)
	return report


## `player`'s besiegers stormed `hub`: the colony is knocked out (the turn's
## elimination step collapses it - see Player.is_wiped_out()) and its hub
## becomes `player`'s FOB.
static func _take_hub(map: HexMap, hub: Player, player: Player) -> void:
	hub.hub_taken = true
	hub.last_attacker = player
	if not Terrain.is_foundation(map.get_tile(hub.hex).terrain):
		map.set_terrain(hub.hex, Terrain.Type.FOUNDATION)
	map.set_structure(hub.hex, Structure.Type.FOB, player.id)
	# The hub stays drawn until the colony collapses, after the replay (see
	# Player.collapse(), Game._on_colonies_eliminated()).


## The siege is won: every besieger's mission is done, and it's based at
## `target` from now on (it walks in from next door). Battle groups that
## besieged it move their base there too. Nobody is based at a Supply Depot
## (see RebaseMission), so after taking one they go home. Armour besieging
## it with them took no part in the assault: its siege is over and it goes
## home to its own base, without moving in.
static func _move_in(player: Player, target: Vector2i, missions: Array) -> void:
	var depot := player.map.get_tile(target).structure == Structure.Type.SUPPLY_DEPOT
	var all := missions.duplicate()
	for u in player.units:
		if u.mission is SiegeMission and (u.mission as SiegeMission).target == target \
				and (u.mission as SiegeMission).is_besieging() and not u.mission in all:
			all.append(u.mission)
	for m: SiegeMission in all:
		var u := m.unit
		if u == null or u.mission != m:
			continue
		if not depot and m in missions:  # The stormers move in; armour doesn't.
			u.base = target
			var group := player.battle_groups.get_group_of(u)
			if group:
				group.base = target
		m.complete()
		u.check_mission_end()


## Who's inside `owner`'s base or hub at `target`.
static func get_inside(map: HexMap, target: Vector2i, owner: Player) -> Array[Unit]:
	if map.get_player_at(target) == owner:
		return owner.units.filter(func(u: Unit) -> bool: return u.is_in_hub() and u.health > 0)
	return owner.fobs.get_units_inside(target)


## Whether `u` (inside a base being stormed) fights the assault: not armour,
## nor aircraft, nor a battle group's star.
static func _fights_inside(u: Unit) -> bool:
	return u.unit_type != Unit.UnitType.ARMOUR and u.unit_type != Unit.UnitType.AIR and u.fights \
		and not u is BattleGroupUnit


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

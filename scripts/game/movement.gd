class_name Movement
extends RefCounted
## The movement phase: moves every unit from every colony at the same time,
## working out where battles break out, then passes those battles to Combat.
##
## Movement is split into ticks, one per movement point (3 for every unit at
## the moment). A step lands on the tick given by Unit.get_next_step_tick():
## foundation steps land one tick apart, an open-ground step lands on tick 3. All
## units whose step lands on the same tick move together, and a unit counts
## as standing on its old tile until its step lands.
##
## A battle breaks out when units of opposing colonies (Miners, Builders and Infantry
## alike) either:
##   - start the turn on the same tile (e.g. survivors of last turn's
##     battle, or a QRF and the enemy it caught): that tile is a battle
##     hex before anyone moves, so they fight again rather than walk away, or
##   - end up on the same tile (one walks onto the other, or both arrive at
##     once): that tile becomes a battle hex, or
##   - try to pass through each other, swapping tiles on the same tick:
##     neither gets across, and both tiles become battle hexes.
## Friendly units, and allies (colonies on the same team - Player.team), never
## start a battle.
##
## Every unit on a battle hex stops there for the rest of the turn, and so
## does any unit that steps onto one later in the turn (it joins the
## battle). Everyone else carries on moving.
##
## Quick reaction forces (QrfMission) don't move with everyone else: once
## all other units have finished, they choose where to go from where the
## enemies ended up and get a movement phase of their own (same ticks, same
## battle rules). Their move is also shown after everyone else's.
##
## Aircraft go first, before anyone on the ground moves. First those flying
## out on a mission (a sortie or carpet bombing - Mission.MovePhase.AIR):
## each jumps straight to its target tile, so it catches whoever is there at
## the start of the turn. Enemies on the tile it lands on make it a battle
## hex (and they stay to fight), and the battle takes in the tiles around it
## as usual; enemies walking onto it later in the turn join in. Then
## interceptors (InterceptMission): each colony sends its standby
## interceptors at the enemy aircraft now in its territory (see
## _plan_intercepts()), and they land the same way. Their flights are shown
## first, in that order, then everyone else's moves.
##
## Battle groups move as one: before each ground phase's ticks, everyone
## with a group's star takes its lead's route, cut to the slowest one's
## reach (see _keep_groups_together()); the star and its escorts move in
## the lead's phase.
##
## Aircraft fly home after combat, in the air return phase
## (return_aircraft(), run by TurnManager).
##
## Battles that share a hex (e.g. several border clashes around one tile)
## are merged into one. What's passed to Combat is the list of battles, each
## an array of hexes - plain JSON-safe data:
##
##   [ [[3, 4], [4, 4]],   # a battle across two hexes
##     [[9, 2]] ]          # a battle on one hex
##
## Hexes within a battle, and the battles themselves, are sorted so every
## computer resolves them in the same order.


## Runs the movement phase: moves every unit, then has Combat fight the
## battles that broke out. Returns a report of each battle (see Combat).
static func run(map: HexMap, turn: int) -> Array[Dictionary]:
	return Combat.resolve(map, _move_units(map), turn)


## Moves every unit, in four phases (see Mission.get_move_phase()): first
## aircraft fly straight to their targets; then interceptors go after enemy
## aircraft; then everyone else moves together, tick by tick; then the QRF
## picks where to go from where everyone ended up, and moves the same way.
## Each phase is shown after the one before. Returns the battles, as
## described above.
static func _move_units(map: HexMap) -> Array:
	var units := map.get_units_in_world()
	var normal: Array[Unit] = []
	var late: Array[Unit] = []
	var air: Array[Unit] = []
	var interceptors: Array[Unit] = []
	for u in units:
		var phase := u.mission.get_move_phase() if u.mission else Mission.MovePhase.NORMAL
		match phase:
			Mission.MovePhase.REACTION:
				late.append(u)
			Mission.MovePhase.AIR:
				air.append(u)
			Mission.MovePhase.INTERCEPT:
				interceptors.append(u)
			_:
				normal.append(u)
	# Each battle as it broke out: an Array of Vector2i. Merged at the end.
	var outbreaks: Array = []
	# Every hex in any battle -> true.
	var battle_hexes := {}
	# Units that start the turn on a tile with enemies fight there.
	for h in _find_meetings(map):
		_add_battle([h], outbreaks, battle_hexes)
	for u in units:
		if battle_hexes.has(u.hex):
			u.engage()
	for u in air:
		u.mission.fly()
	_land(map, outbreaks, battle_hexes)
	var intercept_delay := _anim_end(air, 0.0)
	_plan_intercepts(map, interceptors)
	_land(map, outbreaks, battle_hexes)
	var normal_delay := _anim_end(interceptors, intercept_delay)
	_keep_groups_together(normal)
	_run_ticks(map, normal, outbreaks, battle_hexes)
	var late_delay := _anim_end(normal, normal_delay)
	# Battle groups' stars pick first: their units go where they chose.
	for u in late:
		if u is BattleGroupUnit:
			u.mission.react()
	for u in late:
		if not u is BattleGroupUnit:
			u.mission.react()
	_keep_groups_together(late)
	_run_ticks(map, late, outbreaks, battle_hexes)
	for u in air:
		u.play_movement()  # Aircraft are shown first.
	for u in interceptors:
		u.play_movement(intercept_delay)
	for u in normal:
		u.play_movement(normal_delay)
	for u in late:
		u.play_movement(late_delay)  # Shown moving after everyone else.
	return _merge(outbreaks)


## When the moves of `units` will have finished playing, if they start
## `delay` seconds in (at least `delay`).
static func _anim_end(units: Array[Unit], delay: float) -> float:
	var end := delay
	for u in units:
		end = maxf(end, delay + u.get_movement_anim_time())
	return end


## Each colony sends its interceptors on standby at the enemy aircraft in
## its territory (on one of its structures, or on or next to its hub): the
## nearest to its hub first, as many as it takes to have one more of our aircraft
## there than the enemy has (counting ours already there), then the next;
## the rest stay on standby in reserve.
## Interceptors go Fighters first, then Choppers, then Fighter Bombers
## (see _intercept_rank()), each lot in unit id order. Every colony decides from the same
## picture before anyone launches, so the order colonies are handled in
## doesn't matter.
static func _plan_intercepts(map: HexMap, interceptors: Array[Unit]) -> void:
	# Player -> [Unit] on standby.
	var ready := {}
	for u in interceptors:
		if (u.mission as InterceptMission).is_standing_by():
			if not ready.has(u.player):
				ready[u.player] = []
			ready[u.player].append(u)
	if ready.is_empty():
		return
	var aircraft: Array[Unit] = []
	for u in map.get_units_in_world():
		if u.flies and u.hex != u.player.hex:
			aircraft.append(u)
	var launches: Array = []  # [Unit, Vector2i]
	for colony: Player in ready:
		var waiting: Array = ready[colony]
		waiting.sort_custom(func(a: Unit, b: Unit) -> bool:
			var ra := _intercept_rank(a)
			var rb := _intercept_rank(b)
			return ra < rb or (ra == rb and a.id < b.id))
		for h in _intruder_hexes(map, colony, aircraft):
			var enemies := 0
			var ours := 0
			for u in aircraft:
				if u.hex == h:
					if colony.is_ally(u.player):  # Allies count as ours.
						ours += 1
					else:
						enemies += 1
			while ours < enemies + 1 and not waiting.is_empty():  # One more than theirs; the rest stay in reserve.
				launches.append([waiting.pop_front(), h])
				ours += 1
	for launch: Array in launches:
		(launch[0].mission as InterceptMission).launch(launch[1])


## Which interceptors go up first: Fighters (0), Choppers (1), Fighter
## Bombers (2), anything else last.
static func _intercept_rank(u: Unit) -> int:
	if u is Fighter:
		return 0
	if u is Chopper:
		return 1
	if u is FighterBomber:
		return 2
	return 3


## The tiles in `colony`'s territory (one of its structures, its hub, or next to its
## hub) with enemy aircraft from `aircraft` on them, nearest its hub first.
static func _intruder_hexes(map: HexMap, colony: Player, aircraft: Array[Unit]) -> Array[Vector2i]:
	var hexes: Array[Vector2i] = []
	for u in aircraft:
		if colony.is_ally(u.player) or u.hex in hexes:
			continue
		var tile := map.get_tile(u.hex)
		var on_ours := tile != null and tile.structure != Structure.Type.NONE and tile.structure_owner == colony.id
		if on_ours or Hex.distance(u.hex, colony.hex) <= 1:
			hexes.append(u.hex)
	hexes.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		var da := Hex.distance(a, colony.hex)
		var db := Hex.distance(b, colony.hex)
		return da < db or (da == db and Hex.less(a, b)))
	return hexes


## The air return phase, after combat: every aircraft out on the map ends
## its trip (a Carpet Bomb drops its bombs) and flies home - shown once its
## flight out has played (see Unit.return_from_air()).
static func return_aircraft(map: HexMap) -> void:
	for u in map.get_units_in_world():
		if u.flies:
			u.return_from_air()
			u.play_movement()


## Aircraft have just landed on their targets: enemies where they landed
## start battles.
static func _land(map: HexMap, outbreaks: Array, battle_hexes: Dictionary) -> void:
	for h in _find_meetings(map):
		if not battle_hexes.has(h):
			_add_battle([h], outbreaks, battle_hexes)
	for u in map.get_units_in_world():
		if battle_hexes.has(u.hex):
			u.engage()


## Battle groups move as one: every unit of a group out on the map that's on
## its lead's tile (see BattleGroupUnit.get_group_lead()) - its star, its
## units on the mission and its escorts - takes the lead's route this turn,
## cut short to as far as the slowest of them can walk, so they all end the
## turn on one tile - on the way home too, with the star leading. Units that
## have broken off or finished (while the group carries on), are going
## somewhere else, or are still on a mission of their own (joining it) go
## their own way; one that's fallen
## behind catches up at the group's destination. `units` are the units
## moving in this phase, with their routes already planned.
static func _keep_groups_together(units: Array[Unit]) -> void:
	var moving := {}
	for u in units:
		moving[u] = true
	for u in units:
		if not u is BattleGroupUnit:
			continue
		var star := u as BattleGroupUnit
		var lead := star.get_group_lead()
		if lead == null or not moving.has(lead) or lead.engaged or not lead.is_in_world():
			continue
		if _is_besieging(lead):
			continue  # Each besieger goes to its own post round the target.
		var together: Array[Unit] = [lead]
		if star != lead and star.hex == lead.hex:
			together.append(star)
		for m in star.player.battle_groups.get_members(star):
			if m == lead or not moving.has(m) or m.hex != lead.hex or m.engaged or m.joining_group or _is_besieging(m):
				continue
			if m.state == lead.state and (m.state != Unit.State.RETURNING or m.return_hex() == lead.return_hex()):
				together.append(m)  # Out on the mission with it, or heading home to the same place.
		var path := lead.get_remaining_path()
		var steps := path.size()
		for m in together:
			if m != star:  # The star never holds them up.
				steps = mini(steps, m.count_reachable_steps(path))
		for m in together:
			m.set_path(path, steps)  # The whole route, but only as far as the slowest gets.


## Whether `u` is at work on a siege (see SiegeMission): it keeps to its own
## post, not its group's route.
static func _is_besieging(u: Unit) -> bool:
	return u.mission is SiegeMission and (u.mission as SiegeMission).phase == Mission.Phase.WORKING


## Moves `units`, tick by tick, adding any battles that break out.
static func _run_ticks(map: HexMap, units: Array[Unit], outbreaks: Array, battle_hexes: Dictionary) -> void:
	var ticks := 0
	for u in units:
		ticks = maxi(ticks, u.get_max_movement())
	for tick in range(1, ticks + 1):
		var movers: Array[Unit] = []
		for u in units:
			if u.get_next_step_tick() == tick:
				movers.append(u)
		for crossing in _find_crossings(map, movers):
			_add_battle(crossing, outbreaks, battle_hexes)
		for u in movers:
			if not battle_hexes.has(u.hex):  # Caught in a battle: stays put.
				u.take_step()
		for h in _find_meetings(map):
			if not battle_hexes.has(h):
				_add_battle([h], outbreaks, battle_hexes)
		# Everyone on a battle hex - there from the start, just arrived or
		# just walked in - stops there.
		for u in map.get_units_in_world():
			if battle_hexes.has(u.hex):
				u.engage()


static func _add_battle(hexes: Array, outbreaks: Array, battle_hexes: Dictionary) -> void:
	outbreaks.append(hexes)
	for h in hexes:
		battle_hexes[h] = true


## Pairs of tiles that opposing units are about to swap this tick, each as
## [Vector2i, Vector2i].
static func _find_crossings(map: HexMap, movers: Array[Unit]) -> Array:
	# (from, to) -> {faction -> true} of the units stepping that way.
	var crossing := {}
	for u in movers:
		if not u.fights:
			continue
		var key := _edge(u.hex, u.get_next_step_hex())
		if not crossing.has(key):
			crossing[key] = {}
		crossing[key][u.player.id] = true
	var result := []
	var done := {}
	for key: Vector4i in crossing:
		var reverse := Vector4i(key.z, key.w, key.x, key.y)
		if done.has(key) or not crossing.has(reverse):
			continue
		done[key] = true
		done[reverse] = true
		if _opposed(map, crossing[key], crossing[reverse]):
			result.append([Vector2i(key.x, key.y), Vector2i(key.z, key.w)])
	return result


## True if some faction in `a` is an enemy of some faction in `b` (friendly
## or allied units passing each other don't fight - see Player.team).
static func _opposed(map: HexMap, a: Dictionary, b: Dictionary) -> bool:
	for fa in a:
		for fb in b:
			if not map.are_allied(fa, fb):
				return true
	return false


## Tiles holding units of colonies that are enemies (allies sharing a tile
## don't fight - see Player.team).
static func _find_meetings(map: HexMap) -> Array[Vector2i]:
	# hex -> {faction -> true}
	var factions_at := {}
	for u in map.get_units_in_world():
		if not u.fights:
			continue  # A Battle Group unit never starts a battle.
		if not factions_at.has(u.hex):
			factions_at[u.hex] = {}
		factions_at[u.hex][u.player.id] = true
	var result: Array[Vector2i] = []
	for h: Vector2i in factions_at:
		if factions_at[h].size() >= 2 and _opposed(map, factions_at[h], factions_at[h]):
			result.append(h)
	return result


## Merges battles that share a hex into one, and converts them to sorted,
## JSON-safe data: [[[x, y], ...], ...].
static func _merge(outbreaks: Array) -> Array:
	# Union-find over hexes: hex -> the hex it's joined to.
	var parent := {}
	for battle: Array in outbreaks:
		for h: Vector2i in battle:
			if not parent.has(h):
				parent[h] = h
		for i in range(1, battle.size()):
			var a := _root(parent, battle[0])
			var b := _root(parent, battle[i])
			if a != b:
				parent[b] = a
	# root -> the hexes in that battle.
	var groups := {}
	for h: Vector2i in parent:
		var r := _root(parent, h)
		if not groups.has(r):
			groups[r] = []
		groups[r].append(h)
	var battles: Array = []
	for r in groups:
		var hexes: Array = groups[r]
		hexes.sort_custom(Hex.less)
		battles.append(hexes)
	battles.sort_custom(func(a: Array, b: Array) -> bool: return Hex.less(a[0], b[0]))
	var result := []
	for hexes: Array in battles:
		var data := []
		for h: Vector2i in hexes:
			data.append(SaveGame.hex_to_data(h))
		result.append(data)
	return result


static func _root(parent: Dictionary, h: Vector2i) -> Vector2i:
	while parent[h] != h:
		h = parent[h]
	return h


static func _edge(from: Vector2i, to: Vector2i) -> Vector4i:
	return Vector4i(from.x, from.y, to.x, to.y)

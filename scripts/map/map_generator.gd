class_name MapGenerator
extends RefCounted
## Makes new maps: the terrain and scattered deposits of a HexMap
## (fill_tiles(), which HexMap.generate() calls - also when loading, to
## rebuild the base map), and a whole new world for a game (create_world()):
## where the hubs go, the deposits around them, the remote Electrum and the
## control points. Everything is seeded from the map's seed, so the same
## seed always makes the same world.

## How far from its colony's hub each control point is placed.
const CONTROL_POINT_MIN_DISTANCE := 5
const CONTROL_POINT_MAX_DISTANCE := 10
## Control points are never closer together than this.
const CONTROL_POINT_SPACING := 4
## Random hub layouts tried per map (see _pick_hub_spots()).
const HUB_LAYOUT_TRIES := 300
## New maps tried before bending the remote-deposit rules (see create_world()).
const WORLD_TRIES := 20
## Every hub has exactly these deposits within START_RADIUS tiles, at the
## START_RINGS distances (see place_start_deposits()).
const START_DEPOSITS := [ResourceDeposit.Type.TITANIUM, ResourceDeposit.Type.TITANIUM,
	ResourceDeposit.Type.SEDIMENT, ResourceDeposit.Type.SEDIMENT,
	ResourceDeposit.Type.BIOMASS, ResourceDeposit.Type.BIOMASS, ResourceDeposit.Type.GOLD]
const START_RINGS := [2, 3, 3, 4, 4, 5, 5]
const START_RADIUS := 5

var map: HexMap
## How many colonies (hubs) the world is for, the player's included.
var colony_count := 5
## Hubs are at least this far apart...
var min_player_distance := 10
## ...and at least this far in from the map's edge.
var min_edge_distance := 5
## Where each colony's hub goes, indexed by faction (player first).
var _hub_spots: Array[Vector2i] = []


func _init(p_map: HexMap) -> void:
	map = p_map


## Fills `map`'s tiles from `seed_value`: terrain from two noise layers,
## chasms cut through it (see _cut_chasms()), and deposits scattered on each
## resource's usual terrain.
static func fill_tiles(map: HexMap, seed_value: int) -> void:
	var elevation := FastNoiseLite.new()
	elevation.seed = seed_value
	elevation.frequency = 0.055
	var dust := FastNoiseLite.new()
	dust.seed = seed_value + 1
	dust.frequency = 0.09

	for row in map.height:
		for col in map.width:
			var h := Hex.offset_to_axial(col, row)
			var p := Hex.to_pixel(h, 1.0)
			var e := elevation.get_noise_2d(p.x, p.y)
			var d := dust.get_noise_2d(p.x, p.y)
			map.tiles[h] = HexTile.new(h, _pick_terrain(e, d))
	_cut_chasms(map, seed_value)

	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value + 2
	_scatter_deposits(map, rng)


## How winding and far apart the chasms are: the frequency of the noise
## whose zero line they follow (lower = longer, straighter, fewer).
const CHASM_FREQUENCY := 0.022
## Chasms are broken where a second noise layer is above this, leaving
## ways round them on foot (higher = fewer, shorter gaps).
const CHASM_GAP_LEVEL := 0.15
const CHASM_GAP_FREQUENCY := 0.12


## Cuts the map's chasms: one tile thick cracks (any of them can be crossed
## with a single bridge) that follow the zero line of a noise layer - long
## and winding, with gaps in places (see CHASM_GAP_LEVEL) so most of the
## land stays joined on foot. About 8% of the map, in short broken stretches.
static func _cut_chasms(map: HexMap, seed_value: int) -> void:
	var crack := FastNoiseLite.new()
	crack.seed = seed_value + 3
	crack.frequency = CHASM_FREQUENCY
	var gap := FastNoiseLite.new()
	gap.seed = seed_value + 4
	gap.frequency = CHASM_GAP_FREQUENCY
	var level := {}
	for h: Vector2i in map.tiles:
		var p := Hex.to_pixel(h, 1.0)
		level[h] = crack.get_noise_2d(p.x, p.y)
	# The tiles just below the zero line: a line one tile thick.
	var chasm := {}
	for h: Vector2i in level:
		if level[h] >= 0.0:
			continue
		var p := Hex.to_pixel(h, 1.0)
		if gap.get_noise_2d(p.x, p.y) > CHASM_GAP_LEVEL:
			continue
		for n in Hex.neighbors(h):
			if level.has(n) and level[n] >= 0.0:
				chasm[h] = true
				break
	_thin_chasms(chasm)
	_join_land(map, chasm)
	for h: Vector2i in chasm:
		map.tiles[h].terrain = Terrain.Type.CHASM


## Makes sure every bit of open ground can be walked to from every other
## without a bridge (belt lines need to get anywhere): while chasms wall off
## some land, opens one chasm tile between a walled-off area and its
## neighbour - the first, in a fixed order, that touches two areas.
static func _join_land(map: HexMap, chasm: Dictionary) -> void:
	while true:
		var area := {}  # hex -> area number
		var count := 0
		var starts: Array = map.tiles.keys()
		starts.sort()
		for start: Vector2i in starts:
			if area.has(start) or chasm.has(start):
				continue
			area[start] = count
			var frontier: Array[Vector2i] = [start]
			while not frontier.is_empty():
				var h: Vector2i = frontier.pop_back()
				for n in Hex.neighbors(h):
					if map.tiles.has(n) and not area.has(n) and not chasm.has(n):
						area[n] = count
						frontier.append(n)
			count += 1
		if count <= 1:
			return
		var opened := false
		var hexes: Array = chasm.keys()
		hexes.sort()
		for h: Vector2i in hexes:
			var touching := {}
			for n in Hex.neighbors(h):
				if area.has(n):
					touching[area[n]] = true
			if touching.size() >= 2:
				chasm.erase(h)
				opened = true
				break
		if not opened:
			return  # Can't happen with one-tile-thick chasms, but never loop forever.


## Thins clumps of chasm (where the line bends, three tiles can touch each
## other) down to one tile thick: drops a tile whose chasm neighbours are
## all side by side (one run round it), 2 to 4 of them - they stay joined
## without it, so no crack is broken. Repeats until nothing changes; tiles
## are taken in a fixed order so the same seed gives the same map.
static func _thin_chasms(chasm: Dictionary) -> void:
	var changed := true
	while changed:
		changed = false
		var hexes: Array = chasm.keys()
		hexes.sort()
		for h: Vector2i in hexes:
			var ring: Array[bool] = []
			for direction in 6:
				ring.append(chasm.has(Hex.neighbor(h, direction)))
			var count := ring.count(true)
			if count < 2 or count > 4:
				continue
			var runs := 0
			for i in 6:
				if ring[i] and not ring[(i + 5) % 6]:
					runs += 1
			if runs == 1:
				chasm.erase(h)
				changed = true


## Makes a fresh world for `colony_count` colonies and returns where each
## colony's hub goes, indexed by faction (player first): a new map with
## the same seven deposits round each hub (see place_start_deposits()), and a
## control point for each. If a
## hub is left without Electrum in reach (see
## ResourceType.max_distance_from_hubs), starts again on a new random map -
## up to WORLD_TRIES times; the last try (or a fixed seed) bends the rules
## so every hub still gets one (see place_remote_deposits()).
func create_world() -> Array[Vector2i]:
	for attempt in WORLD_TRIES:
		_generate_world()
		place_start_deposits(_hub_spots)
		var last_try := attempt == WORLD_TRIES - 1 or map.map_seed != 0
		if place_remote_deposits(_hub_spots, last_try):  # Electrum, far from everyone.
			break
		if map.map_seed != 0:
			break  # A fixed seed would only give the same map again.
		push_warning("Map %d left a hub without Electrum in reach - trying another." % map.last_seed)
	place_control_points(_hub_spots)
	return _hub_spots


## Generates maps until one has room for the player and every rival. If none
## does, keeps the attempt that fitted the most.
func _generate_world() -> void:
	var best_seed := -1
	var best_spots: Array[Vector2i] = []
	for attempt in 20:
		map.generate()
		var spots := _pick_hub_spots(colony_count)
		if spots.size() == colony_count:
			_hub_spots = spots
			return
		if spots.size() > best_spots.size():
			best_spots = spots
			best_seed = map.last_seed
	if best_seed == -1:
		push_error("Couldn't find anywhere to put the player's hub.")
		_hub_spots = [Hex.offset_to_axial(map.width >> 1, map.height >> 1)]
		return
	push_warning("Only found room for %d of %d rivals." % [best_spots.size() - 1, colony_count - 1])
	map.generate(best_seed)
	_hub_spots = best_spots


## Random hub spots for `count` players, indexed by faction, following the
## rules: every hub is at least min_player_distance from every other and
## min_edge_distance in from the map's edge, on open ground, and all on the
## same landmass so everyone can walk to everyone else. Nobody gets a
## special spot - the local player's is as random as the rest.
##
## Tries HUB_LAYOUT_TRIES random orders, each time placing hubs one by one on
## the first spot far enough from those already placed. Returns fewer than
## `count` spots if no layout fitted them all (the best one found). Random
## but repeatable: the same map seed gives the same spots.
func _pick_hub_spots(count: int) -> Array[Vector2i]:
	var candidates := _hub_candidates()
	var rng := RandomNumberGenerator.new()
	rng.seed = map.last_seed + 7
	var best: Array[Vector2i] = []
	for attempt in HUB_LAYOUT_TRIES:
		SeededRandom.shuffle(candidates, rng)
		var placed: Array[Vector2i] = []
		for h in candidates:
			if placed.all(func(other: Vector2i) -> bool: return Hex.distance(h, other) >= min_player_distance):
				placed.append(h)
				if placed.size() == count:
					return placed
		if placed.size() > best.size():
			best = placed
	return best


## Every tile a hub may stand on: passable, with at least 5 passable
## neighbours (room to build out from), at least min_edge_distance from the
## map's edge, and on the biggest landmass - which must cover at least a
## quarter of the map. Empty if there's no such landmass.
func _hub_candidates() -> Array[Vector2i]:
	# Split the passable tiles into landmasses (tiles you can walk between).
	var landmass := {}  # hex -> landmass number
	var sizes: Array[int] = []
	for start in map.tiles:
		if landmass.has(start) or not map.is_passable(start):
			continue
		var number := sizes.size()
		landmass[start] = number
		var frontier: Array[Vector2i] = [start]
		var size := 0
		while not frontier.is_empty():
			var h: Vector2i = frontier.pop_back()
			size += 1
			for n in Hex.neighbors(h):
				if not landmass.has(n) and map.is_passable(n):
					landmass[n] = number
					frontier.append(n)
		sizes.append(size)
	var biggest := -1
	for number in sizes.size():
		if sizes[number] >= map.tiles.size() / 4 and (biggest < 0 or sizes[number] > sizes[biggest]):
			biggest = number
	var result: Array[Vector2i] = []
	if biggest < 0:
		return result
	for h in map.tiles:
		if landmass.get(h, -1) != biggest or _distance_from_edge(h) < min_edge_distance:
			continue
		var open := 0
		for n in Hex.neighbors(h):
			if map.is_passable(n):
				open += 1
		if open >= 5:
			result.append(h)
	result.sort()  # map.tiles order isn't guaranteed; keep picks repeatable.
	return result


## How many tiles lie between `h` and the nearest edge of the map (0 for a
## tile on the edge).
func _distance_from_edge(h: Vector2i) -> int:
	var o := Hex.axial_to_offset(h)
	return mini(mini(o.x, map.width - 1 - o.x), mini(o.y, map.height - 1 - o.y))


# --- Deposits and control points ---------------------------------------------

## The open ground for a tile from its elevation `e` and dust `d` noise
## (chasms are cut afterwards - see _cut_chasms()).
static func _pick_terrain(e: float, d: float) -> Terrain.Type:
	if e > 0.2:
		return Terrain.Type.HIGHLANDS
	if d > 0.18:
		return Terrain.Type.DUNES
	if d < -0.15:
		return Terrain.Type.DUST_PLAINS
	return Terrain.Type.REGOLITH


## Randomly places resource deposits. Each resource only appears on its
## preferred terrain (see scripts/resources/); at most one per tile.
static func _scatter_deposits(map: HexMap, rng: RandomNumberGenerator) -> void:
	var infos := ResourceDeposit.all_infos()
	for h in map.tiles:
		var tile: HexTile = map.tiles[h]
		if not tile.is_passable():
			continue
		for info in infos:
			if info.is_remote() or not info.can_spawn_on(tile.terrain):
				continue
			if rng.randf() < info.spawn_chance * map.deposit_density:
				tile.deposit = ResourceDeposit.new(info.type, h)
				break


## Places the "remote" resources (e.g. Electrum - see
## ResourceType.min_distance_from_hubs): as many deposits as fit on map.tiles
## more than min_distance_from_hubs from every hub and more than min_spacing
## from each other, on their usual terrain, reachable from a hub. If the
## resource has a max_distance_from_hubs, one goes within that of each hub
## first (picking map.tiles that serve as many hubs at once as possible), then
## the rest fill in as before. Tiles are tried in a random order from the
## map's seed, so the same map always gets the same deposits. Returns false
## if some hub was left without a deposit within max_distance_from_hubs.
## With `force`, a hub the rules can't serve gets one anyway, bending them
## (see _fallback_remote_spot()), so no hub is ever left without - and it
## returns true.
func place_remote_deposits(hub_spots: Array[Vector2i], force := false) -> bool:
	var rng := RandomNumberGenerator.new()
	rng.seed = map.last_seed + 5
	var all_served := true
	for info in ResourceDeposit.all_infos():
		if not info.is_remote():
			continue
		var candidates: Array[Vector2i] = []
		for h in map.tiles:
			var tile: HexTile = map.tiles[h]
			if tile.is_passable() and tile.deposit == null and info.can_spawn_on(tile.terrain) \
					and _farther_than(h, hub_spots, info.min_distance_from_hubs):
				candidates.append(h)
		SeededRandom.shuffle(candidates, rng)
		var mine: Array[Vector2i] = []
		if info.max_distance_from_hubs > 0:
			for spot in hub_spots:
				if not _farther_than(spot, mine, info.max_distance_from_hubs):
					continue  # A deposit placed for an earlier hub serves this one too.
				var h := _best_remote_spot(spot, candidates, mine, hub_spots, info)
				if h == Vector2i(-9999, -9999) and force:
					h = _fallback_remote_spot(spot, hub_spots, info)
				if h == Vector2i(-9999, -9999):
					push_warning("No %s deposit fits within %d map.tiles of the hub at %s"
						% [info.display_name, info.max_distance_from_hubs, spot])
					all_served = false
					continue
				map.tiles[h].deposit = ResourceDeposit.new(info.type, h)
				mine.append(h)
		for h in candidates:
			if not _farther_than(h, mine, info.min_spacing):
				continue
			if not hub_spots.any(func(spot: Vector2i) -> bool: return not map.find_path(spot, h).is_empty()):
				continue
			map.tiles[h].deposit = ResourceDeposit.new(info.type, h)
			mine.append(h)
		if mine.is_empty():
			push_warning("No room for any %s deposit on this map" % info.display_name)
	map.redraw_all()
	return all_served


## For place_remote_deposits(): the candidate tile within
## info.max_distance_from_hubs of `spot`, far enough from `placed` and
## reachable from `spot`, that's also within reach of the most other hubs
## not yet served. Ties go to the earliest in `candidates` (already
## shuffled). Vector2i(-9999, -9999) if none fits.
func _best_remote_spot(spot: Vector2i, candidates: Array[Vector2i], placed: Array[Vector2i],
		hub_spots: Array[Vector2i], info: ResourceType) -> Vector2i:
	var unserved := hub_spots.filter(func(other: Vector2i) -> bool:
		return _farther_than(other, placed, info.max_distance_from_hubs))
	var scored: Array = []  # [hubs served, index in candidates, hex]
	for i in candidates.size():
		var h := candidates[i]
		if Hex.distance(h, spot) > info.max_distance_from_hubs or not _farther_than(h, placed, info.min_spacing):
			continue
		var served := unserved.filter(func(other: Vector2i) -> bool:
			return Hex.distance(h, other) <= info.max_distance_from_hubs).size()
		scored.append([served, i, h])
	scored.sort_custom(func(a: Array, b: Array) -> bool:
		return a[0] > b[0] or (a[0] == b[0] and a[1] < b[1]))
	for entry: Array in scored:
		if not map.find_path(spot, entry[2]).is_empty():
			return entry[2]
	return Vector2i(-9999, -9999)


## For place_remote_deposits(force): somewhere for a deposit when no tile
## meets every rule - the passable, empty tile within
## info.max_distance_from_hubs of `spot` and reachable from it that's
## furthest from every hub, preferring the resource's usual terrain (the
## spacing between deposits is ignored). Vector2i(-9999, -9999) if there's
## no such tile at all.
func _fallback_remote_spot(spot: Vector2i, hub_spots: Array[Vector2i], info: ResourceType) -> Vector2i:
	var scored: Array = []  # [usual terrain, distance to the nearest hub, hex]
	for h: Vector2i in Hex.within(spot, info.max_distance_from_hubs):
		var tile := map.get_tile(h)
		if tile == null or not tile.is_passable() or tile.deposit != null or h in hub_spots:
			continue
		var nearest := 9999
		for other in hub_spots:
			nearest = mini(nearest, Hex.distance(h, other))
		scored.append([info.can_spawn_on(tile.terrain), nearest, h])
	scored.sort_custom(func(a: Array, b: Array) -> bool:
		if a[0] != b[0]:
			return a[0]
		return a[1] > b[1])
	for entry: Array in scored:
		if not map.find_path(spot, entry[2]).is_empty():
			push_warning("%s for the hub at %s placed at %s, bending the placement rules" % [info.display_name, spot, entry[2]])
			return entry[2]
	return Vector2i(-9999, -9999)


## Places one control point per hub, CONTROL_POINT_MIN_DISTANCE to
## CONTROL_POINT_MAX_DISTANCE map.tiles from it: on open, passable ground with no
## deposit, nearer that hub than any other (so nobody's is handed to a
## rival), at least CONTROL_POINT_SPACING from the others, and reachable on
## foot. Picked at random from the map's seed, so the same map always gets
## the same points. If a hub has no such tile, the "nearer than any other
## hub" rule is dropped for it.
func place_control_points(hub_spots: Array[Vector2i]) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = map.last_seed + 11
	for spot in hub_spots:
		var h: Variant = _pick_control_point(spot, hub_spots, rng, true)
		if h == null:
			h = _pick_control_point(spot, hub_spots, rng, false)
		if h == null:
			push_warning("No room for a control point near %s" % spot)
			continue
		map.tiles[h].control_point = true
		map.control_points.append(h)
	map.redraw_all()


func _pick_control_point(spot: Vector2i, hub_spots: Array[Vector2i], rng: RandomNumberGenerator,
		nearest_only: bool) -> Variant:
	var candidates: Array[Vector2i] = []
	for h in map.tiles:
		var tile: HexTile = map.tiles[h]
		var d := Hex.distance(h, spot)
		if d < CONTROL_POINT_MIN_DISTANCE or d > CONTROL_POINT_MAX_DISTANCE:
			continue
		if not tile.is_passable() or tile.deposit != null or h in hub_spots:
			continue
		if not _farther_than(h, map.control_points, CONTROL_POINT_SPACING - 1):
			continue
		if nearest_only and hub_spots.any(func(other: Vector2i) -> bool:
				return other != spot and Hex.distance(h, other) <= d):
			continue
		candidates.append(h)
	candidates.sort()  # Dictionary order isn't guaranteed; keep it repeatable.
	while not candidates.is_empty():
		var h: Vector2i = candidates.pop_at(rng.randi_range(0, candidates.size() - 1))
		if not map.find_path(spot, h).is_empty():
			return h
	return null


## How many steps it takes to walk from `from` to each tile within
## `limit` steps of it, round chasms (no bridges yet): hex -> steps.
func _walking_steps(from: Vector2i, limit: int) -> Dictionary:
	var steps := {from: 0}
	var frontier: Array[Vector2i] = [from]
	for step in range(1, limit + 1):
		var next: Array[Vector2i] = []
		for h in frontier:
			for n in Hex.neighbors(h):
				if not steps.has(n) and map.is_passable(n):
					steps[n] = step
					next.append(n)
		frontier = next
	return steps


## Whether `h` is more than `distance` map.tiles from every one of `spots`.
func _farther_than(h: Vector2i, spots: Array[Vector2i], distance: int) -> bool:
	for spot in spots:
		if Hex.distance(h, spot) <= distance:
			return false
	return true

## Gives every colony exactly its START_DEPOSITS within START_RADIUS tiles
## of its hub - 2 Titanium, 2 Sediment, 2 Biomass and 1 Gold - and nothing
## else there: one START_RINGS distance each (one 2 tiles away, two 3 away,
## two 4 away and two 5 away; none right next to the hub, nor next to each other), which
## resource goes where picked at random. Distances are walking distances (round
## chasms, no bridges), so none ends up just across a chasm from the hub.
## Each goes on a free open tile that far a walk away, on the resource's usual
## terrain if there is one. Beyond
## START_RADIUS the random scatter (fill_tiles()) is left as it is. Uses the
## map's seed, so the same map always gets the same deposits.
func place_start_deposits(hub_spots: Array[Vector2i]) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = map.last_seed + 3
	for spot in hub_spots:
		for h in Hex.within(spot, START_RADIUS):
			map.remove_deposit(h)
	for spot in hub_spots:
		var types: Array = START_DEPOSITS.duplicate()
		SeededRandom.shuffle(types, rng)
		for i in types.size():
			_add_deposit_at(spot, types[i], START_RINGS[i], hub_spots, rng)
	map.redraw_all()


## Adds a `type` deposit on a free open tile exactly `distance` steps' walk
## from `spot` (round chasms - see _walking_steps()). Best is a tile with no deposit next to it
## (so a colony's start deposits are spread out, not clustered for short
## belt lines), then one on the resource's usual terrain; failing a spaced
## tile it takes a crowded one. Returns whether there was room.
func _add_deposit_at(spot: Vector2i, type: ResourceDeposit.Type, distance: int,
		hub_spots: Array[Vector2i], rng: RandomNumberGenerator) -> bool:
	var buckets: Array = [[], [], [], []]  # Spaced+usual, spaced, crowded+usual, crowded.
	var steps := _walking_steps(spot, distance)
	for h in Hex.within(spot, distance):
		var tile := map.get_tile(h)
		if tile == null or steps.get(h, -1) != distance or tile.deposit != null \
				or not tile.is_passable() or h in hub_spots:
			continue
		# Not within another hub's START_RADIUS: that one gets just its own seven.
		if hub_spots.any(func(o: Vector2i) -> bool: return o != spot and Hex.distance(o, h) <= START_RADIUS):
			continue
		var crowded := Hex.neighbors(h).any(func(n: Vector2i) -> bool:
			return map.get_tile(n) != null and map.get_tile(n).deposit != null)
		var usual := ResourceDeposit.can_spawn_on(type, tile.terrain)
		buckets[(2 if crowded else 0) + (0 if usual else 1)].append(h)
	for i in buckets.size():
		var choices: Array = buckets[i]
		if choices.is_empty():
			continue
		if i >= 2:
			push_warning("No spaced-out room for a %s deposit %d tiles from %s" % [ResourceDeposit.get_type_name(type), distance, spot])
		var h: Vector2i = choices[rng.randi_range(0, choices.size() - 1)]
		map.tiles[h].deposit = ResourceDeposit.new(type, h)
		return true
	push_warning("No room for a %s deposit %d tiles from %s" % [ResourceDeposit.get_type_name(type), distance, spot])
	return false

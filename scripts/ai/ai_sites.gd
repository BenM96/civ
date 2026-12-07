class_name AiSites
extends RefCounted
## What lines would cost the AI (AiController.sites), so its Builders go for
## the cheapest objective rather than the one nearest the hub, and know when
## a Supply Depot on the way makes a far one cheaper (see best_depot()).
##
## refresh() runs one search a turn from the hub over the tiles a line of
## foundations and belts could use (LinePlan's route costs: already-built
## tiles are nearly free, so lines branch off the network), and keeps the
## cheapest route to every tile. Costs below are in resources (every
## resource counted alike).

## The controller this belongs to. Held weakly: the controller holds this
## part, and two RefCounted objects holding each other would never be freed.
var ai: AiController:
	get:
		return _ai.get_ref()
var _ai: WeakRef
## Hex -> LinePlan route cost of the cheapest line from the hub to it.
var _dist: Dictionary = {}
## Hex -> the tile before it on that line (the hub maps to itself).
var _parent: Dictionary = {}
var _hubs: Dictionary = {}


func _init(p_ai: AiController) -> void:
	_ai = weakref(p_ai)


## Searches out from the hub (see the class description). Called once a turn.
func refresh() -> void:
	var player := ai.player
	var map := ai.map
	_hubs = LinePlan.hub_tiles(map)
	var line_layers := LinePlan.expand(player, ConveyorBuildable.new().id)
	_dist = {player.hex: 0}
	_parent = {player.hex: player.hex}
	var step_cost := {}
	var buckets := {0: [player.hex]}
	var waiting := 1
	var d := 0
	while waiting > 0:
		if buckets.has(d):
			for current: Vector2i in buckets[d]:
				waiting -= 1
				if _dist[current] != d:
					continue
				for n in Hex.neighbors(current):
					if not step_cost.has(n):
						step_cost[n] = LinePlan.step_cost(player, map, n, line_layers, _hubs)
					var step: int = step_cost[n]
					if step < 0:
						continue
					var nd := d + step
					if not _dist.has(n) or nd < _dist[n]:
						_dist[n] = nd
						_parent[n] = current
						if not buckets.has(nd):
							buckets[nd] = []
						buckets[nd].append(n)
						waiting += 1
			buckets.erase(d)
		d += 1


## The tiles a line building `buildable_id` at `h` would run along, from
## the hub (not included) to `h`, or [] if it can't get there.
func route_to(h: Vector2i, buildable_id: String) -> Array[Vector2i]:
	var route: Array[Vector2i] = []
	var layers := LinePlan.expand(ai.player, buildable_id)
	if LinePlan.step_cost(ai.player, ai.map, h, layers, _hubs) < 0:
		return route
	var best: Variant = null
	for n in Hex.neighbors(h):
		if _dist.has(n) and (best == null or _dist[n] < _dist[best]):
			best = n
	if best == null:
		return route
	route.append(h)
	var current: Vector2i = best
	while current != ai.player.hex:
		route.push_front(current)
		current = _parent[current]
	return route


## What's still to pay, in resources, to build `buildable_id` at `h` with
## its line from the hub: -1 if it can't be reached.
func line_cost(h: Vector2i, buildable_id: String) -> int:
	var route := route_to(h, buildable_id)
	if route.is_empty():
		return -1
	return _route_cost(route, buildable_id, null)


## What a belt line up to the edge of `h` costs (for a tile a line can't
## enter yet, like a rival's structure we'd capture): the cheapest of the
## lines to its neighbours, or -1 if none can be reached.
func approach_cost(h: Vector2i) -> int:
	var best := -1
	for n in Hex.neighbors(h):
		var cost := line_cost(n, ConveyorBuildable.new().id)
		if cost >= 0 and (best < 0 or cost < best):
			best = cost
	return best


## The cheapest place on the line to `h` for a new Supply Depot, if one
## there would make the depot plus the whole line (to it, then on to `h`
## at the depot's prices) cheaper than the line on its own:
## {"site": hex, "cost": total}. {} if no depot helps, or we can't build
## depots yet.
func best_depot(h: Vector2i, buildable_id: String) -> Dictionary:
	var player := ai.player
	var depot := player.get_buildable(SupplyDepotBuildable.ID)
	if depot == null or player.get_buildable_refusal(depot) != "":
		return {}
	var route := route_to(h, buildable_id)
	if route.is_empty() or player.get_build_distance(h) <= FoundationBuildable.SEDIMENT_BY_DISTANCE[0][0]:
		return {}  # Unreachable, or already as cheap as it gets.
	var direct := _route_cost(route, buildable_id, null)
	var depot_cost := Cost.total(depot.get_cost_at(player, h))
	var best := {}
	for i in route.size() - 1:
		var site := route[i]
		if depot.get_site_reason(ai.map, site) != "" or ai.map.is_enemy_territory(site, player.id):
			continue
		var total := depot_cost + _route_cost(route, buildable_id, site)
		if total < direct and (best.is_empty() or total < best["cost"]):
			best = {"site": site, "cost": total}
	return best


## What `route` (ending at the target) still costs. With a `depot` hex
## (on the route), tiles after it are priced as if it were already a linked
## Supply Depot.
func _route_cost(route: Array[Vector2i], buildable_id: String, depot: Variant) -> int:
	var player := ai.player
	var map := ai.map
	var line_layers := LinePlan.expand(player, ConveyorBuildable.new().id)
	var target_layers := LinePlan.expand(player, buildable_id)
	var past_depot := false
	var total := 0
	for h in route:
		var layers := target_layers if h == route[-1] else line_layers
		for layer in layers:
			if layer.is_built_at(map, h, player.id):
				continue
			if past_depot and (layer is FoundationBuildable or layer is ConveyorBuildable):
				var distance := mini(player.get_build_distance(h), Hex.distance(h, depot))
				total += FoundationBuildable.sediment_at(distance)
			else:
				total += Cost.total(layer.get_cost_at(player, h))
		if depot != null and h == depot:
			past_depot = true
	return total


# --- FOBs ----------------------------------------------------------------------

## Where to build an FOB, or null: if any of our linked extractors is out of
## QRF range of the hub and our FOBs, the belt tile (one an FOB could go on)
## with the most of our extractors, open deposits, command points or
## control points and Supply Depots within QRF range that no base covers
## yet - at least FOB_MIN_COVER of them, one an uncovered extractor. Ties go
## to the one nearest the hub.
func pick_fob_site() -> Variant:
	var player := ai.player
	var map := ai.map
	var fob := player.get_buildable(FobBuildable.ID)
	var bases: Array[Vector2i] = [player.hex]
	for h in map.tiles:
		var tile: HexTile = map.tiles[h]
		if tile.structure == Structure.Type.FOB and tile.structure_owner == player.id:
			bases.append(h)
	var covered := func(h: Vector2i) -> bool:
		return bases.any(func(b: Vector2i) -> bool: return Hex.distance(b, h) <= QrfMission.RANGE)
	var exposed: Array[Vector2i] = []
	for h in player.get_producing_extractors():
		if not covered.call(h):
			exposed.append(h)
	if exposed.is_empty():
		return null
	# What an FOB could cover: uncovered things worth guarding.
	var items: Array[Vector2i] = []
	for h in map.tiles:
		if covered.call(h):
			continue
		var tile: HexTile = map.tiles[h]
		var ours := tile.structure_owner == player.id
		if ours and tile.structure in [Structure.Type.EXTRACTOR, Structure.Type.COMMAND_POINT, Structure.Type.SUPPLY_DEPOT]:
			items.append(h)
		elif tile.structure == Structure.Type.NONE and (tile.has_deposit() or tile.control_point):
			items.append(h)
	var best: Variant = null
	var best_count := 0
	for h in player.get_network_tiles():
		if h == player.hex or fob.get_site_reason(map, h) != "" or map.is_enemy_territory(h, player.id):
			continue
		if not exposed.any(func(e: Vector2i) -> bool: return Hex.distance(e, h) <= QrfMission.RANGE):
			continue
		var count := items.filter(func(i: Vector2i) -> bool: return Hex.distance(i, h) <= QrfMission.RANGE).size()
		if count < AiController.FOB_MIN_COVER:
			continue
		if count > best_count or (count == best_count and Hex.distance(h, player.hex) < Hex.distance(best, player.hex)):
			best = h
			best_count = count
	return best


## Whether we'd like an FOB but can't build them yet (for research).
func wants_fob() -> bool:
	var player := ai.player
	for h in player.get_producing_extractors():
		if Hex.distance(h, player.hex) > QrfMission.RANGE:
			return true
	return false

class_name LinePlan
extends RefCounted
## The plan behind a line build (see LineBuildMission): the route from the
## hub to the target, cheapest in materials, and the stack of jobs ("layers")
## each tile on it needs - a buildable's `requires`, then the buildable -
## skipping whatever is already in place. Also what it all still costs, and
## which jobs could start now (for the AI).

## Route cost of a tile: TILE_COST for its length, plus RESOURCE_COST for
## every resource its remaining jobs cost. So the cheapest line in materials
## wins (a tile with a foundation already down is cheaper for a belt than a
## bare one), and length only settles ties or near-ties.
const TILE_COST := 1
const RESOURCE_COST := 4

## The tile the line runs to, and what's built there (the line's own
## buildable - e.g. belts - goes on every tile before it; see
## Buildable.line_of).
var target: Vector2i
var buildable: Buildable


func _init(p_target: Vector2i, p_buildable: Buildable) -> void:
	target = p_target
	buildable = p_buildable


## The jobs that could be done next on the route - each tile's next job -
## lowest layer first (the order Builders pick them in), for planners.
func get_next_jobs(player: Player, map: HexMap, from: Vector2i) -> Array[Buildable]:
	var jobs: Array[Buildable] = []
	for entry in next_jobs_by_tile(player, map, from, {}):
		jobs.append(entry[1])
	return jobs


## [tile, next job there] for every tile with work left (except tiles in
## `skip`), lowest layer first.
func next_jobs_by_tile(player: Player, map: HexMap, from: Vector2i, skip: Dictionary) -> Array:
	var jobs := []
	for h in plan_route(player, map, from, target):
		if skip.has(h):
			continue
		var pending := pending_layers(player, map, h)
		if not pending.is_empty():
			jobs.append([h, pending[0]])
	jobs.sort_custom(func(a: Array, b: Array) -> bool: return depth(player, a[1]) < depth(player, b[1]))
	return jobs


## How many of those next jobs `budget` (Type -> int) pays for, cheapest
## layers first - i.e. how many more Builders could set to work right now.
## Leaves out tiles in `skip` (e.g. ones builders already took materials
## for). Takes what they'd cost out of `budget`, at most `limit` jobs' worth.
func take_startable(player: Player, map: HexMap, from: Vector2i, budget: Dictionary, limit: int,
		skip: Dictionary = {}) -> int:
	var count := 0
	for entry in next_jobs_by_tile(player, map, from, skip):
		var job: Buildable = entry[1]
		if count >= limit:
			break
		var cost := job.get_cost_at(player, entry[0])
		var fits := true
		for type in cost:
			if budget.get(type, 0) < cost[type]:
				fits = false
		if fits:
			for type in cost:
				budget[type] -= cost[type]
			count += 1
	return count


## Everything the route still needs, in total: ResourceDeposit.Type -> int.
func get_total_cost(player: Player, map: HexMap, from: Vector2i) -> Dictionary:
	var total := {}
	for h in plan_route(player, map, from, target):
		for layer in pending_layers(player, map, h):
			var cost := layer.get_cost_at(player, h)
			for type in cost:
				total[type] = total.get(type, 0) + cost[type]
	return total


## Every job the route still needs, grouped by buildable, lowest layer first:
## [[Buildable, count, total cost], ...]. e.g. 3 Foundations, 4 Conveyor
## Belts, 1 Extractor.
func get_job_counts(player: Player, map: HexMap, from: Vector2i) -> Array:
	var counts := {}
	var costs := {}
	for h in plan_route(player, map, from, target):
		for layer in pending_layers(player, map, h):
			counts[layer] = counts.get(layer, 0) + 1
			var total: Dictionary = costs.get(layer, {})
			var cost := layer.get_cost_at(player, h)
			for type in cost:
				total[type] = total.get(type, 0) + cost[type]
			costs[layer] = total
	var jobs := []
	for layer in expand(player, buildable.line_of) + expand(player, buildable.id):
		if counts.has(layer):
			jobs.append([layer, counts[layer], costs[layer]])
			counts.erase(layer)
	return jobs


## The jobs tile `h` needs, in order: the line's buildable (and what it
## requires) on route tiles, the ordered buildable (and its requirements) on
## the target.
func layers(player: Player, h: Vector2i) -> Array[Buildable]:
	return expand(player, buildable.id if h == target else buildable.line_of)


## `id`'s buildable after everything it needs, in build order.
static func expand(player: Player, id: String) -> Array[Buildable]:
	var b := player.get_buildable(id)
	var layers: Array[Buildable] = []
	for required in b.requires:
		for layer in expand(player, required):
			if layer not in layers:
				layers.append(layer)
	layers.append(b)
	return layers


static func depth(player: Player, b: Buildable) -> int:
	var depth := 0
	for required in b.requires:
		depth = maxi(depth, depth(player, player.get_buildable(required)) + 1)
	return depth


## The jobs still to do on `h` (in order).
func pending_layers(player: Player, map: HexMap, h: Vector2i) -> Array[Buildable]:
	var pending: Array[Buildable] = []
	for layer in layers(player, h):
		if not layer.is_built_at(map, h, player.id):
			pending.append(layer)
	return pending


## Why the jobs on `h` could never be done ("" if they can, or are done).
func site_problem(player: Player, map: HexMap, h: Vector2i) -> String:
	for layer in pending_layers(player, map, h):
		var reason := layer.get_site_reason(map, h)
		if reason != "":
			return reason
	return ""


func count_jobs(player: Player, map: HexMap, route: Array[Vector2i]) -> int:
	var count := 0
	for h in route:
		count += pending_layers(player, map, h).size()
	return count


## The tiles from `from` (not included) to the target that the line runs
## along, or [] if there's no way. Cheapest route over passable tiles whose
## jobs can be done, preferring ones already built. A tile costs TILE_COST
## plus RESOURCE_COST for every resource its missing jobs would take; the
## search takes tiles cheapest first (in buckets by cost, so it never has to
## scan for the cheapest) and stops as soon as it reaches the target.
## From the hub, a line whose target is priced by a Supply Depot (see
## via_depot()) runs from the hub to the depot and on from there.
func plan_route(player: Player, map: HexMap, from: Vector2i, to: Vector2i) -> Array[Vector2i]:
	var line_layers := expand(player, buildable.line_of)
	var target_layers := expand(player, buildable.id)
	if from == player.hex:
		var depot: Variant = via_depot(player, to)
		if depot != null:
			var to_depot := _search(player, map, from, depot, line_layers)
			var onward := _search(player, map, depot, to, target_layers)
			if not to_depot.is_empty() and not onward.is_empty():
				to_depot.append_array(onward)
				return to_depot
	return _search(player, map, from, to, target_layers)


## The Supply Depot of `player`'s, linked to its hub, that prices a job at
## `to` (it's nearer `to` than the hub and any other linked depot - see
## Player.get_build_distance()), or null if the hub does. Lines to `to` run
## via it, and Builders setting out from the hub walk via it.
static func via_depot(player: Player, to: Vector2i) -> Variant:
	var best: Variant = null
	var best_distance := Hex.distance(to, player.hex)
	for depot in player.network.get_linked_depots():
		var distance := Hex.distance(to, depot)
		if depot != to and (distance < best_distance or (best != null and distance == best_distance and Hex.less(depot, best))):
			best = depot
			best_distance = distance
	return best


## The cheapest line from `from` (not included) to `to`, whose jobs on `to`
## are `to_layers` (see plan_route()), or [] if there's no way.
func _search(player: Player, map: HexMap, from: Vector2i, to: Vector2i, to_layers: Array[Buildable]) -> Array[Vector2i]:
	var route: Array[Vector2i] = []
	if from == to:
		return route
	var line_layers := expand(player, buildable.line_of)
	var target_layers := to_layers
	var hubs := hub_tiles(map)
	var step_cost := {}  # Hex -> cost to enter it, or -1 if the line can't go there.
	var dist := {from: 0}
	var parent := {from: from}
	var buckets := {0: [from]}  # Cost -> tiles reached at that cost.
	var waiting := 1
	var d := 0
	while waiting > 0:
		if buckets.has(d):
			for current: Vector2i in buckets[d]:
				waiting -= 1
				if dist[current] != d:
					continue  # Already reached more cheaply.
				if current == to:
					while current != from:
						route.push_front(current)
						current = parent[current]
					return route
				for n in Hex.neighbors(current):
					if not step_cost.has(n):
						step_cost[n] = _step_cost(player, map, n, target_layers if n == to else line_layers, hubs)
					var step: int = step_cost[n]
					if step < 0:
						continue
					var nd := d + step
					if not dist.has(n) or nd < dist[n]:
						dist[n] = nd
						parent[n] = current
						if not buckets.has(nd):
							buckets[nd] = []
						buckets[nd].append(n)
						waiting += 1
			buckets.erase(d)
		d += 1
	return route


## Every hub on the map: hex -> true (lines never run through one).
static func hub_tiles(map: HexMap) -> Dictionary:
	var hubs := {}
	for faction in map.players:
		hubs[map.players[faction].hex] = true
	return hubs


## See _step_cost() (for planners like the AI that search many targets at once).
static func step_cost(player: Player, map: HexMap, h: Vector2i, layers: Array[Buildable], hubs: Dictionary) -> int:
	return _step_cost(player, map, h, layers, hubs)


## What entering `h` costs a line whose jobs there are `layers` (see
## plan_route()), or -1 if the line can't go there.
static func _step_cost(player: Player, map: HexMap, h: Vector2i, layers: Array[Buildable], hubs: Dictionary) -> int:
	if hubs.has(h) or not map.is_passable(h):
		return -1
	var step := TILE_COST
	for layer in layers:
		if layer.is_built_at(map, h, player.id):
			continue
		if layer.get_site_reason(map, h) != "":
			return -1
		var cost := layer.get_cost_at(player, h)
		for type in cost:
			step += RESOURCE_COST * int(cost[type])
	return step

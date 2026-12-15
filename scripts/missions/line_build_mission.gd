class_name LineBuildMission
extends Mission
## Builds something together with everything it needs, along the route from
## the hub to the target (for buildables with a line_of):
##   Build Foundations to X     - a foundation on every tile of the route.
##   Build Conveyor Belts to X  - a foundation (if missing), then a belt, on
##                                every tile of the route.
##   Build Extractor on X       - foundations and belts from the hub to the
##                                deposit, then a foundation, a belt and the
##                                extractor on top on the deposit itself.
## So each tile has a stack of jobs ("layers": a buildable's `requires`, then
## the buildable), and anything already in place is skipped.
##
## Which job next: the Builder does one job per turn, choosing each time -
##   1. the lowest layer first (all the foundations, then belts, then the
##      extractor), nearest the hub first;
##   2. but only jobs the colony can pay for right now - so with no Sediment
##      for a foundation but Titanium to spare, it lays a belt on a tile that
##      already has a foundation instead of waiting.
## After each job the Builder walks back to restock before setting out for
## the next - to the hub, or one of our Supply Depots linked to it, whichever
## is nearest on foot (see _nearest_stop()): the stockpile can be reached at
## any of them. Otherwise it's as if it had been given one order at a time -
## a line order saves the player clicks, not time.
##
## Each job's materials leave the stockpile when the Builder picks it - when
## the order is given, then where it restocks before each trip - and it carries
## them (Unit.materials), so two Builders can never count on the same
## resources. If it can't afford any job on the line, it waits where it
## restocks ("waiting for resources") until it can, then carries on.
## Materials it doesn't use (someone finished that tile first, the job
## became impossible) go back in the stockpile when it next restocks. If a job becomes
## impossible (e.g. another colony builds in the way) the mission fails and
## the Builder heads home; whatever was built stays.
##
## The route avoids tiles where a job couldn't be done (e.g. belts can't go on
## another colony's structure) and is the cheapest in materials, so it runs
## along foundations (and belts) already in place. It may cross deposits: an
## extractor can later go on top of a belt there and the line still carries
## resources through it. It's re-planned
## each time the Builder sets out from the hub, to use anything built since.
##
## Several Builders given the same order share it: each claims the tile it's
## working towards and the others pick different tiles.
##
## A line priced by one of our Supply Depots (see LinePlan.via_depot()) is
## called off if that depot is cut off from the hub (its belts broken): the
## Builder heads home rather than carry on at full price (see prepare()).

var target: Vector2i
var buildable: Buildable
## The route and its jobs (see LinePlan).
var plan: LinePlan
## Every tile from just outside the hub to the target, in order.
var _route: Array[Vector2i] = []
## The tile this Builder is heading for or working on, or null.
var _job_tile: Variant = null
var _turns_worked := 0
## Display name -> how many we've built, for the completion message.
var _built: Dictionary = {}
## Can't afford any job on the line: back at (or heading to) where it
## restocks until we can.
var _waiting_for_resources := false
## Just finished a job: walking back to restock before the next one.
var _going_home := false
## Where it restocks between jobs (see _nearest_stop()): one of our linked
## Supply Depots, or null for the hub.
var _stop: Variant = null
## The Supply Depot pricing the line when it was last planned from the hub,
## or null for the hub (see _depot_cut_off()).
var _priced_by: Variant = null


func _init(p_target: Vector2i, p_buildable: Buildable) -> void:
	target = p_target
	buildable = p_buildable
	plan = LinePlan.new(p_target, p_buildable)


# --- The plan (see LinePlan) -------------------------------------------------------

## See LinePlan.plan_route().
func plan_route(player: Player, map: HexMap, from: Vector2i, to: Vector2i) -> Array[Vector2i]:
	return plan.plan_route(player, map, from, to)


## See LinePlan.get_next_jobs().
func get_next_jobs(player: Player, map: HexMap, from: Vector2i) -> Array[Buildable]:
	return plan.get_next_jobs(player, map, from)


## See LinePlan.take_startable().
func take_startable(player: Player, map: HexMap, from: Vector2i, budget: Dictionary, limit: int,
		skip: Dictionary = {}) -> int:
	return plan.take_startable(player, map, from, budget, limit, skip)


## See LinePlan.get_total_cost().
func get_total_cost(player: Player, map: HexMap, from: Vector2i) -> Dictionary:
	return plan.get_total_cost(player, map, from)


## See LinePlan.get_job_counts().
func get_job_counts(player: Player, map: HexMap, from: Vector2i) -> Array:
	return plan.get_job_counts(player, map, from)


## True for foundation and belt lines; false for "an extractor, connected".
func _is_plain_line() -> bool:
	return buildable.line_of == buildable.id


func get_display_name() -> String:
	return "Build %ss" % buildable.display_name if _is_plain_line() else "Build %s" % buildable.display_name


func get_kind() -> String:
	return "build:" + buildable.id


func _what() -> String:
	if _is_plain_line():
		return "%ss to (%d, %d)" % [buildable.display_name, target.x, target.y]
	return "%s at (%d, %d)" % [buildable.display_name, target.x, target.y]


func get_description() -> String:
	if _is_plain_line():
		return "Build %s" % _what()
	return "Build %s, connected to the hub" % _what()


func get_progress_text() -> String:
	var left := plan.count_jobs(unit.player, unit.map, _route)
	if _waiting_for_resources:
		var job := _cheapest_blocked_job()
		var needs := Cost.format(Cost.shortfall(_job_cost(job), unit.player.inventory)) if not job.is_empty() else "resources"
		var place := unit.player.fobs.place_name(_stop_hex())
		var where := ("Waiting at %s" if unit.hex == _stop_hex() else "Heading back to %s to wait") % place
		return "%s for resources (needs %s) to build %s" % [where, needs, _what()]
	if _going_home:
		return "Heading back to %s to restock before the next job on %s (%d job(s) left)" % [
			unit.player.fobs.place_name(_stop_hex()), _what(), left]
	if is_working():
		return "Building %s (%d job(s) left)" % [_what(), left]
	return "Heading to build %s (%d job(s) left)" % [_what(), left]


func get_completion_text() -> String:
	if _built.is_empty():
		return "left the work on (%d, %d) to other Builders" % [target.x, target.y]
	var parts: PackedStringArray = []
	for name in _built:
		var n: int = _built[name]
		parts.append("%d %s%s" % [n, name, "" if n == 1 else "s"])
	var joined := ", ".join(parts.slice(0, -1)) + " and " + parts[-1] if parts.size() > 1 else parts[0]
	return "built %s %s (%d, %d)" % [joined, "to" if _is_plain_line() else "at", target.x, target.y]


func get_target_hex() -> Variant:
	return target


## Where the Builder is heading: the hub between jobs or while waiting for
## resources, else the tile of its current job; before setting off, the target.
func get_travel_hex() -> Variant:
	if (_waiting_for_resources or _going_home) and unit:
		return _stop_hex()
	if _job_tile != null:
		return _job_tile
	return target


## Setting out from the hub to a job a Supply Depot prices (one nearer the
## job than the hub - see LinePlan.via_depot()), the Builder walks there by
## way of the depot, as the line runs.
func _plan_route() -> void:
	var dest: Variant = get_travel_hex()
	if dest != null and unit.hex == unit.player.hex and dest != unit.player.hex:
		var depot: Variant = LinePlan.via_depot(unit.player, dest)
		if depot != null and unit.set_destination_via(depot, dest):
			return
	super()


## Turns of work still to do along the whole route, for the HUD's estimate.
func get_work_turns() -> int:
	if unit == null:
		return 0
	var turns := 0
	for h in plan.plan_route(unit.player, unit.map, unit.hex, target):
		for layer in plan.pending_layers(unit.player, unit.map, h):
			turns += layer.build_turns
	return turns


## Paid job by job as the Builder goes, not up front.
func get_cost() -> Dictionary:
	return {}


## A Builder waiting at the hub for resources can be called off (anything it
## already built stays; nothing was paid for the jobs it hasn't started).
func can_cancel_at_hub() -> bool:
	return _waiting_for_resources


func get_invalid_reason(u: Unit) -> String:
	if u.map.get_player_at(target) != null:
		return "not on a hub"
	var target_problem := plan.site_problem(u.player, u.map, target)
	if target_problem != "":
		return target_problem
	var route := plan.plan_route(u.player, u.map, u.hex, target)
	if route.is_empty():
		return "no way to build a line there"
	if plan.count_jobs(u.player, u.map, route) == 0:
		return "nothing left to build there"
	return ""  # Can't afford it yet? The Builder waits at the hub until we can.


## Ordered: pick the first job and take its materials from the hub straight
## away, so nothing else can spend them before we set off.
func on_assigned() -> void:
	_route = plan.plan_route(unit.player, unit.map, unit.hex, target)
	_note_pricing()
	var job := _pick_job(unit.player.inventory)
	if not job.is_empty() and unit.player.give_materials(unit, _job_cost(job)):
		_job_tile = job[0]


func begin() -> void:
	_route = plan.plan_route(unit.player, unit.map, unit.hex, target)
	_note_pricing()
	var job_still_there := _job_tile != null and _route.has(_job_tile) \
		and not plan.pending_layers(unit.player, unit.map, _job_tile).is_empty()
	if job_still_there:
		_turns_worked = 0
		phase = Phase.TRAVELLING
		_plan_route()  # Off to the job we took materials for.
	else:
		_choose_next_job()


## Each turn before moving: a worker back where it restocks after a job
## sets off for the next; one waiting for resources sets off as soon as the
## colony can afford a job on the line.
func prepare() -> void:
	if _depot_cut_off():
		unit.repeats_left = 0
		fail("the Supply Depot at (%d, %d) pricing it was cut off from the hub" % [_priced_by.x, _priced_by.y])
		return
	if _going_home:
		if unit.hex == _stop_hex():
			_going_home = false
			_choose_next_job()
		elif not unit.has_destination():
			unit.set_destination(_stop_hex())
		return
	if not _waiting_for_resources:
		super()
		return
	if _is_surplus():
		_leave_to_others()
		return
	if not _pick_job(unit.player.inventory).is_empty() or plan.count_jobs(unit.player, unit.map, _route) == 0:
		_choose_next_job()
	elif unit.hex != _stop_hex() and not unit.has_destination():
		unit.set_destination(_stop_hex())


## One job on the current tile, then back to restock before the next.
func work() -> void:
	if _waiting_for_resources or _going_home or _job_tile == null:
		return
	var map := unit.map
	var h: Vector2i = _job_tile
	var pending := plan.pending_layers(unit.player, map, h)
	if pending.is_empty():
		_choose_next_job()  # Someone else finished it while we were on our way.
		return
	var layer: Buildable = pending[0]
	var problem := layer.get_invalid_reason(map, h)
	if problem != "":
		fail("(%d, %d): %s" % [h.x, h.y, problem])
		return
	if _turns_worked == 0 and not unit.use_materials(layer.get_cost_at(unit.player, h)):
		# What we brought doesn't fit what this tile needs now (someone built
		# part of it meanwhile): back to restock to swap it and choose again.
		_go_home()
		return
	_turns_worked += 1
	if _turns_worked < layer.build_turns:
		return
	layer.apply(map, h, unit.player.id)
	_built[layer.display_name] = _built.get(layer.display_name, 0) + 1
	_turns_worked = 0
	# A free job (clearing rubble) needs no trip back first: carry straight on
	# with this tile's next job if what we brought pays for it (see _job_cost()).
	var next := plan.pending_layers(unit.player, map, h)
	if layer.get_cost_at(unit.player, h).is_empty() and not next.is_empty() \
			and Cost.fits(next[0].get_cost_at(unit.player, h), unit.materials):
		return  # Works on it next turn.
	if _has_unclaimed_jobs():
		_go_home()
	else:
		_choose_next_job()  # Nothing left for us: finish (the unit heads home).


## Notes which Supply Depot prices the line, planned from the hub (or null).
func _note_pricing() -> void:
	_priced_by = LinePlan.via_depot(unit.player, target) if unit.hex == unit.player.hex else _priced_by


## Whether the Supply Depot pricing the line is no longer ours and linked
## to the hub: the line would cost full price from here on, so it's called off.
func _depot_cut_off() -> bool:
	return _priced_by != null and not _priced_by in unit.player.network.get_linked_depots()


## Walks back to restock after a job (see _nearest_stop()); the next job is
## chosen from there.
func _go_home() -> void:
	_job_tile = null
	_going_home = true
	phase = Phase.TRAVELLING
	_stop = _nearest_stop()
	unit.set_destination(_stop_hex())


## Where the Builder restocks between jobs, nearest to it on foot: the hub,
## or one of our Supply Depots linked to it - null for the hub.
func _nearest_stop() -> Variant:
	if unit.hex == unit.player.hex:
		return null
	var faction := unit.player.id
	var best: Variant = null
	var best_steps := unit.map.find_path(unit.hex, unit.player.hex, faction).size()
	if best_steps == 0:
		best_steps = 1 << 30
	for depot in unit.player.network.get_linked_depots():
		var steps := 0 if depot == unit.hex else unit.map.find_path(unit.hex, depot, faction).size()
		if (steps > 0 or depot == unit.hex) and steps < best_steps:
			best = depot
			best_steps = steps
	return best


## The tile of the place it restocks at (see _stop): the hub's, unless that's
## a depot that's still ours and linked.
func _stop_hex() -> Vector2i:
	if _stop != null and _stop in unit.player.network.get_linked_depots():
		return _stop
	return unit.player.hex


## Picks the next job and sets off for it - or waits where it restocks if
## none can be paid for, or finishes if there's nothing left. Where it
## restocks (the hub or a linked Supply Depot), unused materials go back in
## the stockpile and the job's materials are taken out; out in the field,
## only a job the materials we carry cover will do (else we head back to
## swap them).
func _choose_next_job() -> void:
	var at_hub := unit.hex == unit.player.hex or unit.hex in unit.player.network.get_linked_depots()
	if at_hub:
		unit.player.take_back_materials(unit)
	if unit.hex == unit.player.hex:
		# Re-planned from the hub only (from a depot it'd leave out the line
		# behind it).
		var route := plan.plan_route(unit.player, unit.map, unit.hex, target)
		if not route.is_empty():
			_route = route  # Picks up foundations etc. built since we last planned.
			_note_pricing()
	var job := _pick_job(unit.player.inventory if at_hub else unit.materials)
	if not job.is_empty() and at_hub and not unit.player.give_materials(unit, _job_cost(job)):
		job = []
	if job.is_empty():
		_job_tile = null
		if _has_unclaimed_jobs():
			if at_hub and _is_surplus():
				_leave_to_others()
			elif at_hub:
				_wait_for_resources()
			else:
				_go_home()
		elif _built.is_empty() and not _others_building():
			fail("nothing left to build")
		else:
			complete()  # Done, or the rest is in other Builders' hands.
		return
	_waiting_for_resources = false
	_job_tile = job[0]
	_turns_worked = 0
	if unit.hex == _job_tile:
		phase = Phase.WORKING  # Already here; work starts next turn.
		unit.set_destination(unit.hex)
	else:
		phase = Phase.TRAVELLING
		_plan_route()  # Sets the unit walking to get_travel_hex(), i.e. _job_tile.


## The best job `budget` (Type -> int) pays for, as [tile, layer], or [] if
## none: the lowest layer first (foundations before belts before the
## extractor), then the tile nearest the hub. Skips tiles other Builders on
## this order claimed.
func _pick_job(budget: Dictionary) -> Array:
	var best: Array = []
	var best_depth := 1 << 30
	for h in _route:
		if _claimed_by_another(h):
			continue
		var pending := plan.pending_layers(unit.player, unit.map, h)
		if pending.is_empty():
			continue
		var layer: Buildable = pending[0]
		var depth := _depth(layer)
		if depth < best_depth and Cost.fits(layer.get_cost_at(unit.player, h), budget):
			best = [h, layer]
			best_depth = depth
	return best


## Whether any tile on the line still needs a job no other Builder has claimed.
func _has_unclaimed_jobs() -> bool:
	for h in _route:
		if not _claimed_by_another(h) and not plan.pending_layers(unit.player, unit.map, h).is_empty():
			return true
	return false


## For the waiting message: the cheapest job on the line we can't yet pay
## for, as [tile, layer], or [] if none.
func _cheapest_blocked_job() -> Array:
	var best: Array = []
	var best_depth := 1 << 30
	for h in _route:
		var pending := plan.pending_layers(unit.player, unit.map, h)
		if not pending.is_empty() and _depth(pending[0]) < best_depth:
			best = [h, pending[0]]
			best_depth = _depth(pending[0])
	return best


## What a [tile, layer] job costs - for a free one (clearing rubble), what
## the tile's next job costs, so the Builder brings it along and carries
## straight on (see work()).
func _job_cost(job: Array) -> Dictionary:
	var layer: Buildable = job[1]
	var cost := layer.get_cost_at(unit.player, job[0])
	if cost.is_empty():
		var pending := plan.pending_layers(unit.player, unit.map, job[0])
		if pending.size() > 1:
			cost = pending[1].get_cost_at(unit.player, job[0])
	return cost


## Whether this Builder isn't needed: more Builders are on this order than
## it has tiles left to work on, and the others come first (lower ids).
func _is_surplus() -> bool:
	var tiles := 0
	for h in _route:
		if not plan.pending_layers(unit.player, unit.map, h).is_empty():
			tiles += 1
	var ahead := 0
	for other in unit.player.units:
		if other != unit and other.id < unit.id and other.mission is LineBuildMission \
				and other.mission.get_kind() == get_kind() and other.mission.target == target:
			ahead += 1
	return ahead >= tiles


## Not needed here (see _is_surplus()): finish and go free for other orders,
## without repeating this one.
func _leave_to_others() -> void:
	_waiting_for_resources = false
	_job_tile = null
	unit.repeats_left = 0
	complete()


## Goes back to where it restocks (or stays there) until a job can be paid
## for.
func _wait_for_resources() -> void:
	if unit.hex != _stop_hex():
		_stop = _nearest_stop()
	if not _waiting_for_resources:
		var job := _cheapest_blocked_job()
		unit.player.unit_event.emit("%s is waiting at %s for resources (needs %s)" % [
			unit.display_name, unit.player.fobs.place_name(_stop_hex()), Cost.format(Cost.shortfall(_job_cost(job), unit.player.inventory)) if not job.is_empty() else "resources"])
	_waiting_for_resources = true
	unit.set_destination(_stop_hex())  # Just clears the path if already there.
	phase = Phase.WORKING if unit.hex == _stop_hex() else Phase.TRAVELLING


## How far down the stack a buildable sits: 0 for one that needs nothing
## (a foundation), 1 for one that needs that (a belt)...
func _depth(b: Buildable) -> int:
	return LinePlan.depth(unit.player, b)


# --- Sharing the work ------------------------------------------------------

## The tile this Builder has claimed (is heading for or working on), or null.
func get_claimed_tile() -> Variant:
	if result != Result.IN_PROGRESS or _waiting_for_resources:
		return null
	return _job_tile


func _claimed_by_another(h: Vector2i) -> bool:
	for other in _fellow_builders():
		if other.get_claimed_tile() == h:
			return true
	return false


func _others_building() -> bool:
	for other in _fellow_builders():
		if other.get_claimed_tile() != null:
			return true
	return false


## Our other units' line missions for the same kind of order (their tiles
## need exactly the same jobs, so splitting them up is safe).
func _fellow_builders() -> Array[LineBuildMission]:
	var others: Array[LineBuildMission] = []
	for u in unit.player.units:
		if u != unit and u.mission is LineBuildMission and u.mission.get_kind() == get_kind():
			others.append(u.mission)
	return others


# --- Saving ----------------------------------------------------------------

func to_dict() -> Dictionary:
	var data := super()
	var route := []
	for h in _route:
		route.append(SaveGame.hex_to_data(h))
	data["route"] = route
	data["job_tile"] = SaveGame.hex_to_data(_job_tile) if _job_tile != null else null
	data["turns_worked"] = _turns_worked
	data["built"] = _built.duplicate()
	data["waiting_for_resources"] = _waiting_for_resources
	data["going_home"] = _going_home
	data["stop"] = SaveGame.hex_to_data(_stop) if _stop != null else null
	data["priced_by"] = SaveGame.hex_to_data(_priced_by) if _priced_by != null else null
	return data


func load_dict(data: Dictionary) -> void:
	super(data)
	_route.clear()
	for h in data["route"]:
		_route.append(SaveGame.hex_from_data(h))
	_job_tile = null
	if data["job_tile"] != null:
		_job_tile = SaveGame.hex_from_data(data["job_tile"])
	_turns_worked = int(data["turns_worked"])
	_waiting_for_resources = bool(data["waiting_for_resources"])
	_going_home = bool(data["going_home"])
	_stop = SaveGame.hex_from_data(data["stop"]) if data["stop"] != null else null
	_priced_by = SaveGame.hex_from_data(data["priced_by"]) if data["priced_by"] != null else null
	_built = {}
	var built: Dictionary = data["built"]
	for name in built:
		_built[name] = int(built[name])

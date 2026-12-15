class_name AiEconomy
extends RefCounted
## The AI's economy (AiController.economy): which phase it's in (Builders
## first, then extractors in order of need), the project the Builders work
## on, hub buildings and research.
##
## The project, most urgent first (see choose_project()):
##   1. Food   - short of biomass: the cheapest Biomass deposit.
##   2. Repair - one of our extractors, command points, Supply Depots or
##               FOBs cut off from the hub, where our own belts still lead
##               to it: relink it.
##   3. Link   - one we own that our belts never reached (one our Infantry
##               captured): link it. If it's recaptured or destroyed before
##               the line gets there, the Builders are recalled.
##   4. FOB    - an extractor out of QRF range of the hub and our FOBs, and a
##               spot on our belts that would cover several things: build an
##               FOB there (see AiSites.pick_fob_site()).
##   5. Build  - the cheapest objective for this phase: a deposit, or a
##               control point once we can build command points. Cheapest
##               by what its line costs, not by distance - and if a Supply
##               Depot on the way would make it cheaper overall, the depot
##               goes up first.
## Builders sent on repairs and links take an escort if one's free (see
## AiMilitary.plan_escorts()).

## The controller this belongs to. Held weakly: the controller holds this
## part, and two RefCounted objects holding each other would never be freed.
var ai: AiController:
	get:
		return _ai.get_ref()
var _ai: WeakRef
## The phase this turn (see the class description).
var phase := AiController.Phase.WORKFORCE
## The extractor phase this turn (phase, ignoring Workforce).
var extractor_phase := AiController.Phase.CORE
## The tile the Builders are working on this turn, or null.
var project: Variant = null
## What they build there (a Buildable id): "extractor", "command_point",
## "supply_depot", "fob" - or "conveyor" to relink something already there.
var project_kind := "extractor"
## Which of the steps in the class description it came from: "food",
## "repair", "link", "fob" or "build".
var project_reason := "build"
## A deposit a rival has an extractor or belt on that's cheaper than our
## project (passing the same phase's test): Infantry go to capture it, then
## the Builders connect it (see plan_capture()). Or null.
var capture_site: Variant = null
## Tiles of structures we're linking after capturing them (step 3): hex ->
## true. Builders still heading for one that's no longer ours are recalled.
## Not saved: after a load, a link under way just carries on.
var _capture_links: Dictionary = {}


func _init(p_ai: AiController) -> void:
	_ai = weakref(p_ai)


## The civilian we could train now - a Miner if we have none, else a Builder
## if we're under the limit - or null. (Only if we can feed it.)
func _workforce_unit() -> UnitBlueprint:
	for unit_name in [Miner.NAME, Builder.NAME]:
		var bp := ai.player.get_blueprint(unit_name)
		if ai.player.get_training_refusal(bp) == "":
			return bp
	return null


func wants_workforce() -> bool:
	return _workforce_unit() != null


func aim_workers() -> void:
	var bp := _workforce_unit()
	if bp:
		ai.budget.train(bp)


## Phase 4's test (see choose_project()): a deposit of `type` is wanted while
## no Electrum extractor is online (`producing`: types with one online).
func electrum_site_wanted(type: ResourceDeposit.Type, producing: Dictionary) -> bool:
	return type == ResourceDeposit.Type.ELECTRUM and not producing.has(type)


## Works out the extractor phase and picks this turn's project (see the class
## description).
func choose_project() -> void:
	project = null
	project_kind = "extractor"
	project_reason = "build"
	ai.sites.refresh()
	var producing := {}  # Types we have an extractor online for.
	for h in ai.player.get_producing_extractors():
		producing[ai.map.get_tile(h).deposit.type] = true
	var biomass := ai.player.get_biomass_production()
	var biomass_ok := biomass < AiController.BIOMASS_TARGET
	var gold_ok := ai.player.get_resource(ResourceDeposit.Type.GOLD) < ai.player.get_gold_cap()  # Not full.
	var allowed := func(type: ResourceDeposit.Type) -> bool:
		if type == ResourceDeposit.Type.BIOMASS:
			return biomass_ok
		if type == ResourceDeposit.Type.GOLD:
			return gold_ok
		return true
	# Each phase's test: (deposit type, its build distance - see
	# Player.get_build_distance()).
	var milestones: Array = [
		[AiController.Phase.CORE, func(type: ResourceDeposit.Type, _distance: int) -> bool:
			return type in [ResourceDeposit.Type.TITANIUM, ResourceDeposit.Type.SEDIMENT] and not producing.has(type)],
		[AiController.Phase.GOLD, func(type: ResourceDeposit.Type, _distance: int) -> bool:
			return type == ResourceDeposit.Type.GOLD and gold_ok and not producing.has(type)],
		[AiController.Phase.NEAR, func(type: ResourceDeposit.Type, distance: int) -> bool:
			return allowed.call(type) and distance <= AiController.NEAR_EXTRACTOR_RADIUS],
		[AiController.Phase.ELECTRUM, func(type: ResourceDeposit.Type, _distance: int) -> bool:
			return electrum_site_wanted(type, producing)],
		[AiController.Phase.EXPANSION, func(type: ResourceDeposit.Type, _distance: int) -> bool:
			return allowed.call(type)],
	]
	extractor_phase = AiController.Phase.EXPANSION
	var chosen: Callable = milestones[-1][1]
	var sites: Array[Vector2i] = []
	for milestone: Array in milestones:
		sites = _open_sites(milestone[1])
		if not sites.is_empty():
			extractor_phase = milestone[0]
			chosen = milestone[1]
			break
	_choose_build(sites)
	# A rival holds a deposit cheaper to reach than the one we're building
	# on: take it (see plan_capture()); once it's ours it gets linked.
	capture_site = _rival_site_before(chosen, project)
	# Steps 4 to 1 override it, most urgent last.
	var fob: Variant = _pick_fob()
	if fob != null:
		_set_project(fob, FobBuildable.ID, "fob")
	var cut := _cut_off_structures()
	var link: Variant = _cheapest_relink(cut["captured"])
	if link != null:
		_set_project(link, ConveyorBuildable.new().id, "link")
		_capture_links[link] = true
	var repair: Variant = _cheapest_relink(cut["repairs"])
	if repair != null:
		_set_project(repair, ConveyorBuildable.new().id, "repair")
	if biomass < 0:
		var food: Variant = _cheapest(_open_sites(func(type: ResourceDeposit.Type, _distance: int) -> bool:
			return type == ResourceDeposit.Type.BIOMASS), "extractor")
		if food != null:
			_set_project(food, "extractor", "food")
	_recall_lost_links()


func _set_project(h: Vector2i, kind: String, reason: String) -> void:
	project = h
	project_kind = kind
	project_reason = reason


## Step 5: the project among `sites` (deposits passing this phase's test)
## and, once we can build command points, open control points - one our
## Builders are already on if there is one (so they finish what they
## started), else the cheapest. If a Supply Depot on the way makes it
## cheaper, the depot is the project instead.
func _choose_build(sites: Array[Vector2i]) -> void:
	var candidates := {}  # Hex -> buildable id.
	for h in sites:
		candidates[h] = "extractor"
	if ai.player.get_buildable_refusal(ai.player.get_buildable(CommandPointBuildable.ID)) == "":
		for h in _open_control_points():
			candidates[h] = CommandPointBuildable.ID
	# Finish what we started: a line already under way to one of them, or a
	# Supply Depot already under way.
	for u in ai.player.units:
		if not u.mission is LineBuildMission:
			continue
		var target: Vector2i = u.mission.target
		var kind: String = u.mission.get_kind().trim_prefix("build:")
		if candidates.has(target) and candidates[target] == kind:
			_set_project(target, kind, "build")
			return
		if kind == SupplyDepotBuildable.ID and not _is_done(target, kind):
			_set_project(target, kind, "build")
			return
	var best: Variant = null
	var best_cost := 0
	var best_depot := {}
	for h: Vector2i in candidates:
		var kind: String = candidates[h]
		var cost := ai.sites.line_cost(h, kind)
		if cost < 0:
			continue
		var depot := ai.sites.best_depot(h, kind)
		var effective: int = depot["cost"] if not depot.is_empty() else cost
		# Electrum lines run far out: only start one (without a depot first)
		# we can pay for in full.
		if depot.is_empty() and kind == "extractor" and ai.map.get_tile(h).deposit.type == ResourceDeposit.Type.ELECTRUM:
			var m: LineBuildMission = MissionRegistry.create(ai.player, "build:extractor", h)
			if not Cost.fits(m.get_total_cost(ai.player, ai.map, ai.player.hex), ai.player.inventory):
				continue
		if best == null or effective < best_cost or (effective == best_cost and Hex.less(h, best)):
			best = h
			best_cost = effective
			best_depot = depot
	if best == null:
		return
	if not best_depot.is_empty():
		_set_project(best_depot["site"], SupplyDepotBuildable.ID, "build")
	else:
		_set_project(best, candidates[best], "build")


## Whether `kind` is built and linked at `h`.
func _is_done(h: Vector2i, kind: String) -> bool:
	return ai.player.get_buildable(kind).is_built_at(ai.map, h, ai.player.id) and ai.player.is_supply_connected(h)


## Of `sites`, the cheapest to build `kind` on, or null.
func _cheapest(sites: Array[Vector2i], kind: String) -> Variant:
	var best: Variant = null
	var best_cost := 0
	for h in sites:
		var cost := ai.sites.line_cost(h, kind)
		if cost >= 0 and (best == null or cost < best_cost):
			best = h
			best_cost = cost
	return best


## Step 4: an FOB site (see AiSites.pick_fob_site()) - or one our Builders
## are already building - if we can build FOBs.
func _pick_fob() -> Variant:
	if ai.player.get_buildable_refusal(ai.player.get_buildable(FobBuildable.ID)) != "":
		return null
	for u in ai.player.units:
		if u.mission is BuildMission and u.mission.get_kind() == "build:" + FobBuildable.ID \
				and not _is_done(u.mission.target, FobBuildable.ID):
			return u.mission.target
	return ai.sites.pick_fob_site()


## Our extractors (still with something to mine), command points, Supply
## Depots and FOBs that aren't linked to the hub: {"repairs": [...] - our
## own belts still run up to them (a cut line), "captured": [...] - the
## rest (ones we took that our belts never reached)}.
func _cut_off_structures() -> Dictionary:
	var repairs: Array[Vector2i] = []
	var captured: Array[Vector2i] = []
	var kinds := [Structure.Type.EXTRACTOR, Structure.Type.COMMAND_POINT, Structure.Type.SUPPLY_DEPOT]  # FOBs need no belts.
	for h in ai.map.tiles:
		var tile: HexTile = ai.map.tiles[h]
		if tile.structure_owner != ai.player.id or not tile.structure in kinds or ai.player.is_supply_connected(h):
			continue
		if tile.structure == Structure.Type.EXTRACTOR and not tile.has_deposit():
			continue  # Exhausted: nothing to link it for.
		var on_our_line := false
		for n in Hex.neighbors(h):
			var next := ai.map.get_tile(n)
			if next and next.structure_owner == ai.player.id and Structure.carries_resources(next.structure):
				on_our_line = true
				break
		if on_our_line:
			repairs.append(h)
		else:
			captured.append(h)
	return {"repairs": repairs, "captured": captured}


## Of `sites` (cut-off structures of ours), the one a belt line reaches
## most cheaply - one our Builders are already on if there is one - or null.
func _cheapest_relink(sites: Array[Vector2i]) -> Variant:
	var kind := ConveyorBuildable.new().id
	for u in ai.player.units:
		if u.mission is LineBuildMission and u.mission.get_kind() == "build:" + kind and u.mission.target in sites:
			return u.mission.target
	return _cheapest(sites, kind)


## Builders still heading out to link a structure we captured that's since
## been recaptured or destroyed are called home (they bring back what
## they carry).
func _recall_lost_links() -> void:
	for h: Vector2i in _capture_links.keys():
		var tile := ai.map.get_tile(h)
		if tile.structure_owner == ai.player.id:
			if ai.player.is_supply_connected(h):
				_capture_links.erase(h)  # Done.
			continue
		_capture_links.erase(h)
		for u in ai.player.units:
			if u.mission is LineBuildMission and u.mission.target == h and u.state == Unit.State.ON_MISSION:
				ai._order(Orders.recall(u))


## Sends Infantry waiting for orders to capture capture_site: one to take
## it and one more as its escort (if there's a spare). Not if some are
## already on their way.
func plan_capture() -> void:
	if capture_site == null:
		return
	for u in ai.player.units:
		if u.mission is CaptureMission and u.mission.target == capture_site:
			return
	var taker: Unit = null
	for u in ai.player.get_units_needing_orders():
		if u.can_take("capture") and ai.send(u, "capture", capture_site):
			taker = u
			break
	if taker == null or not taker.mission is CaptureMission:
		return
	for u in ai.player.get_units_needing_orders():
		if u.can_take("escort") and not u is GuardUnit and ai._order(Orders.mission(u, "escort:%d" % taker.id, ai.player.hex)):
			return


## The rival-held deposit passing `wanted` that's cheapest to reach, if it's
## cheaper than `target` (or there's no project); else null. Rival-held:
## their extractor or conveyor belt is on it.
func _rival_site_before(wanted: Callable, target: Variant) -> Variant:
	var limit := 1 << 30
	if target != null:
		var to_project := ai.sites.line_cost(target, project_kind)
		if to_project >= 0:
			limit = to_project
	var best: Variant = null
	for h in ai.map.tiles:
		var tile: HexTile = ai.map.tiles[h]
		if not tile.has_deposit() or tile.structure_owner == Faction.NONE or ai.map.are_allied(tile.structure_owner, ai.player.id):
			continue
		if tile.structure != Structure.Type.EXTRACTOR and tile.structure != Structure.Type.CONVEYOR:
			continue
		if not wanted.call(tile.deposit.type, ai.player.get_build_distance(h)):
			continue
		if ai.map.find_path(ai.player.hex, h, ai.player.id).is_empty():
			continue
		# Once ours, the line up to it is what it costs (its own structure is there).
		var cost := ai.sites.approach_cost(h)
		if cost >= 0 and cost < limit:
			limit = cost
			best = h
	return best


## Sends idle Builders to the project, one per job we can pay for (the
## Builder pays job by job as it goes), then holds back what the rest of it
## costs and asks the Miner for what's missing - what its next job needs
## first. Builders sent to a repair or link ask for an escort.
func aim_extractor() -> void:
	if project == null:
		return
	var target: Vector2i = project
	var order_kind := "build:" + project_kind
	if project_kind == FobBuildable.ID:
		_aim_fob(target)
		return
	var plan: LineBuildMission = MissionRegistry.create(ai.player, order_kind, target)
	var idle: Array[Unit] = []
	for u in ai.player.get_units_needing_orders():
		if u.can_take("build"):
			idle.append(u)
	# Tiles builders already took materials for aren't up for grabs.
	var claimed := {}
	for u in ai.player.units:
		if u.mission is LineBuildMission and u.mission.target == target:
			var tile: Variant = u.mission.get_claimed_tile()
			if tile != null:
				claimed[tile] = true
	var jobs := plan.take_startable(ai.player, ai.map, ai.player.hex, ai.budget.left.duplicate(), idle.size(), claimed)
	for j in jobs:
		var builder: Unit = idle.pop_front()
		if ai._order(Orders.mission(builder, order_kind, target)):
			ai.budget.spend(builder.materials)
			if project_reason == "repair" or project_reason == "link":
				ai.military.escort_requests.append(builder)
	# What's still to pay for: everything left on the line, less what our
	# Builders are already carrying for it.
	var left := plan.get_total_cost(ai.player, ai.map, ai.player.hex)
	for u in ai.player.units:
		if u.mission is LineBuildMission and u.mission.target == target:
			for type in u.materials:
				left[type] = maxi(left.get(type, 0) - u.materials[type], 0)
	var next_jobs := plan.get_next_jobs(ai.player, ai.map, ai.player.hex)
	if not next_jobs.is_empty():
		for type in next_jobs[0].cost:
			ai.budget.needed_first[type] = true
	ai.budget.save_for(left)


## An FOB needs no line: one idle Builder goes and builds it, once we can
## pay; until then we save up for it.
func _aim_fob(target: Vector2i) -> void:
	for u in ai.player.units:
		if u.mission is BuildMission and u.mission.get_kind() == "build:" + FobBuildable.ID and u.mission.target == target:
			return
	var cost := ai.player.get_buildable(FobBuildable.ID).get_cost_at(ai.player, target)
	for u in ai.player.get_units_needing_orders():
		if u.can_take("build") and Cost.fits(cost, ai.budget.left):
			if ai._order(Orders.mission(u, "build:" + FobBuildable.ID, target)):
				ai.budget.spend(u.materials)
				return
	ai.budget.save_for(cost)


## Deposits passing `wanted` (type, build distance) that we could put an
## extractor on (or reconnect ours to) and a line can reach.
func _open_sites(wanted: Callable) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for h in ai.map.tiles:
		var tile: HexTile = ai.map.tiles[h]
		if not tile.has_deposit() or not _is_open_site(h, tile):
			continue
		if not wanted.call(tile.deposit.type, ai.player.get_build_distance(h)):
			continue
		if ai.sites.line_cost(h, "extractor") >= 0:
			result.append(h)
	return result


## Whether we could build an extractor on deposit tile `h`: nothing there, or
## our own belt - or our own extractor that's been cut off from the hub (the
## line is rebuilt).
func _is_open_site(h: Vector2i, tile: HexTile) -> bool:
	match tile.structure:
		Structure.Type.NONE:
			return true
		Structure.Type.CONVEYOR:
			return tile.structure_owner == ai.player.id
		Structure.Type.EXTRACTOR:
			return tile.structure_owner == ai.player.id and not ai.player.is_supply_connected(h)
	return false


## Control points we could build a command point on (or relink ours to)
## that a line can reach.
func _open_control_points() -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for h in ai.map.control_points:
		var tile := ai.map.get_tile(h)
		var open := false
		match tile.structure:
			Structure.Type.NONE:
				open = true
			Structure.Type.CONVEYOR:
				open = tile.structure_owner == ai.player.id
			Structure.Type.COMMAND_POINT:
				open = tile.structure_owner == ai.player.id and not ai.player.is_supply_connected(h)
		if open and ai.sites.line_cost(h, CommandPointBuildable.ID) >= 0:
			result.append(h)
	return result


## Orders every hub building we're allowed (tech researched, under the
## limit, anything it needs built), in list order (Greenhouses first). Saves
## up for the first one we can't afford yet. Runs before every other aim
## but the hub repair, so buildings go up as soon as they're unlocked.
func aim_buildings() -> void:
	for type in ai.player.building_types:
		var reason := ai.player.get_building_refusal(type.id)
		if reason != "" and not reason.begins_with("need "):
			continue  # Locked, or at its limit.
		var cost := ai.player.get_building_cost()  # Rises with each one ordered.
		if reason == "" and ai.budget.affordable(cost) and ai._order(Orders.build_building(type.id)):
			ai.budget.spend(cost)
			continue
		ai.budget.save_for(cost)
		return

## Hub buildings the AI pushes for before anything else in research: their
## techs (and any tech before them on the same tree) come first, and the
## Miner fetches the Electrum for them as soon as a Titanium and a Sediment
## extractor are online. Once every one
## of these is built, research goes back to the cheapest techs on offer.
const PRIORITY_BUILDINGS: Array[String] = [BarracksBuilding.ID, MedBayBuilding.ID]


## Researches the techs on offer (the next on each tree) that we can afford.
## While a PRIORITY_BUILDINGS tech is still to come, the techs on the way to
## it go first (_on_priority_path()) and the Miner is asked for their
## Electrum once a Titanium and a Sediment extractor are online; otherwise
## it's cheapest first. If the first one is out of reach and `ask_miner`
## (or it's on a priority path and those extractors are online), asks the
## Miner for the Electrum.
func aim_research(ask_miner: bool) -> void:
	if ai.player.tech_trees == null:
		return
	var offered: Array[String] = []
	for tree: Array in ai.player.tech_trees.trees:
		for tech_id: String in tree:
			if not ai.player.has_tech(tech_id):
				if not tech_id in ai.player.research_queue:
					offered.append(tech_id)
				break
	offered.sort_custom(func(a: String, b: String) -> bool:
		var push_a := _on_priority_path(a)
		if push_a != _on_priority_path(b):
			return push_a
		return ai.player.tech_trees.get_cost_of(a) < ai.player.tech_trees.get_cost_of(b))
	var asked := false
	for tech_id in offered:
		var reason := ai.player.get_research_refusal(tech_id)
		var cost := ai.player.get_research_cost(tech_id)
		if reason == "" and ai.budget.affordable(cost) and ai._order(Orders.research(tech_id)):
			ai.budget.spend(cost)
		elif reason.begins_with("need ") and not asked:
			if ask_miner or (_on_priority_path(tech_id) and ai.harvest.core_online()):
				ai.budget.save_for(cost)
			asked = true


## Whether `tech_id` is a tech we still need for one of PRIORITY_BUILDINGS
## we haven't built: that building's tech, or one before it on its tree.
func _on_priority_path(tech_id: String) -> bool:
	var trees := ai.player.tech_trees
	for building_id in PRIORITY_BUILDINGS:
		if ai.player.count_buildings(building_id) > 0:
			continue
		var target := TechList.unlocking_building(building_id)
		if target == null or ai.player.has_tech(target.id):
			continue
		var step := target.id
		while step != "":
			if step == tech_id:
				return true
			step = trees.get_previous(step)
	return false

class_name AiEconomy
extends RefCounted
## The AI's economy (AiController.economy): which phase it's in (Builders
## first, then extractors in order of need), the project the Builders work
## on (an extractor, a command point, or a site to capture), hub buildings
## and research.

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
## The tile the Builders are working on this turn (a deposit, or a control
## point in phase 5), or null.
var project: Variant = null
## What they build there: "extractor" or "command_point".
var project_kind := "extractor"
## A deposit a rival has an extractor or belt on that's nearer than our
## project (passing the same phase's test): Infantry go to capture it, then
## the Builders connect it (see _plan_capture()). Or null.
var capture_site: Variant = null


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


## Works out the extractor phase and picks this turn's project (see the class
## description).
func choose_project() -> void:
	project = null
	project_kind = "extractor"
	var producing := {}  # Types we have an extractor online for.
	for h in ai.player.get_producing_extractors():
		producing[ai.map.get_tile(h).deposit.type] = true
	var biomass := ai.player.get_biomass_production()
	var biomass_ok := biomass < AiController.BIOMASS_TARGET
	var unit_gold: int = ai.player.get_training_cost(ai.player.get_blueprint("Infantry")).get(ResourceDeposit.Type.GOLD, 0)
	var gold_ok := ai.player.get_resource(ResourceDeposit.Type.GOLD) < AiController.GOLD_RESERVE * unit_gold
	var allowed := func(type: ResourceDeposit.Type) -> bool:
		if type == ResourceDeposit.Type.BIOMASS:
			return biomass_ok
		if type == ResourceDeposit.Type.GOLD:
			return gold_ok
		return true
	var milestones: Array = [
		[AiController.Phase.CORE, func(type: ResourceDeposit.Type, distance: int) -> bool:
			return type in [ResourceDeposit.Type.TITANIUM, ResourceDeposit.Type.SEDIMENT] \
				and not producing.has(type) and distance <= AiController.MAX_EXTRACTOR_DISTANCE],
		[AiController.Phase.GOLD, func(type: ResourceDeposit.Type, distance: int) -> bool:
			return type == ResourceDeposit.Type.GOLD and gold_ok and not producing.has(type) \
				and distance <= AiController.MAX_EXTRACTOR_DISTANCE],
		[AiController.Phase.NEAR, func(type: ResourceDeposit.Type, distance: int) -> bool:
			return allowed.call(type) and distance <= AiController.NEAR_EXTRACTOR_RADIUS],
		[AiController.Phase.ELECTRUM, func(type: ResourceDeposit.Type, distance: int) -> bool:
			return type == ResourceDeposit.Type.ELECTRUM and not producing.has(type) \
				and distance <= AiController.ELECTRUM_HARVEST_DISTANCE],
		[AiController.Phase.EXPANSION, func(type: ResourceDeposit.Type, distance: int) -> bool:
			return allowed.call(type) and distance <= _extractor_range(type)],
	]
	extractor_phase = AiController.Phase.EXPANSION
	var chosen: Callable = milestones[-1][1]
	for milestone: Array in milestones:
		var site: Variant = _pick_site(milestone[1])
		if site != null:
			extractor_phase = milestone[0]
			project = site
			chosen = milestone[1]
			break
	# A rival holds a deposit nearer than the one we're building on: take it
	# (see _plan_capture()); once it's ours it's reconnected like any site.
	capture_site = _rival_site_before(chosen, project)
	# Phase 5: command points before more extractors.
	if extractor_phase == AiController.Phase.EXPANSION:
		var point: Variant = _pick_command_point_site()
		if point != null:
			project = point
			project_kind = CommandPointBuildable.ID
	# Starving: food comes first, whatever the phase.
	if biomass < 0:
		var food: Variant = _pick_site(func(type: ResourceDeposit.Type, distance: int) -> bool:
			return type == ResourceDeposit.Type.BIOMASS and distance <= AiController.MAX_EXTRACTOR_DISTANCE)
		if food != null:
			project = food
			project_kind = "extractor"


## The rival-held deposit passing `wanted` with the shortest walk from the
## hub, if that walk is shorter than to `project` (or there's no project);
## else null. Rival-held: their extractor or conveyor belt is on it.
func _rival_site_before(wanted: Callable, target: Variant) -> Variant:
	var limit := 1 << 30
	if target != null:
		var to_project := ai.map.find_path(ai.player.hex, target, ai.player.id)
		if not to_project.is_empty():
			limit = ai.map.get_path_cost(to_project)
	var best: Variant = null
	for h in ai.map.tiles:
		var tile: HexTile = ai.map.tiles[h]
		if not tile.has_deposit() or tile.structure_owner == Faction.NONE or ai.map.are_allied(tile.structure_owner, ai.player.id):
			continue
		if tile.structure != Structure.Type.EXTRACTOR and tile.structure != Structure.Type.CONVEYOR:
			continue
		if not wanted.call(tile.deposit.type, Hex.distance(ai.player.hex, h)):
			continue
		var path := ai.map.find_path(ai.player.hex, h, ai.player.id)
		if path.is_empty():
			continue
		var cost := ai.map.get_path_cost(path)
		if cost < limit:
			limit = cost
			best = h
	return best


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
		if u.can_take("capture") and ai._order(Orders.mission(u, "capture", capture_site)):
			taker = u
			break
	if taker == null:
		return
	for u in ai.player.get_units_needing_orders():
		if u.can_take("escort") and ai._order(Orders.mission(u, "escort:%d" % taker.id, ai.player.hex)):
			return


## Sends idle Builders to the project, one per job we can pay for (the
## Builder pays job by job as it goes), then holds back what the rest of it
## costs and asks the Miner for what's missing - what its next job needs
## first.
func aim_extractor() -> void:
	if project == null:
		return
	var target: Vector2i = project
	var order_kind := "build:" + project_kind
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


## The deposit to build on among those passing `wanted` (type, hex distance
## from the hub), or null: one our Builders are already working on if there
## is one (so they finish what they started), else the shortest walk from the
## hub. Only deposits we can run belts to.
func _pick_site(wanted: Callable) -> Variant:
	var sites := _open_sites(wanted)
	if sites.is_empty():
		return null
	for u in ai.player.units:
		if u.mission is LineBuildMission and u.mission.target in sites:
			return u.mission.target
	for h in sites:
		var m: LineBuildMission = MissionRegistry.create(ai.player, "build:extractor", h)
		if m.plan_route(ai.player, ai.map, ai.player.hex, h).is_empty():
			continue
		# Electrum lines run far out, where foundations are dear: only start
		# one we can pay for in full.
		if ai.map.get_tile(h).deposit.type == ResourceDeposit.Type.ELECTRUM \
				and not Cost.fits(m.get_total_cost(ai.player, ai.map, ai.player.hex), ai.player.inventory):
			continue
		return h
	return null


## Deposits passing `wanted` that we could put an extractor on (or reconnect
## ours to), shortest walk from the hub first. Unreachable ones are left out.
func _open_sites(wanted: Callable) -> Array[Vector2i]:
	var walk := {}
	for h in ai.map.tiles:
		var tile: HexTile = ai.map.tiles[h]
		if not tile.has_deposit() or not _is_open_site(h, tile):
			continue
		if not wanted.call(tile.deposit.type, Hex.distance(ai.player.hex, h)):
			continue
		var path := ai.map.find_path(ai.player.hex, h, ai.player.id)
		if not path.is_empty():
			walk[h] = ai.map.get_path_cost(path)
	var result: Array[Vector2i] = []
	result.assign(walk.keys())
	result.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return walk[a] < walk[b])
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


## The control point to build a command point on (or relink ours to), or
## null: none once we can't build them yet. One our Builders are already on
## if there is one, else the shortest walk from the hub that a line can reach.
func _pick_command_point_site() -> Variant:
	if ai.player.get_buildable_refusal(ai.player.get_buildable(CommandPointBuildable.ID)) != "":
		return null
	var walk := {}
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
		if not open:
			continue
		var path := ai.map.find_path(ai.player.hex, h, ai.player.id)
		if not path.is_empty():
			walk[h] = ai.map.get_path_cost(path)
	var sites: Array = walk.keys()
	sites.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return walk[a] < walk[b])
	for u in ai.player.units:
		if u.mission is LineBuildMission and u.mission.target in sites:
			return u.mission.target
	for h: Vector2i in sites:
		var m: LineBuildMission = MissionRegistry.create(ai.player, "build:" + CommandPointBuildable.ID, h)
		if not m.plan_route(ai.player, ai.map, ai.player.hex, h).is_empty():
			return h
	return null


func _extractor_range(type: ResourceDeposit.Type) -> int:
	return AiController.ELECTRUM_HARVEST_DISTANCE if type == ResourceDeposit.Type.ELECTRUM else AiController.MAX_EXTRACTOR_DISTANCE


## Orders every hub building we're allowed (tech researched, under the
## limit, anything it needs built), in list order (Greenhouses first). Saves
## up for the first one we can't afford yet.
func aim_buildings() -> void:
	for type in ai.player.building_types:
		var reason := ai.player.get_building_refusal(type.id)
		if reason != "" and not reason.begins_with("need "):
			continue  # Locked, or at its limit.
		if reason == "" and ai.budget.affordable(type.cost) and ai._order(Orders.build_building(type.id)):
			ai.budget.spend(type.cost)
			continue
		ai.budget.save_for(type.cost)
		return


## Researches the techs on offer (the next on each tree) that we can afford,
## most useful first (_research_rank()), cheapest on a tie. If the most
## useful one is out of reach and `ask_miner`, asks the Miner for the
## Electrum.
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
		var rank_a := _research_rank(TechList.get_tech(a))
		var rank_b := _research_rank(TechList.get_tech(b))
		if rank_a != rank_b:
			return rank_a < rank_b
		return ai.player.tech_trees.get_cost_of(a) < ai.player.tech_trees.get_cost_of(b))
	var asked := false
	for tech_id in offered:
		var reason := ai.player.get_research_refusal(tech_id)
		var cost := ai.player.get_research_cost(tech_id)
		if reason == "" and ai.budget.affordable(cost) and ai._order(Orders.research(tech_id)):
			ai.budget.spend(cost)
		elif reason.begins_with("need ") and not asked:
			if ask_miner:
				ai.budget.save_for(cost)
			asked = true


## How much we want `tech` (lower first): more Builders and food, then the
## basic buildings, then units, then Weapons for unit types we have, the rest,
## and the Command Points tech last - except in phase 5, where it comes first (we
## build command points then).
func _research_rank(tech: Tech) -> int:
	if tech.builder_limit_bonus > 0:
		return 0
	if tech.building_limit_bonus.has(Greenhouse.ID):
		return 1
	if tech.unlocks_buildings.any(func(b: String) -> bool: return b in [BarracksBuilding.ID, MedBayBuilding.ID, GarageBuilding.ID, HangarBuilding.ID]):
		return 2
	if tech.unlocks_unit != "":
		return 3
	# Weapons techs (Civil Defence, for civilians, is just "the rest").
	if tech.type_damage_attacker >= 0 and tech.type_damage_attacker != Unit.UnitType.CIVILIAN:
		var have := ai.player.units.any(func(u: Unit) -> bool: return u.unit_type == tech.type_damage_attacker)
		return 4 if have else 6
	if tech.unlocks_buildable == CommandPointBuildable.ID:
		return 0 if extractor_phase == AiController.Phase.EXPANSION else 7
	if tech.unlocks_buildable != "":
		return 7
	return 5

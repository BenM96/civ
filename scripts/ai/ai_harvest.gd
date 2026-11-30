class_name AiHarvest
extends RefCounted
## The AI's Miner (AiController.harvest): which deposit it fetches from
## next, for what the AI's aims are short of.

## The controller this belongs to. Held weakly: the controller holds this
## part, and two RefCounted objects holding each other would never be freed.
var ai: AiController:
	get:
		return _ai.get_ref()
var _ai: WeakRef



func _init(p_ai: AiController) -> void:
	_ai = weakref(p_ai)


## Sends the Miner (if idle) out. Once Labwork is researched it only does
## Research; before that, once a Titanium and a Sediment extractor are both
## online, it only fetches Electrum (unless there's no Electrum deposit it
## can harvest - then it carries on as below). Either way, if we're short of Gold with
## no Gold extractor online, it fetches Gold first (off Research if need
## be). Before all that, it fetches what the aims are short of (budget
## wants), highest aim first, counting what's already on its way home. With
## nothing short, it fetches Electrum from phase 3 on (until an extractor
## brings it in), otherwise whichever of Titanium and Sediment we have least
## of (every extractor needs both). It goes to the nearest deposit of the
## most wanted resource it can reach.
func plan_harvesting() -> void:
	var idle: Array[Unit] = []
	for worker in ai.player.get_units_needing_orders():
		if worker.can_take("harvest"):
			idle.append(worker)
	var incoming := _incoming_resources()
	var queue: Array = []
	var lab := ai.player.has_tech(ResearchMission.TECH)
	if lab or _core_online():
		var gold := ResourceDeposit.Type.GOLD
		if _gold_short(incoming):
			for u in ai.player.units:
				if u.mission is ResearchMission and u.can_take("harvest") and ai._order(Orders.cancel_mission(u)):
					idle.append(u)
			queue.append([gold, idle.size()])
		elif lab:
			for worker in idle:
				ai._order(Orders.mission(worker, ResearchMission.kind_name(), ai.player.hex))
			return
		elif not _harvestable_deposits_by_walk({ResourceDeposit.Type.ELECTRUM: true}).is_empty():
			queue.append([ResourceDeposit.Type.ELECTRUM, idle.size()])
		# (No Electrum it can reach: it fetches what's short, as before.)
	if idle.is_empty():
		return
	# What's still to fetch, most wanted first: [[type, amount], ...].
	if queue.is_empty():
		for want in ai.budget.wants:
			var types: Array = want.keys()
			types.sort_custom(func(a: int, b: int) -> bool: return ai.budget.needed_first.has(a) and not ai.budget.needed_first.has(b))
			for type in types:
				var covered: int = mini(incoming.get(type, 0), want[type])
				incoming[type] = incoming.get(type, 0) - covered
				if want[type] - covered > 0:
					queue.append([type, want[type] - covered])
	if queue.is_empty():
		queue.append([_spare_harvest_type(), idle.size()])
	var wanted_types := {}
	for entry in queue:
		wanted_types[entry[0]] = true
	var deposits := _harvestable_deposits_by_walk(wanted_types)
	var reserved := {}  # Deposit -> our workers already heading there.
	for u in ai.player.units:
		if u.mission is HarvestMission:
			reserved[u.mission.target] = reserved.get(u.mission.target, 0) + 1
	for worker in idle:
		for entry in queue:
			if entry[1] <= 0:
				continue
			var sent := false
			for h: Vector2i in deposits:
				var deposit := ai.map.get_tile(h).deposit
				if deposit == null or deposit.type != entry[0]:
					continue
				var per_trip := ResourceDeposit.get_info(deposit.type).harvest_amount
				if deposit.amount <= reserved.get(h, 0) * per_trip:
					continue  # Others will empty it before this worker gets there.
				if ai._order(Orders.mission(worker, "harvest", h)):
					reserved[h] = reserved.get(h, 0) + 1
					entry[1] -= per_trip
					sent = true
					break
			if sent:
				break


## Whether a Titanium and a Sediment extractor are both online.
func _core_online() -> bool:
	var producing := {}
	for h in ai.player.get_producing_extractors():
		producing[ai.map.get_tile(h).deposit.type] = true
	return producing.has(ResourceDeposit.Type.TITANIUM) and producing.has(ResourceDeposit.Type.SEDIMENT)


## Whether an aim is short of Gold that isn't already on its way (in
## `incoming`), with no Gold extractor online to bring it in.
func _gold_short(incoming: Dictionary) -> bool:
	var gold := ResourceDeposit.Type.GOLD
	if ai.player.get_income().get(gold, 0.0) > 0:
		return false
	var short := 0
	for want in ai.budget.wants:
		short += want.get(gold, 0)
	return short > incoming.get(gold, 0)


## What the Miner fetches when nothing is short (see plan_harvesting()).
func _spare_harvest_type() -> ResourceDeposit.Type:
	var electrum := ResourceDeposit.Type.ELECTRUM
	if ai.economy.extractor_phase >= AiController.Phase.NEAR and ai.player.get_income().get(electrum, 0.0) <= 0 \
			and ai._can_gather_all({electrum: 1}):
		return electrum
	var titanium := ResourceDeposit.Type.TITANIUM
	var sediment := ResourceDeposit.Type.SEDIMENT
	return titanium if ai.player.get_resource(titanium) <= ai.player.get_resource(sediment) else sediment


## Unmined deposits of the wanted resource types within harvesting range,
## shortest walk from the hub first (deposits we can't reach are left out).
## A deposit with an extractor on its way (a foundation or belt laid there)
## is still harvested until the extractor is built.
func _harvestable_deposits_by_walk(wanted: Dictionary) -> Array[Vector2i]:
	var walk := {}
	for h in ai.map.tiles:
		var tile: HexTile = ai.map.tiles[h]
		if not tile.has_deposit() or not wanted.has(tile.deposit.type):
			continue
		if not ResourceDeposit.get_info(tile.deposit.type).can_harvest:
			continue  # Extractors only.
		if tile.structure == Structure.Type.EXTRACTOR:
			continue  # Already being mined.
		if Hex.distance(ai.player.hex, h) > harvest_range(tile.deposit.type):
			continue
		var path := ai.map.find_path(ai.player.hex, h, ai.player.id)
		if not path.is_empty():
			walk[h] = ai.map.get_path_cost(path)
	var result: Array[Vector2i] = []
	result.assign(walk.keys())
	result.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return walk[a] < walk[b])
	return result


## How far the Miner will go to harvest `type`.
func harvest_range(type: ResourceDeposit.Type) -> int:
	return AiController.ELECTRUM_HARVEST_DISTANCE if type == ResourceDeposit.Type.ELECTRUM else AiController.MAX_HARVEST_DISTANCE


## Resources our units are bringing home: carried, or about to be harvested.
func _incoming_resources() -> Dictionary:
	var incoming := {}
	for u in ai.player.units:
		for type in u.cargo:
			incoming[type] = incoming.get(type, 0) + u.cargo[type]
		if u.mission is HarvestMission:
			var tile := ai.map.get_tile(u.mission.target)
			if tile and tile.has_deposit():
				var amount := ResourceDeposit.get_info(tile.deposit.type).harvest_amount
				incoming[tile.deposit.type] = incoming.get(tile.deposit.type, 0) + amount
	return incoming

extends AiHarvest
## The "tk_elec" Miner: as the base AI until a Titanium and a Sediment
## extractor are online; then one load of Gold, then only Electrum - or
## Research once Labwork is in. With no Electrum (or Gold) deposit it can
## reach, it carries on as the base AI does.

## Whether it has been sent for its one load of Gold.
var _gold_fetched := false


func plan_harvesting() -> void:
	var lab := ai.player.has_tech(ResearchMission.TECH)
	if not lab and not core_online():
		super()
		return
	var idle: Array[Unit] = []
	for worker in ai.player.get_units_needing_orders():
		if worker.can_take("harvest"):
			idle.append(worker)
	if idle.is_empty():
		return
	if lab:
		for worker in idle:
			ai._order(Orders.mission(worker, ResearchMission.kind_name(), ai.player.hex))
		return
	var gold := ResourceDeposit.Type.GOLD
	var electrum := ResourceDeposit.Type.ELECTRUM
	var wanted := gold if not _gold_fetched else electrum
	var deposits := _harvestable_deposits_by_walk({wanted: true})
	if deposits.is_empty() and wanted == gold:
		_gold_fetched = true  # No Gold to fetch: straight on to Electrum.
		wanted = electrum
		deposits = _harvestable_deposits_by_walk({wanted: true})
	if deposits.is_empty():
		super()
		return
	for worker in idle:
		for h: Vector2i in deposits:
			if ai._order(Orders.mission(worker, "harvest", h)):
				if wanted == gold:
					_gold_fetched = true
				break

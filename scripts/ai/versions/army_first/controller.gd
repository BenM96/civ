extends AiController
## AI version "army_first": in the early phases (before Expansion) it trains
## its army before saving for the next extractor, as the base AI only does
## once it reaches Expansion.


func take_turn(turn: int) -> void:
	_rng.seed = hash([map.last_seed, turn, player.id])
	budget.left = player.inventory.duplicate()
	budget.wants = []
	budget.needed_first = {}
	military.escort_requests.clear()
	seen = Visibility.compute(map, player)
	# A damaged hub is repaired first (losing it loses the game).
	if player.get_hub_repair_refusal() == "" and _order(Orders.repair_hub()):
		budget.spend(Player.HUB_REPAIR_COST)
	# Then every hub building it's allowed, as soon as it's unlocked (saving
	# up and sending the Miner for any it can't afford yet).
	economy.aim_buildings()
	economy.choose_project()
	economy.phase = Phase.WORKFORCE if economy.wants_workforce() else economy.extractor_phase
	economy.aim_workers()
	if economy.extractor_phase == Phase.EXPANSION:
		military.aim_army()
		economy.aim_extractor()
		economy.aim_research(true)
	else:
		military.aim_army()  # Army before the next extractor.
		economy.aim_extractor()
		economy.aim_research(economy.extractor_phase >= Phase.NEAR)
	harvest.plan_harvesting()
	military.plan_healing()
	military.plan_medics()
	military.plan_attack_wave()
	military.plan_qrf()
	military.plan_escorts()
	economy.plan_capture()
	military.plan_air()

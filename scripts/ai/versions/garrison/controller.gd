extends AiController
## AI version "garrison": keeps a standing army. While it has fewer fighting
## units (not counting Guards) than army_floor(), the next one is paid for
## before hub buildings and the extractor project - the base AI pays for
## those first, and their savings can starve the army for hundreds of turns.


## The army it won't go below: 4, and 1 more for every 4 extractors.
func army_floor() -> int:
	return 4 + player.get_producing_extractors().size() / 4


## Our fighting units, not Guards, counting any in training.
func army_size() -> int:
	var count := 0
	for u in player.units:
		if u.unit_type != Unit.UnitType.CIVILIAN and not u is GuardUnit:
			count += 1
	for t in player.training_queue:
		if t.blueprint.unit_type != Unit.UnitType.CIVILIAN:
			count += 1
	return count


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
	if army_size() < army_floor():
		military.aim_army()  # The standing army comes first.
	economy.aim_buildings()
	economy.choose_project()
	economy.phase = Phase.WORKFORCE if economy.wants_workforce() else economy.extractor_phase
	economy.aim_workers()
	if economy.extractor_phase == Phase.EXPANSION:
		military.aim_army()
		economy.aim_extractor()
		economy.aim_research(true)
	else:
		economy.aim_extractor()
		economy.aim_research(economy.extractor_phase >= Phase.NEAR)
		military.aim_army()
	harvest.plan_harvesting()
	military.plan_healing()
	military.plan_medics()
	military.plan_attack_wave()
	military.plan_qrf()
	military.plan_escorts()
	economy.plan_capture()
	military.plan_air()

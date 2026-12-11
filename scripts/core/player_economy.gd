class_name PlayerEconomy
extends RefCounted
## A colony's economy (Player.economy): its stockpile, paying for things,
## what it makes and eats each turn (extractors, buildings, Research,
## Biomass upkeep), and starvation.

## HP a starving unit loses each turn (see starve()).
const STARVE_DAMAGE := 1

var player: Player
## Stockpiled resources: ResourceDeposit.Type -> int.
var inventory: Dictionary = {}
## Extractor hex -> hundredths of a unit mined towards its next delivery.
var _extractor_progress: Dictionary = {}
## Hundredths of a unit of Electrum made by units on Research (see
## ResearchMission) towards the next whole one.
var _research_progress := 0


func _init(p_player: Player) -> void:
	player = p_player


## What every building in the hub produces in a turn: Type -> int.
func get_building_output() -> Dictionary:
	var total := {}
	for b in player.buildings:
		for type in b.output:
			total[type] = total.get(type, 0) + b.output[type]
	return total


## Hands the hub's resources to `unit` to carry for a job (Unit.materials).
## Returns false (taking nothing) if the stockpile can't cover `cost`.
func give_materials(unit: Unit, cost: Dictionary) -> bool:
	if not pay(cost):
		return false
	unit.add_materials(cost)
	return true


## Puts whatever `unit` is carrying for its job back in the stockpile.
## Returns what came back.
func take_back_materials(unit: Unit) -> Dictionary:
	var returned := unit.take_materials()
	change_resources(returned, 1)
	return returned


## Adds to the stockpile. Resources that aren't stored (Biomass - see
## ResourceType.stored) are ignored: they count as production instead. Gold
## stops at get_gold_cap(): anything past it is lost (Gold already over the
## cap, e.g. after a cancelled unit, is kept).
func add_resource(type: ResourceDeposit.Type, amount: int) -> void:
	if not ResourceDeposit.get_info(type).stored:
		return
	var total := get_resource(type) + amount
	if type == ResourceDeposit.Type.GOLD and amount > 0:
		total = mini(total, maxi(get_gold_cap(), get_resource(type)))
	inventory[type] = total
	player.inventory_changed.emit()


func get_resource(type: ResourceDeposit.Type) -> int:
	return inventory.get(type, 0)


## The most Gold the stockpile holds: the most Gold any unit costs to train
## next (1, plus 1 for every military unit trained - see
## PlayerTraining.get_training_cost()). Gold is only spent on units.
func get_gold_cap() -> int:
	var most := 0
	for bp in player.blueprints:
		most = maxi(most, player.get_training_cost(bp).get(ResourceDeposit.Type.GOLD, 0))
	return most


## Takes `cost` from the stockpile if the colony can afford it. Returns
## whether it did.
func pay(cost: Dictionary) -> bool:
	if not can_afford(cost):
		return false
	change_resources(cost, -1)
	return true


func can_afford(cost: Dictionary) -> bool:
	return Cost.fits(cost, inventory)


func change_resources(cost: Dictionary, direction: int) -> void:
	if cost.is_empty():
		return
	for type in cost:
		inventory[type] = get_resource(type) + cost[type] * direction
	player.inventory_changed.emit()


## Biomass made per turn (Greenhouses and Biomass extractors) less what every
## unit eats. Below zero (a lost extractor, say) no more units can be trained
## (see PlayerTraining), and a unit starves a little each turn (see starve()).
func get_biomass_production() -> float:
	return get_net_income()[ResourceDeposit.Type.BIOMASS]


## "Starvation" step: if biomass production is below zero, one unit goes
## hungry and loses STARVE_DAMAGE HP - the most injured military unit first
## (ties at random, so healthy ones go at random), and the Miner and
## Builders only once nobody else is left. At 0 HP it dies. Battle group
## stars and Guards eat nothing, so never starve. Returns what happened (for
## the event log and the starvation popup):
## {"unit": its name, "hp": HP left, "max_hp", "died": bool, "production":
## before, "after": production now, "eaten": what the units ate, "units": how
## many there were}, or {} if nobody starved.
func starve(rng: RandomNumberGenerator) -> Dictionary:
	var production := get_biomass_production()
	if production >= 0:  # (Units in training count, but never starve.)
		return {}
	var others: Array[Unit] = []
	var civilians: Array[Unit] = []
	for u in player.units:
		if u is BattleGroupUnit or u is GuardUnit or u.upkeep <= 0 or u.health <= 0:
			continue  # Eats nothing (or already dead).
		if UnitTypeInfo.of(u.unit_type).starves_last:
			civilians.append(u)
		else:
			others.append(u)
	if others.is_empty() and civilians.is_empty():
		return {}
	var victim := _most_injured(others if not others.is_empty() else civilians, rng)
	var report := {"unit": victim.display_name, "production": production,
		"eaten": get_upkeep(), "units": player.units.size(), "max_hp": victim.max_health}
	# Straight off its HP - not held back for a battle replay like a hit.
	victim.health -= STARVE_DAMAGE
	victim.queue_redraw()
	victim.state_changed.emit(victim)
	report["hp"] = maxi(victim.health, 0)
	report["died"] = victim.health <= 0
	if report["died"]:
		player.remove_unit(victim)
		player.unit_event.emit("%s has starved to death - biomass production is %s a turn" % [
			victim.display_name, ResourceDeposit.format_change(production)])
	else:
		player.unit_event.emit("%s is starving: -%d HP (%d/%d) - biomass production is %s a turn" % [
			victim.display_name, STARVE_DAMAGE, victim.health, victim.max_health, ResourceDeposit.format_change(production)])
	report["after"] = get_biomass_production()
	return report


## The unit with the lowest share of its HP left; a random one of those tied.
static func _most_injured(candidates: Array[Unit], rng: RandomNumberGenerator) -> Unit:
	var lowest := INF
	var tied: Array[Unit] = []
	for u in candidates:
		var share := float(u.health) / u.max_health
		if share < lowest - 0.0001:
			lowest = share
			tied.clear()
		if share < lowest + 0.0001:
			tied.append(u)
	return tied[rng.randi_range(0, tied.size() - 1)]


## Biomass eaten per turn by all of this hub's units, counting the ones in
## training: their food is set aside from the moment they're ordered.
func get_upkeep() -> int:
	var total := 0
	for u in player.units:
		total += u.upkeep
	for order in player.training_queue:
		total += order.blueprint.upkeep
	return total


## Overall change per turn, on average: extractors + buildings - unit
## upkeep. Type -> float (may be fractional or negative).
func get_net_income() -> Dictionary:
	var net := get_income()
	var made := get_building_output()
	for type in made:
		net[type] = net.get(type, 0.0) + made[type]
	var biomass := ResourceDeposit.Type.BIOMASS
	net[biomass] = net.get(biomass, 0.0) - get_upkeep()
	return net


## Resources delivered per turn by the supply network, on average:
## Type -> float.
func get_income() -> Dictionary:
	var income := {}
	for h in player.get_producing_extractors():
		var type := player.map.get_tile(h).deposit.type
		income[type] = income.get(type, 0.0) + player.get_extractor_output(type)
	var research := get_research_electrum()
	if research > 0.0:
		var electrum := ResourceDeposit.Type.ELECTRUM
		income[electrum] = income.get(electrum, 0.0) + research
	return income


## Electrum a turn made by units on Research (the Miner, with Labwork).
func get_research_electrum() -> float:
	var total := 0.0
	for u in player.units:
		if u.mission is ResearchMission and (u.mission as ResearchMission).is_researching():
			total += ResearchMission.ELECTRUM_PER_TURN
	return total


## Units on Research add their Electrum (counted in hundredths, like an
## extractor's; every full 100 is 1 Electrum).
func process_research() -> void:
	_research_progress += roundi(get_research_electrum() * 100)
	var whole := _research_progress / 100
	_research_progress %= 100
	if whole > 0:
		add_resource(ResourceDeposit.Type.ELECTRUM, whole)


## Each producing extractor adds its output to its progress (in hundredths);
## every full 100 delivers 1 unit from its deposit (deposits never run out).
func process_extractors() -> void:
	# Forget progress on tiles that are no longer our extractors.
	for h in _extractor_progress.keys():
		var tile := player.map.get_tile(h)
		if tile.structure != Structure.Type.EXTRACTOR or tile.structure_owner != player.id:
			_extractor_progress.erase(h)
	for h in player.get_producing_extractors():
		var deposit := player.map.get_tile(h).deposit
		var rate := roundi(player.get_extractor_output(deposit.type) * 100)
		var progress: int = _extractor_progress.get(h, 0) + rate
		var whole := progress / 100
		_extractor_progress[h] = progress % 100
		if whole > 0:
			add_resource(deposit.type, whole)



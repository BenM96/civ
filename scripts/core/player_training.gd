class_name PlayerTraining
extends RefCounted
## A colony's unit training (Player.training): the queue, what each unit
## costs and why it can't be trained yet.

var player: Player
## Only the first order progresses; the rest wait their turn.
var training_queue: Array[Player.TrainingOrder] = []
## Military units (not civilians) we've paid to train so far, cancelled
## orders aside. Each makes the next military unit cost 1 more Gold (see
## get_training_cost()). Part of the saved game.
var military_trained := 0


func _init(p_player: Player) -> void:
	player = p_player


## What training one more of `blueprint` costs: its base price, and for a
## military unit (anything but a civilian) 1 more Gold for every military
## unit we've trained before (military_trained).
func get_training_cost(blueprint: UnitBlueprint) -> Dictionary:
	var cost := blueprint.base_cost.duplicate()
	if is_military(blueprint) and military_trained > 0:
		var gold := ResourceDeposit.Type.GOLD
		cost[gold] = cost.get(gold, 0) + military_trained
	return cost


## Fighting units: everything but civilians (Miner, Builder).
static func is_military(blueprint: UnitBlueprint) -> bool:
	return blueprint.unit_type != Unit.UnitType.CIVILIAN


## Whether the room that holds `blueprint` while training (its quarters)
## is open, i.e. its building has been built.
func has_training_building(blueprint: UnitBlueprint) -> bool:
	return get_missing_training_building(blueprint) == ""


## The building `blueprint` needs before it can train, or "" if none.
func get_missing_training_building(blueprint: UnitBlueprint) -> String:
	for room in player.rooms:
		if room.holds_training(blueprint) and not player.is_room_open(room):
			return room.required_building
	return ""


## Why `blueprint` can't be trained at all right now (e.g. "needs a
## Barracks"), or "" if it can - not counting whether we can afford it. A
## unit needs the room that holds it while training (its quarters) to be
## built, and its unlock tech if it has one (see TechList); the Miner and
## Builders are capped (get_unit_limit()).
func get_training_refusal(blueprint: UnitBlueprint) -> String:
	if not player.has_unit_tech(blueprint):
		return "needs the %s tech" % TechList.unlocking_unit(blueprint.unit_name).display_name
	var missing := get_missing_training_building(blueprint)
	if missing != "":
		return "needs a %s" % Building.get_name_for(missing)
	var limit := player.get_unit_limit(blueprint.unit_name)
	if limit >= 0 and player.count_units_named(blueprint.unit_name) >= limit:
		return "%s limit reached (%d)" % [blueprint.unit_name, limit]
	# Never train a unit we couldn't feed (production already counts the
	# ones in training - see get_upkeep()).
	var after := player.get_biomass_production() - blueprint.upkeep
	if after < 0:
		return "not enough biomass (would be %s a turn)" % ResourceDeposit.format_change(after)
	return ""


## Pays for and queues a new unit. Returns false if we can't afford it or
## haven't the building it needs.
func queue_training(blueprint: UnitBlueprint) -> bool:
	var cost := get_training_cost(blueprint)
	if not player.can_afford(cost) or get_training_refusal(blueprint) != "":
		return false
	player.change_resources(cost, -1)
	training_queue.append(Player.TrainingOrder.new(blueprint, cost))
	if is_military(blueprint):
		military_trained += 1
	player.unit_event.emit("Started training a %s (%s)" % [blueprint.unit_name, Cost.format(cost)])
	player.training_changed.emit()
	return true


## Removes an order from the queue and refunds what was paid for it.
func cancel_training(index: int) -> bool:
	if index < 0 or index >= training_queue.size():
		return false
	var order := training_queue[index]
	training_queue.remove_at(index)
	player.change_resources(order.paid, 1)
	if is_military(order.blueprint):
		military_trained = maxi(military_trained - 1, 0)
	player.unit_event.emit("Cancelled %s training (refunded %s)" % [order.blueprint.unit_name, Cost.format(order.paid)])
	player.training_changed.emit()
	return true


func process_training() -> void:
	if training_queue.is_empty():
		return
	var order := training_queue[0]
	order.turns_left -= 1
	if order.turns_left <= 0:
		training_queue.remove_at(0)
		var unit := order.blueprint.create_unit()
		player.add_unit(unit)
		player.unit_event.emit("%s has finished training and is ready for orders" % unit.display_name)
		player.unit_trained.emit(unit)
	player.training_changed.emit()

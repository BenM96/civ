class_name AiBudget
extends RefCounted
## What the AI can spend this turn (AiController.budget): the stockpile it
## starts the turn with, less what each order takes, highest aim first;
## what an aim it can't afford yet holds back; and what the Miner is asked
## to fetch.

## The controller this belongs to. Held weakly: the controller holds this
## part, and two RefCounted objects holding each other would never be freed.
var ai: AiController:
	get:
		return _ai.get_ref()
var _ai: WeakRef
## What this turn's orders and savings haven't spoken for yet: Type -> int.
var left: Dictionary = {}
## What each aim is short of (Type -> amount), highest aim first, for the
## Miner to fetch.
var wants: Array[Dictionary] = []
## The resource types the project's next job needs (fetched first within the
## project's want).
var needed_first: Dictionary = {}


func _init(p_ai: AiController) -> void:
	_ai = weakref(p_ai)


func affordable(cost: Dictionary) -> bool:
	return Cost.fits(cost, left)


func spend(cost: Dictionary) -> void:
	for type in cost:
		left[type] = left.get(type, 0) - cost[type]


## An aim can't afford `cost` yet: hold back what we do have towards it (so
## lower aims don't spend it) and ask the Miner for the rest.
func save_for(cost: Dictionary) -> void:
	var short := {}
	for type in cost:
		var have := maxi(left.get(type, 0), 0)
		if have < cost[type]:
			short[type] = cost[type] - have
		left[type] = maxi(have - cost[type], 0)
	if not short.is_empty() and ai._can_gather_all(short):
		wants.append(short)


## Trains `bp` if the queue is free and it fits the budget; otherwise saves
## up for it. (One unit in training at a time.)
func train(bp: UnitBlueprint) -> void:
	if not ai.player.training_queue.is_empty():
		return
	var cost := ai.player.get_training_cost(bp)
	if affordable(cost) and ai._order(Orders.train(bp.unit_name)):
		spend(cost)
	else:
		save_for(cost)

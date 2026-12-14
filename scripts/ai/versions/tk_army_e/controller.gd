extends "res://scripts/ai/versions/tk_army/controller.gd"
## AI version "tk_army_e": "tk_army" that values deposits differently:
##   - Electrum counts as ELECTRUM_WEIGHT deposits when it picks a region to
##     expand into (see exp_open's region_value());
##   - with PLENTY or more of a resource in store, that resource's deposits
##     aren't worth anything to it - in a region, or as its next extractor
##     (economy.gd) - until it's used some.

const ELECTRUM_WEIGHT := 4.0
const PLENTY := 30


func _init(p_player: Player, p_map: HexMap, p_orders: Orders) -> void:
	super(p_player, p_map, p_orders)
	economy = preload("economy.gd").new(self)


## Whether deposits of `type` are worth building on: not while we've
## PLENTY of it in store.
func values_deposit(type: ResourceDeposit.Type) -> bool:
	return player.get_resource(type) < PLENTY


func deposit_weight(type: ResourceDeposit.Type) -> float:
	if not values_deposit(type):
		return 0.0
	if type == ResourceDeposit.Type.ELECTRUM:
		return ELECTRUM_WEIGHT
	return super(type)

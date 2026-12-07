extends "res://scripts/ai/versions/exp_early/controller.gd"
## AI version "exp_hunt": "exp_early" with hunting raids - every rival
## structure is weighed by what it is worth against how far it is, and the
## whole army at home goes for the best one it outnumbers the defenders of
## (see military.gd).


func _init(p_player: Player, p_map: HexMap, p_orders: Orders) -> void:
	super(p_player, p_map, p_orders)
	military = preload("military.gd").new(self)

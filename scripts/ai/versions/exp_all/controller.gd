extends "res://scripts/ai/versions/exp_early/controller.gd"
## AI version "exp_all": "exp_early" with all-in raiding - its whole army
## goes out whenever there's a target it can win at, rather than waiting
## until it outnumbers everything the rival has on QRF (see military.gd).


func _init(p_player: Player, p_map: HexMap, p_orders: Orders) -> void:
	super(p_player, p_map, p_orders)
	military = preload("military.gd").new(self)

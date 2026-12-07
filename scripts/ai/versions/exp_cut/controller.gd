extends "res://scripts/ai/versions/exp_early/controller.gd"
## AI version "exp_cut": "exp_early" with cutting raids - hunting raids
## (exp_hunt) that value a rival belt by how many of their structures it
## alone links to their hub, so it goes for choke points (see military.gd).


func _init(p_player: Player, p_map: HexMap, p_orders: Orders) -> void:
	super(p_player, p_map, p_orders)
	military = preload("military.gd").new(self)

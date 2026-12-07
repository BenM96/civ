extends "res://scripts/ai/versions/tk/controller.gd"
## AI version "tk_hunt": "tk" whose raids, when it isn't taking an area,
## are exp_hunt's (see military.gd).


func _init(p_player: Player, p_map: HexMap, p_orders: Orders) -> void:
	super(p_player, p_map, p_orders)
	military = preload("military.gd").new(self)

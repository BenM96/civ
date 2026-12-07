extends "res://scripts/ai/versions/garrison/controller.gd"
## AI version "g_depot": "garrison" that values Supply Depots for
## their free Guards too, not just for cheaper lines (see sites.gd).


func _init(p_player: Player, p_map: HexMap, p_orders: Orders) -> void:
	super(p_player, p_map, p_orders)
	sites = preload("sites.gd").new(self)

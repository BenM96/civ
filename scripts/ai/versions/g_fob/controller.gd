extends "res://scripts/ai/versions/garrison/controller.gd"
## AI version "g_fob": "garrison" with bolder FOB placement (see
## sites.gd).


func _init(p_player: Player, p_map: HexMap, p_orders: Orders) -> void:
	super(p_player, p_map, p_orders)
	sites = preload("sites.gd").new(self)

extends "res://scripts/ai/versions/garrison/controller.gd"
## AI version "wf_garrison": the "garrison" AI's standing army with the
## "workforce" AI's economy (Workforce techs first).


func _init(p_player: Player, p_map: HexMap, p_orders: Orders) -> void:
	super(p_player, p_map, p_orders)
	economy = preload("res://scripts/ai/versions/workforce/economy.gd").new(self)

extends "res://scripts/ai/versions/wf_garrison/controller.gd"
## AI version "wf_g_home": "wf_garrison", but raids leave a home guard
## behind (see military.gd), so the hub isn't left empty while the army is
## away.


func _init(p_player: Player, p_map: HexMap, p_orders: Orders) -> void:
	super(p_player, p_map, p_orders)
	military = preload("military.gd").new(self)

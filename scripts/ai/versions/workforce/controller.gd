extends AiController
## AI version "workforce": researches the Workforce techs (more Builders)
## before anything else - see economy.gd.


func _init(p_player: Player, p_map: HexMap, p_orders: Orders) -> void:
	super(p_player, p_map, p_orders)
	economy = preload("economy.gd").new(self)

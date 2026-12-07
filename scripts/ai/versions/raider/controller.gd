extends AiController
## AI version "raider": raids as soon as its party at home matches the
## rival's QRF (the base AI waits until it outnumbers it) - see military.gd.


func _init(p_player: Player, p_map: HexMap, p_orders: Orders) -> void:
	super(p_player, p_map, p_orders)
	military = preload("military.gd").new(self)

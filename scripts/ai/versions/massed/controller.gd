extends AiController
## AI version "massed": raids only with a big party - twice the rival's
## QRF plus 2 - see military.gd.


func _init(p_player: Player, p_map: HexMap, p_orders: Orders) -> void:
	super(p_player, p_map, p_orders)
	military = preload("military.gd").new(self)

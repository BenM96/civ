extends "res://scripts/ai/versions/tk_army/controller.gd"
## AI version "tk_elec": "tk_army" going for Electrum the way a player does:
##   - once every deposit near the hub has an extractor, every Electrum
##     deposit it can reach gets one before it expands further
##     (economy.gd);
##   - once a Titanium and a Sediment extractor are online, the Miner
##     fetches one load of Gold, then only Electrum (Research once Labwork
##     is in, which makes Electrum too) (harvest.gd);
##   - it trains the best unit it can afford: the one doing most damage
##     to the army of the rival it's after, the dearer on a tie
##     (military.gd).


func _init(p_player: Player, p_map: HexMap, p_orders: Orders) -> void:
	super(p_player, p_map, p_orders)
	economy = preload("economy.gd").new(self)
	harvest = preload("harvest.gd").new(self)
	military = preload("military.gd").new(self)

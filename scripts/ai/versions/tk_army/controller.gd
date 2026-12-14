extends "res://scripts/ai/versions/tk/controller.gd"
## AI version "tk_army": "tk" with a different army (military.gd):
##   - once it has a Barracks and a Med Bay, units come before more hub
##     buildings (economy.gd);
##   - it trains the unit it has fewest of among every one it can train, so
##     it keeps an even mix;
##   - it raids whenever its whole army is at full health (nothing is
##     threatening it), even with no target it can beat.


func _init(p_player: Player, p_map: HexMap, p_orders: Orders) -> void:
	super(p_player, p_map, p_orders)
	economy = preload("economy.gd").new(self)
	military = preload("military.gd").new(self)


## Whether every land fighting unit we have (not Guards) is at full
## health - nobody's been hurt, so nothing's threatening us.
func army_at_full_health() -> bool:
	for u in player.units:
		if u is GuardUnit or u.flies or u.unit_type == Unit.UnitType.CIVILIAN:
			continue
		if u.health < u.max_health:
			return false
	return true

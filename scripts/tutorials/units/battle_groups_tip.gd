class_name BattleGroupsTip
extends Tutorial
## The second ground fighting unit trained (Guards don't count).


func _init() -> void:
	super("battle_groups", "Battle Groups", Tutorials.UNIT_TRAINED,
		"You now have more than one fighting unit. Battle groups let them take orders together.\n\n" +
		"Open Battle Groups (G) and drag units into a group. Each group gets a gold star on the " +
		"map: give the star an order in Mission Briefing and the whole group goes - units that " +
		"can do the mission do it, and the rest escort the star.\n\n" +
		"The group moves as one, at its slowest unit's pace; units that break head home and " +
		"the rest carry on. Back home it regroups, and the star is ready for orders once everyone " +
		"is back (units that joined while out too) and healed. Infantry and armour can " +
		"join groups; aircraft and Guards can't.")


func matches(data: Dictionary, player: Player) -> bool:
	var unit: Unit = data.get("unit")
	if unit == null or not _groupable(unit):
		return false
	return player.units.filter(_groupable).size() >= 2


static func _groupable(unit: Unit) -> bool:
	return unit.unit_type in [Unit.UnitType.INFANTRY, Unit.UnitType.ARMOUR] \
		and not unit is GuardUnit and not unit is BattleGroupUnit

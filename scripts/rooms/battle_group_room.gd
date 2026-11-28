class_name BattleGroupRoom
extends Room
## Where units in a battle group wait at home: they get their orders from
## their group (see BattleGroups), never from Mission Briefing. A group's
## own unit (BattleGroupUnit) waits here too while it regroups - until all of
## its units are home and healed, when it goes to Mission Briefing for the
## group's next order - and while the player has it standing by.
##
## Units only come here by joining a group in the Battle Groups panel. A
## group's unit can be dragged in (to stand by) and out to Mission Briefing.

const ID := "battle_groups"


func _init() -> void:
	id = ID
	display_name = "Battle Groups"
	description = "Units in a battle group wait here for their group's orders (they never go to Mission Briefing). Put units in groups in the Battle Groups panel (G).\nEach group's star waits here until all of its units are home and healed, then goes to Mission Briefing to get the group's next order. Drag a star here to keep its group standing by."


func get_refusal(unit: Unit) -> String:
	if unit is BattleGroupUnit:
		return ""
	return "units join battle groups in the Battle Groups panel (G)"


func get_activity_text(unit: Unit) -> String:
	var groups := unit.player.battle_groups if unit.player else null
	if groups == null:
		return super(unit)
	if unit is BattleGroupUnit:
		return groups.get_waiting_text(unit as BattleGroupUnit)
	var group := groups.get_group_of(unit)
	return "Waiting for %s" % (group.display_name if group else "its battle group")

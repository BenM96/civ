class_name GroupsPanelTip
extends PanelTip
## The Battle Groups panel was opened for the first time.


func _init() -> void:
	super("panel_groups", "Battle Groups", Hud.Section.GROUPS,
		"Battle Groups (G): drag ground units from the list on the left into a group, or back " +
		"out. The group then takes orders together, through its gold star in Mission Briefing. " +
		"A unit put in a group that's out moves to the group's base, then goes out to escort " +
		"its star for the rest of the mission.\n\n" +
		"A new group is based at the hub. Each group shows where it's based, and has Show (centre the map on it), Recall (call " +
		"the whole group home, wherever its units are) and Rebase (pick your hub or an FOB: the " +
		"whole group is based there at once, even while some units are healing). A unit out on " +
		"the map away from its group gets a Show of its own.")

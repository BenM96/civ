class_name ResearchPanelTip
extends PanelTip
## The Research panel was opened for the first time.


func _init() -> void:
	super("panel_research", "Research", Hud.Section.RESEARCH,
		"Research (R) unlocks new units, buildings, structures and missions. Techs are paid in " +
		"Electrum and finish at the end of the turn. Each tree is researched in order, from " +
		"its first tier up. Hover over a tech to see what it unlocks.")

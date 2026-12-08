class_name BriefingPanelTip
extends PanelTip
## The Mission Briefing panel was opened for the first time.


func _init() -> void:
	super("panel_briefing", "Mission Briefing", Hud.Section.BRIEFING,
		"Mission Briefing (M) lists the units waiting for orders. Pick a mission for one, then " +
		"click its target on the map (right-click or Esc to cancel). Some missions can be " +
		"repeated a number of times, or forever.\n\n" +
		"A battle group gets its orders here through its gold star. Aircraft get theirs in Air " +
		"Command (C) instead.")

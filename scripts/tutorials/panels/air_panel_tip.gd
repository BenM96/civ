class_name AirPanelTip
extends PanelTip
## The Air Command panel was opened for the first time.


func _init() -> void:
	super("panel_air", "Air Command", Hud.Section.AIR,
		"Air Command (C) is where your aircraft get their orders. Drag each between:\n" +
		"  - Intercept: stands by to chase enemy aircraft in your territory - one more of yours " +
		"than theirs goes up, the rest stay in reserve.\n" +
		"  - Standby: waits in the Hangar.\n" +
		"  - Refitting: refits now (repairing it fully).\n\n" +
		"Sortie (Carpet Bomb for a Bomber), then a tile on the map, sends one out. After every " +
		"flight it refits, then goes back to Intercept or Standby, whichever it was on.")

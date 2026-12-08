class_name HubPanelTip
extends PanelTip
## The Central Hub panel was opened for the first time.


func _init() -> void:
	super("panel_hub", "Central Hub", Hud.Section.HUB,
		"The Central Hub (H) shows the rooms of your hub and who is in each. Drag a unit to " +
		"another room to move it there - while dragging, the rooms it can go to light up green.\n\n" +
		"  - Mission Briefing: units waiting for orders.\n" +
		"  - Barracks, Garage, Hangar: where units rest, are trained, and wait off duty.\n" +
		"  - Med Bay and Garage heal; the green box shows who is being healed now. Drag hurt " +
		"units onto each other to change who is healed first.\n\n" +
		"Regroup gathers your army at home, and RTB recalls everyone. Hover over a room to see " +
		"what it does.")

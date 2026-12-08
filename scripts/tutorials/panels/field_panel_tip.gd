class_name FieldPanelTip
extends PanelTip
## The In the Field panel was opened for the first time.


func _init() -> void:
	super("panel_field", "In the Field", Hud.Section.FIELD,
		"In the Field (F) shows every unit out on the map - not those at home in the hub, or " +
		"inside an FOB or Supply Depot - in four columns: Civilian, Battle Groups, Ground and Air.\n\n" +
		"Every tile has Show (centre the map on it) and Recall (call it home). A battle group is " +
		"one tile with one Show and one Recall; any of its units away from the main force get a " +
		"bigger row of their own in it, with their own Show.")

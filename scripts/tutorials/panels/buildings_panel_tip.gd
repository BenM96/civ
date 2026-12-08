class_name BuildingsPanelTip
extends PanelTip
## The Buildings panel was opened for the first time.


func _init() -> void:
	super("panel_buildings", "Buildings", Hud.Section.BUILDINGS,
		"Buildings (B) are built in your hub: paid for now, ready at the end of the turn. Many " +
		"open a new room (the Barracks, Med Bay, Garage, Hangar...) or upgrade one.\n\n" +
		"Research techs to unlock more. Structures out on the map (belts, extractors, FOBs) are " +
		"built by Builders instead, from Mission Briefing.")

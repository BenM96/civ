class_name AirTip
extends Tutorial
## The first aircraft trained.


func _init() -> void:
	super("air", "Aircraft", Tutorials.UNIT_TRAINED,
		"Aircraft don't walk. Every flight takes one turn: they fly straight to their target " +
		"over anything in between, fight there, and fly home the same turn.\n\n" +
		"  - Sortie: fly to a tile and fight whoever is there.\n" +
		"  - Intercept: stand by in the Hangar and chase enemy aircraft that come into your territory.\n\n" +
		"In a battle aircraft fire before any ground unit, and most ground units only do 2 damage " +
		"to them. After every flight an aircraft refits in the Hangar for 10 turns, which also " +
		"repairs it, so use each flight well.")
	unit_type = Unit.UnitType.AIR

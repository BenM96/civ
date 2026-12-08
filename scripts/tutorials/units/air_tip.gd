class_name AirTip
extends Tutorial
## The first aircraft trained.


func _init() -> void:
	super("air", "Aircraft", Tutorials.UNIT_TRAINED,
		"Aircraft fly instead of walking. Each flight takes a single turn: the aircraft flies " +
		"straight to its target, fights there, and flies back to the Hangar.\n\n" +
		"After every flight it refits in the Hangar for 10 turns. Refitting also repairs it.\n\n" +
		"Give aircraft their orders in Air Command (C):\n" +
		"  - Intercept: wait in the Hangar and attack enemy aircraft that enter your territory.\n" +
		"  - Standby: wait in the Hangar until you send it out.\n" +
		"  - Sortie: press its Sortie button, then click a tile on the map to attack it.\n\n" +
		"In battle, aircraft take their turns to fire mixed in with your other military units, " +
		"always aiming at enemy aircraft first. Most ground units do only 2 damage to them.")
	unit_type = Unit.UnitType.AIR

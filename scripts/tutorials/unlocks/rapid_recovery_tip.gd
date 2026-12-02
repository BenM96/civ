class_name RapidRecoveryTip
extends Tutorial
## The tech that unlocks Rapid Recovery has been researched.


func _init() -> void:
	super("rapid_recovery", "Rapid Recovery", Tutorials.TECH_RESEARCHED,
		"Four new buildings speed up healing (up to 2 of each):\n\n" +
		"  - Regen Lab: units in the Med Bay heal 1 health a turn faster.\n" +
		"  - Surgical Ward: one more unit heals in the Med Bay at a time.\n" +
		"  - Machine Shop: vehicles in the Garage are repaired 1 health a turn faster.\n" +
		"  - Repair Bay: one more vehicle is repaired in the Garage at a time.\n\n" +
		"The first two need a Med Bay, the last two a Garage.")
	unlocks = RegenLab.ID

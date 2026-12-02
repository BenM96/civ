class_name TankDestroyerTip
extends Tutorial
## The tech that unlocks the Tank Destroyer has been researched.


func _init() -> void:
	super("tank_destroyer", "Tank Destroyers", Tutorials.TECH_RESEARCHED,
		"The Tank Destroyer hunts other vehicles: 8 damage to armour, twice each turn in a battle, " +
		"but only 2 to infantry.\n\n" +
		"Bring them when the enemy fields armour, and keep infantry or Tanks beside them to deal " +
		"with foot soldiers. They train in the Garage and cost 1 Electrum extra.")
	unlocks = "Tank Destroyer"

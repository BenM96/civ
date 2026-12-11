class_name BomberTip
extends Tutorial
## The tech that unlocks the Bomber has been researched.


func _init() -> void:
	super("bomber", "Bombers", Tutorials.TECH_RESEARCHED,
		"The Bomber has one mission: Carpet Bomb. It flies to a tile and flattens everything " +
		"man-made on it (leaving rubble), or knocks 1 health off an enemy hub or FOB, in one turn. " +
		"Its bombs also do 4 damage to every ground unit on the tile, yours too - once it has come " +
		"through the fight with them.\n\n" +
		"Its guns can't hurt ground units and only do 2 to aircraft, so it is easy prey for " +
		"Fighters, Stinger Infantry and Anti-Aircraft Guns. Use it to cut enemy belt lines and " +
		"wreck extractors. It trains in the Hangar.")
	unlocks = "Bomber"

class_name AtInfantryTip
extends Tutorial
## The tech that unlocks the AT Infantry has been researched.


func _init() -> void:
	super("at_infantry", "AT Infantry", Tutorials.TECH_RESEARCHED,
		"AT (anti-tank) Infantry carry rockets: 8 damage to armour, most of a vehicle's 10 HP, " +
		"and 3 to infantry.\n\n" +
		"Send them along wherever you expect enemy tanks or APCs, or keep them on QRF to stop an " +
		"armoured raid. They train in the Barracks and cost 1 Electrum extra.")
	unlocks = "AT Infantry"

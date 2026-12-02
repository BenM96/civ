class_name AtInfantryTip
extends Tutorial
## The tech that unlocks the AT Infantry has been researched.


func _init() -> void:
	super("at_infantry", "AT Infantry", Tutorials.TECH_RESEARCHED,
		"AT (anti-tank) Infantry carry rockets: 10 damage to armour, enough to knock out a " +
		"vehicle in one hit, and 5 to infantry.\n\n" +
		"Send them along wherever you expect enemy tanks or APCs, or keep them on QRF to stop an " +
		"armoured raid. They train in the Barracks and cost 1 Electrum extra.")
	unlocks = "AT Infantry"

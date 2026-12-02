class_name StingerInfantryTip
extends Tutorial
## The tech that unlocks the Stinger Infantry has been researched.


func _init() -> void:
	super("stinger_infantry", "Stinger Infantry", Tutorials.TECH_RESEARCHED,
		"Stinger Infantry carry anti-aircraft missiles: 10 damage to aircraft, 6 to armour and " +
		"4 to infantry. Most ground units only do 2 damage to aircraft.\n\n" +
		"Keep some on QRF or guarding key tiles so enemy aircraft pay for every visit. They train " +
		"in the Barracks and cost 1 Electrum extra.")
	unlocks = "Stinger Infantry"

class_name FighterBomberTip
extends Tutorial
## The tech that unlocks the Fighter Bomber has been researched.


func _init() -> void:
	super("fighter_bomber", "Fighter Bombers", Tutorials.TECH_RESEARCHED,
		"The Fighter Bomber is a tank hunter from the air: 10 damage to armour and 6 to everything " +
		"else.\n\n" +
		"Fly sorties at enemy vehicles - they can only answer with 2 damage, unless an " +
		"Anti-Aircraft Gun is with them. It trains in the Hangar.")
	unlocks = "Fighter Bomber"

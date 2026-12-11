class_name FighterTip
extends Tutorial
## The tech that unlocks the Fighter has been researched.


func _init() -> void:
	super("fighter", "Fighters", Tutorials.TECH_RESEARCHED,
		"The Fighter rules the skies: 10 damage to aircraft, 6 to infantry and civilians, but only " +
		"2 to armour.\n\n" +
		"Put Fighters on Intercept to chase off enemy aircraft that come into your territory, or " +
		"send them on sorties against infantry in the open. They train in the Hangar and cost " +
		"1 Electrum on top of a Chopper's price, like every specialist unit.")
	unlocks = "Fighter"

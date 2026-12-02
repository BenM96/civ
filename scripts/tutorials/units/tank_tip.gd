class_name TankTip
extends Tutorial
## The tech that unlocks the Tank has been researched.


func _init() -> void:
	super("tank", "Tanks", Tutorials.TECH_RESEARCHED,
		"The Tank is the best armour against infantry: 6 damage to infantry, 4 to armour and 8 to " +
		"civilians - and like all armour it fires twice each turn in a battle.\n\n" +
		"Use Tanks to escort your infantry and break up enemy foot soldiers. Watch out for AT " +
		"Infantry and Tank Destroyers. Tanks train in the Garage and cost 1 Electrum extra.")
	unlocks = "Tank"

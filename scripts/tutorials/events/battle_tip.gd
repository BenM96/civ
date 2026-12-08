class_name BattleTip
extends Tutorial
## Our units fought their first battle (shown after its replay).


func _init() -> void:
	super("battle", "Battles", Tutorials.BATTLE,
		"Your units have fought a battle. A battle starts when units from rival colonies meet on a " +
		"tile or try to walk past each other, and draws in everyone on the tiles around.\n\n" +
		"The sides take turns to fire, the colony with the most initiative first. On each side the " +
		"military units - aircraft too - fire in a random order, and civilians fire last. Each unit " +
		"shoots the enemy it does the most damage to. A unit hit down to half health or less breaks and " +
		"flees home.\n\n" +
		"After each turn the camera replays the battles you were in (Space skips them). Hurt units " +
		"heal at the hub - in the Med Bay for infantry and civilians, the Garage for armour. Need " +
		"one sooner? Skip healing (on its card) sends it back out still hurt.")

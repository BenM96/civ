class_name ArmourTip
extends Tutorial
## The first armour unit trained.


func _init() -> void:
	super("armour", "Armour", Tutorials.UNIT_TRAINED,
		"Armour units are vehicles. They differ from infantry in three ways:\n\n" +
		"  - They fire twice each time their turn comes in a battle.\n" +
		"  - They shrug off rifles: ordinary infantry only do 2 damage to them.\n" +
		"  - They can't capture or demolish anything.\n\n" +
		"So send armour to escort your infantry, patrol a tile or stand by on QRF, and let the " +
		"infantry do the capturing. Damaged armour is repaired in the Garage, not the Med Bay.")
	unit_type = Unit.UnitType.ARMOUR

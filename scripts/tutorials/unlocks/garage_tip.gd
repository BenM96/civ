class_name GarageTip
extends Tutorial
## The tech that unlocks the Garage has been researched.


func _init() -> void:
	super("garage", "Garage", Tutorials.TECH_RESEARCHED,
		"You can now build a Garage (Buildings, B). It lets you train armour - starting with the " +
		"APC - and repairs damaged armour, 1 health a turn.\n\n" +
		"Armour fires twice in every battle and is hard for infantry to hurt, but can't capture " +
		"or demolish.")
	unlocks = GarageBuilding.ID

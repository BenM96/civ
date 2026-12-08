class_name MedBayTip
extends Tutorial
## The tech that unlocks the Med Bay has been researched.


func _init() -> void:
	super("med_bay", "Med Bay", Tutorials.TECH_RESEARCHED,
		"You can now build a Med Bay (Buildings, B). It heals injured infantry and civilians, 1 " +
		"health a turn, one unit at a time. Units that come home hurt go straight there - press " +
		"Skip healing on one to send it back to work still hurt.\n\n" +
		"Without one, hurt units stay hurt - and a unit at half health or less breaks and flees " +
		"from its next fight.")
	unlocks = MedBayBuilding.ID

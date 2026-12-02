class_name HangarTip
extends Tutorial
## The tech that unlocks the Hangar has been researched.


func _init() -> void:
	super("hangar", "Hangar", Tutorials.TECH_RESEARCHED,
		"You can now build a Hangar (Buildings, B). It lets you train aircraft - starting with the " +
		"Chopper.\n\n" +
		"Aircraft fly to their target and back in one turn, then refit in the Hangar for 10 turns. " +
		"They need Electrum to train.")
	unlocks = HangarBuilding.ID

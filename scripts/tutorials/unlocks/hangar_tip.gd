class_name HangarTip
extends Tutorial
## The tech that unlocks the Hangar has been researched.


func _init() -> void:
	super("hangar", "Hangar", Tutorials.TECH_RESEARCHED,
		"You can now build a Hangar (Buildings, B). It lets you train aircraft, starting with the " +
		"Chopper, which needs no Electrum. Later aircraft also cost Electrum.\n\n" +
		"Aircraft live in the Hangar. You give them orders in Air Command (C).")
	unlocks = HangarBuilding.ID

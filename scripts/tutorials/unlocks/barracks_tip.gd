class_name BarracksTip
extends Tutorial
## The tech that unlocks the Barracks has been researched.


func _init() -> void:
	super("barracks", "Barracks", Tutorials.TECH_RESEARCHED,
		"You can now build a Barracks: open Buildings (B). Your first building costs 5 Titanium and " +
		"5 Sediment, and each one after costs 5 more of each. It is ready at the end of the turn.\n\n" +
		"The Barracks opens the Barracks room and lets you train Infantry. Infantry are the only " +
		"units that can capture and demolish - you will need them to take ground from your rivals.")
	unlocks = BarracksBuilding.ID

class_name FobTip
extends Tutorial
## The tech that unlocks FOBs has been researched.


func _init() -> void:
	super("fob", "Forward Operating Bases", Tutorials.TECH_RESEARCHED,
		"An FOB is a small fort a Builder can build on any open land - it needs no belts or " +
		"foundations (5 Titanium + 5 Sediment, +5 of each for every FOB you have built). Each one " +
		"comes with 3 free Guards inside, on QRF duty.\n\n" +
		"Give infantry or armour Rebase to base them there. They wait hidden inside, set out from " +
		"the FOB and come back to it, and on QRF they defend your structures within 5 tiles of it " +
		"- so an FOB lets you protect far-off extractors. Units on Garrison there don't go out at " +
		"all: they're there to defend it.\n\n" +
		"Click an FOB to open its panel. It has 5 health, and a Builder can Repair it. Enemy " +
		"Infantry can storm it: they wait 3 turns next to it - nobody inside can leave meanwhile, " +
		"though more can come in - then go in and fight everyone inside, who are Unbreakable: " +
		"they fight to the death.")
	unlocks = FobBuildable.ID

class_name FobTip
extends Tutorial
## The tech that unlocks FOBs has been researched.


func _init() -> void:
	super("fob", "Forward Operating Bases", Tutorials.TECH_RESEARCHED,
		"An FOB is a small fort a Builder builds on one of your conveyor belts (5 Titanium + 5 " +
		"Sediment, +5 of each for every FOB or Supply Depot you have built).\n\n" +
		"While it is linked to your hub, give infantry or armour Rebase to base them there. They " +
		"wait hidden inside, set out from the FOB and come back to it, and on QRF they defend " +
		"your structures within 5 tiles of it - so an FOB lets you protect far-off extractors.\n\n" +
		"Click an FOB to open its panel. It has 5 health, and a Builder can Repair FOB.")
	unlocks = FobBuildable.ID

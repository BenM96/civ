class_name SupplyDepotTip
extends Tutorial
## The Supply Depots tech has been researched.


func _init() -> void:
	super("supply_depots", "Supply Depots", Tutorials.TECH_RESEARCHED,
		"Foundations and belts cost more the further they are from your hub: 1 within 5 tiles, " +
		"3 within 10, 10 within 20 and 20 beyond.\n\n" +
		"A Supply Depot, built by a Builder on one of your belts, is a new starting point for those " +
		"prices while it is linked to the hub. A depot 10 tiles out makes the next 5 tiles cost 1 " +
		"each instead of 10 - build one on the way to far-off deposits like Electrum and save a lot.\n\n" +
		"The first costs 10 Titanium + 10 Sediment, and each one after costs 10 more of each. Enemy " +
		"Infantry can capture a depot, but nothing can destroy it.")
	unlocks = SupplyDepotBuildable.ID

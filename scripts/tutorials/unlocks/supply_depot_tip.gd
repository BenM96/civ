class_name SupplyDepotTip
extends Tutorial
## The Supply Depots tech has been researched. Its picture (SupplyDepotDiagram)
## shows the price bands and what a depot saves.


func _init() -> void:
	super("supply_depots", "Supply Depots", Tutorials.TECH_RESEARCHED,
		"Foundations and belts cost more the further they are from your hub. A Supply Depot, built " +
		"by a Builder on one of your belts, is a new starting point for those prices while it is " +
		"linked to the hub - build one on the way to far-off deposits like Electrum and save a lot.\n\n" +
		"The first costs 5 Titanium + 5 Sediment, and every depot you build adds 5 of each. It " +
		"comes with 3 free Guards in its Guard Room, and you can Rebase more units there - they " +
		"wait in its Billet (armour in its Workshop) and only defend it (their only order is Rebase), and a Builder on Medic duty there heals them. " +
		"Enemy Infantry can storm a depot from next door to capture it (everyone inside defends " +
		"it, Unbreakable), or knock its 5 health down by demolishing or bombing it; " +
		"a Builder can Repair it.")
	unlocks = SupplyDepotBuildable.ID


func make_illustration() -> Control:
	return SupplyDepotDiagram.new()

extends Tech
## LOCKED: do not move to another tier or change without asking first.
## Lets Builders build Supply Depots: while linked to the hub by belts, each
## is a new start point for the price of foundations and belts, so distant
## deposits are worth reaching (see SupplyDepotBuildable).


func _init() -> void:
	super("supply_depots", "Supply Depots")
	unlocks_buildable = SupplyDepotBuildable.ID

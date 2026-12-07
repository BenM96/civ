extends Tech
## LOCKED: do not move to another tier or change without asking first.
## CCTV: cameras on the colony's structures. Until it's researched only the
## hub (and units out on the map) see through the fog of war; with it, FOBs,
## extractors and belts see too (see Visibility). Took Hydroponics I's place
## in tier 1 (Hydroponics I is in disabled/techs/).


func _init() -> void:
	super("cctv", "CCTV")
	structure_vision = true

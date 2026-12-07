extends Tech
## FLEXIBLE: can be moved to another tier or used as filler without asking.
## Radar Masts (was CCTV, until CCTV became the tier 1 tech that gives
## structures vision at all): every structure that gives vision (the hub,
## FOBs, connected extractors and belts - see Visibility) sees 1 tile
## further through the fog of war.


func _init() -> void:
	super("radar_masts", "Radar Masts")
	vision_bonus = 1

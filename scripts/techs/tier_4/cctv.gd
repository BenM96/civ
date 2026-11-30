extends Tech
## FLEXIBLE: can be moved to another tier or used as filler without asking.
## CCTV: cameras on the colony's structures. Every structure that gives
## vision (the hub, connected FOBs and connected belts) sees 1 tile further
## through the fog of war (see Visibility).


func _init() -> void:
	super("cctv", "CCTV")
	vision_bonus = 1

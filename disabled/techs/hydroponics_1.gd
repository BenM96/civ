extends Tech
## DISABLED: taken out of tier 1 for CCTV. To restore it, move this file back
## to scripts/techs/tier_1/x_hydroponics_1.gd (swapping another tech out),
## and make Hydroponics II require it again.
## LOCKED: do not move to another tier or change without asking first.
## +1 Greenhouse limit. Greenhouses grow food for the colony's units.


func _init() -> void:
	super("hydroponics_1", "Hydroponics I")
	building_limit_bonus = {Greenhouse.ID: 1}

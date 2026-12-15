class_name Infantry
extends Unit
## Military unit. Can escort another unit from its hub,
## capture other colonies' extractors and conveyors, demolish man-made
## structures (foundations, bridges, extractors, conveyors), leaving rubble
## behind, and stand by as a quick reaction force (QRF). Can't harvest or
## build. The colony's basic fighter (see Combat). Pentagon icon; waits in
## the Barracks. Assault, AT and Stinger Infantry are variants of it.


## What it does to each unit type - and what civilians do once Civil
## Defence arms them (see Unit.get_base_damage()).
const DAMAGE := {UnitType.CIVILIAN: 3, UnitType.INFANTRY: 3, UnitType.ARMOUR: 2, UnitType.AIR: 2}


func _init() -> void:
	unit_name = "Infantry"
	short_name = "I"
	cost = {ResourceDeposit.Type.GOLD: 1, ResourceDeposit.Type.TITANIUM: 2}
	train_turns = 1
	upkeep = 1
	max_movement = 3
	unit_type = UnitType.INFANTRY
	damage = DAMAGE.duplicate()
	body_color = Color(0.9, 0.35, 0.3)
	allowed_missions = ["move", "patrol", "escort", "capture", "demolish", "siege", "qrf", "guard"]

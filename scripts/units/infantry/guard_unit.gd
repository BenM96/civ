class_name GuardUnit
extends Unit
## The hub's own defence against early rushes: every colony starts with
## GUARDS_AT_START of them, on QRF duty with no time limit (see
## Game._create_player()). They hit as hard as Infantry and are infantry
## (so they take hits like Infantry and heal in the Med Bay), but they eat
## no Biomass, can only do QRF duty, and can't be trained - once one is
## lost, it's gone. They stay out of Regroup (they're already defending)
## and out of battle groups. Pentagon icon, like Infantry. Every FOB built
## comes with FobBuildable.FREE_GUARDS more, on QRF duty inside it.

const NAME := "Guard"
## How many Guards every colony starts with.
const GUARDS_AT_START := 3


func _init() -> void:
	unit_name = NAME
	short_name = "G"
	cost = {}
	train_turns = 0
	upkeep = 0
	max_movement = 3
	unit_type = UnitType.INFANTRY
	#                    civilian, infantry, armour, air (as Infantry)
	damage = damage_vs(6, 3, 3, 2)
	body_color = Color(0.95, 0.85, 0.45)
	allowed_missions = ["qrf"]


## QRF only - not Regroup either (they're already defending the hub).
func can_take(kind: String) -> bool:
	if kind == "regroup":
		return false
	return super(kind)

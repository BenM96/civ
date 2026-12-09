class_name GuardUnit
extends Unit
## A base's own defence: every colony starts with GUARDS_AT_START of them
## at the hub (see Game._create_player()), and every FOB or depot built
## comes with FobBuildable.FREE_GUARDS more. They hit 1 less than Infantry
## and are infantry (so they take hits like Infantry), but they eat no
## Biomass, aren't trained, and look after themselves - the player can't
## give them any order (see Orders.GUARD_REFUSAL), move them between rooms
## or send them anywhere. The only say the player has over them is a Sally
## out from a besieged base, which takes everyone inside (see Sallies).
##
## What they do (see Fobs.update_guards(), Fobs.settle_guard()): at the hub
## or an FOB they stand by on QRF there; at a Supply Depot they wait in its
## Guard Room. A hurt Guard comes off duty to its base's Guard Room, where
## the Guards heal 1 HP a turn, one at a time, and go back on duty once
## healed - they're healed nowhere else (not in a Med Bay, nor by Medics).
## While nobody is healing in a Guard Room and its base has fewer than
## Fobs.MAX_GUARDS, a new Guard arrives there at 1 HP (not while the base is
## besieged). Guards are lost with their FOB or depot. They stay out of
## Regroup, RTB and battle groups. Pentagon icon, like Infantry.

const NAME := "Guard"
## How many Guards every colony starts with.
const GUARDS_AT_START := 3

## Turns this Guard has spent healing in a Guard Room since it last got an
## HP back (it gets one every Fobs.GUARD_HEAL_TURNS turns).
var heal_turns := 0


func _init() -> void:
	unit_name = NAME
	short_name = "G"
	cost = {}
	train_turns = 0
	upkeep = 0
	max_movement = 3
	unit_type = UnitType.INFANTRY
	#                    civilian, infantry, armour, air (as Infantry)
	damage = damage_vs(5, 2, 1, 1)
	body_color = Color(0.95, 0.85, 0.45)
	allowed_missions = ["qrf", "guard"]


## QRF and Guard only - not Regroup either (they're already defending).
func can_take(kind: String) -> bool:
	if kind == "regroup":
		return false
	return super(kind)


## Never: Guards get no orders (see Orders.GUARD_REFUSAL).
func needs_orders() -> bool:
	return false


func to_dict() -> Dictionary:
	var data := super()
	data["heal_turns"] = heal_turns
	return data


func load_dict(data: Dictionary) -> void:
	super(data)
	heal_turns = int(data["heal_turns"])

class_name GuardRoom
extends Room
## Where the hub's Guards (see GuardUnit) heal - and only Guards ever come
## in here. A hurt Guard is taken off QRF and comes here by itself; the
## Guards here heal 1 HP every 2 turns, one at a time, and go back on QRF once
## healed. With nobody healing here and fewer than Fobs.MAX_GUARDS Guards,
## a new one turns up here at 1 HP (not while the hub is besieged). FOBs
## and depots have a Guard Room of their own that works the same way (see
## Fobs.update_guards(), which runs them all - this room only shows the
## hub's).
##
## Guards can't be healed anywhere else, and the player can't move anyone
## in or out.

const ID := "guard_room"


func _init() -> void:
	id = ID
	display_name = "Guard Room"
	description = "Only Guards come in here, by themselves: a hurt Guard comes off QRF to heal, 1 HP every 2 turns, one at a time, then goes back on QRF.\nWhile nobody is healing here and the hub has fewer than %d Guards, a new one arrives here at 1 HP (not while the hub is under siege).\nGuards heal nowhere else, and can't be given orders." % Fobs.MAX_GUARDS


func get_refusal(unit: Unit) -> String:
	if unit is GuardUnit:
		return "Guards come and go from here by themselves"
	return "only Guards go in the Guard Room"


func get_leave_refusal(unit: Unit) -> String:
	if unit is GuardUnit:
		return "Guards come and go from here by themselves"
	return ""


func heals_unit(unit: Unit) -> bool:
	return unit is GuardUnit


func heals_any() -> bool:
	return true


func get_heal_slots(_player: Player) -> int:
	return 1


func get_heal_rate_text(_player: Player) -> String:
	return Fobs.GUARD_HEAL_TEXT


func get_healing_queue(player: Player) -> Array[Unit]:
	return player.fobs.get_guard_queue(player.hex)


## Guards here can't be reordered: they heal in the order they came in.
func move_in_healing_queue(_player: Player, _unit: Unit, _index: int) -> String:
	return "Guards heal in the order they came in"


## The healing (and new Guards) are done by Fobs.update_guards(), for every
## base at once.
func process_turn(_player: Player) -> void:
	pass

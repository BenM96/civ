class_name MechanicMission
extends MedicMission
## Mechanic (the Field Medicine tech, like Medic): the same as MedicMission,
## but for armour. A Builder goes inside one of our FOBs or Supply Depots
## and each Mechanic there repairs one damaged armour unit inside it 1 HP a
## turn, wherever in the base it's waiting (see Fobs.get_mechanics()); the
## base is drawn with a wrench for each. At the hub it works in the Garage,
## repairing one more vehicle at a time there (see GarageRoom.get_heal_slots()).


static func kind_name() -> String:
	return "mechanic"


static func create(_player: Player, _kind: String, p_target: Vector2i) -> Mission:
	return MechanicMission.new(p_target)


static func menu_choices(player: Player, _unit: Unit) -> Array:
	var ready := player.has_tech(TECH)
	return [["mechanic", "Mechanic",
		"Go to one of your FOBs or Supply Depots (or stay at the hub) and repair damaged armour there until you recall it. At a base it goes inside, and each Mechanic repairs one armour unit inside it %d HP a turn - a base with no Mechanic can't repair armour. At the hub, each Mechanic lets one more vehicle be repaired at a time in the Garage." % HEAL_RATE,
		ready, "" if ready else "Needs the Field Medicine tech."]]


static func target_hint(_player: Player, _kind: String) -> String:
	return "your hub or one of your FOBs or Supply Depots to work as a Mechanic at"


## Medic's text covers both (the tech unlocks Medic).
static func unlock_text() -> String:
	return ""


func treats(u: Unit) -> bool:
	return u.unit_type == Unit.UnitType.ARMOUR


func role() -> String:
	return "Mechanic"


func hub_room_id() -> String:
	return GarageRoom.ID


func hub_room_name() -> String:
	return "Garage"

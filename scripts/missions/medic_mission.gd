class_name MedicMission
extends Mission
## Medic (the Field Medicine tech): a Builder goes to one of our FOBs or
## Supply Depots, or stays at the hub, and treats the wounded there until
## it's taken off the duty - there's no time limit.
##   - At an FOB or depot it goes inside (off the map, like the units based
##     there - see Unit.is_inside_fob()), and the base's Med Bay is open:
##     each Medic there heals one injured infantry unit inside it 1 HP a
##     turn (see Fobs.get_heal_slots()). With no Medic there, it doesn't
##     heal. The base is drawn with a red cross for each Medic inside.
##   - At the hub it works in the Med Bay (which must be built), healing one
##     more unit at a time there (see MedBayRoom.get_heal_slots()).
## Recall it from the map (or, at the hub, drag it out of the Med Bay) to end
## the duty. If its base is lost or cut off from the hub, it comes home.
##
## MechanicMission is the same for armour: it repairs instead of heals.

## The tech that unlocks it (and Mechanic).
const TECH := "field_medicine"
## HP a turn each Medic at an FOB heals the unit it's treating.
const HEAL_RATE := 1

var target: Vector2i


func _init(p_target: Vector2i) -> void:
	target = p_target


static func kind_name() -> String:
	return "medic"


static func create(_player: Player, _kind: String, p_target: Vector2i) -> Mission:
	return MedicMission.new(p_target)


static func menu_choices(player: Player, _unit: Unit) -> Array:
	var ready := player.has_tech(TECH)
	return [["medic", "Medic",
		"Go to one of your FOBs or Supply Depots (or stay at the hub) and treat the wounded there until you recall it. At a base it goes inside, and each Medic heals one injured infantry unit inside it %d HP a turn - a base with no Medic doesn't heal. At the hub, each Medic lets one more unit heal at a time in the Med Bay." % HEAL_RATE,
		ready, "" if ready else "Needs the Field Medicine tech."]]


static func needs_target(_player: Player, _kind: String) -> bool:
	return true


static func target_hint(_player: Player, _kind: String) -> String:
	return "your hub or one of your FOBs or Supply Depots to work as a Medic at"


## For the Research panel (see Tech.get_effect_text()).
static func unlock_text() -> String:
	return "Builders can go on Medic duty at an FOB or depot (each heals one injured infantry unit inside it %d HP a turn) or at the hub (one more unit heals at a time in the Med Bay), or on Mechanic duty, the same for armour (repaired in place at a base, or in the hub's Garage)." % HEAL_RATE


## Whether this duty treats `u`: infantry and civilians (a Mechanic: armour).
func treats(u: Unit) -> bool:
	return UnitTypeInfo.of(u.unit_type).heals_at_fobs


## What it's called on duty: "Medic" (or "Mechanic").
func role() -> String:
	return "Medic"


## The hub room it works in: the Med Bay (a Mechanic: the Garage).
func hub_room_id() -> String:
	return MedBayRoom.ID


## The building that room needs, for messages: "Med Bay".
func hub_room_name() -> String:
	return "Med Bay"


## Whether the duty is at the hub (rather than an FOB or depot).
func is_at_hub() -> bool:
	return unit != null and target == unit.player.hex


## Whether it's at its post, treating the wounded.
func is_on_duty() -> bool:
	return unit != null and phase == Phase.WORKING and unit.hex == target and unit.state == Unit.State.ON_MISSION


## On duty inside an FOB or depot (not the hub): off the map, inside it.
func is_inside_base() -> bool:
	return is_on_duty() and not is_at_hub()


func get_invalid_reason(u: Unit) -> String:
	if not u.player.has_tech(TECH):
		return "needs the Field Medicine tech"
	if target == u.player.hex:
		if not u.player.is_room_open(u.player.get_room(hub_room_id())):
			return "the hub needs a %s first" % hub_room_name()
		return ""
	if not target in u.player.fobs.get_bases():
		return "pick your hub or one of your FOBs or Supply Depots"
	if u.map.find_path(u.hex, target, u.player.id).is_empty():
		return "unreachable"
	return ""


func get_display_name() -> String:
	return role()


func get_kind() -> String:
	return kind_name()


func _place() -> String:
	if is_at_hub():
		return "the hub's %s" % hub_room_name()
	return unit.player.fobs.place_name(target) if unit else "(%d, %d)" % [target.x, target.y]


func get_description() -> String:
	return "%s %s %s" % [role(), "in" if is_at_hub() else "at", _place()]


func get_progress_text() -> String:
	if is_on_duty():
		return "%s: %s the %s %s %s" % [role(), "treating" if role() == "Medic" else "repairing",
			"wounded" if role() == "Medic" else "damaged", "in" if is_at_hub() else "inside", _place()]
	return "Heading to %s to work as a %s (%d turn(s) to arrive)" % [
		_place(), role(), unit.estimate_turns(unit.get_remaining_path())]


func get_deploying_text() -> String:
	if is_at_hub():
		return "Starts as a %s in the %s at the end of the turn" % [role(), hub_room_name()]
	return super()


func get_completion_text() -> String:
	return "finished %s duty" % role()


func get_target_hex() -> Variant:
	return target


## At the hub it waits in its room; to a base it leaves by the Airlock.
func get_departure_room_id() -> String:
	return hub_room_id() if is_at_hub() else AirlockRoom.ID


## On duty in the hub, it can be taken off by dragging it out of its room.
func can_cancel_at_hub() -> bool:
	return true


## Each turn: comes home if its post is gone (the base lost or cut off, or
## the hub's room gone).
func prepare() -> void:
	super()
	if is_at_hub():
		if not unit.player.is_room_open(unit.player.get_room(hub_room_id())):
			fail("the hub has no %s any more" % hub_room_name())
	elif not target in unit.player.fobs.get_bases():
		fail("%s is gone or cut off" % _place())


## Got there: goes inside (off the map - see Unit.is_inside_fob()).
func on_arrived() -> void:
	super()
	unit.refresh_visibility()


## The healing itself is done by the base or the hub's room (see the class
## description): the duty never ends by itself.
func work() -> void:
	pass


func to_dict() -> Dictionary:
	return super()


func load_dict(data: Dictionary) -> void:
	super(data)

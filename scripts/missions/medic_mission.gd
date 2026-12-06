class_name MedicMission
extends Mission
## Medic (the Field Medicine tech): a Builder goes to one of our FOBs, or
## stays at the hub, and treats the wounded there until it's taken off the
## duty - there's no time limit.
##   - At an FOB it stands on the FOB's tile, and the FOB's Med Bay is open:
##     each Medic there heals one injured infantry unit inside it 1 HP a turn
##     (see Fobs.get_heal_slots()). With no Medic there, the FOB doesn't heal.
##   - At the hub it works in the Med Bay (which must be built), healing one
##     more unit at a time there (see MedBayRoom.get_heal_slots()).
## Recall it from the map (or, at the hub, drag it out of the Med Bay) to end
## the duty. If its FOB is lost or cut off from the hub, it comes home.

## The tech that unlocks it.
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
		"Go to one of your FOBs (or stay at the hub) and treat the wounded there until you recall it. At an FOB, each Medic heals one injured infantry unit inside it %d HP a turn - an FOB with no Medic doesn't heal. At the hub, each Medic lets one more unit heal at a time in the Med Bay." % HEAL_RATE,
		ready, "" if ready else "Needs the Field Medicine tech."]]


static func needs_target(_player: Player, _kind: String) -> bool:
	return true


static func target_hint(_player: Player, _kind: String) -> String:
	return "your hub or one of your FOBs to work as a Medic at"


## For the Research panel (see Tech.get_effect_text()).
static func unlock_text() -> String:
	return "Builders can go on Medic duty at an FOB (each heals one injured infantry unit inside it %d HP a turn) or at the hub (one more unit heals at a time in the Med Bay)." % HEAL_RATE


## Whether the duty is at the hub (rather than an FOB).
func is_at_hub() -> bool:
	return unit != null and target == unit.player.hex


## Whether it's at its post, treating the wounded.
func is_on_duty() -> bool:
	return unit != null and phase == Phase.WORKING and unit.hex == target and unit.state == Unit.State.ON_MISSION


func get_invalid_reason(u: Unit) -> String:
	if not u.player.has_tech(TECH):
		return "needs the Field Medicine tech"
	if target == u.player.hex:
		if not u.player.is_room_open(u.player.get_room(MedBayRoom.ID)):
			return "the hub needs a Med Bay first"
		return ""
	if not target in u.player.fobs.get_bases():
		return "pick your hub or one of your FOBs (linked to the hub by belts)"
	if u.map.find_path(u.hex, target, u.player.id).is_empty():
		return "unreachable"
	return ""


func get_display_name() -> String:
	return "Medic"


func get_kind() -> String:
	return "medic"


func get_description() -> String:
	if is_at_hub():
		return "Medic in the hub's Med Bay"
	return "Medic at the FOB at (%d, %d)" % [target.x, target.y]


func get_progress_text() -> String:
	if is_on_duty():
		return "Medic: treating the wounded " + ("in the hub's Med Bay" if is_at_hub() \
			else "at the FOB at (%d, %d)" % [target.x, target.y])
	return "Heading to the FOB at (%d, %d) to work as a Medic (%d turn(s) to arrive)" % [
		target.x, target.y, unit.estimate_turns(unit.get_remaining_path())]


func get_deploying_text() -> String:
	if is_at_hub():
		return "Starts as a Medic in the Med Bay at the end of the turn"
	return super()


func get_completion_text() -> String:
	return "finished Medic duty"


func get_target_hex() -> Variant:
	return target


## At the hub it waits in the Med Bay; to an FOB it leaves by the Airlock.
func get_departure_room_id() -> String:
	return MedBayRoom.ID if is_at_hub() else AirlockRoom.ID


## On duty in the hub, it can be taken off by dragging it out of the Med Bay.
func can_cancel_at_hub() -> bool:
	return true


## Each turn: comes home if its post is gone (the FOB lost or cut off, or
## the hub's Med Bay gone).
func prepare() -> void:
	super()
	if is_at_hub():
		if not unit.player.is_room_open(unit.player.get_room(MedBayRoom.ID)):
			fail("the hub has no Med Bay any more")
	elif not target in unit.player.fobs.get_bases():
		fail("the FOB at (%d, %d) is gone or cut off" % [target.x, target.y])


## The healing itself is done by the FOB or Med Bay (see the class
## description): the duty never ends by itself.
func work() -> void:
	pass


func to_dict() -> Dictionary:
	return super()


func load_dict(data: Dictionary) -> void:
	super(data)

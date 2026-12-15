class_name GuardMission
extends Mission
## Garrison duty (called Guard for a Guard - see GuardUnit): the unit goes
## to one of our FOBs or Supply Depots and stays inside it for TURNS turns,
## doing nothing but defend it - it never goes out (QRF is the duty that
## goes after enemies), but it fights everyone storming the base from inside
## (see Assaults). Then it comes home. Its home doesn't change: units can't
## be based at a depot (see RebaseMission), and garrisoning an FOB doesn't
## base it there either - like a Medic (see MedicMission), it's only there on
## duty. Inside, it waits in the Billet, or the Workshop for armour (see
## Fobs.waiting_room()).
##
## Hurt inside, it's healed there while a Medic (or Mechanic) is at that FOB;
## otherwise it stays on, hurt, unless it's down to half its HP or less
## (where it would break in battle - Unit.is_broken()): then it ends its
## Garrison and heads home to heal. Recall it (or
## drag it to Mission Briefing, at its own FOB) to take it off sooner. If the
## base is lost, it's over too.
##
## A battle group goes as a whole: its units and its star each go there on
## Garrison (see BattleGroups.give_mission()), and the group regroups at
## home afterwards.
##
## A Guard's Guard duty is the same mission given in place at its own depot
## (see Fobs.put_on_guard()), with no time limit: Guards wait in the Guard
## Room.

## How many turns a Garrison lasts once the unit is inside.
const TURNS := 40

## The FOB or depot it garrisons.
var target: Vector2i
## Turns left inside before it comes home; Unit.REPEAT_FOREVER for a Guard's.
var turns_left := TURNS
## Only sheltering there till the siege is over (it was outside when a sally
## ended in a draw - see Unit.take_shelter()): it comes home once it is.
var until_siege_lifted := false


func _init(p_target: Vector2i, p_turns := TURNS) -> void:
	target = p_target
	turns_left = p_turns


static func kind_name() -> String:
	return "guard"


static func create(_player: Player, _kind: String, p_target: Vector2i) -> Mission:
	return GuardMission.new(p_target)


static func menu_choices(player: Player, _unit: Unit) -> Array:
	if player.fobs.get_bases().is_empty():
		return []  # Nowhere to garrison yet.
	return [["guard", "Garrison",
		"Pick one of your FOBs or Supply Depots: the unit goes there and stays inside for %d turns (in the Billet, or the Workshop for armour), defending it if it's stormed, then comes home. Its home doesn't change. Never goes out (that's QRF)." % TURNS, true]]


static func needs_target(_player: Player, _kind: String) -> bool:
	return true


static func target_hint(_player: Player, _kind: String) -> String:
	return "an FOB or depot to garrison"


func get_invalid_reason(u: Unit) -> String:
	if u is GuardUnit:
		if u.base == null or u.hex != u.base or target != u.base:
			return "%s isn't inside its base" % u.display_name
		return ""
	if not target in u.player.fobs.get_bases():
		return "pick one of your FOBs or Supply Depots (the hub has no Garrison)"
	if u.hex != target and u.map.find_path(u.hex, target, u.player.id).is_empty():
		return "unreachable"
	return ""


func get_display_name() -> String:
	return _duty_name()


## "Guard" for a Guard, "Garrison" for anyone else.
func _duty_name() -> String:
	return "Guard" if unit is GuardUnit else "Garrison"


func get_kind() -> String:
	return "guard"


func _place() -> String:
	return unit.player.fobs.place_name(target) if unit else "(%d, %d)" % [target.x, target.y]


func get_description() -> String:
	return "%s %s" % [_duty_name(), _place()]


func get_deploying_text() -> String:
	if unit and unit.hex == target:
		return "On %s" % _duty_name()
	return super()


func get_progress_text() -> String:
	if is_inside_base():
		if until_siege_lifted:
			return "Sheltering in %s: comes home once the siege is over" % _place()
		if turns_left == Unit.REPEAT_FOREVER:
			return "On %s: defends it if it's stormed" % _duty_name()
		return "On %s at %s: defends it if it's stormed (%d turn%s left)" % [_duty_name(), _place(),
			turns_left, "" if turns_left == 1 else "s"]
	return "Heading to %s to garrison it (%d turn(s) to arrive)" % [_place(), unit.estimate_turns(unit.get_remaining_path())]


func get_completion_text() -> String:
	return "finished its Garrison at %s" % _place()


func get_target_hex() -> Variant:
	return target


func get_travel_hex() -> Variant:
	return target


## Inside its base already (a Guard, or a unit at its own FOB): it waits in
## its room; anywhere else it leaves by the Airlock.
func get_departure_room_id() -> String:
	if unit is GuardUnit:
		return Fobs.GUARD_ROOM
	if unit and unit.hex == target:
		return Fobs.waiting_room(unit)
	return AirlockRoom.ID


## Whether it's inside its base on duty (off the map - see
## Unit.is_inside_fob()).
func is_inside_base() -> bool:
	return unit != null and phase == Phase.WORKING and unit.hex == target and unit.state == Unit.State.ON_MISSION


## Already there (a Guard, or a unit at its own FOB): on duty at once.
func begin() -> void:
	if unit.hex == target:
		on_arrived()
		return
	super()


## Each turn: over if the base is gone; a broken unit (half its HP or less)
## the base can't treat ends its Garrison and heads home to heal.
func prepare() -> void:
	super()
	if not target in unit.player.fobs.get_bases():
		fail("%s is gone" % _place())
		return
	if is_inside_base() and not unit is GuardUnit and unit.is_broken() and not unit.skips_healing \
			and not unit.player.fobs.heals(unit):
		unit.player.unit_event.emit("%s is badly hurt and left its Garrison at %s to heal" % [unit.display_name, _place()])
		complete()


## Got there: goes inside (off the map), to the Billet or Workshop.
func on_arrived() -> void:
	super()
	unit.set_room(Fobs.GUARD_ROOM if unit is GuardUnit else Fobs.waiting_room(unit))
	unit.refresh_visibility()


## One turn inside; home once its turns are up (or, sheltering, once the
## siege is over).
func work() -> void:
	if until_siege_lifted:
		if not unit.player.fobs.is_besieged(target):
			complete()
		return
	if turns_left == Unit.REPEAT_FOREVER:
		return
	turns_left -= 1
	if turns_left <= 0:
		complete()


## At its own FOB it can be taken off at any time (dragged to Mission
## Briefing); away from home it's Recalled.
func can_cancel_at_hub() -> bool:
	return true


func to_dict() -> Dictionary:
	var data := super()
	data["turns_left"] = turns_left
	data["until_siege_lifted"] = until_siege_lifted
	return data


func load_dict(data: Dictionary) -> void:
	super(data)
	turns_left = int(data["turns_left"])
	until_siege_lifted = bool(data["until_siege_lifted"])

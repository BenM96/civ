class_name GuardMission
extends Mission
## Garrison duty (called Guard for a Guard - see GuardUnit): the unit stays
## inside the FOB or Supply Depot it's based at and does nothing but defend
## it - it never goes out (QRF is the duty that goes after enemies), but it
## fights everyone storming the base from inside (see Assaults). It waits
## in the Billet, or the Workshop for armour (see Fobs.waiting_room()); a
## Guard in the Guard Room. Units inside a base are on QRF or Garrison (or
## healing, or waiting for orders in an FOB's Mission Briefing); a Supply
## Depot's units are always on Garrison, and its Guards on Guard.
##
## No time limit: it lasts until the unit is dragged to Mission Briefing,
## or given Rebase or Heal at hub (which take it off - see Orders). Hurt
## infantry are healed in place while a Medic is there.
## Given from Mission Briefing (the hub's or an FOB's) with a target, one of
## the colony's FOBs or depots: the base it's in starts it there and then;
## any other, it's posted there first (see Postings) - battle groups too,
## whose star then waits in the Billet with them. Also given automatically
## to a unit waiting in a depot (see Fobs.put_on_guard()).

## The base it was given for (see Postings), or null (given in place).
var post: Variant = null


func _init(p_post: Variant = null) -> void:
	post = p_post


static func kind_name() -> String:
	return "guard"


static func create(_player: Player, _kind: String, target: Vector2i) -> Mission:
	return GuardMission.new(target)


static func menu_choices(player: Player, _unit: Unit) -> Array:
	if player.fobs.get_bases().is_empty():
		return []  # Nowhere to garrison yet.
	return [["guard", "Garrison",
		"Pick one of your FOBs or Supply Depots: the unit goes there (based there from then on - see Rebase), then stays inside (in the Billet, or the Workshop for armour) and defends it if it's stormed. Never goes out (that's QRF).", true]]


static func needs_target(_player: Player, _kind: String) -> bool:
	return true


static func target_hint(_player: Player, _kind: String) -> String:
	return "an FOB or depot to garrison"


func get_invalid_reason(u: Unit) -> String:
	if u.base == null or u.hex != u.base or not u.player.fobs.is_valid_base(u.base):
		return "%s isn't inside the FOB or depot it's based at" % u.display_name
	return ""


func get_display_name() -> String:
	return _duty_name()


## "Guard" for a Guard, "Garrison" for anyone else.
func _duty_name() -> String:
	return "Guard" if unit is GuardUnit else "Garrison"


func get_kind() -> String:
	return "guard"


func get_description() -> String:
	return "%s %s" % [_duty_name(), (unit.player.fobs.place_name(unit.base) if unit and unit.base != null else "its base")]


func get_deploying_text() -> String:
	return "On %s" % _duty_name()


func get_progress_text() -> String:
	return "On %s: defends it if it's stormed" % _duty_name()


func get_target_hex() -> Variant:
	return unit.base if unit else null


func get_departure_room_id() -> String:
	if unit == null or unit is GuardUnit:
		return Fobs.GUARD_ROOM
	return Fobs.waiting_room(unit)


## Stays inside: no route, nothing to arrive at.
func begin() -> void:
	phase = Phase.WORKING


func prepare() -> void:
	pass


## Guarding is just being there; it never finishes by itself.
func work() -> void:
	pass


## Inside its base it can be taken off at any time.
func can_cancel_at_hub() -> bool:
	return true

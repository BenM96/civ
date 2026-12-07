class_name GuardMission
extends Mission
## Guard duty: the unit stays inside the FOB or Supply Depot it's based at,
## in its Guard Room, and does nothing but defend it - it never goes out
## (QRF is the duty that goes after enemies), but it fights everyone
## storming the base from inside (see Assaults). Units inside a base are on
## QRF or Guard (or healing, or waiting for orders in an FOB's Mission
## Briefing); a Supply Depot's units are always on Guard.
##
## No target and no time limit: it lasts until the unit is dragged out of
## the Guard Room, or given Rebase or Heal at hub (which take it off - see
## Orders). Hurt infantry are healed in place while a Medic is there.
## Given by dragging a unit into the Guard Room, from an FOB's Mission
## Briefing, or automatically to a unit waiting in a depot (see
## Fobs.put_on_guard()).


static func kind_name() -> String:
	return "guard"


static func create(_player: Player, _kind: String, _target: Vector2i) -> Mission:
	return GuardMission.new()


static func menu_choices(_player: Player, unit: Unit) -> Array:
	if unit == null or not unit.is_inside_fob():
		return []  # Only inside an FOB or depot.
	return [["guard", "Guard",
		"Stay inside this base in the Guard Room and defend it if it's stormed. Never goes out (that's QRF).", true]]


static func needs_target(_player: Player, _kind: String) -> bool:
	return false


static func target_hint(_player: Player, _kind: String) -> String:
	return ""


func get_invalid_reason(u: Unit) -> String:
	if u.base == null or u.hex != u.base or not u.player.fobs.is_valid_base(u.base):
		return "%s isn't inside the FOB or depot it's based at" % u.display_name
	return ""


func get_display_name() -> String:
	return "Guard"


func get_kind() -> String:
	return "guard"


func get_description() -> String:
	return "Guard %s" % (unit.player.fobs.place_name(unit.base) if unit and unit.base != null else "its base")


func get_deploying_text() -> String:
	return "On Guard"


func get_progress_text() -> String:
	return "On Guard: defends it if it's stormed"


func get_target_hex() -> Variant:
	return unit.base if unit else null


func get_departure_room_id() -> String:
	return Fobs.GUARD_ROOM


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

class_name HealAtHubMission
extends Mission
## Takes a hurt unit inside the FOB or Supply Depot it's based at to the hub
## to be healed (or, armour, repaired) - for units the FOB can't heal (no
## Medic, or armour) - then it walks back to its base on its own once
## healed (see UnitDuties.return_to_bases()). It stays based at its FOB or
## depot the whole time.
##
## Given from the FOB panel ("Heal at hub" on a hurt unit's card, or on a
## battle group's block for its hurt units - see Player.send_to_heal_at_hub())
## and the hurt-units alert. It waits in the FOB's Airlock until it sets out.
## On reaching the hub it's done: it goes in and to the Med Bay or Garage
## like any unit home hurt (Unit.heading_to_heal makes the hub its home for
## that moment).


static func kind_name() -> String:
	return "heal_at_hub"


static func create(_player: Player, _kind: String, _target: Vector2i) -> Mission:
	return HealAtHubMission.new()


## Not in Mission Briefing's list: it's given with the Heal at hub buttons.
static func menu_choices(_player: Player, _unit: Unit) -> Array:
	return []


static func needs_target(_player: Player, _kind: String) -> bool:
	return false


func get_display_name() -> String:
	return "Heal at hub"


func get_kind() -> String:
	return "heal_at_hub"


func _healing_word() -> String:
	return "repaired" if unit and unit.unit_type == Unit.UnitType.ARMOUR else "healed"


func get_description() -> String:
	return "Go to the hub to be %s, then come back" % _healing_word()


func get_progress_text() -> String:
	return "Heading to the hub to be %s (%d turn(s) to arrive) - back here afterwards" % [
		_healing_word(), unit.estimate_turns(unit.get_remaining_path())]


func get_completion_text() -> String:
	return "reached the hub to be %s" % _healing_word()


func get_target_hex() -> Variant:
	return unit.player.hex if unit else null


func get_travel_hex() -> Variant:
	return unit.player.hex


## Why `u` can't go to the hub to heal now, or "".
func get_invalid_reason(u: Unit) -> String:
	if u.base == null or not u.is_inside_fob():
		return "%s isn't inside its FOB or depot" % u.display_name
	if not u.is_injured():
		return "%s isn't hurt" % u.display_name
	if u.player.get_healing_room_for(u, true) == null:
		return "the hub has nowhere to %s %s" % ["repair" if u.unit_type == Unit.UnitType.ARMOUR else "heal", u.display_name]
	if u.player.fobs.is_locked_in(u):
		return "enemy Infantry are about to storm it - nobody can leave"
	if u.map.find_path(u.hex, u.player.hex, u.player.id).is_empty():
		return "it can't get to the hub"
	return ""


## At the hub: done. It goes in and heals there, its base unchanged.
func on_arrived() -> void:
	unit.heading_to_heal = true  # The hub is home just now (Unit.return_hex()).
	complete()

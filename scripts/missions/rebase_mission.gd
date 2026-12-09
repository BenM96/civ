class_name RebaseMission
extends Mission
## Moves a ground military unit's base (Unit.base) to one of its colony's
## FOBs or Supply Depots, or back to the hub. At a depot it waits in the
## Guard Room and can only be rebased again (battle groups can't be based
## at one). The unit walks
## there and is based there once it arrives: from then on it sets out from
## there, comes back there and waits there for orders, inside the FOB (it
## still goes to the hub to heal - see Unit.return_hex()). Given to a battle
## group's star, the whole group rebases (see BattleGroups.give_mission()).
##
## Also how Guard and QRF given at another base get there: the duty to take
## up there is then_duty (see Postings). A battle group can be based at a
## Supply Depot only to guard it.
##
## Also used by itself to walk a unit back to its base when it's at home
## somewhere else - healed at the hub, say (see UnitDuties.return_to_bases()).

var target: Vector2i
## The duty ("guard", "qrf") it's being posted there for, or "" (see
## Postings). Kept on the unit too (Unit.then_duty), which is what's saved.
var then_duty := ""


func _init(p_target: Vector2i, p_then_duty := "") -> void:
	target = p_target
	then_duty = p_then_duty


static func kind_name() -> String:
	return "rebase"


static func create(_player: Player, _kind: String, p_target: Vector2i) -> Mission:
	return RebaseMission.new(p_target)


## Only offered once there's somewhere else to be based: an FOB linked to
## the hub, or (for a unit based at an FOB) the hub.
static func menu_choices(player: Player, unit: Unit) -> Array:
	if player.fobs.get_bases().is_empty() and unit.base == null:
		return []
	return [["rebase", "Rebase",
		"Move this unit's base to one of your FOBs or Supply Depots, or back to the hub. It walks there, and from then on sets out from there, comes back there and waits there for orders (at a depot it only guards it). It still goes to the hub to heal.", true]]


static func needs_target(_player: Player, _kind: String) -> bool:
	return true


static func target_hint(_player: Player, _kind: String) -> String:
	return "a new base: your hub, or one of your FOBs or Supply Depots"


func get_display_name() -> String:
	return "Rebase"


func get_kind() -> String:
	return "rebase"


func _place_name() -> String:
	if unit and target == unit.player.hex:
		return "the hub"
	if unit and unit.player.fobs.is_depot(target):
		return "the Supply Depot at (%d, %d)" % [target.x, target.y]
	return "the FOB at (%d, %d)" % [target.x, target.y]


func get_description() -> String:
	var duty := _duty(unit) if unit else then_duty
	if duty != "":
		return "%s at %s" % ["Garrison" if duty == "guard" else "QRF", _place_name()]
	return "Rebase to %s" % _place_name()


## The duty it's being posted for: its own, or its unit's (or the unit's
## battle group's) once saved and loaded.
func _duty(u: Unit) -> String:
	if then_duty != "":
		return then_duty
	if u.then_duty != "":
		return u.then_duty
	var group := u.player.get_unit(u.battle_group_id) if u.battle_group_id != 0 else null
	return group.then_duty if group else ""


func get_progress_text() -> String:
	return "Heading to its new base, %s (%d turn(s) to arrive)" % [
		_place_name(), unit.estimate_turns(unit.get_remaining_path())]


func get_completion_text() -> String:
	return "is now based at %s" % _place_name()


func get_target_hex() -> Variant:
	return target


func get_invalid_reason(u: Unit) -> String:
	if not u.player.fobs.is_valid_base(target):
		return "pick your hub or one of your FOBs or Supply Depots"
	if u.player.fobs.is_depot(target) and (u is BattleGroupUnit or u.battle_group_id != 0) and _duty(u) != "guard":
		return "battle groups can only be based at a Supply Depot to garrison it (give Garrison)"
	if u.player.fobs.is_locked_in(u):
		return "enemy Infantry are about to storm its base - nobody can leave"
	if target == u.home_hex() and u.hex == target:
		return "already based there"
	if u.hex != target and u.map.find_path(u.hex, target, u.player.id).is_empty():
		return "unreachable"
	return ""


## There: it's based here now, and done - so it's home straight away.
func on_arrived() -> void:
	unit.base = target if target != unit.player.hex else null
	complete()


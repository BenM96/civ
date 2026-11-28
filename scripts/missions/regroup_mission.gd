class_name RegroupMission
extends QrfMission
## Regroup: gathers units back at the hub until they're all home and healed.
## There are two scopes, run by the same code (see Player's Regroup section):
##   - the whole ground army (group_id 0): giving any unit Regroup, or the
##     Central Hub panel's Regroup button, starts it for every military unit
##     that can regroup (see Player.start_regroup()). When it's over they all
##     go to Mission Briefing (units in a battle group to their quarters,
##     and the groups' stars to Mission Briefing);
##   - one battle group (group_id = its star's id): a group regroups by
##     itself whenever it gets home from an order (see BattleGroups). When
##     it's over its units go to their quarters (Barracks or Garage) and its
##     star to Mission Briefing for the group's next order.
## A unit on Regroup stands by in the QRF room and defends like the QRF (see
## QrfMission); hurt ones go off to heal and come back. It has no turn limit;
## it ends with the regroup.

## The battle group (its star's unit id) this regroup is for, or 0 for the
## whole army.
var group_id := 0


func _init(p_group_id := 0) -> void:
	super()
	group_id = p_group_id


static func kind_name() -> String:
	return "regroup"


static func create(_player: Player, _kind: String, _target: Vector2i) -> Mission:
	return RegroupMission.new()


static func menu_choices(_player: Player, _unit: Unit) -> Array:
	return [["regroup", "Regroup",
		"Regroup the whole ground army: every military unit comes home (dropping its mission - QRF units carry on with theirs) and stands by in the QRF room (defending like the QRF, healing when hurt) until all of them are home and at full health. Then they all come to Mission Briefing together. Aircraft aren't part of it.", true]]


static func needs_target(_player: Player, _kind: String) -> bool:
	return false


static func target_hint(_player: Player, _kind: String) -> String:
	return ""


func get_display_name() -> String:
	return "Regroup"


func get_kind() -> String:
	return "regroup"


func get_description() -> String:
	if group_id != 0:
		return "Regroup (stand by until the whole battle group is home and healed)"
	return "Regroup (stand by until the whole army is home and healed)"


## Hurt: an army regroup remembers to take the unit back once it's healed
## (Unit.rejoin_mission); a battle group takes its units back by itself (see
## BattleGroups.update_group()).
func _leave_to_heal() -> void:
	if group_id == 0:
		super()


func make_rejoin() -> Mission:
	var m := RegroupMission.new()
	m.unit = unit
	return m


## Only if the army's regroup is still on.
func on_rejoin(player: Player) -> bool:
	return player.is_regrouping()


func to_dict() -> Dictionary:
	var data := super()
	data["group"] = group_id
	return data


func load_dict(data: Dictionary) -> void:
	super(data)
	group_id = int(data["group"])


func get_deploying_text() -> String:
	return "Joins the regroup at the end of the turn"


func get_completion_text() -> String:
	if _off_to_heal:
		return "left the regroup to be healed (back afterwards)"
	return "regrouped"


func get_progress_text() -> String:
	var text := super()
	return text.replace("QRF:", "Regroup:")

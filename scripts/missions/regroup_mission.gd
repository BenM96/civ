class_name RegroupMission
extends QrfMission
## Regroup: the colony gathers its ground army back at the hub (giving any
## unit Regroup starts a regroup for all of them - see Player.start_regroup()).
## A military unit on
## Regroup stands by in the QRF room and defends like the QRF (see
## QrfMission) - hurt ones go off to heal and come back - until every
## military unit that can regroup (Unit.can_take("regroup")) is home and at
## full health. Then the regroup is over and all of them go to Mission
## Briefing together, ready for new orders (see Player.check_regroup()).
##
## Given to one unit in Mission Briefing, or to every military unit that
## comes home while the Central Hub panel's Regroup button is on
## (Player.regroup_active). It has no turn limit; it ends with the regroup.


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
	return "Regroup (stand by until the whole army is home and healed)"


func get_deploying_text() -> String:
	return "Joins the regroup at the end of the turn"


func get_completion_text() -> String:
	if _off_to_heal:
		return "left the regroup to be healed (back afterwards)"
	return "regrouped"


func get_progress_text() -> String:
	var text := super()
	return text.replace("QRF:", "Regroup:")

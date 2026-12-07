extends "res://scripts/ai/versions/garrison/controller.gd"
## AI version "g_recall": "garrison" that calls its raiders home when the hub
## is in danger - it's been hit, or there are more enemies near it than we
## have on QRF there - since losing the hub loses everything.


func take_turn(turn: int) -> void:
	if _hub_in_danger():
		for u in player.units:
			if u.state != Unit.State.ON_MISSION or u.mission == null or u.home_hex() != player.hex:
				continue
			var kind: String = u.mission.get_kind()
			if kind in ["demolish", "capture"] or kind.begins_with("escort"):
				_order(Orders.recall(u))
	super(turn)


func _hub_in_danger() -> bool:
	if player.hub_health < Player.HUB_MAX_HEALTH:
		return true
	var threat: int = military._threat_at(player.hex)
	if threat == 0:
		return false
	var defenders := 0
	for u in player.units:
		if u.mission is QrfMission and (u.mission as QrfMission).base_hex() == player.hex:
			defenders += 1
	return threat > defenders

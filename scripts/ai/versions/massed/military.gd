extends AiMilitary
## The "massed" version's military: waits for twice the rival's QRF plus 2
## before raiding.

func plan_attack_wave() -> void:
	var rival := ai._nearest_rival()
	if rival == null:
		return
	var party := _raid_party()
	var infantry := party.filter(func(u: Unit) -> bool: return u.can_take("demolish"))
	if infantry.is_empty() or party.size() < 2 * _defenders(rival) + 2:
		return
	var target := _pick_raid_target(rival, party.size(), infantry[0])
	if target.is_empty():
		return
	var sent: Array[Unit] = []
	for u: Unit in infantry:
		if _standing_by(u) and not ai._order(Orders.cancel_mission(u)):
			continue
		if ai.send(u, target["kind"], target["hex"]) and u.mission and u.mission.get_kind() == target["kind"]:
			sent.append(u)
	if sent.is_empty():
		return
	last_wave = target["what"]
	var i := 0
	for u in party:
		if u in infantry or not u.can_take("escort"):
			continue
		if _standing_by(u) and not ai._order(Orders.cancel_mission(u)):
			continue
		if ai._order(Orders.mission(u, "escort:%d" % sent[i % sent.size()].id, ai.player.hex)):
			i += 1



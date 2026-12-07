extends "res://scripts/ai/versions/exp_open/military.gd"
## "All-in" raiding: the whole army at home goes out whenever there's a
## target it can win at - no army is kept idle at home (QRF still goes up
## at a base when enemies come near it - see plan_qrf()).
##
## The base AI only raids once its party outnumbers every unit the rival has
## on QRF anywhere (the Guards at its hub and every FOB included), so against
## a rival with a couple of FOBs it sits at home until it has 10 or more.
## Here the target is picked first (see _pick_raid_target()), and the party
## only has to outnumber the defenders that could reach that target. Every
## rival is tried, the one we're focused on (or the nearest) first.


func plan_attack_wave() -> void:
	var party := _raid_party()
	var infantry := party.filter(func(u: Unit) -> bool: return u.can_take("demolish"))
	if infantry.is_empty():
		return
	var rivals: Array[Player] = []
	var first: Player = ai._nearest_rival()
	if first:
		rivals.append(first)
	for r in ai._rivals_by_distance():
		if r != first:
			rivals.append(r)
	for rival in rivals:
		var target := _pick_raid_target(rival, party.size(), infantry[0])
		if target.is_empty() or party.size() <= defenders_near(rival, target["hex"]):
			continue
		_send_raid(party, infantry, target)
		return


## Only enemies that could be coming for us count as a threat: not ones
## standing on QRF at their own base (they defend, they don't attack), so a
## base near a rival's doesn't keep its QRF up for good.
func _threat_at(h: Vector2i) -> int:
	var count := 0
	for u in ai.map.get_units_in_world():
		if u.player == null or not u.fights or u.flies or u.unit_type == Unit.UnitType.CIVILIAN or not ai.player.is_enemy(u.player):
			continue
		if u.mission is QrfMission and u.hex == (u.mission as QrfMission).base_hex():
			continue
		if Hex.distance(u.hex, h) <= AiController.THREAT_RANGE:
			count += 1
	return count


## How many of `rival`'s fighters could defend `h`: units on QRF at a base
## within QRF range of it (Guards included), and fighting units within 3.
static func defenders_near(rival: Player, h: Vector2i) -> int:
	var count := 0
	for u in rival.units:
		if not u.fights or u.unit_type == Unit.UnitType.CIVILIAN:
			continue
		if u.mission is QrfMission:
			if Hex.distance((u.mission as QrfMission).base_hex(), h) <= QrfMission.RANGE:
				count += 1
		elif Hex.distance(u.hex, h) <= 3:
			count += 1
	return count


## Sends the raid: the Infantry at `target`, the rest escorting them.
func _send_raid(party: Array[Unit], infantry: Array, target: Dictionary) -> void:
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

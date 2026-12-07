extends "res://scripts/ai/versions/exp_hunt/military.gd"
## The "tk" versions' military: while a takeover is on (see the
## controller), the attackers rebase into the staging FOB and, once there
## are enough of them, go for the area's structures together. Otherwise
## (and while the staging FOB is going up) it raids as exp_hunt does.


func plan_attack_wave() -> void:
	var area: Variant = ai.takeover_area
	if area == null:
		super()
		return
	var rival: Player = ai.takeover_rival
	var fob: Variant = ai.staging_fob()
	var party: Array[Unit] = []
	if fob != null:
		_gather_at(fob)
		for u in ai.player.units:
			if u.home_hex() == fob and _is_attacker(u) and (u.needs_orders() or _standing_by(u)) and not _can_heal(u):
				party.append(u)
	elif ai.staging_site != null:
		super()  # Raids all-in while the staging FOB goes up.
		return
	else:
		party = _raid_party()
	var infantry := party.filter(func(u: Unit) -> bool: return u.can_take("capture"))
	if infantry.is_empty() or party.size() < ai.assault_size(ai.area_defenders(area, rival)):
		return
	var targets := _area_targets(area, rival, fob if fob != null else ai.player.hex)
	if targets.is_empty():
		return
	var sent: Array[Unit] = []
	var i := 0
	for u: Unit in infantry:
		for tries in targets.size():
			var t: Array = targets[(i + tries) % targets.size()]
			if not _valid_order(u, t[1], t[0]):
				continue
			if _standing_by(u) and not ai._order(Orders.cancel_mission(u)):
				break
			if ai._order(Orders.mission(u, t[1], t[0])):
				sent.append(u)
				i += tries + 1
				break
	if sent.is_empty():
		return
	last_wave = "structure"
	var j := 0
	for u in party:
		if u in infantry or not u.can_take("escort"):
			continue
		if _standing_by(u) and not ai._order(Orders.cancel_mission(u)):
			continue
		if ai._order(Orders.mission(u, "escort:%d" % sent[j % sent.size()].id, u.home_hex())):
			j += 1


## A land fighting unit that could join an attack (not a Guard, not in a
## battle group).
func _is_attacker(u: Unit) -> bool:
	return not u is GuardUnit and not u.flies and u.unit_type != Unit.UnitType.CIVILIAN \
			and u.battle_group_id == 0


## Rebases our idle attackers at the hub to the staging FOB.
func _gather_at(fob: Vector2i) -> void:
	for u in ai.player.get_units_needing_orders():
		if u.home_hex() == ai.player.hex and _is_attacker(u) and not _can_heal(u) \
				and u.can_take("rebase"):
			ai._order(Orders.mission(u, "rebase", fob))


## The area's structures to go for, as [hex, kind]: by priority (depots
## and FOBs, then command points and extractors, then belts), nearest to
## `from` first within each.
func _area_targets(area: Vector2i, rival: Player, from: Vector2i) -> Array:
	var order := {Structure.Type.SUPPLY_DEPOT: 0, Structure.Type.FOB: 0, Structure.Type.COMMAND_POINT: 1,
		Structure.Type.EXTRACTOR: 1, Structure.Type.CONVEYOR: 2}
	var found: Array = []
	for h in ai.area_structures(area, rival):
		var type := ai.map.get_tile(h).structure
		if not order.has(type):
			continue
		var buildable := Structure.get_buildable(type)
		var kind := "capture" if buildable.can_be_captured else "demolish"
		if kind == "demolish" and not buildable.can_be_demolished:
			continue
		found.append([h, kind, order[type], Hex.distance(from, h)])
	found.sort_custom(func(a: Array, b: Array) -> bool:
		if a[2] != b[2]:
			return a[2] < b[2]
		return a[3] < b[3] or (a[3] == b[3] and Hex.less(a[0], b[0])))
	return found

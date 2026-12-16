class_name AiMilitary
extends RefCounted
## The AI's armed forces (AiController.military): which units it trains,
## QRF where a base is threatened, escorts for Builders, raids (on the
## nearest rival once our party outnumbers its QRF) and its aircraft
## (intercepts, bombing, sorties).

## The controller this belongs to. Held weakly: the controller holds this
## part, and two RefCounted objects holding each other would never be freed.
var ai: AiController:
	get:
		return _ai.get_ref()
var _ai: WeakRef
## What the last raid went for: "base" or "structure" ("" before the first).
var last_wave := ""
## Builders sent this turn to repair or link a line, who'd like an escort
## (see plan_escorts()). Filled by AiEconomy.aim_extractor().
var escort_requests: Array[Unit] = []


func _init(p_ai: AiController) -> void:
	_ai = weakref(p_ai)


func aim_army() -> void:
	var bp := _next_army_unit()
	if bp:
		ai.budget.train(bp)


## The fighting unit to train next, or null if we can't train any (no
## building or tech for them, or no biomass to feed one). Keeps about
## INFANTRY_PER_ARMOUR Infantry per armour unit and LAND_PER_AIRCRAFT land
## units per aircraft, among the types we can train; within the type, the
## unit that hits the nearest rival's army hardest (_best_counter()).
func _next_army_unit() -> UnitBlueprint:
	var options := {}  # UnitType -> Array[UnitBlueprint] we can train now.
	for bp in ai.player.blueprints:
		if bp.unit_type == Unit.UnitType.CIVILIAN or ai.player.get_training_refusal(bp) != "":
			continue
		if not options.has(bp.unit_type):
			options[bp.unit_type] = []
		options[bp.unit_type].append(bp)
	if options.is_empty():
		return null
	var counts := _army_counts()
	var infantry: int = counts.get(Unit.UnitType.INFANTRY, 0)
	var armour: int = counts.get(Unit.UnitType.ARMOUR, 0)
	var air: int = counts.get(Unit.UnitType.AIR, 0)
	var order: Array[Unit.UnitType] = []
	if (air + 1) * AiController.LAND_PER_AIRCRAFT <= infantry + armour:
		order.append(Unit.UnitType.AIR)
	if (armour + 1) * AiController.INFANTRY_PER_ARMOUR <= infantry:
		order.append(Unit.UnitType.ARMOUR)
	for type in [Unit.UnitType.INFANTRY, Unit.UnitType.ARMOUR, Unit.UnitType.AIR]:
		if not type in order:
			order.append(type)
	for type in order:
		if options.has(type):
			return _best_counter(options[type])
	return null


## Our fighting units by type, counting any in training.
func _army_counts() -> Dictionary:
	var counts := {}
	for u in ai.player.units:
		if u.unit_type != Unit.UnitType.CIVILIAN:
			counts[u.unit_type] = counts.get(u.unit_type, 0) + 1
	for t in ai.player.training_queue:
		if t.blueprint.unit_type != Unit.UnitType.CIVILIAN:
			counts[t.blueprint.unit_type] = counts.get(t.blueprint.unit_type, 0) + 1
	return counts


## Of `choices`, the one doing the most damage against what the rival we
## attack (AiController._target_rival()) has (its fighting units, or all its units if it has none). Ties go
## to the cheapest.
func _best_counter(choices: Array) -> UnitBlueprint:
	var enemy_types := {}
	var rival := ai._target_rival()
	if rival:
		for u in rival.units:
			if u.unit_type != Unit.UnitType.CIVILIAN:
				enemy_types[u.unit_type] = enemy_types.get(u.unit_type, 0) + 1
		if enemy_types.is_empty():
			for u in rival.units:
				enemy_types[u.unit_type] = enemy_types.get(u.unit_type, 0) + 1
	var best: UnitBlueprint = null
	var best_score := -1
	var best_price := 0
	for bp: UnitBlueprint in choices:
		var score := 0
		for type in enemy_types:
			score += enemy_types[type] * bp.get_damage(type)
		var price := Cost.total(ai.player.get_training_cost(bp))
		if score > best_score or (score == best_score and price < best_price):
			best = bp
			best_score = score
			best_price = price
	return best


## Our bases: the hub, then our FOBs linked to it.
func _bases() -> Array[Vector2i]:
	var bases: Array[Vector2i] = [ai.player.hex]
	bases.append_array(ai.player.fobs.get_fob_bases())
	return bases


## How many enemy ground fighting units (not civilians) are within
## AiController.THREAT_RANGE of `h`.
func _threat_at(h: Vector2i) -> int:
	var count := 0
	for u in ai.map.get_units_in_world():
		if u.player != null and u.fights and not u.flies and u.unit_type != Unit.UnitType.CIVILIAN and ai.player.is_enemy(u.player) \
				and Hex.distance(u.hex, h) <= AiController.THREAT_RANGE:
			count += 1
	return count


## Where a unit on QRF stands by (its base), or null if it isn't on QRF.
static func _qrf_base(u: Unit) -> Variant:
	return (u.mission as QrfMission).base_hex() if u.mission is QrfMission else null


## Whether `u` is on QRF and standing by at its base (not out chasing), so
## it can be taken off duty now.
static func _standing_by(u: Unit) -> bool:
	return u.mission is QrfMission and u.state == Unit.State.IN_HUB and u.hex == u.home_hex() and not u.engaged


## QRF only where it's needed: a base (the hub or one of our FOBs) with
## enemy ground units within THREAT_RANGE gets one more unit on QRF than
## there are enemies (Guards count, at the hub). Idle units based there
## join; others rebase there first. Bases with no threat stand their QRF
## down (Guards stay on), and so do bases with more than they need.
func plan_qrf() -> void:
	for base in _bases():
		var threat := _threat_at(base)
		var wanted := threat + 1 if threat > 0 else 0
		var on_duty: Array[Unit] = []
		var heading := 0
		for u in ai.player.units:
			if _qrf_base(u) == base:
				on_duty.append(u)
			elif u.mission is RebaseMission and u.mission.target == base:
				heading += 1
		var have := on_duty.size() + heading
		if have > wanted:
			for u in on_duty:
				if have <= wanted:
					break
				if not u is GuardUnit and _standing_by(u) and ai._order(Orders.cancel_mission(u)):
					have -= 1
			continue
		for u in ai.player.get_units_needing_orders():
			if have >= wanted:
				break
			if not u.can_take("qrf") or u is GuardUnit:
				continue
			if u.home_hex() == base:
				if ai._order(Orders.mission(u, "qrf", base, Orders.REPEAT_FOREVER)):
					have += 1
			elif u.can_take("rebase") and ai._order(Orders.mission(u, "rebase", base)):
				have += 1


## Sends an escort with each Builder in escort_requests (going to repair or
## link a line): an idle ground fighting unit based at the hub, if any.
func plan_escorts() -> void:
	for builder in escort_requests:
		for u in ai.player.get_units_needing_orders():
			if u.can_take("escort") and not u.flies and u.home_hex() == ai.player.hex \
					and ai._order(Orders.mission(u, "escort:%d" % builder.id, ai.player.hex)):
				break
	escort_requests.clear()


## Whether `u` is hurt and could be healed - in the hub (a Med Bay or
## Garage), or inside its FOB (a Medic is there). It shouldn't go out until it is.
func _can_heal(u: Unit) -> bool:
	if not u.is_injured():
		return false
	if u.is_inside_fob():
		return true  # At its FOB's Med Bay, or back at the hub's.
	return ai.player.get_healing_room_for(u) != null


## Hurt units waiting for orders go to be healed first: to the hub's Med
## Bay or Garage, or - inside an FOB - to its Med Bay (armour: Workshop) if
## a Medic (Mechanic) there treats them, else back to the hub. They take orders again once
## healed (their room sends them to Mission Briefing).
func plan_healing() -> void:
	for u in ai.player.get_units_needing_orders():
		if u.unit_type == Unit.UnitType.CIVILIAN or not _can_heal(u):
			continue
		if u.is_inside_fob():
			if ai.player.fobs.heals(u):
				ai._order(Orders.move_room(u, Fobs.treatment_room(u)))  # Med Bay, or Workshop for armour.
			else:
				ai._order(Orders.heal_at_hub(u))  # And back once healed.
		else:
			ai._order(Orders.move_room(u, ai.player.get_healing_room_for(u).id))


## With Field Medicine: one Builder on Medic duty at each of our FOBs that
## has infantry based at it, while we've another Builder left to build with.
## A Medic at an FOB with no infantry left is recalled.
func plan_medics() -> void:
	if not ai.player.has_tech(MedicMission.TECH):
		return
	var builders := 0
	var posted := {}  # FOB (or hub) hex -> a Medic there or on the way.
	for u in ai.player.units:
		if u.can_take(MedicMission.kind_name()):
			builders += 1
			if u.mission is MedicMission and not u.mission is MechanicMission:
				posted[(u.mission as MedicMission).target] = u
	for h: Vector2i in posted:
		var medic: Unit = posted[h]
		if h != ai.player.hex and not _has_infantry_based(h) and medic.state == Unit.State.ON_MISSION:
			ai._order(Orders.recall(medic))
	for h in ai.player.fobs.get_fob_bases():
		if posted.has(h) or not _has_infantry_based(h) or builders - posted.size() < 2:
			continue
		for u in ai.player.get_units_needing_orders():
			if u.can_take(MedicMission.kind_name()) and ai._order(Orders.mission(u, MedicMission.kind_name(), h)):
				posted[h] = u
				break


## Whether any of our infantry are based at the FOB at `h`.
func _has_infantry_based(h: Vector2i) -> bool:
	return ai.player.fobs.get_units(h).any(func(u: Unit) -> bool:
		return UnitTypeInfo.of(u.unit_type).heals_at_fobs)


## Our land fighting units at home - idle, or standing by on QRF - that
## could join a raid (not Guards, which only defend, nor hurt units that
## could be healed first).
func _raid_party() -> Array[Unit]:
	var party: Array[Unit] = []
	for u in ai.player.units:
		if u is GuardUnit or u.flies or u.unit_type == Unit.UnitType.CIVILIAN or u.battle_group_id != 0:
			continue
		if _can_heal(u):
			continue
		if u.needs_orders() or _standing_by(u):
			party.append(u)
	return party


## How many of `rival`'s units are on QRF duty (at `base`, or anywhere if
## it's null). Guards count.
static func _defenders(rival: Player, base: Variant = null) -> int:
	var count := 0
	for u in rival.units:
		if u.mission is QrfMission and (base == null or _qrf_base(u) == base):
			count += 1
	return count


## Our besieged hub or bases (see SiegeMission) sally out (see Sallies)
## only when those inside who can fight have more HP between them than the
## besiegers outside; otherwise they sit tight.
func plan_sallies() -> void:
	var places: Array[Vector2i] = [ai.player.hex]
	places.append_array(ai.player.fobs.get_bases())
	for h in places:
		if ai.player.fobs.is_sallying(h) or ai.player.fobs.get_sally_refusal(h) != "":
			continue
		var inside := ai.player.fobs.get_sally_units(h)
		if _total_hp(inside) > _total_hp(ai.player.fobs.get_besiegers(h)):
			ai._order(Orders.sally_out(h, true))


## A teammate's hub under siege (see SiegeMission) gets our help: our whole
## party at home (see _raid_party()) - off QRF if need be - marches on the
## besiegers, each onto one of their posts (spread round them, nearest
## first), which starts a fight there that pulls in every besieger round
## the hub, and the garrison sallies out to join it (see Combat). The
## nearest besieged teammate first. Raids (plan_attack_wave()) only get
## whoever's left.
func plan_ally_relief() -> void:
	var allies: Array[Player] = []
	for faction in ai.map.players:
		var other: Player = ai.map.players[faction]
		if other != ai.player and ai.player.is_ally(other) and not other.collapsed \
				and other.fobs.is_besieged(other.hex):
			allies.append(other)
	if allies.is_empty():
		return
	allies.sort_custom(func(a: Player, b: Player) -> bool:
		return Hex.distance(ai.player.hex, a.hex) < Hex.distance(ai.player.hex, b.hex))
	var ally := allies[0]
	var posts: Array[Vector2i] = []
	for u in ally.fobs.get_besiegers(ally.hex):
		if not u.hex in posts:
			posts.append(u.hex)
	posts.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		var da := Hex.distance(ai.player.hex, a)
		var db := Hex.distance(ai.player.hex, b)
		return da < db or (da == db and Hex.less(a, b)))
	var i := 0
	for u in _raid_party():
		if not u.can_take(MoveMission.kind_name()):
			continue
		for tries in posts.size():
			var post: Vector2i = posts[(i + tries) % posts.size()]
			if not _valid_order(u, MoveMission.kind_name(), post):
				continue
			if _standing_by(u) and not ai._order(Orders.cancel_mission(u)):
				break
			if ai.send(u, MoveMission.kind_name(), post):
				i += tries + 1
				break


## The HP units have left between them.
static func _total_hp(units: Array[Unit]) -> int:
	var total := 0
	for u in units:
		total += maxi(u.health, 0)
	return total


## A raid on the rival we attack (AiController._target_rival() - the nearest,
## unless one is far ahead or about to win), once our party at home (see
## _raid_party()) outnumbers its units on QRF duty - or straight away, with
## whatever we have, if it's about to win (AiController.winning_threat()). Everyone goes, off QRF if need be,
## after one target (see _pick_raid_target()): the Infantry do the work and
## armour escorts them. They come home afterwards like any mission.
func plan_attack_wave() -> void:
	var rival := ai._target_rival()
	if rival == null:
		return
	var emergency := rival == ai.winning_threat()
	var party := _raid_party()
	var infantry := party.filter(func(u: Unit) -> bool: return SiegeMission.can_breach(u))
	if infantry.is_empty() or (party.size() <= _defenders(rival) and not emergency):
		return
	var target: Dictionary = {}
	if emergency:
		target = _pick_command_point(rival, infantry[0])
	if target.is_empty():
		target = _pick_raid_target(rival, party.size(), infantry[0])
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


## What a raid of `strength` units goes for, checked as an order for
## `infantry` (one of them): {"hex", "kind" ("siege", "demolish" or
## "capture"), "what" ("base" or "structure")}, or {} if nothing.
##   - With at least twice the defenders on QRF at one of the rival's bases
##     (its hub, an FOB or a Supply Depot), the nearest such base: besiege it.
##   - Otherwise its nearest other structure: captured if it's within
##     QrfMission.RANGE of our belt network (our Builders can link it up),
##     else demolished.
func _pick_raid_target(rival: Player, strength: int, infantry: Unit) -> Dictionary:
	var by_distance := func(a: Vector2i, b: Vector2i) -> bool:
		var da := Hex.distance(ai.player.hex, a)
		var db := Hex.distance(ai.player.hex, b)
		return da < db or (da == db and Hex.less(a, b))
	var bases: Array[Vector2i] = [rival.hex]
	var structures: Array[Vector2i] = []
	for h in ai.map.tiles:
		var tile: HexTile = ai.map.tiles[h]
		if tile.structure_owner != rival.id or tile.structure == Structure.Type.NONE:
			continue
		if Fobs.is_base_type(tile.structure):
			bases.append(h)
		else:
			structures.append(h)
	bases.sort_custom(by_distance)
	for base in bases:
		if strength >= 2 * _defenders(rival, base) and _valid_order(infantry, "siege", base):
			return {"hex": base, "kind": "siege", "what": "base"}
	structures.sort_custom(by_distance)
	var network := ai.player.get_network_tiles()
	for h in structures:
		var near := network.any(func(n: Vector2i) -> bool: return Hex.distance(n, h) <= QrfMission.RANGE)
		var buildable := Structure.get_buildable(ai.map.get_tile(h).structure)
		var kind := "capture" if near and buildable.can_be_captured else "demolish"
		if kind == "demolish" and not buildable.can_be_demolished:
			continue
		if _valid_order(infantry, kind, h):
			return {"hex": h, "kind": kind, "what": "structure"}
	return {}


## `rival`'s command point nearest our hub, to stop it winning: captured if
## it's within QrfMission.RANGE of our belt network, else demolished -
## checked as an order for `infantry`. {"hex", "kind", "what": "structure"},
## or {} if there's none we can go for.
func _pick_command_point(rival: Player, infantry: Unit) -> Dictionary:
	var points: Array[Vector2i] = []
	for h in ai.map.control_points:
		var tile := ai.map.get_tile(h)
		if tile.structure == Structure.Type.COMMAND_POINT and tile.structure_owner == rival.id:
			points.append(h)
	points.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		var da := Hex.distance(ai.player.hex, a)
		var db := Hex.distance(ai.player.hex, b)
		return da < db or (da == db and Hex.less(a, b)))
	var network := ai.player.get_network_tiles()
	for h in points:
		var near := network.any(func(n: Vector2i) -> bool: return Hex.distance(n, h) <= QrfMission.RANGE)
		for kind in (["capture", "demolish"] if near else ["demolish", "capture"]):
			if _valid_order(infantry, kind, h):
				return {"hex": h, "kind": kind, "what": "structure"}
	return {}


## Whether `u` could take a `kind` mission to `h` (ignoring that it may be
## on QRF right now).
func _valid_order(u: Unit, kind: String, h: Vector2i) -> bool:
	var m := MissionRegistry.create(ai.player, kind, h)
	if m == null:
		return false
	m.unit = u
	return m.get_invalid_reason(u) == ""


## `rival`'s structure nearest our hub that `u` could demolish (or, with
## `kind` "carpet_bomb", bomb - only ones in our sight: aircraft don't fly
## into the fog of war, see AiController.seen), or null.
func _nearest_structure_of(rival: Player, u: Unit, taken: Dictionary, kind := "demolish") -> Variant:
	var candidates: Array[Vector2i] = []
	for h in ai.map.tiles:
		var tile: HexTile = ai.map.tiles[h]
		if tile.structure != Structure.Type.NONE and tile.structure_owner == rival.id and not taken.has(h) \
				and (kind != "carpet_bomb" or ai.seen.has(h)):
			candidates.append(h)
	candidates.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return Hex.distance(ai.player.hex, a) < Hex.distance(ai.player.hex, b))
	for h in candidates:
		var m := MissionRegistry.create(ai.player, kind, h)
		if Orders.get_invalid_reason(ai.player, u, m) == "":
			return h
	return null


## Our aircraft: half of those that can intercept stand by on Intercept;
## Bombers carpet bomb; the rest fly sorties.
func plan_air() -> void:
	_plan_intercepts()
	_plan_carpet_bombing()
	_plan_sorties()


## Keeps half our interceptor-capable aircraft (rounded down) on Intercept
## duty in Air Command (Unit.air_duty - they go back to it after every
## flight and refit); the rest on Standby, to fly sorties.
func _plan_intercepts() -> void:
	var able: Array[Unit] = []
	var on_duty := 0
	for u in ai.player.units:
		if u.can_take("intercept"):
			able.append(u)
			if u.air_duty == AirUnit.INTERCEPT:
				on_duty += 1
	var want := able.size() / 2
	for u in able:
		if on_duty > want and u.air_duty == AirUnit.INTERCEPT:
			if ai._order(Orders.air_duty(u, AirUnit.STANDBY)):
				on_duty -= 1
		elif on_duty < want and u.air_duty == AirUnit.STANDBY:
			if ai._order(Orders.air_duty(u, AirUnit.INTERCEPT)):
				on_duty += 1


## Our aircraft on Standby in the Hangar, ready to fly: not refitting, with
## nothing to do.
func _ready_aircraft() -> Array[Unit]:
	var result: Array[Unit] = []
	for u in ai.player.units:
		if u.flies and u.state == Unit.State.IN_HUB and u.mission == null and u.refit_turns_left <= 0 \
				and u.hex == ai.player.hex and u.air_duty == AirUnit.STANDBY:
			result.append(u)
	return result


## Sends ready Bombers at the nearest rival's structures nearest us (one
## each), or its hub when there's nothing else - the rival we attack first
## (AiController._target_rival()), and if it's about to win, its command
## points before anything else.
func _plan_carpet_bombing() -> void:
	var taken := ai._targets_in_progress()
	var first := ai._target_rival()
	var rivals := ai._rivals_by_distance()
	if first:
		rivals.erase(first)
		rivals.push_front(first)
	var threat := ai.winning_threat()
	for u in _ready_aircraft():
		if not u.can_take("carpet_bomb"):
			continue
		if threat and _bomb_command_point(u, threat, taken):
			continue
		for rival in rivals:
			var target: Variant = _nearest_structure_of(rival, u, taken, "carpet_bomb")
			if target != null and ai._order(Orders.mission(u, "carpet_bomb", target)):
				taken[target] = true
				break
			if ai.seen.has(rival.hex) and ai._order(Orders.mission(u, "carpet_bomb", rival.hex)):
				break


## Sends Bomber `u` at one of `rival`'s command points we can see (not one
## already `taken`), nearest us first. Whether it went.
func _bomb_command_point(u: Unit, rival: Player, taken: Dictionary) -> bool:
	var points: Array[Vector2i] = []
	for h in ai.map.control_points:
		var tile := ai.map.get_tile(h)
		if tile.structure == Structure.Type.COMMAND_POINT and tile.structure_owner == rival.id \
				and not taken.has(h) and ai.seen.has(h):
			points.append(h)
	points.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return Hex.distance(ai.player.hex, a) < Hex.distance(ai.player.hex, b))
	for h in points:
		if ai._order(Orders.mission(u, "carpet_bomb", h)):
			taken[h] = true
			return true
	return false


## Sends ready aircraft on sorties: at enemies standing on our structures
## first, then the enemy units nearest our hub. Never at a hub.
func _plan_sorties() -> void:
	var aircraft: Array[Unit] = []
	for u in _ready_aircraft():
		if u.can_take("sortie"):
			aircraft.append(u)
	if aircraft.is_empty():
		return
	var targets: Array[Vector2i] = []
	for u in ai.map.get_units_in_world():
		if u.player == null or not u.fights or ai.player.is_ally(u.player) or ai.map.get_player_at(u.hex) != null or u.is_inside_fob():
			continue
		if not ai.seen.has(u.hex):
			continue  # In the fog of war: our aircraft only go where we can see.
		if not u.hex in targets:
			targets.append(u.hex)
	if targets.is_empty():
		return
	targets.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		var a_ours := ai.map.are_allied(ai.map.get_tile(a).structure_owner, ai.player.id)
		var b_ours := ai.map.are_allied(ai.map.get_tile(b).structure_owner, ai.player.id)
		if a_ours != b_ours:
			return a_ours
		return Hex.distance(ai.player.hex, a) < Hex.distance(ai.player.hex, b))
	for i in aircraft.size():
		ai._order(Orders.mission(aircraft[i], "sortie", targets[mini(i, targets.size() - 1)]))

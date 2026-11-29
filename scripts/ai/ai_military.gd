class_name AiMilitary
extends RefCounted
## The AI's armed forces (AiController.military): which units it trains,
## the share it keeps on QRF, its attack waves (raids, demolishing,
## taking command points) and its aircraft (intercepts, bombing, sorties).

## The controller this belongs to. Held weakly: the controller holds this
## part, and two RefCounted objects holding each other would never be freed.
var ai: AiController:
	get:
		return _ai.get_ref()
var _ai: WeakRef
## What the last attack wave went for: "raid" or "command_points" ("" before
## the first).
var last_wave := ""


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


## Of `choices`, the one doing the most damage against what the nearest
## rival has (its fighting units, or all its units if it has none). Ties go
## to the cheapest.
func _best_counter(choices: Array) -> UnitBlueprint:
	var enemy_types := {}
	var rival := ai._nearest_rival()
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


## Keeps a third of the army (at least 1 once there is one) on QRF duty,
## sending armour before Infantry so Infantry are free to attack.
func plan_qrf() -> void:
	var army := 0
	var on_qrf := 0
	for u in ai.player.units:
		if u.can_take("qrf"):
			army += 1
			if u.mission is QrfMission:
				on_qrf += 1
	var wanted := maxi(1, army / AiController.QRF_SHARE) if army > 0 else 0
	if on_qrf >= wanted:
		return
	var ready: Array[Unit] = []
	for u in ai.player.get_units_needing_orders():
		if u.can_take("qrf"):
			ready.append(u)
	ready.sort_custom(func(a: Unit, b: Unit) -> bool:
		return not a.can_take("demolish") and b.can_take("demolish"))
	for u in ready:
		if on_qrf >= wanted:
			return
		if ai._order(Orders.mission(u, "qrf", ai.player.hex, Orders.REPEAT_FOREVER)):
			on_qrf += 1


## Every ready Infantry sets off together, and spare armour each escort one
## of them. Before phase 5 every wave is a raid (_raid()); in phase 5 it's a
## raid or a command-point wave (_take_command_points()), at random - a
## command-point wave with nothing to go for raids instead.
func plan_attack_wave() -> void:
	var infantry: Array[Unit] = []
	for u in ai.player.get_units_needing_orders():
		if u.can_take("demolish"):
			infantry.append(u)
	if infantry.is_empty():
		return
	var wave: Array[Unit] = []
	if ai.economy.extractor_phase == AiController.Phase.EXPANSION and ai._rng.randf() < 0.5:
		wave = _take_command_points(infantry)
		if not wave.is_empty():
			last_wave = "command_points"
	if wave.is_empty():
		wave = _raid(infantry)
		if not wave.is_empty():
			last_wave = "raid"
	if wave.is_empty():
		return
	var escort_index := 0
	for u in ai.player.get_units_needing_orders():
		if not u.can_take("escort") or u.can_take("demolish"):
			continue  # Armour only (Infantry are in the wave).
		var escortee := wave[escort_index % wave.size()]
		if ai._order(Orders.mission(u, "escort:%d" % escortee.id, ai.player.hex)):
			escort_index += 1


## Raids the nearest rival that has anything to hit. Some waves (one in
## about 1/HUB_RAID_CHANCE) all go to demolish its hub; otherwise each of
## `infantry` demolishes one of its structures (nearest to us first), and
## with none left they demolish the hub. Returns the units sent.
func _raid(infantry: Array[Unit]) -> Array[Unit]:
	var taken := ai._targets_in_progress()
	var wave: Array[Unit] = []
	var at_hub := ai._rng.randf() < AiController.HUB_RAID_CHANCE
	for rival in ai._rivals_by_distance():
		for u in infantry:
			if u in wave:
				continue
			if at_hub and ai._order(Orders.mission(u, "demolish", rival.hex)):
				wave.append(u)
				continue
			var target: Variant = _nearest_structure_of(rival, u, taken)
			if target != null and ai._order(Orders.mission(u, "demolish", target)):
				taken[target] = true
				wave.append(u)
				continue
			if ai._order(Orders.mission(u, "demolish", rival.hex)):
				wave.append(u)
		if not wave.is_empty():
			break  # One wave, one rival.
	return wave


## Goes for the control points with `infantry`: each to capture a rival's
## command point (nearest to us first, one each). Infantry left over escort
## the others. Returns the units sent (empty if there was nothing to take).
func _take_command_points(infantry: Array[Unit]) -> Array[Unit]:
	var taken := ai._targets_in_progress()
	var captures: Array[Vector2i] = []
	for h in ai.map.control_points:
		if taken.has(h):
			continue
		var tile := ai.map.get_tile(h)
		if tile.structure == Structure.Type.COMMAND_POINT and not ai.map.are_allied(tile.structure_owner, ai.player.id):
			captures.append(h)
	var by_distance := func(a: Vector2i, b: Vector2i) -> bool:
		return Hex.distance(ai.player.hex, a) < Hex.distance(ai.player.hex, b)
	captures.sort_custom(by_distance)
	var wave: Array[Unit] = []
	for u in infantry:
		for h in captures:
			if not taken.has(h) and ai._order(Orders.mission(u, "capture", h)):
				taken[h] = true
				wave.append(u)
				break
	if wave.is_empty():
		return wave
	var i := 0
	for u in infantry:
		if u in wave:
			continue
		if ai._order(Orders.mission(u, "escort:%d" % wave[i % wave.size()].id, ai.player.hex)):
			i += 1
	return wave


## `rival`'s structure nearest our hub that `u` could demolish (or, with
## `kind` "carpet_bomb", bomb), or null.
func _nearest_structure_of(rival: Player, u: Unit, taken: Dictionary, kind := "demolish") -> Variant:
	var candidates: Array[Vector2i] = []
	for h in ai.map.tiles:
		var tile: HexTile = ai.map.tiles[h]
		if tile.structure != Structure.Type.NONE and tile.structure_owner == rival.id and not taken.has(h):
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
## duty - counting those refitting before going back on it.
func _plan_intercepts() -> void:
	var total := 0
	var on_duty := 0
	for u in ai.player.units:
		if not u.can_take("intercept"):
			continue
		total += 1
		if u.mission is InterceptMission or u.get_rejoin_kind() == "intercept":
			on_duty += 1
	for u in ai.player.get_units_needing_orders():
		if on_duty >= total / 2:
			return
		if u.can_take("intercept") and ai._order(Orders.mission(u, "intercept", ai.player.hex, Orders.REPEAT_FOREVER)):
			on_duty += 1


## Sends ready Bombers at the nearest rival's structures nearest us (one
## each), or its hub when there's nothing else.
func _plan_carpet_bombing() -> void:
	var taken := ai._targets_in_progress()
	for u in ai.player.get_units_needing_orders():
		if not u.can_take("carpet_bomb"):
			continue
		for rival in ai._rivals_by_distance():
			var target: Variant = _nearest_structure_of(rival, u, taken, "carpet_bomb")
			if target != null and ai._order(Orders.mission(u, "carpet_bomb", target)):
				taken[target] = true
				break
			if ai._order(Orders.mission(u, "carpet_bomb", rival.hex)):
				break


## Sends ready aircraft on sorties: at enemies standing on our structures
## first, then the enemy units nearest our hub. Never at a hub.
func _plan_sorties() -> void:
	var aircraft: Array[Unit] = []
	for u in ai.player.get_units_needing_orders():
		if u.can_take("sortie"):
			aircraft.append(u)
	if aircraft.is_empty():
		return
	var targets: Array[Vector2i] = []
	for u in ai.map.get_units_in_world():
		if u.player == null or not u.fights or ai.player.is_ally(u.player) or ai.map.get_player_at(u.hex) != null or u.is_inside_fob():
			continue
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

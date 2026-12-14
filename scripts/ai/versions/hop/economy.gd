extends "res://scripts/ai/versions/tk_army/economy.gd"
## The "hop" version's economy (see the controller): the cheap band's
## deposits first, then a depot hop to bring more into it. Anything more
## urgent - food, repairs, links, an FOB to cover exposed extractors, a
## takeover's staging FOB or a captured area's depot - still comes first,
## and so does a command point.


func choose_project() -> void:
	super()
	if project_reason in ["food", "repair", "link", "fob", "takeover", "expand"]:
		return
	if project != null and project_kind == CommandPointBuildable.ID:
		return
	var near := _open_sites(func(type: ResourceDeposit.Type, distance: int) -> bool:
		return distance <= ai.CHEAP_BAND and _wanted(type))
	if not near.is_empty():
		var best: Variant = _cheapest(near, "extractor")
		if best != null:
			_set_project(best, "extractor", "build")
			return
	var site: Variant = _hop_site()
	if site != null:
		_set_project(site, SupplyDepotBuildable.ID, "hop")
		return
	# No hop to make: the cheapest deposit we still want, anywhere.
	if project != null and project_kind == "extractor" \
			and not _wanted(ai.map.get_tile(project).deposit.type):
		project = null
		var anywhere := _open_sites(func(type: ResourceDeposit.Type, _distance: int) -> bool:
			return _wanted(type))
		var best: Variant = _cheapest(anywhere, "extractor")
		if best != null:
			_set_project(best, "extractor", "build")


## Whether we want another extractor on a deposit of `type`: not one of a
## resource we have plenty of, nor food or Gold we don't need (as the base
## AI decides).
func _wanted(type: ResourceDeposit.Type) -> bool:
	if not ai.values_deposit(type):
		return false
	if type == ResourceDeposit.Type.BIOMASS:
		return ai.player.get_biomass_production() < AiController.BIOMASS_TARGET
	if type == ResourceDeposit.Type.GOLD:
		return ai.player.get_resource(ResourceDeposit.Type.GOLD) < ai.player.get_gold_cap()
	return true


## Where our next depot hop goes (see the controller), or null: the one
## we're building, else the tile in the next price band (and on our side of
## the map) that brings the most deposits we want into the cheap band -
## Electrum counting extra - with the cheaper line breaking ties.
func _hop_site() -> Variant:
	var player := ai.player
	var map := ai.map
	var depot := player.get_buildable(SupplyDepotBuildable.ID)
	if depot == null or player.get_buildable_refusal(depot) != "":
		return null
	var current: Variant = ai.hop_site
	if current != null:
		var tile := map.get_tile(current)
		if tile.structure == Structure.Type.SUPPLY_DEPOT and tile.structure_owner == player.id:
			if not player.is_supply_connected(current):
				return current  # Built, not linked yet.
			ai.hop_site = null  # Done: hop on from it.
		elif depot.get_site_reason(map, current) == "" and not map.is_enemy_territory(current, player.id) \
				and ai.sites.line_cost(current, SupplyDepotBuildable.ID) >= 0:
			return current
		else:
			ai.hop_site = null
	# The deposits a hop could bring into the cheap band.
	var deposits: Array = []  # [hex, weight]
	for h in map.tiles:
		var tile: HexTile = map.tiles[h]
		if not tile.has_deposit() or tile.structure != Structure.Type.NONE or not _wanted(tile.deposit.type):
			continue
		if player.get_build_distance(h) <= ai.CHEAP_BAND:
			continue
		deposits.append([h, ai.deposit_weight(tile.deposit.type)])
	if deposits.is_empty():
		return null
	var rivals: Array[Player] = ai._rivals_by_distance()
	var scored: Array = []  # [value, hex]
	for h in map.tiles:
		var distance := player.get_build_distance(h)
		if distance <= ai.CHEAP_BAND or distance > ai.HOP_BAND:
			continue
		var tile: HexTile = map.tiles[h]
		if tile.has_deposit() or depot.get_site_reason(map, h) != "" or map.is_enemy_territory(h, player.id):
			continue
		if rivals.any(func(r: Player) -> bool: return Hex.distance(r.hex, h) < ai.HOP_RIVAL_KEEP_OFF):
			continue
		var value := 0.0
		for d: Array in deposits:
			if Hex.distance(d[0], h) <= ai.CHEAP_BAND:
				value += d[1]
		if value >= ai.MIN_HOP_VALUE:
			scored.append([value, h])
	scored.sort_custom(func(a: Array, b: Array) -> bool:
		return a[0] > b[0] or (a[0] == b[0] and Hex.less(a[1], b[1])))
	var best: Variant = null
	var best_value := 0.0
	var best_cost := 0
	for entry: Array in scored.slice(0, 12):
		if best != null and entry[0] < best_value:
			break  # Only the best value's sites compete on cost.
		var cost := ai.sites.line_cost(entry[1], SupplyDepotBuildable.ID)
		if cost < 0:
			continue
		if best == null or cost < best_cost:
			best = entry[1]
			best_value = entry[0]
			best_cost = cost
	ai.hop_site = best
	return best

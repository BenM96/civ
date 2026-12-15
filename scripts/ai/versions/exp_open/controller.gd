extends AiController
## AI version "exp_open": sets up a second base once its local deposits
## run out. It picks a region to expand into (region_value(): open
## deposits, weighed by type, less the distance - and it keeps away from
## rivals), builds an FOB there (no belt needed, so it's guarded early),
## then a Supply Depot linked back to the network (so the region's lines
## are cheap), then fills the region with extractors as usual (see
## economy.gd). When the region runs dry it picks the next one.
##
## The other "exp_" versions extend this one and change how a region is
## valued, or when expansion starts.

## Deposits within this of the hub are "local".
const LOCAL_RADIUS := 7
## A region: everything within this of its centre (an FOB's QRF range).
const REGION_RADIUS := QrfMission.RANGE
## Rival hubs closer than this to a region rule it out (region_value()).
const RIVAL_HUB_KEEP_OFF := 10
## How often (turns) a region is chosen again while we have one.
const RETHINK_EVERY := 25

## The centre of the region we're expanding into, or null.
var expansion_target: Variant = null
## The rival we're taking it from (aggressive versions), or null.
var target_rival: Player = null
## The depot site chosen for the region (kept so the Builders finish it).
var depot_site: Variant = null
var _picked_on := -1000
var _turn := 0
## A region where we've built nothing new for this many turns is given up
## (our Builders keep getting turned back on the way) - see update_expansion().
const STALL_TURNS := 100
## Regions given up on: centre -> true. No region centred within
## GIVEN_UP_RADIUS of one is picked again.
var _given_up := {}
const GIVEN_UP_RADIUS := 3
## How many of our structures the current region had, and when that last went up.
var _region_ours := -1
## The region those are for.
var _progress_target: Variant = null
var _progress_on := 0


func _init(p_player: Player, p_map: HexMap, p_orders: Orders) -> void:
	super(p_player, p_map, p_orders)
	economy = preload("economy.gd").new(self)
	military = preload("military.gd").new(self)


func take_turn(turn: int) -> void:
	_turn = turn
	super(turn)


## The aggressive versions raid the rival they're expanding against.
func _nearest_rival() -> Player:
	if target_rival != null and not target_rival.collapsed:
		return target_rival
	return super()


## Expansion starts once this many open local deposits or fewer are left...
func local_left() -> int:
	return 1


## ...or the economy reaches this phase (nothing near worth building).
func expand_from_phase() -> int:
	return Phase.EXPANSION


## Regions further than this from the hub are ruled out.
func max_distance() -> int:
	return 16


## How much each deposit type is worth to a region.
func deposit_weight(type: ResourceDeposit.Type) -> float:
	match type:
		ResourceDeposit.Type.ELECTRUM:
			return 2.5
		ResourceDeposit.Type.GOLD:
			return 2.0
		ResourceDeposit.Type.BIOMASS:
			return 1.0
	return 1.5


## Whether it's time to expand: our local deposits are (nearly) all taken,
## or none of those left are worth building on.
func wants_expansion() -> bool:
	if economy.extractor_phase >= expand_from_phase():
		return true
	var open := 0
	for h in Hex.within(player.hex, LOCAL_RADIUS):
		var tile := map.get_tile(h)
		if tile and tile.has_deposit() and tile.structure == Structure.Type.NONE:
			open += 1
	return open <= local_left()


## What's in the region around `center`: {"open": weighted open deposits,
## "open_count", "rival_structures": {faction: count}, "rival_extractors":
## {faction: count}, "ours": our structures there, "rival_hub": distance to
## the nearest rival hub, "distance": from our hub}.
func region_stats(center: Vector2i) -> Dictionary:
	var stats := {"open": 0.0, "open_count": 0, "rival_structures": {}, "rival_extractors": {}, "ours": 0,
		"rival_hub": 1000, "distance": Hex.distance(player.hex, center)}
	for h in Hex.within(center, REGION_RADIUS):
		var tile := map.get_tile(h)
		if tile == null:
			continue
		if tile.structure != Structure.Type.NONE:
			var owner_id := tile.structure_owner
			if owner_id == player.id:
				stats["ours"] += 1
			elif map.players.has(owner_id) and player.is_enemy(map.players[owner_id]):
				stats["rival_structures"][owner_id] = stats["rival_structures"].get(owner_id, 0) + 1
				if tile.structure == Structure.Type.EXTRACTOR:
					stats["rival_extractors"][owner_id] = stats["rival_extractors"].get(owner_id, 0) + 1
		elif tile.has_deposit():
			stats["open"] += deposit_weight(tile.deposit.type)
			stats["open_count"] += 1
	for rival in _rivals_by_distance():
		stats["rival_hub"] = mini(stats["rival_hub"], Hex.distance(rival.hex, center))
	return stats


## How good a region `stats` describes is to expand into, or -INF to rule
## it out. This version: uncontested land only - open deposits less a
## little for the distance; none of a rival's structures in it and no
## rival hub near.
func region_value(stats: Dictionary) -> float:
	if not stats["rival_structures"].is_empty() or stats["rival_hub"] < RIVAL_HUB_KEEP_OFF:
		return -INF
	if stats["open_count"] < 2:
		return -INF
	return stats["open"] - 0.6 * stats["distance"]


## The rival a region `stats` takes us against (aggressive versions), or null.
func region_rival(_stats: Dictionary) -> Player:
	return null


## Keeps expansion_target up to date: drops it when the region has nothing
## left for us, and every RETHINK_EVERY turns (or with none) picks the best
## region going. Called by the economy each turn.
func update_expansion() -> void:
	if expansion_target != null:
		var stats := region_stats(expansion_target)
		if expansion_target != _progress_target:
			_progress_target = expansion_target
			_region_ours = stats["ours"]
			_progress_on = _turn
		if stats["open_count"] == 0 and (target_rival == null or not stats["rival_structures"].has(target_rival.id)):
			expansion_target = null
			target_rival = null
			depot_site = null
		elif stats["ours"] > _region_ours:
			_region_ours = stats["ours"]
			_progress_on = _turn
		elif stats["ours"] < _region_ours:
			_region_ours = stats["ours"]  # Lost some: building them again counts.
		elif _turn - _progress_on >= STALL_TURNS:
			# Stuck: give it up and pick another below.
			_given_up[expansion_target] = true
			expansion_target = null
			target_rival = null
			depot_site = null
	if not wants_expansion():
		return
	if expansion_target != null and _turn - _picked_on < RETHINK_EVERY:
		return
	_picked_on = _turn
	var scored: Array = []
	for h in map.tiles:
		var d := Hex.distance(player.hex, h)
		if d <= LOCAL_RADIUS or d > max_distance():
			continue
		var tile: HexTile = map.tiles[h]
		if not tile.has_deposit() and tile.structure == Structure.Type.NONE:
			continue  # Centres on deposits and structures only (fewer to score).
		if _given_up.keys().any(func(g: Vector2i) -> bool: return Hex.distance(g, h) <= GIVEN_UP_RADIUS):
			continue
		var stats := region_stats(h)
		var value := region_value(stats)
		if value > -INF:
			scored.append([value, h, stats])
	scored.sort_custom(func(a: Array, b: Array) -> bool:
		return a[0] > b[0] or (a[0] == b[0] and Hex.less(a[1], b[1])))
	for entry in scored.slice(0, 6):
		if not map.find_path(player.hex, entry[1], player.id).is_empty():
			if entry[1] != expansion_target:
				depot_site = null
			expansion_target = entry[1]
			target_rival = region_rival(entry[2])
			return

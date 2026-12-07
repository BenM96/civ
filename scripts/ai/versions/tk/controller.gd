extends "res://scripts/ai/versions/exp_early/controller.gd"
## AI version "tk": "exp_early" that also takes over rival areas.
##
## Once it has TAKEOVER_ARMY fighting units it picks a rival area (a centre
## and everything within AREA_RADIUS - see area_value()), then:
##   1. Stage   - builds an FOB about STAGING_DISTANCE from the area, on our
##                side and out of the rival's QRF range (economy.gd), and
##                rebases its attackers into it (military.gd).
##   2. Assault - once the party there is at least twice the area's
##                defenders plus 2, its Infantry go for the area's
##                structures, spread out: depots and FOBs first (their
##                supply and guard post), then command points, extractors
##                and belts - captured where they can be, else demolished.
##                The rest escort them.
##   3. Take    - once the rival has nothing left there, the area becomes
##                our expansion target: the expansion economy puts our
##                depot up there and links what we captured (see exp_open).
## Then it picks the next area. If FOBs aren't researched yet it attacks
## from home.

const TAKEOVER_ARMY := 6
const AREA_RADIUS := 4
const STAGING_DISTANCE := 6
const TAKEOVER_MAX_DISTANCE := 20

## The centre of the rival area we're taking, or null.
var takeover_area: Variant = null
## Whose it is.
var takeover_rival: Player = null
## Where our staging FOB goes (or is), or null to attack from home.
var staging_site: Variant = null
var _takeover_picked := -1000
var _staged := false
## For the tests (tools/ai_tournament.gd): takeovers started and areas taken.
var takeovers_started := 0
var takeovers_done := 0


func _init(p_player: Player, p_map: HexMap, p_orders: Orders) -> void:
	super(p_player, p_map, p_orders)
	economy = preload("economy.gd").new(self)
	military = preload("military.gd").new(self)


func _nearest_rival() -> Player:
	if takeover_rival != null and not takeover_rival.collapsed:
		return takeover_rival
	return super()


## Our fighting units, not Guards, counting any in training.
func army_size() -> int:
	var count := 0
	for u in player.units:
		if u.unit_type != Unit.UnitType.CIVILIAN and not u is GuardUnit:
			count += 1
	for t in player.training_queue:
		if t.blueprint.unit_type != Unit.UnitType.CIVILIAN:
			count += 1
	return count


## The army we need before taking an area on.
func takeover_army() -> int:
	return TAKEOVER_ARMY


## Our staging FOB, if it's built, else null.
func staging_fob() -> Variant:
	if staging_site == null:
		return null
	for b in player.fobs.get_fob_bases():
		if Hex.distance(b, staging_site) <= 2:
			return b
	return null


## The rival's structures in the area around `center`.
func area_structures(center: Vector2i, rival: Player) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for h in Hex.within(center, AREA_RADIUS):
		var tile := map.get_tile(h)
		if tile and tile.structure != Structure.Type.NONE and tile.structure_owner == rival.id:
			result.append(h)
	return result


## Roughly how many of `rival`'s fighters would defend the area: units on
## QRF at a base within QRF range of it (hub or FOB), and fighting units
## standing in or near it.
func area_defenders(center: Vector2i, rival: Player) -> int:
	var count := 0
	for u in rival.units:
		if not u.fights or u.unit_type == Unit.UnitType.CIVILIAN:
			continue
		if u.mission is QrfMission:
			if Hex.distance((u.mission as QrfMission).base_hex(), center) <= QrfMission.RANGE + AREA_RADIUS:
				count += 1
		elif Hex.distance(u.hex, center) <= AREA_RADIUS + 2:
			count += 1
	return count


## The party an assault on an area with `defenders` needs.
func assault_size(defenders: int) -> int:
	return defenders + 3


## Whether the rival still has anything but belts in the area (belts don't
## count - they're cheap, and they lay them again).
func _area_holds_anything(center: Vector2i, rival: Player) -> bool:
	for h in area_structures(center, rival):
		if map.get_tile(h).structure != Structure.Type.CONVEYOR:
			return true
	return false


## How much a structure of type `type` is worth taking.
func structure_weight(type: Structure.Type) -> float:
	match type:
		Structure.Type.SUPPLY_DEPOT, Structure.Type.FOB:
			return 4.0
		Structure.Type.EXTRACTOR, Structure.Type.COMMAND_POINT:
			return 3.0
		Structure.Type.CONVEYOR:
			return 0.2
	return 0.0


## How good the rival area around `center` is to take, or -INF: what's
## there, less the distance and the defenders. At least 2 extractors, and
## not right by their hub.
func area_value(center: Vector2i, rival: Player) -> float:
	if Hex.distance(center, rival.hex) < 7:
		return -INF
	var value := 0.0
	var extractors := 0
	for h in area_structures(center, rival):
		var type := map.get_tile(h).structure
		value += structure_weight(type)
		if type == Structure.Type.EXTRACTOR:
			extractors += 1
	if extractors < 2:
		return -INF
	return value - 0.4 * Hex.distance(player.hex, center) - 1.5 * area_defenders(center, rival)


## Keeps the takeover up to date (called by the economy each turn): hands a
## cleared area to the expansion logic, drops one that's gone wrong, and
## picks a new one when we've the army for it.
func update_takeover() -> void:
	if takeover_area != null:
		if takeover_rival.collapsed or not _area_holds_anything(takeover_area, takeover_rival):
			# Taken: our depot and links go up there next (exp_open).
			if not takeover_rival.collapsed:
				takeovers_done += 1
			expansion_target = takeover_area
			target_rival = null
			depot_site = null
			_picked_on = _turn
			_clear_takeover()
			return
		if staging_fob() != null:
			_staged = true
		elif _staged:
			_clear_takeover()  # Our staging FOB was lost: start again.
			return
		if army_size() < takeover_army() / 2:
			_clear_takeover()
			return
		if _turn - _takeover_picked >= RETHINK_EVERY:
			# Still worth it? (Their defenders may have grown.)
			_takeover_picked = _turn
			if army_size() < assault_size(area_defenders(takeover_area, takeover_rival)):
				_clear_takeover()  # We can't win it: don't keep the army waiting.
				return
			if staging_site == null:
				staging_site = _pick_staging(takeover_area, takeover_rival)
		return
	if army_size() < takeover_army() or _turn - _takeover_picked < RETHINK_EVERY:
		return
	_takeover_picked = _turn
	var best: Array = []  # [value, centre, rival]
	for rival in _rivals_by_distance():
		for h in map.tiles:
			var tile: HexTile = map.tiles[h]
			if tile.structure != Structure.Type.EXTRACTOR or tile.structure_owner != rival.id:
				continue
			if Hex.distance(player.hex, h) > TAKEOVER_MAX_DISTANCE:
				continue
			var value := area_value(h, rival)
			if value > -INF and army_size() < assault_size(area_defenders(h, rival)):
				continue  # Not yet.
			if value > -INF and (best.is_empty() or value > best[0] or (value == best[0] and Hex.less(h, best[1]))):
				best = [value, h, rival]
	if best.is_empty() or best[0] <= 0:
		return
	takeover_area = best[1]
	takeovers_started += 1
	takeover_rival = best[2]
	staging_site = _pick_staging(takeover_area, takeover_rival)


func _clear_takeover() -> void:
	takeover_area = null
	takeover_rival = null
	staging_site = null
	_staged = false


## Where to stage an attack on `area`: an FOB site about STAGING_DISTANCE
## from it, outside QRF range of the rival's hub and FOBs, nearest our hub
## and walkable. Null if FOBs aren't researched or there's no such site (or
## we already have an FOB close enough - then that one).
func _pick_staging(area: Vector2i, rival: Player) -> Variant:
	for b in player.fobs.get_fob_bases():
		if Hex.distance(b, area) <= STAGING_DISTANCE + 1:
			return b
	var fob := player.get_buildable(FobBuildable.ID)
	if player.get_buildable_refusal(fob) != "":
		return null
	var rival_bases: Array[Vector2i] = [rival.hex]
	rival_bases.append_array(rival.fobs.get_fob_bases())
	var candidates: Array[Vector2i] = []
	for h in Hex.within(area, STAGING_DISTANCE + 1):
		if Hex.distance(h, area) < STAGING_DISTANCE - 1 or map.get_tile(h) == null:
			continue
		if fob.get_site_reason(map, h) != "" or map.is_enemy_territory(h, player.id):
			continue
		if rival_bases.any(func(b: Vector2i) -> bool: return Hex.distance(b, h) <= QrfMission.RANGE):
			continue
		candidates.append(h)
	candidates.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		var da := Hex.distance(player.hex, a)
		var db := Hex.distance(player.hex, b)
		return da < db or (da == db and Hex.less(a, b)))
	for h in candidates.slice(0, 5):
		if not map.find_path(player.hex, h, player.id).is_empty():
			return h
	return null

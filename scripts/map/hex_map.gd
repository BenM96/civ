class_name HexMap
extends Node2D
## Owns the tile data and answers pathfinding / coordinate questions for the
## rest of the game. Making a new map is MapGenerator's job, and drawing it
## HexMapRenderer's (the map passes drawing calls on to it).

signal map_generated
## A tile's terrain changed after generation (e.g. a foundation was laid).
signal tile_changed(h: Vector2i)
## A colony lost a structure to another: `by_faction` demolished it (it's
## gone) or captured it (it's theirs now). Not sent when a colony removes or
## replaces its own.
signal structure_lost(h: Vector2i, type: Structure.Type, owner_faction: int, by_faction: int)

@export var width := 40
@export var height := 26
@export var hex_size := 36.0
## 0 = pick a random seed each time.
@export var map_seed := 0
## Multiplies every resource's spawn chance (per-resource chances live in
## each resource's own file in scripts/resources/).
@export_range(0.0, 5.0) var deposit_density := 1.0

## Vector2i (axial) -> HexTile
var tiles: Dictionary = {}

var _astar := AStar2D.new()
## Command point, FOB and Supply Depot hex -> owner faction (other colonies route round
## them, and round each other's hubs - see find_path()).
var _blocking_structures: Dictionary = {}
var _point_ids: Dictionary = {}  # Vector2i -> int
var _id_to_hex: Array[Vector2i] = []
var _foundation_anchors: Array[Vector2i] = []
## Faction -> Player, for drawing ownership and supply networks.
var players: Dictionary = {}
## The seed the current map was generated from (pass it back to generate()
## to make the same map again).
var last_seed := 0
## This turn's hits on hubs, FOBs and depots, for the replays (see
## StructureStrikes). Cleared at the start of every turn; not saved.
var strikes: Array[Dictionary] = []
## Hubs, FOBs and depots sallied out of this turn (hex -> true; see
## Combat.resolve_sally()): their besiegers' blast timers stand still this
## turn (see SiegeMission.work()). Cleared at the start of every turn; not
## saved.
var sallied_from := {}
## Unit ids are n * UNIT_ID_STRIDE + the colony's faction (see take_unit_id()).
## More than the most colonies a game can have (Faction.PALETTE).
const UNIT_ID_STRIDE := 64
## Faction -> how many units that colony has been given an id for.
var _unit_serials: Dictionary = {}
## The control points (see MapGenerator.place_control_points()): a colony that has a
## command point on every one, each linked to its hub, wins.
var control_points: Array[Vector2i] = []
## Draws the map (see HexMapRenderer).
var renderer: HexMapRenderer
## Fog of war (see Visibility): whose view the map shows (Faction.NONE: no
## fog, everything shown), and the tiles that colony can see: hex -> true.
## Drawing only; the game itself never looks at it.
var fog_faction := Faction.NONE
var _seen: Dictionary = {}
## Hex -> who owned the structure (or hub) there when fog_faction last saw
## it, for drawing it in the fog (see shown_owner()). Saved.
var _last_seen_owner: Dictionary = {}



func _init() -> void:
	renderer = HexMapRenderer.new(self)


## Whether factions `a` and `b` are on the same team (see Player.team): the
## same faction is its own ally; Faction.NONE (no owner) is nobody's.
func are_allied(a: int, b: int) -> bool:
	if a == Faction.NONE or b == Faction.NONE:
		return false
	if a == b:
		return true
	var pa: Player = players.get(a)
	var pb: Player = players.get(b)
	return pa != null and pa.is_ally(pb)


## Hands out a unit id no other unit in this game has had, for a new unit of
## colony `faction`. Each colony counts its own units, so the ids don't
## depend on which colony made a unit first: in a network game, two players
## forming Battle Groups in the same turn get the same ids on every
## computer, whichever order their orders arrive in.
func take_unit_id(faction: int) -> int:
	var serial: int = _unit_serials.get(faction, 0) + 1
	_unit_serials[faction] = serial
	return serial * UNIT_ID_STRIDE + faction


## Builds a new map. Uses `seed_override` if given, else map_seed, else a
## random seed.
func generate(seed_override := 0) -> void:
	tiles.clear()
	_foundation_anchors.clear()
	_blocking_structures.clear()
	control_points.clear()
	var seed_value := seed_override if seed_override != 0 else (map_seed if map_seed != 0 else randi())
	if seed_value == 0:
		seed_value = 1  # 0 means "random", so it could never be regenerated.
	last_seed = seed_value

	MapGenerator.fill_tiles(self, seed_value)

	_rebuild_pathfinding()
	renderer.build_chunks()
	map_generated.emit()


# --- Saving ----------------------------------------------------------------

## The map as plain data (see SaveGame): how it was generated, plus every
## tile's current terrain, structure and deposit (which change in play).
func to_dict() -> Dictionary:
	var tile_data := []
	for h in tiles:
		var tile: HexTile = tiles[h]
		tile_data.append([
			h.x, h.y,
			Terrain.Type.keys()[tile.terrain],
			Structure.Type.keys()[tile.structure],
			tile.structure_owner,
			ResourceDeposit.Type.keys()[tile.deposit.type] if tile.deposit else null,
			tile.structure_health,
		])
	return {
		"control_points": control_points.map(func(h: Vector2i) -> Array: return [h.x, h.y]),
		"seed": last_seed,
		"unit_serials": _unit_serials_to_data(),
		"width": width,
		"height": height,
		"deposit_density": deposit_density,
		"tiles": tile_data,
	}


## [[faction, serial], ...] in faction order, so the same counts always
## save the same way.
func _unit_serials_to_data() -> Array:
	var factions := _unit_serials.keys()
	factions.sort()
	return factions.map(func(f: int) -> Array: return [f, _unit_serials[f]])


## Rebuilds the map that to_dict() saved. Do this before placing any hubs.
func load_dict(data: Dictionary) -> void:
	width = int(data["width"])
	height = int(data["height"])
	deposit_density = float(data["deposit_density"])
	generate(int(data["seed"]))
	_unit_serials.clear()
	for pair: Array in data["unit_serials"]:
		_unit_serials[int(pair[0])] = int(pair[1])
	for entry: Array in data["tiles"]:
		var h := Vector2i(int(entry[0]), int(entry[1]))
		var tile: HexTile = tiles[h]
		tile.terrain = Terrain.from_save_name(entry[2])
		tile.structure = Structure.Type[entry[3]]
		tile.structure_owner = int(entry[4])
		tile.structure_health = int(entry[6])
		if Structure.blocks_movement(tile.structure):
			_blocking_structures[h] = tile.structure_owner
		tile.deposit = null
		if entry[5] != null:
			tile.deposit = ResourceDeposit.new(ResourceDeposit.Type[entry[5]], h)
	for entry: Array in data["control_points"]:
		var h := Vector2i(int(entry[0]), int(entry[1]))
		tiles[h].control_point = true
		control_points.append(h)
	_rebuild_pathfinding()
	redraw_all()


func remove_deposit(h: Vector2i) -> void:
	var tile := get_tile(h)
	if tile and tile.deposit:
		tile.deposit = null
		mark_dirty(h)


## Changes a tile's terrain at runtime (e.g. a foundation being laid) and updates
## pathfinding to match.
func set_terrain(h: Vector2i, terrain: Terrain.Type) -> void:
	var tile := get_tile(h)
	if tile == null:
		return
	tile.terrain = terrain
	var id: int = _point_ids[h]
	_astar.set_point_weight_scale(id, float(tile.get_move_cost()))
	_astar.set_point_disabled(id, not tile.is_passable())
	mark_dirty(h, true)
	tile_changed.emit(h)


## Places (or clears, with Structure.Type.NONE) a structure on a tile,
## owned by the faction whose hub built it. Only command points, FOBs and depots affect
## movement: other colonies' units can't pass through them (see find_path()).
## `by_faction`: who did it, when clearing (demolishing) - defaults to the
## new owner (building or capturing). See structure_lost.
func set_structure(h: Vector2i, type: Structure.Type, owner_faction := Faction.NONE, by_faction := Faction.NONE) -> void:
	var tile := get_tile(h)
	if tile == null:
		return
	var new_owner := Faction.NONE if type == Structure.Type.NONE else owner_faction
	if tile.structure == type and tile.structure_owner == new_owner:
		return
	var old_type := tile.structure
	var old_owner := tile.structure_owner
	var by := by_faction if by_faction != Faction.NONE else new_owner
	if type != old_type:
		var buildable := Structure.get_buildable(type)
		tile.structure_health = buildable.max_health if buildable else 0
	tile.structure = type
	tile.structure_owner = new_owner
	if Structure.blocks_movement(type):
		_blocking_structures[h] = new_owner
	else:
		_blocking_structures.erase(h)
	if fog_faction != Faction.NONE and not is_fogged(h):
		_remember_owner(h)  # Seen happening.
	mark_dirty(h)
	tile_changed.emit(h)
	if old_owner != Faction.NONE and new_owner != old_owner and by != old_owner:
		structure_lost.emit(h, old_type, old_owner, by)


## Lets the map draw each faction's hub links and supply network.
func register_player(player: Player) -> void:
	players[player.id] = player
	add_foundation_anchor(player.hex)


## Whether `h` is in the territory of a colony that isn't `faction` or its
## ally: on one of that colony's structures, or on or next to its hub (the
## same territory as for interceptors and the blockers list).
func is_enemy_territory(h: Vector2i, faction: int) -> bool:
	var tile := get_tile(h)
	if tile != null and tile.structure != Structure.Type.NONE and tile.structure_owner != Faction.NONE 			and not are_allied(tile.structure_owner, faction):
		return true
	for f in players:
		if not are_allied(f, faction) and not players[f].collapsed and Hex.distance(players[f].hex, h) <= 1:
			return true
	return false


## The colony whose hub is on `h`, or null - not one whose hub was stormed
## (Player.hub_taken: it's an FOB now).
func get_player_at(h: Vector2i) -> Player:
	for faction in players:
		if players[faction].hex == h and not players[faction].hub_taken:
			return players[faction]
	return null


## Every faction's units that are out on the map (not garrisoned).
func get_units_in_world() -> Array[Unit]:
	var result: Array[Unit] = []
	for faction in players:
		for u: Unit in players[faction].units:
			if u.is_in_world():
				result.append(u)
	return result


## Units out on the map standing on `h`, from any faction (not QRF units
## inside an FOB there).
func get_units_at(h: Vector2i) -> Array[Unit]:
	var result: Array[Unit] = []
	for u in get_units_in_world():
		if u.hex == h and not u.is_inside_fob():
			result.append(u)
	return result


## Tiles that foundations visually connect to even though they aren't foundations
## themselves (e.g. the hub).
func add_foundation_anchor(h: Vector2i) -> void:
	if h not in _foundation_anchors:
		_foundation_anchors.append(h)
		mark_dirty(h)


## Whether a foundation next to `h` draws a link into it: foundations,
## bridges and anchors (see add_foundation_anchor()).
func connects_foundation(h: Vector2i) -> bool:
	var tile := get_tile(h)
	if h in _foundation_anchors:
		return true
	return tile != null and (tile.terrain == Terrain.Type.FOUNDATION or tile.terrain == Terrain.Type.BRIDGE)


# --- Queries ---------------------------------------------------------------

func has_tile(h: Vector2i) -> bool:
	return tiles.has(h)


func get_tile(h: Vector2i) -> HexTile:
	return tiles.get(h)


func is_passable(h: Vector2i) -> bool:
	var tile := get_tile(h)
	return tile != null and tile.is_passable()


func hex_to_world(h: Vector2i) -> Vector2:
	return to_global(Hex.to_pixel(h, hex_size))


func world_to_hex(world_pos: Vector2) -> Vector2i:
	return Hex.from_pixel(to_local(world_pos), hex_size)


func get_world_rect() -> Rect2:
	var rect := Rect2()
	var first := true
	for h in tiles:
		var p := hex_to_world(h)
		if first:
			rect = Rect2(p, Vector2.ZERO)
			first = false
		else:
			rect = rect.expand(p)
	return rect.grow(hex_size)


## Whether `faction`'s ground units may never stand on `h`: another colony's
## hub, FOB or Supply Depot (they go round, and work on it from next door).
func is_closed_to(h: Vector2i, faction: int) -> bool:
	var hub := get_player_at(h)
	if hub != null:
		return hub.id != faction
	var tile := get_tile(h)
	return tile != null and Fobs.is_base_type(tile.structure) and tile.structure_owner != faction


## Returns the path from `from` to `to`, NOT including `from`.
## Empty if unreachable (or if from == to).
## `faction`: whose unit is moving. Other colonies' command points, FOBs and
## hubs block it - it has to go round them. It can still end its move on a
## command point (`to`, to capture it), but never on another colony's hub or
## FOB or Supply Depot (those are demolished from next door - see is_closed_to()). It can
## always set off from where it is.
func find_path(from: Vector2i, to: Vector2i, faction := Faction.NONE) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	if from == to or not _point_ids.has(from) or not _point_ids.has(to):
		return result
	var blocked: Array[int] = []
	if faction != Faction.NONE:
		var closed := {}  # Hex -> true: other colonies' command points, FOBs and hubs.
		for h: Vector2i in _blocking_structures:
			if _blocking_structures[h] != faction:
				closed[h] = true
		for other: int in players:
			if other != faction and not players[other].hub_taken:
				closed[players[other].hex] = true
		for h: Vector2i in closed:
			if h == from or not _point_ids.has(h):
				continue
			if h == to and not is_closed_to(h, faction):
				continue  # A command point, to capture.
			var id: int = _point_ids[h]
			if not _astar.is_point_disabled(id):
				_astar.set_point_disabled(id, true)
				blocked.append(id)
	result = _find_path(from, to)
	for id in blocked:
		_astar.set_point_disabled(id, false)
	return result


func _find_path(from: Vector2i, to: Vector2i) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	# A unit can be left standing on a tile that became impassable (a bridge
	# collapsing under it): let it path off, just not back on.
	var from_id: int = _point_ids[from]
	var stranded := _astar.is_point_disabled(from_id)
	if stranded:
		_astar.set_point_disabled(from_id, false)
	var ids := _astar.get_id_path(from_id, _point_ids[to])
	if stranded:
		_astar.set_point_disabled(from_id, true)
	for i in range(1, ids.size()):
		result.append(_id_to_hex[ids[i]])
	return result


func get_path_cost(path: Array[Vector2i]) -> int:
	var cost := 0
	for h in path:
		cost += get_tile(h).get_move_cost()
	return cost


## Number of passable tiles reachable from `start` (flood fill).
func count_reachable(start: Vector2i) -> int:
	if not is_passable(start):
		return 0
	var seen := {start: true}
	var frontier: Array[Vector2i] = [start]
	while not frontier.is_empty():
		var current: Vector2i = frontier.pop_back()
		for n in Hex.neighbors(current):
			if not seen.has(n) and is_passable(n):
				seen[n] = true
				frontier.append(n)
	return seen.size()


# --- Pathfinding -----------------------------------------------------------

func _rebuild_pathfinding() -> void:
	_astar.clear()
	_point_ids.clear()
	_id_to_hex.clear()
	var next_id := 0
	for h in tiles:
		var tile: HexTile = tiles[h]
		_point_ids[h] = next_id
		_id_to_hex.append(h)
		# Point positions are in local space; all neighbours are the same
		# distance apart, so weight_scale acts as the cost of entering a tile.
		_astar.add_point(next_id, Hex.to_pixel(h, hex_size), float(tile.get_move_cost()))
		_astar.set_point_disabled(next_id, not tile.is_passable())
		next_id += 1
	for h in tiles:
		for n in Hex.neighbors(h):
			if _point_ids.has(n):
				_astar.connect_points(_point_ids[h], _point_ids[n])


# --- Drawing (see HexMapRenderer) ---------------------------------------------

## Redraws the whole map (after generating or loading it).
func redraw_all() -> void:
	renderer.redraw_all()


## Something on `h` changed: redraws the chunks holding it and its
## neighbours. `terrain` also redraws the ground there.
func mark_dirty(h: Vector2i, terrain := false) -> void:
	renderer.mark_dirty(h, terrain)


## Keeps drawing `h` as it looks now, whatever changes on it, until
## show_now(h) - so a change can appear when the player sees it happen.
func show_as_before(h: Vector2i) -> void:
	renderer.show_as_before(h)


## Draws `h` as it really is again (see show_as_before()).
func show_now(h: Vector2i) -> void:
	renderer.show_now(h)


## Draws every tile as it really is again: this turn's replays are over.
func show_all_now() -> void:
	renderer.show_all_now()


## Draws one chunk's tiles onto it (HexMapChunk._draw() calls this).
func draw_chunk(chunk: HexMapChunk) -> void:
	renderer.draw_chunk(chunk)


# --- Fog of war (see Visibility) -------------------------------------------------

## Shows the map as colony `faction` sees it: `seen` (hex -> true, see
## Visibility) is what it can see, the rest is in the fog. Redraws only what
## changed.
func set_seen(faction: int, seen: Dictionary) -> void:
	var first := fog_faction != faction
	if first and fog_faction != Faction.NONE:
		_last_seen_owner.clear()  # Someone else's view now.
	var old := _seen
	fog_faction = faction
	_seen = seen
	for h: Vector2i in seen:
		_remember_owner(h)
	if first:
		renderer.redraw_all()
		return
	for h: Vector2i in old:
		if not seen.has(h):
			renderer.mark_fog_dirty(h)
	for h: Vector2i in seen:
		if not old.has(h):
			renderer.mark_fog_dirty(h)


## Whether `h` is in the fog of war for the colony the map is shown for.
func is_fogged(h: Vector2i) -> bool:
	return fog_faction != Faction.NONE and not _seen.has(h)


## Whether the player can tell that `faction` owns what's on `h`: it's ours
## (or an ally's), or not in the fog.
func shows_owner(h: Vector2i, faction: int) -> bool:
	return fog_faction == Faction.NONE or are_allied(faction, fog_faction) or not is_fogged(h)


## Who the player sees as owning `faction`'s structure (or hub) on `h`:
## `faction` itself where shows_owner(); in the fog, whoever owned what
## stood there when the player last saw it (Faction.NONE if never seen).
func shown_owner(h: Vector2i, faction: int) -> int:
	if shows_owner(h, faction):
		return faction
	return _last_seen_owner.get(h, Faction.NONE)


## The colour to draw `faction`'s structure (or hub) on `h` in: its own,
## or in the fog its last seen owner's (see shown_owner()) -
## Visibility.NEUTRAL_COLOR if the player has never seen it.
func owner_color(h: Vector2i, faction: int) -> Color:
	var shown := shown_owner(h, faction)
	return Faction.get_color(shown) if shown != Faction.NONE else Visibility.NEUTRAL_COLOR


## Notes who owns what stands on `h` (a structure or a hub), for when it's
## back in the fog (see shown_owner()).
func _remember_owner(h: Vector2i) -> void:
	var tile := get_tile(h)
	if tile == null:
		return
	var hub := get_player_at(h)
	if hub:
		_last_seen_owner[h] = hub.id
	elif tile.structure != Structure.Type.NONE and tile.structure_owner != Faction.NONE:
		_last_seen_owner[h] = tile.structure_owner
	else:
		_last_seen_owner.erase(h)


## Whether `unit` is shown standing on `h`: our own and allies' units
## always; anyone else's only outside the fog.
func shows_unit_at(unit: Unit, h: Vector2i) -> bool:
	return unit.player == null or shows_owner(h, unit.player.id)


# --- Supply networks, for drawing ---------------------------------------------

## Which faction's supply network this tile could belong to: the owner of
## its conveyor/extractor, or the faction whose hub stands on it.
func belt_owner(h: Vector2i) -> int:
	var tile := get_tile(h)
	if tile and Structure.carries_resources(tile.structure):
		return tile.structure_owner
	var player := get_player_at(h)
	return player.id if player else Faction.NONE


## Belts only link up with the same faction's belts, extractors and hub -
## and abandoned ones (Faction.NONE) with abandoned ones and the ruin of a
## collapsed colony's hub (see is_abandoned_belt()).
func connects_belt(h: Vector2i, owner_faction: int) -> bool:
	if owner_faction == Faction.NONE:
		return is_abandoned_belt(h)
	return has_tile(h) and belt_owner(h) == owner_faction


## A collapsed colony's belt or extractor (left to nobody - see
## Player.collapse()), or its ruined hub: drawn greyed out, still linked up
## as they were.
func is_abandoned_belt(h: Vector2i) -> bool:
	var tile := get_tile(h)
	if tile == null:
		return false
	if Structure.carries_resources(tile.structure):
		return tile.structure_owner == Faction.NONE
	var player := get_player_at(h)
	return player != null and player.collapsed


## No belt links drawn on a tile (see drawn_belt_owner()).
const NO_BELT := -2


## Whose belt links the map draws on `h`: a faction's, Faction.NONE for
## abandoned ones (see is_abandoned_belt()), or NO_BELT. Belts and
## extractors always draw (linking to whatever's next to them); a hub only
## its half of its links to belts.
func drawn_belt_owner(h: Vector2i) -> int:
	var tile := get_tile(h)
	if tile == null:
		return NO_BELT
	if is_abandoned_belt(h):
		if Structure.carries_resources(tile.structure) or Hex.neighbors(h).any(func(n: Vector2i) -> bool:
				return get_tile(n) != null and Structure.carries_resources(get_tile(n).structure) and is_abandoned_belt(n)):
			return Faction.NONE
		return NO_BELT
	var owner_faction := belt_owner(h)
	if owner_faction == Faction.NONE:
		return NO_BELT
	if Structure.carries_resources(tile.structure) or has_belt_neighbour(h, owner_faction):
		return owner_faction
	return NO_BELT


func has_belt_neighbour(h: Vector2i, owner_faction: int) -> bool:
	for n in Hex.neighbors(h):
		var tile := get_tile(n)
		if tile and Structure.carries_resources(tile.structure) and tile.structure_owner == owner_faction:
			return true
	return false


func is_supply_connected(h: Vector2i, owner_faction: int) -> bool:
	return players.has(owner_faction) and players[owner_faction].is_supply_connected(h)

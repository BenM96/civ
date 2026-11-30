class_name DemolitionBuildable
extends Buildable
## Not something you build, but it works exactly like a build job: travel
## to a tile, work a turn, change the tile. Clears every man-made thing on
## the tile (foundations, extractors, conveyors) and leaves Rubble - except a
## bridge, which collapses back into the Chasm. Bridges are demolished from
## the bank so the unit isn't standing on it when it falls.
##
## An enemy hub can be demolished too, from a tile next to it: each
## demolition knocks 1 off its health (see Hub.damage()), and at 0 the
## colony is knocked out. So can an enemy FOB, the same way: it has
## FobBuildable.MAX_HEALTH (5), and at 0 it's flattened (see Player.fobs.damage()).
## A Supply Depot can't be demolished at all (Buildable.can_be_demolished),
## nor anything under it - only captured.
## Used by DemolishMission and CarpetBombMission; Infantry do this, not
## Builders.


func _init() -> void:
	id = "demolish"
	display_name = "Demolition"
	cost = {}
	build_turns = 3


## A base (a hub or an FOB) still standing on `h` after `attacker_faction`
## hit it: {"hub": true for a hub, "health": what's left, "max": its full
## health}, or {} if there's none (it was flattened, or it isn't a base).
static func get_damaged_base(map: HexMap, h: Vector2i, attacker_faction: int) -> Dictionary:
	var hub := map.get_player_at(h)
	if hub:
		return {"hub": true, "health": hub.hub_health, "max": Hub.MAX_HEALTH}
	var tile := map.get_tile(h)
	if tile == null or tile.structure != Structure.Type.FOB or tile.structure_owner == attacker_faction:
		return {}
	return {"hub": false, "health": tile.structure_health, "max": FobBuildable.MAX_HEALTH}


## Whether anything on `tile` was made by people.
static func is_man_made(tile: HexTile) -> bool:
	return tile.structure != Structure.Type.NONE \
		or tile.terrain == Terrain.Type.FOUNDATION or tile.terrain == Terrain.Type.BRIDGE


## A short description of what demolishing `tile` would destroy.
static func describe(tile: HexTile) -> String:
	var parts: PackedStringArray = []
	if tile.structure != Structure.Type.NONE:
		parts.append(Structure.get_display_name(tile.structure))
	if tile.terrain == Terrain.Type.FOUNDATION or tile.terrain == Terrain.Type.BRIDGE:
		parts.append(Terrain.get_display_name(tile.terrain))
	return " and ".join(parts)


func get_invalid_reason(map: HexMap, h: Vector2i) -> String:
	var hub := map.get_player_at(h)
	if hub:
		return "that colony is already gone" if hub.collapsed or hub.hub_health <= 0 else ""
	var tile := map.get_tile(h)
	if tile == null or not is_man_made(tile):
		return "nothing man-made to demolish"
	var buildable := Structure.get_buildable(tile.structure)
	if buildable and not buildable.can_be_demolished:
		return "%ss can't be destroyed (capture it instead)" % buildable.display_name
	return ""


## Hubs and FOBs (which other colonies' units can't walk onto) are worked on
## from next door, and so are bridges.
func works_from_adjacent(map: HexMap, h: Vector2i) -> bool:
	var tile := map.get_tile(h)
	return map.get_player_at(h) != null or (tile != null and (tile.terrain == Terrain.Type.BRIDGE \
		or tile.structure == Structure.Type.FOB))


func apply(map: HexMap, h: Vector2i, owner_faction: int) -> void:
	var hub := map.get_player_at(h)
	if hub:
		hub.damage_hub(map.players.get(owner_faction))
		return
	var tile := map.get_tile(h)
	var fob_owner: Player = map.players.get(tile.structure_owner) if tile.structure == Structure.Type.FOB else null
	if fob_owner and fob_owner.id != owner_faction:  # Our own goes in one go.
		fob_owner.fobs.damage(h, map.players.get(owner_faction))  # Flattens it at 0.
		return
	flatten(map, h, owner_faction)


## Clears every man-made thing on `h`, leaving Rubble (or the Chasm, for a
## bridge). `by_faction`: who did it.
static func flatten(map: HexMap, h: Vector2i, by_faction: int) -> void:
	var was_bridge := map.get_tile(h).terrain == Terrain.Type.BRIDGE
	# Structure first so the supply network sees the final state last.
	map.set_structure(h, Structure.Type.NONE, Faction.NONE, by_faction)
	map.set_terrain(h, Terrain.Type.CHASM if was_bridge else Terrain.Type.RUBBLE)

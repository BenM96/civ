class_name Buildable
extends RefCounted
## Something a Builder can construct on a tile (foundations, later farms, mines...).
##
## Each structure keeps ALL its data in its own file: name, cost, build time,
## where it can go, what it does when finished, and any gameplay numbers.
##
## To add a new structure: extend this class, set its data in _init(),
## override get_invalid_reason() and apply(), then add it to Registry.buildables().
## If it stands on tiles as a Structure (rather than changing the terrain,
## like foundations), also add a value to Structure.Type.

## One of every buildable, in the order the Builders' menu lists them - the
## one list of them (Player.buildables and Structure both use it).
static func create_all() -> Array[Buildable]:
	var result: Array[Buildable] = []
	for script in Registry.buildables():
		result.append(script.new())
	return result


## Short unique id used by the UI, e.g. "foundation".
var id := ""
var display_name := "Structure"
## ResourceDeposit.Type -> int. Paid when the order is given.
var cost: Dictionary = {}
## Turns the builder spends working once on the tile.
var build_turns := 1
## If true the builder works from a passable neighbouring tile instead of
## standing on the target (e.g. bridges over impassable chasms).
var build_from_adjacent := false
## The Structure.Type this places on a tile, or NONE if it changes the
## terrain instead (foundations, bridges).
var structure_type := Structure.Type.NONE
## Whether resources travel through this structure as part of a hub's
## supply network.
var carries_resources := false
## Whether other colonies' units have to go round a tile with this
## structure (see HexMap.find_path()).
var blocks_movement := false
## Health the structure has when built (HexTile.structure_health), or 0 if
## it has none (it goes in one demolition).
var max_health := 0
## Whether another colony's Infantry can capture it (see CaptureMission).
var can_be_captured := false
## Whether it can be demolished or bombed (see DemolitionBuildable). A
## Supply Depot can only be captured.
var can_be_demolished := true
## Ids of buildables that must be on the same tile first, e.g. a conveyor
## needs a "foundation". Builders build them automatically.
var requires: Array[String] = []
## If set, ordering this is a line job (see LineBuildMission): the Builder
## builds this buildable (with its requirements) on every tile from the hub
## to the target, e.g. "conveyor" for an extractor so it's connected, or the
## buildable's own id for foundations and belts. "" = a single-tile build.
var line_of := ""
## What to pick on the map when ordering it, for the Mission Briefing tooltip.
var site_name := "a tile"


## Why this can't be built at `h`, or "" if it can.
func get_invalid_reason(_map: HexMap, _h: Vector2i) -> String:
	return ""


## Why colony `faction` can't build this at `h` on top of
## get_invalid_reason() - e.g. FOBs and depots stay out of enemy territory -
## or "".
func get_faction_reason(_map: HexMap, _h: Vector2i, _faction: int) -> String:
	return ""


## Like get_invalid_reason(), but ignoring missing `requires` - i.e. could it
## go here once they're built? Used to plan lines ahead.
func get_site_reason(map: HexMap, h: Vector2i) -> String:
	return get_invalid_reason(map, h)


## Whether this is already in place at `h` for `faction` (so a line job can
## skip it).
func is_built_at(_map: HexMap, _h: Vector2i, _faction: int) -> bool:
	return false


func can_build_at(map: HexMap, h: Vector2i) -> bool:
	return get_invalid_reason(map, h) == ""


## Changes the world once construction finishes.
func apply(_map: HexMap, _h: Vector2i, _owner_faction: int) -> void:
	pass


## What building it at `h` costs `player` (most cost the same anywhere;
## foundations, belts and extractors cost more the further they are from the
## hub).
func get_cost_at(_player: Player, _h: Vector2i) -> Dictionary:
	return cost


func get_cost_text() -> String:
	return Cost.format(cost)


## The price to show on a build order now (FOBs and Supply Depots go up as
## you build them).
func get_cost_now_text(player: Player) -> String:
	return Cost.format(get_cost_at(player, player.hex))


## Whether the unit must work from a neighbouring tile rather than stand on
## `h` (e.g. the tile is, or will become, impassable).
func works_from_adjacent(_map: HexMap, _h: Vector2i) -> bool:
	return build_from_adjacent


## Draws what this puts on tile `h` of `map` onto `canvas` (the map's
## features layer - see HexMapRenderer, which calls it). Owner colours go
## through map.owner_color(), which greys them out in the fog of war.
## Default: nothing.
func draw(_canvas: CanvasItem, _map: HexMap, _h: Vector2i) -> void:
	pass

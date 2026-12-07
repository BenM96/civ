class_name ClearRubbleBuildable
extends Buildable
## Clearing rubble: a free job (one turn's work) that turns a Rubble tile -
## left wherever something was demolished or bombed - back into plain
## Regolith. A foundation can't go on rubble, so a Foundation requires this:
## any line or build order that crosses rubble clears it first, by itself
## (see LinePlan - like the foundations laid under belts). On a tile without
## rubble it counts as already done. Not offered as an order of its own.

const ID := "clear_rubble"
## What a cleared tile becomes.
const CLEARED_TERRAIN := Terrain.Type.REGOLITH


func _init() -> void:
	id = ID
	display_name = "Rubble Clearing"
	cost = {}
	build_turns = 1
	site_name = "a tile of rubble"


func get_cost_text() -> String:
	return "free"


func get_cost_now_text(_player: Player) -> String:
	return "free"


func get_invalid_reason(map: HexMap, h: Vector2i) -> String:
	var tile := map.get_tile(h)
	if tile == null or tile.terrain != Terrain.Type.RUBBLE:
		return "no rubble to clear"
	return ""


## Rubble can always be cleared.
func get_site_reason(map: HexMap, h: Vector2i) -> String:
	var tile := map.get_tile(h)
	return "" if tile != null and tile.is_passable() else "can't build on impassable ground"


## Done wherever there's no rubble.
func is_built_at(map: HexMap, h: Vector2i, _faction: int) -> bool:
	var tile := map.get_tile(h)
	return tile == null or tile.terrain != Terrain.Type.RUBBLE


func apply(map: HexMap, h: Vector2i, _owner_faction: int) -> void:
	map.set_terrain(h, CLEARED_TERRAIN)

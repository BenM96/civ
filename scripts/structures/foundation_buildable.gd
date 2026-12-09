class_name FoundationBuildable
extends Buildable
## Lays a Foundation: prepared ground that is cheap to move across (like a
## road) and that conveyor belts and extractors must be built on. It costs
## Sediment, more the further it is from the colony's hub or nearest linked
## Supply Depot (see SEDIMENT_BY_DISTANCE and Player.get_build_distance()).
## It can't go on rubble: it requires the rubble cleared first
## (ClearRubbleBuildable), which line orders do by themselves.

## [furthest distance from the hub (or a linked Supply Depot), Sediment] bands, nearest first; anything
## beyond the last band costs FAR_SEDIMENT.
const SEDIMENT_BY_DISTANCE := [[5, 1], [10, 5], [20, 10]]
const FAR_SEDIMENT := 20


func _init() -> void:
	id = "foundation"
	display_name = "Foundation"
	cost = {ResourceDeposit.Type.SEDIMENT: 1}
	build_turns = 1
	line_of = "foundation"
	requires = [ClearRubbleBuildable.ID]


## Sediment for a foundation `distance` tiles from its hub.
static func sediment_at(distance: int) -> int:
	for band: Array in SEDIMENT_BY_DISTANCE:
		if distance <= band[0]:
			return band[1]
	return FAR_SEDIMENT


func get_cost_at(player: Player, h: Vector2i) -> Dictionary:
	return {ResourceDeposit.Type.SEDIMENT: sediment_at(player.get_build_distance(h))}


func get_cost_text() -> String:
	return "1-20 Sediment, more the further from the hub or a Supply Depot"


func get_invalid_reason(map: HexMap, h: Vector2i) -> String:
	var tile := map.get_tile(h)
	if tile == null or not tile.is_passable():
		return "can't build on impassable ground"
	if tile.terrain == Terrain.Type.BRIDGE:
		return "a bridge already counts as a foundation"
	if tile.terrain == Terrain.Type.FOUNDATION:
		return "already has a foundation"
	if tile.terrain == Terrain.Type.RUBBLE:
		return "the rubble has to be cleared first"
	return ""


## Rubble is fine for planning: it gets cleared first.
func get_site_reason(map: HexMap, h: Vector2i) -> String:
	var tile := map.get_tile(h)
	if tile != null and tile.terrain == Terrain.Type.RUBBLE:
		return ""
	return get_invalid_reason(map, h)


func is_built_at(map: HexMap, h: Vector2i, _faction: int) -> bool:
	return Terrain.is_foundation(map.get_tile(h).terrain)


func apply(map: HexMap, h: Vector2i, _owner_faction: int) -> void:
	map.set_terrain(h, Terrain.Type.FOUNDATION)


## Paved strips from the tile centre towards every connected neighbour.
func draw(canvas: CanvasItem, map: HexMap, h: Vector2i) -> void:
	var s := map.hex_size
	var c := Hex.to_pixel(h, s)
	var edge := Color(0.3, 0.24, 0.22)
	var surface := Color(0.52, 0.47, 0.44)
	var stripe := Color(0.95, 0.85, 0.5, 0.8)
	var ends: Array[Vector2] = []
	for n in Hex.neighbors(h):
		if map.connects_foundation(n):
			ends.append(c + (Hex.to_pixel(n, s) - c) * 0.5)
	canvas.draw_circle(c, 0.17 * s, edge)
	for e in ends:
		canvas.draw_line(c, e, edge, 0.34 * s)
	canvas.draw_circle(c, 0.13 * s, surface)
	for e in ends:
		canvas.draw_line(c, e, surface, 0.24 * s)
	for e in ends:
		canvas.draw_dashed_line(c, e, stripe, 1.5, 0.12 * s)

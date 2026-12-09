class_name ConveyorBuildable
extends Buildable
## One tile of conveyor belt. A continuous line of belts from an extractor to
## the hub carries the extractor's output home every turn. Must be built on a
## foundation (never a bridge). Extractors are built on top of a belt. Costs
## Titanium, more the further from the hub or nearest linked Supply Depot
## (see get_cost_at()).


func _init() -> void:
	id = "conveyor"
	display_name = "Conveyor Belt"
	cost = {ResourceDeposit.Type.TITANIUM: 1}
	build_turns = 1
	structure_type = Structure.Type.CONVEYOR
	can_be_captured = true
	carries_resources = true
	requires = ["foundation"]
	line_of = "conveyor"


## Titanium for a belt: more the further from the hub (or the nearest Supply
## Depot linked to it - see Player.get_build_distance()), in the same bands as
## foundations' Sediment (see FoundationBuildable.SEDIMENT_BY_DISTANCE) -
## so far-off lines are a big investment.
func get_cost_at(player: Player, h: Vector2i) -> Dictionary:
	if player == null:
		return cost
	return {ResourceDeposit.Type.TITANIUM: FoundationBuildable.sediment_at(player.get_build_distance(h))}


func get_cost_text() -> String:
	return "1-20 Titanium, more the further from the hub or a Supply Depot"


func get_invalid_reason(map: HexMap, h: Vector2i) -> String:
	var reason := get_site_reason(map, h)
	if reason != "":
		return reason
	if not Terrain.is_foundation(map.get_tile(h).terrain):
		return "needs a foundation first"
	return ""


## Why a belt could never go at `h`, ignoring whether it has a foundation
## yet - so planners (like the AI) can find routes before laying them.
func get_site_reason(map: HexMap, h: Vector2i) -> String:
	var tile := map.get_tile(h)
	if tile == null or not tile.is_passable():
		return "can't build on impassable ground"
	if tile.terrain == Terrain.Type.BRIDGE:
		return "belts can't run over a bridge"
	if tile.structure != Structure.Type.NONE:
		return "already has a %s" % Structure.get_display_name(tile.structure)
	return ""  # Deposits too: a belt there is the base for an Extractor.


## A belt line counts as done where we already have a belt or an extractor
## (both carry resources).
func is_built_at(map: HexMap, h: Vector2i, faction: int) -> bool:
	var tile := map.get_tile(h)
	return Structure.carries_resources(tile.structure) and tile.structure_owner == faction


func apply(map: HexMap, h: Vector2i, owner_faction: int) -> void:
	map.set_structure(h, Structure.Type.CONVEYOR, owner_faction)


## Half a belt from this tile's centre to each linked neighbour; the
## neighbour draws the other half. Connected belts have rails in their
## faction's colour and chevrons pointing the way resources flow (towards
## the hub); disconnected ones are dull.
static func draw_belt_links(canvas: CanvasItem, map: HexMap, h: Vector2i, owner_faction: int) -> void:
	var s := map.hex_size
	var c := Hex.to_pixel(h, s)
	var tile := map.get_tile(h)
	var is_belt := tile.structure == Structure.Type.CONVEYOR
	var lit := map.is_supply_connected(h, owner_faction)
	var faction_color := map.owner_color(h, owner_faction)
	var frame := Color(0.16, 0.16, 0.19)
	var surface := Color(0.36, 0.4, 0.46) if lit else Color(0.33, 0.3, 0.3)
	var rail := Color(faction_color, 0.95) if lit else Color(faction_color.darkened(0.45), 0.7)
	var ends: Array[Vector2] = []
	for n in Hex.neighbors(h):
		if map.connects_belt(n, owner_faction):
			ends.append(c + (Hex.to_pixel(n, s) - c) * 0.5)
	if is_belt:
		canvas.draw_circle(c, 0.17 * s, frame)
	for e in ends:
		canvas.draw_line(c, e, frame, 0.3 * s)
	if is_belt:
		canvas.draw_circle(c, 0.12 * s, surface)
	for e in ends:
		canvas.draw_line(c, e, surface, 0.2 * s)
		var side := (e - c).orthogonal().normalized() * 0.1 * s
		canvas.draw_line(c + side, e + side, rail, 1.5)
		canvas.draw_line(c - side, e - side, rail, 1.5)
	# Flow chevrons on the segment towards the hub.
	var next_hex: Vector2i = map.players[owner_faction].get_network_parent(h) if lit else h
	if lit and next_hex != h:
		var target := c + (Hex.to_pixel(next_hex, s) - c) * 0.5
		var dir := (target - c).normalized()
		var perp := dir.orthogonal()
		for t in [0.3, 0.75]:
			var tip := c.lerp(target, t) + dir * 0.05 * s
			canvas.draw_polyline(PackedVector2Array([
				tip - dir * 0.08 * s + perp * 0.07 * s, tip, tip - dir * 0.08 * s - perp * 0.07 * s,
			]), faction_color.lightened(0.6), 2.0)

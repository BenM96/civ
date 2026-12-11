class_name CommandPointBuildable
extends Buildable
## A command post built on a control point (see HexMap.control_points). A
## colony (or team) with command points on a majority of the map's control
## points (needed_to_win()), each one linked to its hub by conveyor belts,
## wins (see TurnManager).
##
## Built like an extractor: on top of one of our conveyor belts, which it
## replaces (and still carries resources like one). Ordering one also lays
## the foundations and belts from the hub to it (line_of = "conveyor",
## requires "conveyor"). Other colonies' Infantry can capture or demolish it.

const ID := "command_point"
## What it costs of each of Titanium and Sediment (Gold is only for units).
const COST_EACH := 10


## How many of the map's `control_points` a colony (or team) must hold to
## win: a majority - more than half (2 of 2, 2 of 3, 3 of 4...).
static func needed_to_win(control_points: int) -> int:
	return int(control_points / 2.0) + 1


func _init() -> void:
	id = ID
	display_name = "Command Point"
	cost = {
		ResourceDeposit.Type.TITANIUM: COST_EACH,
		ResourceDeposit.Type.SEDIMENT: COST_EACH,
	}
	build_turns = 1
	structure_type = Structure.Type.COMMAND_POINT
	blocks_movement = true
	can_be_captured = true
	carries_resources = true
	requires = ["conveyor"]
	line_of = "conveyor"
	site_name = "a control point"


func get_invalid_reason(map: HexMap, h: Vector2i) -> String:
	var reason := get_site_reason(map, h)
	if reason != "":
		return reason
	if map.get_tile(h).structure != Structure.Type.CONVEYOR:
		return "needs a conveyor belt first"
	return ""


## Why a command point could never go at `h`, ignoring whether it has its
## foundation and belt yet.
func get_site_reason(map: HexMap, h: Vector2i) -> String:
	var tile := map.get_tile(h)
	if tile == null or not tile.control_point:
		return "must be built on a control point"
	if not tile.is_passable():
		return "can't build on impassable ground"
	if tile.structure != Structure.Type.NONE and tile.structure != Structure.Type.CONVEYOR:
		return "already has a %s" % Structure.get_display_name(tile.structure)
	return ""


func is_built_at(map: HexMap, h: Vector2i, faction: int) -> bool:
	var tile := map.get_tile(h)
	return tile.structure == Structure.Type.COMMAND_POINT and tile.structure_owner == faction


func apply(map: HexMap, h: Vector2i, owner_faction: int) -> void:
	map.set_structure(h, Structure.Type.COMMAND_POINT, owner_faction)


## A command point: a squat bunker with an antenna and a flag in its
## owner's colour, plus a status light - green when linked to its hub by
## belts (it counts towards victory), red when it isn't.
func draw(canvas: CanvasItem, map: HexMap, h: Vector2i) -> void:
	var s := map.hex_size
	var c := Hex.to_pixel(h, s)
	var tile := map.get_tile(h)
	var colour := map.owner_color(h, tile.structure_owner)
	var dark := Color(0.2, 0.21, 0.25)
	var ring := Hex.corners(c, s * 0.8)
	ring.append(ring[0])
	canvas.draw_polyline(ring, Color(0.15, 0.1, 0.05, 0.6), 5.0, true)
	canvas.draw_polyline(ring, colour, 2.5, true)
	# Bunker.
	var bunker := PackedVector2Array([
		c + Vector2(-0.36, 0.3) * s, c + Vector2(-0.26, 0.02) * s,
		c + Vector2(0.26, 0.02) * s, c + Vector2(0.36, 0.3) * s])
	canvas.draw_colored_polygon(bunker, Color(0.62, 0.64, 0.68))
	bunker.append(bunker[0])
	canvas.draw_polyline(bunker, dark, 2.0, true)
	canvas.draw_rect(Rect2(c + Vector2(-0.16, 0.1) * s, Vector2(0.32, 0.07) * s), dark)
	draw_flag(canvas, c, s, colour, Color(0.85, 0.85, 0.88))
	var light := Color(0.35, 1.0, 0.4) if map.is_supply_connected(h, tile.structure_owner) else Color(1.0, 0.3, 0.25)
	canvas.draw_circle(c + Vector2(-0.22, -0.05) * s, 0.08 * s, dark)
	canvas.draw_circle(c + Vector2(-0.22, -0.05) * s, 0.055 * s, light)


## An unclaimed control point: a gold ring round the tile and a white
## marker flag.
static func draw_control_point(canvas: CanvasItem, map: HexMap, h: Vector2i) -> void:
	var s := map.hex_size
	var c := Hex.to_pixel(h, s)
	var gold := Color(1.0, 0.82, 0.3)
	var ring := Hex.corners(c, s * 0.8)
	ring.append(ring[0])
	canvas.draw_polyline(ring, Color(0.15, 0.1, 0.05, 0.6), 5.0, true)
	canvas.draw_polyline(ring, gold, 2.5, true)
	draw_flag(canvas, c, s, Color(0.95, 0.95, 0.9), gold)


## A flagpole rising from the middle of the tile with a pennant.
static func draw_flag(canvas: CanvasItem, c: Vector2, s: float, flag_color: Color, pole_color: Color) -> void:
	var foot := c + Vector2(0.06, 0.05) * s
	var top := c + Vector2(0.06, -0.55) * s
	canvas.draw_line(foot, top, Color(0.1, 0.08, 0.06), 3.5)
	canvas.draw_line(foot, top, pole_color, 1.8)
	var pennant := PackedVector2Array([top, top + Vector2(0.34, 0.1) * s, top + Vector2(0, 0.22) * s])
	canvas.draw_colored_polygon(pennant, flag_color)
	pennant.append(pennant[0])
	canvas.draw_polyline(pennant, Color(0.1, 0.08, 0.06), 1.5, true)

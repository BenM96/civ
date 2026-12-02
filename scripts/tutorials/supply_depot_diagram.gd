class_name SupplyDepotDiagram
extends Control
## The Supply Depots tip's picture (see SupplyDepotTip): two belt lines
## running out from a hub, laid a tile at a time with each tile's price
## popping up over it and a running total at the end. The top line has no
## depot, so prices climb with distance from the hub; the bottom one has a
## depot part way out, where prices drop back to 1. Then it shows how much
## the depot saved, and starts again.
##
## Prices come from FoundationBuildable.sediment_at(), so the picture
## follows the game's real price bands.

## Tiles in each line, not counting the hub.
const TILES := 14
## How far out the depot is (in tiles from the hub) on the bottom line.
const DEPOT_AT := 8
## Seconds between tiles being laid.
const STEP := 0.32
## Seconds the finished picture holds before starting again.
const HOLD := 3.0
const TILE_RADIUS := 13.0
const TILE_GAP := 29.0
const LEFT := 34.0
const ROW_Y: Array[float] = [52.0, 160.0]
const TEXT_COLOR := Color(0.9, 0.9, 0.9)
const NOTE_COLOR := Color(0.7, 0.7, 0.7)
const GROUND_COLOR := Color(0.25, 0.16, 0.13)
const BELT_COLOR := Color(0.45, 0.42, 0.4)
const HUB_COLOR := Color(0.55, 0.85, 1.0)
const DEPOT_COLOR := Color(0.95, 0.75, 0.3)
const SAVING_COLOR := Color(0.5, 0.95, 0.5)

## Seconds since the animation (re)started.
var _time := 0.0


func _init() -> void:
	custom_minimum_size = Vector2(LEFT + TILE_GAP * (TILES + 1) + 90.0, 226.0)


func _process(delta: float) -> void:
	_time += delta
	if _time > STEP * (TILES + 1) + HOLD:
		_time = 0.0
	queue_redraw()


## How many tiles of each line are laid so far.
func _laid() -> int:
	return clampi(int(_time / STEP), 0, TILES)


## The price of the tile `distance` from the hub on line `row` (1: with the depot).
static func price(row: int, distance: int) -> int:
	var from := distance
	if row == 1 and distance > DEPOT_AT:
		from = distance - DEPOT_AT
	return FoundationBuildable.sediment_at(from)


static func total(row: int, tiles: int) -> int:
	var sum := 0
	for d in range(1, tiles + 1):
		sum += price(row, d)
	return sum


func _draw() -> void:
	var font := get_theme_default_font()
	var laid := _laid()
	_text(font, Vector2(0, 14), "Without a depot", 14, TEXT_COLOR)
	_text(font, Vector2(0, ROW_Y[1] - 38), "With a depot %d tiles out" % DEPOT_AT, 14, TEXT_COLOR)
	for row in 2:
		var y: float = ROW_Y[row]
		# The hub.
		_hex(Vector2(LEFT - 14, y), TILE_RADIUS + 4, HUB_COLOR.darkened(0.55), HUB_COLOR)
		_text(font, Vector2(LEFT - 26, y + 34), "Hub", 12, HUB_COLOR)
		for d in range(1, TILES + 1):
			var c := Vector2(LEFT + TILE_GAP * d, y)
			if d > laid:
				_hex(c, TILE_RADIUS, GROUND_COLOR.darkened(0.3), GROUND_COLOR)
				continue
			_hex(c, TILE_RADIUS, BELT_COLOR.darkened(0.4), BELT_COLOR)
			draw_line(c - Vector2(TILE_RADIUS * 0.7, 0), c + Vector2(TILE_RADIUS * 0.7, 0), BELT_COLOR.lightened(0.3), 3.0)
			if row == 1 and d == DEPOT_AT:
				draw_rect(Rect2(c - Vector2(7, 7), Vector2(14, 14)), DEPOT_COLOR)
				draw_circle(c, 3.0, SAVING_COLOR)
				_text(font, c + Vector2(-18, 34), "Depot", 12, DEPOT_COLOR)
			# The price pops up as the tile is laid.
			var cost := price(row, d)
			var age := _time - d * STEP
			var lift := clampf(age / 0.2, 0.0, 1.0)
			_text(font, c + Vector2(-6 if cost < 10 else -9, -18 - 4 * lift), str(cost), 13, _band_color(cost))
		# The builder, at the end of the line so far.
		if laid < TILES:
			draw_circle(Vector2(LEFT + TILE_GAP * (laid + 1), y), 5.0, Color(1, 1, 1, 0.9))
		# The running total.
		var right := LEFT + TILE_GAP * (TILES + 1) + 4
		_text(font, Vector2(right, y - 4), "Total", 12, NOTE_COLOR)
		_text(font, Vector2(right, y + 14), str(total(row, laid)), 18, TEXT_COLOR)
	if laid == TILES:
		var saved := total(0, TILES) - total(1, TILES)
		_text(font, Vector2(LEFT + TILE_GAP * (TILES + 1) + 4, ROW_Y[1] + 36), "Saves %d" % saved, 14, SAVING_COLOR)
	_text(font, Vector2(0, 222), "Price of each foundation (Sediment) and belt (Titanium) on the line", 12, NOTE_COLOR)


static func _band_color(cost: int) -> Color:
	if cost <= 1:
		return SAVING_COLOR
	if cost <= 3:
		return Color(1.0, 0.9, 0.4)
	if cost <= 10:
		return Color(1.0, 0.6, 0.3)
	return Color(1.0, 0.35, 0.3)


func _hex(c: Vector2, r: float, fill: Color, edge: Color) -> void:
	var points := PackedVector2Array()
	for i in 6:
		var a := deg_to_rad(60.0 * i - 30.0)
		points.append(c + Vector2(cos(a), sin(a)) * r)
	draw_colored_polygon(points, fill)
	points.append(points[0])
	draw_polyline(points, edge, 1.5)


func _text(font: Font, pos: Vector2, text: String, size: int, color: Color) -> void:
	draw_string(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)

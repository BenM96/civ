class_name HexOverlay
extends Node2D
## Draws transient highlights on top of the map: hovered tile, mission path
## previews, markers for where units in the field are heading, and range
## outlines while placing an FOB or Supply Depot (see set_ranges()), and
## the price bands of things priced by distance (see set_price_bands()).

var map: HexMap

var _hover := Vector2i.ZERO
var _has_hover := false
var _preview_path: Array[Vector2i] = []
var _preview_valid := true
var _preview_label := ""
var _markers: Array[Vector2i] = []
## See set_carers().
var _carers: Dictionary = {}
## Range outlines (see set_ranges()): [{"radius", "label", "color",
## "edges": PackedVector2Array (pairs of points, map-local), "top": Vector2}].
var _ranges: Array[Dictionary] = []
var _ranges_center := Vector2i.ZERO
## Price band outlines (see set_price_bands()), drawn like _ranges.
var _bands: Array[Dictionary] = []
## What _bands were made for, so they're only remade when that changes.
var _bands_key := ""
## Each tile's price while the bands show: hex -> [price, colour] (see
## set_price_bands()), drawn small at the bottom of the tile.
var _prices: Dictionary = {}


func set_hover(h: Vector2i, has_hover: bool) -> void:
	_hover = h
	_has_hover = has_hover
	queue_redraw()


## `path` should include the starting hex as its first element.
func set_preview(path: Array[Vector2i], valid: bool, label: String) -> void:
	_preview_path = path
	_preview_valid = valid
	_preview_label = label
	queue_redraw()


func clear_preview() -> void:
	_preview_path = []
	_preview_label = ""
	queue_redraw()


## Outlines every tile within each ring's radius of `center`, with the
## ring's label above its top edge: `rings` is [[radius, label, colour]...].
## E.g. an FOB's QRF range while one is being placed. Pass [] to clear.
func set_ranges(center: Vector2i, rings: Array) -> void:
	if rings.is_empty():
		if not _ranges.is_empty():
			_ranges.clear()
			queue_redraw()
		return
	if center == _ranges_center and _ranges.size() == rings.size() \
			and _ranges.map(func(r: Dictionary) -> String: return r["label"]) == rings.map(func(r: Array) -> String: return r[1]):
		return  # Already showing these.
	_ranges_center = center
	_ranges.clear()
	for ring: Array in rings:
		_ranges.append(_make_range(center, ring[0], ring[1], ring[2]))
	queue_redraw()


## The outline of the tiles (on the map) within `radius` of `center`: the
## edges between a tile inside and one outside.
func _make_range(center: Vector2i, radius: int, label: String, color: Color) -> Dictionary:
	var size := map.hex_size
	var edges := PackedVector2Array()
	var top := Vector2(0, INF)
	for h in Hex.within(center, radius):
		if Hex.distance(h, center) != radius or not map.has_tile(h):
			continue
		var c := Hex.to_pixel(h, size)
		var corners := Hex.corners(c, size)
		for n in Hex.neighbors(h):
			if Hex.distance(n, center) <= radius:
				continue
			# The two corners of h nearest the middle of the edge it shares with n.
			var mid := (c + Hex.to_pixel(n, size)) / 2.0
			var sorted := Array(corners)
			sorted.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.distance_to(mid) < b.distance_to(mid))
			edges.append(sorted[0])
			edges.append(sorted[1])
			if sorted[0].y < top.y:
				top = sorted[0]
	if top.y == INF:
		top = Hex.to_pixel(center, size)
	return {"radius": radius, "label": label, "color": color, "edges": edges,
		"top": Vector2(Hex.to_pixel(center, size).x, top.y)}


## Outlines the price bands of things priced by distance (see
## FoundationBuildable.SEDIMENT_BY_DISTANCE): for each band [distance,
## label, colour], every tile within `distance` of the nearest of
## `sources` (the hub and its linked Supply Depots) - one merged outline,
## not a ring round each source, labelled above each separate area - and
## each tile's own price, small at the bottom of it, in its band's colour
## (beyond the last band, FoundationBuildable.FAR_SEDIMENT in white). `key`
## names what they're for; they're only remade when it changes. Pass "" and
## [] to clear.
func set_price_bands(key: String, sources: Array[Vector2i], bands: Array) -> void:
	if key == _bands_key:
		return
	_bands_key = key
	_bands.clear()
	_prices.clear()
	if not bands.is_empty() and not sources.is_empty():
		var distance := {}
		for h: Vector2i in map.tiles:
			var best := Hex.distance(h, sources[0])
			for s in sources:
				best = mini(best, Hex.distance(h, s))
			distance[h] = best
		for band: Array in bands:
			_bands.append_array(_make_regions(distance, band[0], band[1], band[2]))
		for h: Vector2i in distance:
			var color := Color.WHITE
			for band: Array in bands:
				if distance[h] <= band[0]:
					color = band[2]
					break
			_prices[h] = [FoundationBuildable.sediment_at(distance[h]), color]
	queue_redraw()


## The outlines of the areas of tiles whose `distance` is at most `radius`:
## for each separate area, the edges between a tile in it and one outside
## (not the map's edge), labelled above its top.
func _make_regions(distance: Dictionary, radius: int, label: String, color: Color) -> Array[Dictionary]:
	var size := map.hex_size
	var result: Array[Dictionary] = []
	var seen := {}
	for start: Vector2i in distance:
		if seen.has(start) or distance[start] > radius:
			continue
		var edges := PackedVector2Array()
		var top := Vector2(0, INF)
		seen[start] = true
		var todo: Array[Vector2i] = [start]
		while not todo.is_empty():
			var h: Vector2i = todo.pop_back()
			var c := Hex.to_pixel(h, size)
			for n in Hex.neighbors(h):
				if not distance.has(n):
					continue  # The map's edge.
				if distance[n] <= radius:
					if not seen.has(n):
						seen[n] = true
						todo.append(n)
					continue
				# The two corners of h nearest the middle of the edge it shares with n.
				var mid := (c + Hex.to_pixel(n, size)) / 2.0
				var sorted := Array(Hex.corners(c, size))
				sorted.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.distance_to(mid) < b.distance_to(mid))
				edges.append(sorted[0])
				edges.append(sorted[1])
				if sorted[0].y < top.y:
					top = sorted[0]
		if not edges.is_empty():
			result.append({"radius": radius, "label": label, "color": color, "edges": edges, "top": top})
	return result

func set_markers(markers: Array[Vector2i]) -> void:
	_markers = markers
	queue_redraw()


## Our bases with Builders inside on Medic or Mechanic duty: hex ->
## [medics, mechanics]. Each base gets a row of badges along its bottom left
## - a red cross per Medic, a wrench per Mechanic.
func set_carers(carers: Dictionary) -> void:
	if carers == _carers:
		return
	_carers = carers
	queue_redraw()


## A row of `medics` red crosses then `mechanics` wrenches along the bottom
## left of the base at `h`, left to right - no backing disc, just a dark
## outline so they show on any ground.
func _draw_carers(h: Vector2i, medics: int, mechanics: int) -> void:
	var size := map.hex_size
	var r := size * 0.15
	var count := medics + mechanics
	var step := r * 2.2
	var start := to_local(map.hex_to_world(h)) + Vector2(-size * 0.55, size * 0.52)
	var outline := Color(0.05, 0.05, 0.05, 0.85)
	for i in count:
		var p := start + Vector2(step * i, 0)
		if i < medics:
			var arm := r * 0.9
			var w := r * 0.6
			for pass_ in 2:  # The outline, then the cross.
				var grow := 1.5 if pass_ == 0 else 0.0
				var c := outline if pass_ == 0 else Color(0.9, 0.12, 0.12)
				draw_rect(Rect2(p - Vector2(arm + grow, w / 2.0 + grow), Vector2((arm + grow) * 2.0, w + grow * 2.0)), c)
				draw_rect(Rect2(p - Vector2(w / 2.0 + grow, arm + grow), Vector2(w + grow * 2.0, (arm + grow) * 2.0)), c)
		else:
			# A wrench: a handle on the diagonal, an open jaw at the top right.
			var dir := Vector2(1, -1).normalized()
			for pass_ in 2:
				var grow := 1.5 if pass_ == 0 else 0.0
				var metal := outline if pass_ == 0 else Color(0.82, 0.85, 0.9)
				draw_line(p - dir * r * 0.95, p + dir * r * 0.35, metal, r * 0.42 + grow * 2.0)
				draw_arc(p + dir * r * 0.6, r * 0.42, dir.angle() + PI * 0.75, dir.angle() + PI * 2.25, 12, metal, r * 0.32 + grow * 2.0)


func _draw() -> void:
	if map == null:
		return
	var size := map.hex_size

	for r in _ranges + _bands:
		var color: Color = r["color"]
		var edges: PackedVector2Array = r["edges"]
		var points := PackedVector2Array()
		for p in edges:
			points.append(to_local(map.to_global(p)))
		if not points.is_empty():
			draw_multiline(points, Color(0, 0, 0, 0.5), 5.0, true)
			draw_multiline(points, color, 2.5, true)
		_draw_label(to_local(map.to_global(r["top"])) + Vector2(0, -6), r["label"], color)

	if not _prices.is_empty():
		_draw_prices()

	for m in _markers:
		_draw_hex_outline(m, size * 0.85, Color(1.0, 0.9, 0.3, 0.8), 2.0)

	for h: Vector2i in _carers:
		_draw_carers(h, _carers[h][0], _carers[h][1])

	if _preview_path.size() > 0:
		var color := Color(0.4, 1.0, 0.5) if _preview_valid else Color(1.0, 0.35, 0.3)
		var target: Vector2i = _preview_path[-1]
		draw_colored_polygon(Hex.corners(map.to_local(map.hex_to_world(target)), size),
			Color(color, 0.25))
		var points := PackedVector2Array()
		for h in _preview_path:
			points.append(to_local(map.hex_to_world(h)))
		if points.size() > 1:
			draw_polyline(points, Color(color, 0.9), 3.0, true)
			for i in range(1, points.size()):
				draw_circle(points[i], 4.0, color)
		if _preview_label != "":
			_draw_label(to_local(map.hex_to_world(target)) + Vector2(0, -size * 1.1), _preview_label)

	if _has_hover:
		_draw_hex_outline(_hover, size, Color(1, 1, 1, 0.9), 2.0)


func _draw_hex_outline(h: Vector2i, radius: float, color: Color, line_width: float) -> void:
	var points := Hex.corners(to_local(map.hex_to_world(h)), radius)
	points.append(points[0])
	draw_polyline(points, color, line_width, true)


## Each tile's price (see _prices): a small number at the bottom middle.
func _draw_prices() -> void:
	var font := ThemeDB.fallback_font
	var size := map.hex_size
	var font_size := maxi(8, roundi(size * 0.3))
	for h: Vector2i in _prices:
		var text := str(_prices[h][0])
		var text_size := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
		var bottom := to_local(map.hex_to_world(h)) + Vector2(-text_size.x / 2.0, size * 0.78)
		draw_string_outline(font, bottom, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 3, Color(0, 0, 0, 0.85))
		draw_string(font, bottom, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, _prices[h][1])


func _draw_label(pos: Vector2, text: String, color := Color.WHITE) -> void:
	var font := ThemeDB.fallback_font
	var font_size := 16
	var text_size := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
	var origin := pos - Vector2(text_size.x / 2.0, 0)
	draw_string_outline(font, origin, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 4, Color.BLACK)
	draw_string(font, origin, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)

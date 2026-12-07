class_name HexOverlay
extends Node2D
## Draws transient highlights on top of the map: hovered tile, mission path
## previews, markers for where units in the field are heading, and range
## outlines while placing an FOB or Supply Depot (see set_ranges()).

var map: HexMap

var _hover := Vector2i.ZERO
var _has_hover := false
var _preview_path: Array[Vector2i] = []
var _preview_valid := true
var _preview_label := ""
var _markers: Array[Vector2i] = []
## Range outlines (see set_ranges()): [{"radius", "label", "color",
## "edges": PackedVector2Array (pairs of points, map-local), "top": Vector2}].
var _ranges: Array[Dictionary] = []
var _ranges_center := Vector2i.ZERO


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


func set_markers(markers: Array[Vector2i]) -> void:
	_markers = markers
	queue_redraw()


func _draw() -> void:
	if map == null:
		return
	var size := map.hex_size

	for r in _ranges:
		var color: Color = r["color"]
		var edges: PackedVector2Array = r["edges"]
		var points := PackedVector2Array()
		for p in edges:
			points.append(to_local(map.to_global(p)))
		if not points.is_empty():
			draw_multiline(points, Color(0, 0, 0, 0.5), 5.0, true)
			draw_multiline(points, color, 2.5, true)
		_draw_label(to_local(map.to_global(r["top"])) + Vector2(0, -6), r["label"], color)

	for m in _markers:
		_draw_hex_outline(m, size * 0.85, Color(1.0, 0.9, 0.3, 0.8), 2.0)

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


func _draw_label(pos: Vector2, text: String, color := Color.WHITE) -> void:
	var font := ThemeDB.fallback_font
	var font_size := 16
	var text_size := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
	var origin := pos - Vector2(text_size.x / 2.0, 0)
	draw_string_outline(font, origin, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 4, Color.BLACK)
	draw_string(font, origin, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)

class_name UnitIcons
extends RefCounted
## How units are drawn, shared by the map (Unit._draw()) and the battle
## replay (BattleView): a unit type's icon (its shape from UnitTypeInfo, in
## its body colour, ringed in its owner's colour, with its short name on it)
## and an aircraft's top-down outline.

## Draws a unit icon on `canvas`: its type's shape (see shape_points()) in
## `body` colour, with a ring of the owner's colour and `label` on it.
## Shared with the battle replay (BattleView).
static func draw_icon(canvas: CanvasItem, type: Unit.UnitType, c: Vector2, r: float,
		faction_color: Color, body: Color, label: String, alpha := 1.0) -> void:
	var ring := faction_color
	ring.a *= alpha
	var gap := Color(0, 0, 0, 0.8 * alpha)
	var fill := body
	fill.a *= alpha
	if type == Unit.UnitType.CIVILIAN:
		canvas.draw_circle(c, r + r * 0.27, ring)
		canvas.draw_circle(c, r + r * 0.12, gap)
		canvas.draw_circle(c, r, fill)
	else:
		canvas.draw_colored_polygon(shape_points(type, c, r + r * 0.3), ring)
		canvas.draw_colored_polygon(shape_points(type, c, r + r * 0.14), gap)
		canvas.draw_colored_polygon(shape_points(type, c, r), fill)
	# Label shrinks to fit (e.g. "APC"), and sits a little low in a triangle.
	var font := ThemeDB.fallback_font
	var font_size := maxi(6, roundi(r * 1.15))
	var max_width := r * (1.3 if type == Unit.UnitType.AIR else 1.75)
	while font_size > 6 and font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x > max_width:
		font_size -= 1
	var text_width := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var baseline := (font.get_ascent(font_size) - font.get_descent(font_size)) / 2.0
	var drop := r * 0.25 if type == Unit.UnitType.AIR else 0.0
	canvas.draw_string(font, c + Vector2(-text_width / 2.0, baseline + drop), label,
		HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color(0.1, 0.1, 0.1, alpha))


## Top-down outlines of each aircraft (see `silhouette`), nose up, in units
## of about half the wingspan: [nose y, right-hand outline from nose to tail,
## tail y]. The left half is the mirror image.
const SILHOUETTES := {
	"helicopter": [-0.62, [Vector2(0.12, -0.58), Vector2(0.2, -0.4), Vector2(0.22, -0.1),
		Vector2(0.17, 0.12), Vector2(0.06, 0.25), Vector2(0.04, 0.78), Vector2(0.18, 0.76),
		Vector2(0.2, 0.84), Vector2(0.18, 0.92), Vector2(0.04, 0.9)], 0.95],
	"spitfire": [-1.0, [Vector2(0.07, -0.97), Vector2(0.1, -0.8), Vector2(0.11, -0.42),
		Vector2(0.45, -0.4), Vector2(0.75, -0.34), Vector2(0.93, -0.25), Vector2(1.0, -0.15),
		Vector2(0.96, -0.07), Vector2(0.78, -0.01), Vector2(0.45, 0.03), Vector2(0.11, 0.06),
		Vector2(0.08, 0.58), Vector2(0.3, 0.62), Vector2(0.38, 0.69), Vector2(0.34, 0.78),
		Vector2(0.07, 0.8)], 0.95],
	"eurofighter": [-1.0, [Vector2(0.05, -0.82), Vector2(0.09, -0.6), Vector2(0.3, -0.5),
		Vector2(0.3, -0.45), Vector2(0.1, -0.43), Vector2(0.12, -0.15), Vector2(0.78, 0.55),
		Vector2(0.78, 0.66), Vector2(0.15, 0.66), Vector2(0.13, 0.88), Vector2(0.03, 0.88)], 0.84],
	"lancaster": [-0.95, [Vector2(0.07, -0.9), Vector2(0.09, -0.72), Vector2(0.1, -0.42),
		Vector2(0.2, -0.42), Vector2(0.21, -0.58), Vector2(0.28, -0.58), Vector2(0.29, -0.41),
		Vector2(0.43, -0.4), Vector2(0.44, -0.55), Vector2(0.51, -0.55), Vector2(0.52, -0.39),
		Vector2(1.0, -0.33), Vector2(1.0, -0.24), Vector2(0.1, -0.14), Vector2(0.07, 0.6),
		Vector2(0.34, 0.62), Vector2(0.34, 0.54), Vector2(0.42, 0.54), Vector2(0.42, 0.8),
		Vector2(0.34, 0.8), Vector2(0.34, 0.74), Vector2(0.05, 0.74)], 0.82],
}


## Draws an aircraft on `canvas`: its top-down outline (see SILHOUETTES) in
## `body` colour, edged in the owner's colour, centred on `c`, about `r`
## (an icon's radius) across each wing, its nose pointing `heading` radians
## clockwise from straight up. Shared with the battle replay (BattleView).
static func draw_aircraft(canvas: CanvasItem, kind: String, c: Vector2, r: float,
		faction_color: Color, body: Color, heading := 0.0, alpha := 1.0) -> void:
	var size := r * 1.5
	var outline := aircraft_points(kind, c, size, heading)
	var closed := outline.duplicate()
	closed.append(outline[0])
	var edge := maxf(1.5, r * 0.2)
	canvas.draw_polyline(closed, Color(0, 0, 0, 0.7 * alpha), edge + 2.0, true)
	var ring := faction_color
	ring.a *= alpha
	canvas.draw_polyline(closed, ring, edge, true)
	var fill := body
	fill.a *= alpha
	canvas.draw_colored_polygon(outline, fill)
	if kind == "helicopter":
		# Main rotor: two blades across a faint disc.
		var hub := c + Vector2(0, -0.15 * size).rotated(heading)
		var disc := ring
		disc.a *= 0.35
		canvas.draw_arc(hub, size * 0.95, 0.0, TAU, 24, disc, maxf(1.0, r * 0.08), true)
		# Blades along and across the body, so they don't read as a cross-out.
		var blade := Color(0.2, 0.2, 0.22, 0.75 * alpha)
		for angle in [0.0, PI / 2.0]:
			var tip := Vector2(0, -size * 0.9).rotated(heading + angle)
			canvas.draw_line(hub - tip, hub + tip, blade, maxf(1.0, r * 0.09), true)
		canvas.draw_circle(hub, maxf(1.5, r * 0.12), blade)


## The outline of aircraft `kind` (see SILHOUETTES) around `c`, `size`
## pixels per unit, turned `heading` radians.
static func aircraft_points(kind: String, c: Vector2, size: float, heading := 0.0) -> PackedVector2Array:
	var data: Array = SILHOUETTES.get(kind, SILHOUETTES["spitfire"])
	var half: Array = data[1]
	var local: Array[Vector2] = [Vector2(0, data[0])]
	local.append_array(half)
	local.append(Vector2(0, data[2]))
	for i in range(half.size() - 1, -1, -1):
		local.append(Vector2(-half[i].x, half[i].y))
	var points := PackedVector2Array()
	for p in local:
		points.append(c + (p * size).rotated(heading))
	return points


## The outline of a unit type's icon around `c`, sized to look about as big
## as a circle of radius `r`: a pentagon (infantry), square (armour) or
## triangle (air). Civilians are round - this gives a 20-sided polygon.
static func shape_points(type: Unit.UnitType, c: Vector2, r: float) -> PackedVector2Array:
	return UnitTypeInfo.of(type).icon_points(c, r)

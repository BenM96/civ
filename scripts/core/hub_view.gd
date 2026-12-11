class_name HubView
extends Node2D
## Draws a colony's hub on the map (a child of its Player, which stands on
## the hub's tile, added before any unit so it draws under them): the
## landing pad edged in the colony's colour, linked geodesic domes, the
## badge counting the units at home and, once damaged, a health bar. In the
## fog of war a rival's hub shows, but not whose it is or who's home.
## Player.redraw_hub() asks for a redraw.

var player: Player


func _init(p_player: Player) -> void:
	player = p_player


## One geodesic glass dome of the hub, standing on `base` (its rim's centre):
## seen from the front, rings of panel joints joined into triangles.
static func _draw_hub_dome(canvas: CanvasItem, base: Vector2, r: float) -> void:
	var dome := PackedVector2Array()
	for i in 17:
		var a := PI + PI * i / 16.0
		dome.append(Vector2(cos(a), sin(a)) * r + base)
	canvas.draw_colored_polygon(dome, Color(0.72, 0.88, 0.98, 0.95))
	# Rings of joints, rim first, each with one fewer joint; the apex last.
	const RINGS := 3
	var rings: Array[PackedVector2Array] = []
	for k in RINGS:
		var lat := PI / 2.0 * k / RINGS
		var ring := PackedVector2Array()
		var n := 6 - k
		for j in n + 1:
			var lon := PI * j / n
			ring.append(base + Vector2(r * cos(lat) * cos(lon), -r * sin(lat)))
		rings.append(ring)
	var apex := base + Vector2(0, -r)
	var frame := Color(0.35, 0.5, 0.62, 0.9)
	for k in RINGS:
		var ring := rings[k]
		if k > 0:
			canvas.draw_polyline(ring, frame, 1.0, true)
		var above := rings[k + 1] if k + 1 < RINGS else PackedVector2Array([apex])
		# Triangles: each joint to the nearest one or two in the ring above.
		for j in ring.size():
			var t := float(j) / (ring.size() - 1)
			var m := t * (above.size() - 1)
			canvas.draw_line(ring[j], above[floori(m)], frame, 1.0, true)
			if ceili(m) != floori(m):
				canvas.draw_line(ring[j], above[ceili(m)], frame, 1.0, true)
	canvas.draw_polyline(dome, Color(0.25, 0.4, 0.55), 2.0, true)
	canvas.draw_arc(base, r * 0.65, PI * 1.12, PI * 1.38, 6, Color(1, 1, 1, 0.75), 2.0)


## The hub itself - landing pad edged in `colour` and its domes - centred at
## `c` for a hex of size `size` (no badge or health bar): on the map, or in
## a replay (StrikeView).
static func draw_shape(canvas: CanvasItem, c: Vector2, size: float, colour: Color) -> void:
	var outer := Hex.corners(c, size * 0.82)
	# Landing pad.
	canvas.draw_colored_polygon(outer, Color(0.32, 0.34, 0.38))
	var outline := outer.duplicate()
	outline.append(outer[0])
	canvas.draw_polyline(outline, colour, 3.0, true)
	# Linked geodesic biome domes, like a chain of bubbles: a big one with
	# the antenna and door, then a medium and a small one drawn in front.
	var base_y := size * 0.34
	var big := [c + Vector2(-size * 0.12, base_y), size * 0.42]
	var bubbles := [big, [c + Vector2(size * 0.38, base_y), size * 0.27], [c + Vector2(-size * 0.52, base_y), size * 0.17]]
	var top: Vector2 = big[0] + Vector2(0, -big[1])
	canvas.draw_line(top, top + Vector2(0, -size * 0.16), Color(0.8, 0.82, 0.85), 2.0)
	canvas.draw_circle(top + Vector2(0, -size * 0.16), size * 0.05, Color(1.0, 0.3, 0.25))
	for bubble: Array in bubbles:
		_draw_hub_dome(canvas, bubble[0], bubble[1])
	var foot := Rect2(c.x - size * 0.66, c.y + base_y, size * 1.32, size * 0.08)
	canvas.draw_rect(foot, Color(0.6, 0.62, 0.66))
	canvas.draw_rect(foot, Color(0.25, 0.3, 0.38), false, 1.0)
	canvas.draw_rect(Rect2(big[0].x - size * 0.07, c.y + base_y - size * 0.16, size * 0.14, size * 0.16), Color(0.2, 0.25, 0.32))


func _draw() -> void:
	var size := player.map.hex_size if player.map else 36.0
	# In the fog of war (see Visibility) a rival's hub shows in the colour of
	# whoever the player last saw it belong to (grey if never seen), and not
	# who's home.
	var known := player.map == null or player.map.shows_owner(player.hex, player.id)
	draw_shape(self, Vector2.ZERO, size, player.map.owner_color(player.hex, player.id) if player.map else player.get_color())

	# Badge: units at home.
	if not known:
		return
	var badge := Vector2(size * 0.55, -size * 0.55)
	draw_circle(badge, size * 0.24, Color(0.1, 0.1, 0.1))
	var font := ThemeDB.fallback_font
	var font_size := 14
	var text := str(player.get_garrison().size())
	var tw := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var baseline := (font.get_ascent(font_size) - font.get_descent(font_size)) / 2.0
	draw_string(font, badge + Vector2(-tw / 2.0, baseline), text,
		HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color.WHITE)
	# Health bar along the bottom of the pad, once it's been damaged.
	var health := player.get_shown_hub_health()
	if health < Player.HUB_MAX_HEALTH and not player.collapsed:
		var bar := Rect2(-size * 0.55, size * 0.5, size * 1.1, size * 0.13)
		draw_rect(bar.grow(1.5), Color(0.05, 0.05, 0.05))
		var share := float(health) / Player.HUB_MAX_HEALTH
		var fill := Color(0.35, 0.85, 0.35) if share > 0.6 else (Color(1.0, 0.75, 0.2) if share > 0.3 else Color(1.0, 0.3, 0.25))
		draw_rect(Rect2(bar.position, Vector2(bar.size.x * share, bar.size.y)), fill)
		for i in range(1, Player.HUB_MAX_HEALTH):
			var x := bar.position.x + bar.size.x * i / Player.HUB_MAX_HEALTH
			draw_line(Vector2(x, bar.position.y), Vector2(x, bar.end.y), Color(0, 0, 0, 0.6), 1.0)

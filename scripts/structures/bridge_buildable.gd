class_name BridgeBuildable
extends Buildable
## Spans a chasm tile, making it passable. Builders can't stand in a chasm,
## so they build from a neighbouring tile - a finished bridge tile then
## lets them reach the next one, so wide chasms are crossed tile by tile.
## It costs Titanium and Sediment, as much of each as a foundation on its
## tile (see FoundationBuildable.SEDIMENT_BY_DISTANCE).


func _init() -> void:
	id = "bridge"
	display_name = "Bridge"
	cost = {ResourceDeposit.Type.TITANIUM: 1, ResourceDeposit.Type.SEDIMENT: 1}
	build_turns = 1
	build_from_adjacent = true


## x Titanium + x Sediment, x being what a foundation would cost here (1, 5,
## 10 or 20 by distance from the hub or a linked Supply Depot).
func get_cost_at(player: Player, h: Vector2i) -> Dictionary:
	if player == null:
		return cost
	var x := FoundationBuildable.sediment_at(player.get_build_distance(h))
	return {ResourceDeposit.Type.TITANIUM: x, ResourceDeposit.Type.SEDIMENT: x}


func get_cost_text() -> String:
	return "1-20 Titanium + as much Sediment, more the further from the hub or a Supply Depot"


## The price depends on where it goes, so the order shows the range.
func get_cost_now_text(_player: Player) -> String:
	return "1-20 Titanium + Sediment"


func get_invalid_reason(map: HexMap, h: Vector2i) -> String:
	var tile := map.get_tile(h)
	if tile == null:
		return "off the map"
	if tile.terrain == Terrain.Type.BRIDGE:
		return "already bridged"
	if tile.terrain != Terrain.Type.CHASM:
		return "bridges can only span chasms"
	return ""


func apply(map: HexMap, h: Vector2i, _owner_faction: int) -> void:
	map.set_terrain(h, Terrain.Type.BRIDGE)


## Wooden-decked span from the centre towards every passable neighbour, with
## a girder underneath and rails along each side.
func draw(canvas: CanvasItem, map: HexMap, h: Vector2i) -> void:
	var s := map.hex_size
	var c := Hex.to_pixel(h, s)
	var ends: Array[Vector2] = []
	for n in Hex.neighbors(h):
		if map.is_passable(n):
			ends.append(c + (Hex.to_pixel(n, s) - c) * 0.5)
	var girder := Color(0.22, 0.22, 0.26)
	var deck := Color(0.62, 0.45, 0.28)
	var plank := Color(0.42, 0.29, 0.17)
	var rail := Color(0.8, 0.82, 0.86)
	canvas.draw_circle(c, 0.22 * s, girder)
	for e in ends:
		canvas.draw_line(c, e, girder, 0.42 * s)
	canvas.draw_circle(c, 0.17 * s, deck)
	for e in ends:
		canvas.draw_line(c, e, deck, 0.32 * s)
	for e in ends:
		var dir := (e - c).normalized()
		var side := dir.orthogonal() * 0.16 * s
		var length := c.distance_to(e)
		var step := 0.1 * s
		var d := step
		while d < length:
			var p := c + dir * d
			canvas.draw_line(p - side, p + side, plank, 1.0)
			d += step
		canvas.draw_line(c + side, e + side, rail, 2.0)
		canvas.draw_line(c - side, e - side, rail, 2.0)

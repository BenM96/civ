class_name ExtractorBuildable
extends Buildable
## Mining rig placed on a resource deposit, on top of one of our conveyor
## belts (which sits on a foundation). It replaces the belt and still carries
## resources like one. Once linked to the hub by conveyor belts it delivers
## its resource every turn - how much depends on the resource (see
## extractor_output in its file in scripts/resources/). Ordering one also
## lays the foundations and belts from the hub to it, and under it (line_of =
## "conveyor", requires "conveyor"). Costs Titanium and Sediment, as much of
## each as a foundation or belt on its tile (see get_cost_at()).


## What an extractor on a deposit of `type` delivers per turn.
static func output_for(type: ResourceDeposit.Type) -> float:
	return ResourceDeposit.get_info(type).extractor_output


func _init() -> void:
	id = "extractor"
	display_name = "Extractor"
	cost = {ResourceDeposit.Type.TITANIUM: 1, ResourceDeposit.Type.SEDIMENT: 1}
	build_turns = 1
	structure_type = Structure.Type.EXTRACTOR
	can_be_captured = true
	carries_resources = true
	requires = ["conveyor"]
	line_of = "conveyor"
	site_name = "a deposit"


## Titanium and Sediment for an extractor: as much of each as a foundation or
## belt on the same tile costs (FoundationBuildable.SEDIMENT_BY_DISTANCE, by
## distance from the hub or the nearest linked Supply Depot).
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
	var reason := get_site_reason(map, h)
	if reason != "":
		return reason
	if map.get_tile(h).structure != Structure.Type.CONVEYOR:
		return "needs a conveyor belt first"
	return ""


## Why an extractor could never go at `h`, ignoring whether it has its
## foundation and belt yet. (Whose belt it is gets checked by the line job:
## another colony's belt can't be built over.)
func get_site_reason(map: HexMap, h: Vector2i) -> String:
	var tile := map.get_tile(h)
	if tile == null or not tile.is_passable():
		return "can't build on impassable ground"
	if tile.structure != Structure.Type.NONE and tile.structure != Structure.Type.CONVEYOR:
		return "already has a %s" % Structure.get_display_name(tile.structure)
	if not tile.has_deposit():
		return "must be built on a resource deposit"
	return ""


func is_built_at(map: HexMap, h: Vector2i, faction: int) -> bool:
	var tile := map.get_tile(h)
	return tile.structure == Structure.Type.EXTRACTOR and tile.structure_owner == faction


func apply(map: HexMap, h: Vector2i, owner_faction: int) -> void:
	map.set_structure(h, Structure.Type.EXTRACTOR, owner_faction)


## A small drilling derrick over the deposit, with a status light:
## green = connected and producing, red = not connected, grey = exhausted.
func draw(canvas: CanvasItem, map: HexMap, h: Vector2i) -> void:
	var s := map.hex_size
	var c := Hex.to_pixel(h, s)
	var tile := map.get_tile(h)
	var metal := Color(0.75, 0.78, 0.82)
	var dark := Color(0.2, 0.21, 0.25)
	var top := c + Vector2(0, -0.42) * s
	var left := c + Vector2(-0.26, 0.24) * s
	var right := c + Vector2(0.26, 0.24) * s
	# Base platform, edged in the owner's colour.
	canvas.draw_rect(Rect2(c + Vector2(-0.34, 0.2) * s, Vector2(0.68, 0.13) * s), dark)
	canvas.draw_rect(Rect2(c + Vector2(-0.34, 0.2) * s, Vector2(0.68, 0.13) * s),
		map.owner_color(h, tile.structure_owner), false, 2.5)
	# Tower legs and cross braces.
	for leg in [left, right]:
		canvas.draw_line(leg, top, dark, 4.0)
		canvas.draw_line(leg, top, metal, 2.0)
	for t in [0.35, 0.65]:
		canvas.draw_line(left.lerp(top, t), right.lerp(top, t), metal, 1.5)
	# Drill shaft.
	canvas.draw_line(top, c + Vector2(0, 0.2) * s, Color(0.95, 0.95, 0.95), 1.5)
	# Hopper showing the resource being mined.
	var res_color := tile.deposit.get_color() if tile.has_deposit() else Color(0.5, 0.5, 0.5)
	canvas.draw_rect(Rect2(c + Vector2(-0.11, 0.0) * s, Vector2(0.22, 0.16) * s), res_color)
	canvas.draw_rect(Rect2(c + Vector2(-0.11, 0.0) * s, Vector2(0.22, 0.16) * s), dark, false, 1.5)
	# Status light.
	var light := Color(0.55, 0.55, 0.55)
	if tile.has_deposit():
		light = Color(0.35, 1.0, 0.4) if map.is_supply_connected(h, tile.structure_owner) else Color(1.0, 0.3, 0.25)
	canvas.draw_circle(top, 0.09 * s, dark)
	canvas.draw_circle(top, 0.065 * s, light)

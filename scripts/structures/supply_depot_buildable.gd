class_name SupplyDepotBuildable
extends Buildable
## A Supply Depot: a forward stockpile out on the belt network. While it's
## linked to its hub by belts it counts as a new start point for the price
## of foundations and belts: each tile costs by its distance to the nearest
## of the hub or a linked depot of ours (see SupplyNetwork.get_build_distance()),
## so distant deposits are worth reaching. Belts already built keep their
## price; only new building gets cheaper.
##
## Built like an FOB: on top of one of our conveyor belts, which it replaces
## (and still carries resources like one). Ordering one also lays the
## foundations and belts from the hub to it. It's priced like an FOB (see
## FobBuildable.cost_after()), going up with every depot the colony has
## built (FOBs don't count). Other colonies' Infantry
## can capture it, storming it from next door like an FOB (see
## CaptureMission, Assaults) - it then works for them, if linked to their
## hub. Like an
## FOB it has FobBuildable.MAX_HEALTH (5, kept on its tile): enemies demolish
## or bomb it 1 health at a time, flattening it at 0 (see Fobs.damage()), and
## Builders repair it (RepairMission).
##
## Units can be based at it (see Fobs): they wait in its Guard Room - their
## only order is Rebase - and defend it if it's stormed. Builders on Medic
## duty there heal them. Every new depot comes with FobBuildable.FREE_GUARDS
## Guards in its Guard Room.

const ID := "supply_depot"


func _init() -> void:
	id = ID
	display_name = "Supply Depot"
	cost = FobBuildable.cost_after(0)
	build_turns = 1
	structure_type = Structure.Type.SUPPLY_DEPOT
	blocks_movement = true
	can_be_captured = true
	max_health = FobBuildable.MAX_HEALTH
	carries_resources = true
	requires = ["conveyor"]
	line_of = "conveyor"
	site_name = "a tile on one of your belts"


func get_cost_at(player: Player, _h: Vector2i) -> Dictionary:
	return FobBuildable.cost_after(player.depots_built) if player else cost


func get_cost_text() -> String:
	return FobBuildable.cost_text_for("Supply Depots")


func get_invalid_reason(map: HexMap, h: Vector2i) -> String:
	var reason := get_site_reason(map, h)
	if reason != "":
		return reason
	if map.get_tile(h).structure != Structure.Type.CONVEYOR:
		return "needs a conveyor belt first"
	return ""


## Why a depot could never go at `h`, ignoring whether it has its foundation
## and belt yet.
func get_site_reason(map: HexMap, h: Vector2i) -> String:
	var tile := map.get_tile(h)
	if tile == null or not tile.is_passable():
		return "can't build on impassable ground"
	if tile.control_point:
		return "control points are for command points"
	if tile.has_deposit():
		return "deposits are for extractors"
	if map.get_player_at(h) != null:
		return "can't build on a hub"
	if tile.structure != Structure.Type.NONE and tile.structure != Structure.Type.CONVEYOR:
		return "already has a %s" % Structure.get_display_name(tile.structure)
	return ""


## Not in another colony's territory (see HexMap.is_enemy_territory()).
func get_faction_reason(map: HexMap, h: Vector2i, faction: int) -> String:
	return "can't build in another colony's territory" if map.is_enemy_territory(h, faction) else ""


func is_built_at(map: HexMap, h: Vector2i, faction: int) -> bool:
	var tile := map.get_tile(h)
	return tile.structure == Structure.Type.SUPPLY_DEPOT and tile.structure_owner == faction


func apply(map: HexMap, h: Vector2i, owner_faction: int) -> void:
	map.set_structure(h, Structure.Type.SUPPLY_DEPOT, owner_faction)
	var player: Player = map.players.get(owner_faction)
	if player:
		player.depots_built += 1
		FobBuildable.add_guards(player, h)


## A Supply Depot: a squat storage shed with a ridged roof in its owner's
## colour, a stack of crates beside it, and a status light - green while
## it's linked to its hub (belts near it are cheap), red while it's cut off.
func draw(canvas: CanvasItem, map: HexMap, h: Vector2i) -> void:
	var s := map.hex_size
	var c := Hex.to_pixel(h, s)
	var tile := map.get_tile(h)
	draw_shape(canvas, c, s, map.owner_color(h, tile.structure_owner), map.is_supply_connected(h, tile.structure_owner))
	FobBuildable.draw_health_bar(canvas, c, s, tile.structure_health)


## The depot itself (no health bar) centred at `c`, for a hex of size `s`,
## its roof in its owner's `colour`, its light green if `lit` (linked) -
## on the map, or in a replay (StrikeView, BattleView).
static func draw_shape(canvas: CanvasItem, c: Vector2, s: float, colour: Color, lit: bool) -> void:
	var wall := Color(0.66, 0.6, 0.5)
	var dark := Color(0.2, 0.19, 0.17)
	var crate := Color(0.78, 0.6, 0.32)
	# Shed walls.
	var shed := Rect2(c + Vector2(-0.38, -0.08) * s, Vector2(0.5, 0.36) * s)
	canvas.draw_rect(shed.grow(1.5), dark)
	canvas.draw_rect(shed, wall)
	# Roof in the owner's colour.
	var roof := PackedVector2Array([
		c + Vector2(-0.44, -0.08) * s, c + Vector2(-0.13, -0.32) * s, c + Vector2(0.18, -0.08) * s])
	canvas.draw_colored_polygon(roof, colour)
	roof.append(roof[0])
	canvas.draw_polyline(roof, dark, 1.5, true)
	# Roll-up door with slats.
	var door := Rect2(c + Vector2(-0.24, 0.04) * s, Vector2(0.22, 0.24) * s)
	canvas.draw_rect(door, wall.darkened(0.35))
	for i in range(1, 4):
		var y := door.position.y + door.size.y * i / 4.0
		canvas.draw_line(Vector2(door.position.x, y), Vector2(door.end.x, y), dark, 1.0)
	# Crates stacked beside it.
	for box: Vector2 in [Vector2(0.16, 0.12), Vector2(0.3, 0.12), Vector2(0.23, -0.02)]:
		var r := Rect2(c + box * s, Vector2(0.13, 0.13) * s)
		canvas.draw_rect(r, crate)
		canvas.draw_rect(r, dark, false, 1.0)
		canvas.draw_line(r.position, r.end, crate.darkened(0.35), 1.0)
	# Status light.
	var light := Color(0.35, 1.0, 0.4) if lit else Color(1.0, 0.3, 0.25)
	var lamp := c + Vector2(0.3, -0.18) * s
	canvas.draw_circle(lamp, 0.08 * s, dark)
	canvas.draw_circle(lamp, 0.055 * s, light)

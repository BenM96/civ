class_name FobBuildable
extends Buildable
## A Forward Operating Base: a fort out on the belt network. While it's
## linked to its hub by belts, QRF units can be based there instead of the
## hub (see QrfMission), standing by on the FOB and defending from it.
##
## Built like a command point: on top of one of our conveyor belts, which it
## replaces (and still carries resources like one). Ordering one also lays
## the foundations and belts from the hub to it. FOBs and Supply Depots are
## priced the same way, each kind on its own (cost_after()): BASE_COST
## Titanium and Sediment, plus COST_STEP of each for every one of that kind
## the colony has built (Player.fobs_built, Player.depots_built).
## It has MAX_HEALTH (5, kept on its tile): enemies demolish it
## (from next door) or bomb it 1 health at a time, and can storm it to
## capture it (see CaptureMission, Assaults); Builders repair it
## (RepairMission). Every new FOB comes with FREE_GUARDS Guards inside, on
## QRF duty there (see GuardUnit).

const ID := "fob"
## Titanium and Sediment the first FOB (or Supply Depot) costs.
const BASE_COST := 5
## Added to each for every FOB (or, for a depot, every depot) built before.
const COST_STEP := 5
## Health a new FOB has (see Fobs.damage()).
const MAX_HEALTH := 5
## Guards that come with every FOB built (not one captured).
const FREE_GUARDS := 3


func _init() -> void:
	id = ID
	display_name = "FOB"
	cost = cost_after(0)
	build_turns = 1
	structure_type = Structure.Type.FOB
	blocks_movement = true
	can_be_captured = true
	max_health = MAX_HEALTH
	carries_resources = true
	requires = ["conveyor"]
	line_of = "conveyor"
	site_name = "a tile on one of your belts"


## What the next FOB (or Supply Depot) costs a colony that has built
## `built` of that kind already.
static func cost_after(built: int) -> Dictionary:
	var amount := BASE_COST + COST_STEP * maxi(built, 0)
	return {ResourceDeposit.Type.TITANIUM: amount, ResourceDeposit.Type.SEDIMENT: amount}


## The price, for an FOB or (`plural` "Supply Depots") a depot.
static func cost_text_for(plural: String) -> String:
	return "%s, +%d of each for every one of your %s you've built" % [Cost.format(cost_after(0)), COST_STEP, plural]


func get_cost_at(player: Player, _h: Vector2i) -> Dictionary:
	return cost_after(player.fobs_built) if player else cost


func get_cost_text() -> String:
	return cost_text_for("FOBs")


func get_invalid_reason(map: HexMap, h: Vector2i) -> String:
	var reason := get_site_reason(map, h)
	if reason != "":
		return reason
	if map.get_tile(h).structure != Structure.Type.CONVEYOR:
		return "needs a conveyor belt first"
	return ""


## Why an FOB could never go at `h`, ignoring whether it has its foundation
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


func is_built_at(map: HexMap, h: Vector2i, faction: int) -> bool:
	var tile := map.get_tile(h)
	return tile.structure == Structure.Type.FOB and tile.structure_owner == faction


func apply(map: HexMap, h: Vector2i, owner_faction: int) -> void:
	map.set_structure(h, Structure.Type.FOB, owner_faction)
	var player: Player = map.players.get(owner_faction)
	if player:
		player.fobs_built += 1
		add_guards(player, h)


## Puts FREE_GUARDS new Guards inside `player`'s new FOB at `h`, on QRF
## duty there with no time limit (like the hub's - see GuardUnit).
static func add_guards(player: Player, h: Vector2i) -> void:
	for i in FREE_GUARDS:
		var guard := GuardUnit.new()
		player.add_unit(guard)
		guard.base = h
		guard.hex = h
		guard.global_position = player.map.hex_to_world(h)
		player.assign_mission(guard, QrfMission.new())
		guard.refresh_visibility()
	player.unit_event.emit("%d Guards moved into the new FOB at (%d, %d)" % [FREE_GUARDS, h.x, h.y])


## The FOB is drawn this much bigger than a tile (see draw()).
const FOB_SCALE := 1.4


## An FOB: a pressurised habitat dome on a metal base, with an airlock door
## and an antenna topped by a beacon in its owner's colour. The beacon glows
## while it's linked to the hub and goes dark while it's cut off.
func draw(canvas: CanvasItem, map: HexMap, h: Vector2i) -> void:
	var s := map.hex_size
	var c := Hex.to_pixel(h, s)
	var tile := map.get_tile(h)
	draw_shape(canvas, c, s, map.owner_color(h, tile.structure_owner), map.is_supply_connected(h, tile.structure_owner))
	draw_health_bar(canvas, c, s, tile.structure_health)


## The FOB itself (no health bar) centred at `c`, for a hex of size `s`, in
## its owner's `colour`, its beacon lit if `lit` - on the map, or in a
## replay (StrikeView, BattleView).
static func draw_shape(canvas: CanvasItem, c: Vector2, s: float, colour: Color, lit: bool) -> void:
	var shell := Color(0.84, 0.82, 0.78)
	var metal := Color(0.55, 0.57, 0.6)
	var dark := Color(0.2, 0.2, 0.22)
	# Drawn 1.4x size about the tile centre (the shapes below are in hex sizes).
	canvas.draw_set_transform(c * (1.0 - FOB_SCALE), 0.0, Vector2(FOB_SCALE, FOB_SCALE))
	var base_y := 0.14
	var radius := 0.36
	# Dome: the top half of a circle, outlined.
	var dome := PackedVector2Array()
	for i in 17:
		var a := PI + PI * i / 16.0
		dome.append(c + Vector2(cos(a) * radius, base_y + sin(a) * radius) * s)
	canvas.draw_colored_polygon(dome, shell)
	# Ribs: meridians from the top of the dome down to its rim, and a band.
	for k in [-0.55, 0.55]:
		var rib := PackedVector2Array()
		for i in 9:
			var t := PI / 2.0 * i / 8.0
			rib.append(c + Vector2(k * radius * sin(t), base_y - radius * cos(t)) * s)
		canvas.draw_polyline(rib, shell.darkened(0.3), 1.0)
	var band := PackedVector2Array()
	for i in 13:
		var a := PI + PI * i / 12.0
		band.append(c + Vector2(cos(a) * radius * 0.94, base_y - 0.12 + sin(a) * radius * 0.25) * s)
	canvas.draw_polyline(band, shell.darkened(0.3), 1.0)
	canvas.draw_polyline(dome, dark, 1.5)
	# Metal base with the owner's trim.
	var base := Rect2(c + Vector2(-0.42, base_y) * s, Vector2(0.84, 0.14) * s)
	canvas.draw_rect(base.grow(1.5), dark)
	canvas.draw_rect(base, metal)
	canvas.draw_rect(Rect2(base.position + Vector2(0, 0.05) * s, Vector2(base.size.x, 0.04 * s)), colour)
	# Airlock door, with a small window.
	var door := Rect2(c + Vector2(-0.08, base_y - 0.16) * s, Vector2(0.16, 0.16) * s)
	canvas.draw_rect(door, metal.darkened(0.2))
	canvas.draw_rect(door, dark, false, 1.0)
	canvas.draw_rect(Rect2(c + Vector2(-0.04, base_y - 0.13) * s, Vector2(0.08, 0.05) * s), Color(0.55, 0.8, 0.95))
	# Antenna and beacon.
	var top := c + Vector2(0, base_y - radius) * s
	var tip := top + Vector2(0, -0.22) * s
	canvas.draw_line(top, tip, dark, 2.0)
	if lit:
		canvas.draw_circle(tip, 0.09 * s, Color(colour, 0.35))
	canvas.draw_circle(tip, 0.05 * s, colour if lit else colour.darkened(0.6))
	canvas.draw_set_transform(Vector2.ZERO)


## A health bar under the structure centred at `c` (`s`: the hex size) once
## it's been damaged (like the hub's): an FOB's or a Supply Depot's.
static func draw_health_bar(canvas: CanvasItem, c: Vector2, s: float, health: int) -> void:
	if health >= MAX_HEALTH:
		return
	var bar := Rect2(c + Vector2(-0.5, 0.52) * s, Vector2(1.0, 0.12) * s)
	canvas.draw_rect(bar.grow(1.5), Color(0.05, 0.05, 0.05))
	var share := float(health) / MAX_HEALTH
	var fill := Color(0.35, 0.85, 0.35) if share > 0.6 else (Color(1.0, 0.75, 0.2) if share > 0.3 else Color(1.0, 0.3, 0.25))
	canvas.draw_rect(Rect2(bar.position, Vector2(bar.size.x * share, bar.size.y)), fill)
	for i in range(1, MAX_HEALTH):
		var x := bar.position.x + bar.size.x * i / MAX_HEALTH
		canvas.draw_line(Vector2(x, bar.position.y), Vector2(x, bar.end.y), Color(0, 0, 0, 0.6), 1.0)

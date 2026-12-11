class_name ReplayMap
extends RefCounted
## Draws what stands on a replay's tiles the way the map draws it - terrain
## details, foundations, resource deposits, belts linked to their
## neighbours, extractors, FOBs, depots and hubs - from
## StructureStrikes.snapshot_area(), so a replay shows them as they were
## before it happened. Used by StrikeView (and BattleView).


## Draws `area` onto `canvas`, where a replay shows hex (0, 0)'s centre at
## `origin` and its hexes `hex_size` across. `skip`: tiles blown up - drawn
## as they are now (rubble), and belts don't link into them. `bases`:
## whether to draw FOBs, depots and hubs too.
static func draw_area(canvas: CanvasItem, map: HexMap, area: Dictionary, origin: Vector2, hex_size: float,
		skip: Array = [], bases := true) -> void:
	var ms := map.hex_size
	var k := hex_size / ms
	# Lend the map the tiles as they were (the map draws from its own tiles,
	# and foundations link up with their neighbours').
	var real := {}
	for h: Vector2i in area:
		if not h in skip:
			real[h] = map.tiles[h]
			map.tiles[h] = area[h]["tile"]
	# Draw in map coordinates, scaled up to the replay's.
	canvas.draw_set_transform(origin, 0.0, Vector2(k, k))
	for h: Vector2i in area:
		map.renderer.draw_tile_details(canvas, h)
	for h: Vector2i in area:
		var belt: Dictionary = area[h]["belt"]
		if not belt.is_empty() and not h in skip:
			ConveyorBuildable.draw_belt_picture(canvas, ms, h, belt, skip)
	for h: Vector2i in area:
		if map.tiles[h].structure == Structure.Type.EXTRACTOR and not h in skip:
			Structure.get_buildable(Structure.Type.EXTRACTOR).draw(canvas, map, h)
	canvas.draw_set_transform(Vector2.ZERO)
	for h: Vector2i in real:
		map.tiles[h] = real[h]
	if not bases:
		return
	# These set their own transforms, so they're drawn at the replay's size.
	for h: Vector2i in area:
		if h in skip:
			continue
		var tile: HexTile = area[h]["tile"]
		var c := origin + Hex.to_pixel(h, hex_size)
		if tile.structure == Structure.Type.FOB:
			FobBuildable.draw_shape(canvas, c, hex_size, Faction.get_color(tile.structure_owner), true)
		elif tile.structure == Structure.Type.SUPPLY_DEPOT:
			SupplyDepotBuildable.draw_shape(canvas, c, hex_size, Faction.get_color(tile.structure_owner), true)
		elif int(area[h]["hub"]) != Faction.NONE:
			HubView.draw_shape(canvas, c, hex_size, Faction.get_color(area[h]["hub"]))
		canvas.draw_set_transform(Vector2.ZERO)

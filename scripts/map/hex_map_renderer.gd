class_name HexMapRenderer
extends RefCounted
## Draws a HexMap. The map is drawn in blocks (HexMapChunk), each its own
## node (a child of the map), so a change only redraws the blocks it touches
## (mark_dirty()). Three layers: the terrain, the features on it (deposits,
## foundations and bridges, belts, structures, control points) and the fog
## of war over both. Each structure draws itself (Buildable.draw()); this
## draws the ground, the decorations and the deposits, and decides the order.
##
## HexMap passes on redraw_all(), mark_dirty(), show_as_before() and
## show_now(), so the rest of the game just talks to the map.

## Chunks are this many tiles across and down (see HexMapChunk).
const CHUNK_TILES := 8
## The terrain buildables, which draw the foundations and bridges.
static var _FOUNDATION := FoundationBuildable.new()
static var _BRIDGE := BridgeBuildable.new()

var map: HexMap
## Chunk key -> chunk, per layer.
var _terrain_chunks: Dictionary = {}
var _feature_chunks: Dictionary = {}
var _fog_chunks: Dictionary = {}
## What draw calls go to while a chunk is drawing (see draw_chunk()).
var _canvas: CanvasItem
## Tiles still drawn as they looked before a change the player hasn't seen
## happen yet (a Bomber's bombs land once its flight there has played - see
## show_as_before()): hex -> a copy of the old HexTile. Drawing only; the
## game itself always uses the real tile.
var _shown_before: Dictionary = {}


func _init(p_map: HexMap) -> void:
	map = p_map


# --- Drawing ---------------------------------------------------------------

## Makes the chunk nodes (see HexMapChunk) for the current map.tiles: a terrain
## layer under a features layer, each split into CHUNK_TILES blocks.
func build_chunks() -> void:
	for chunk: HexMapChunk in _terrain_chunks.values() + _feature_chunks.values() + _fog_chunks.values():
		chunk.queue_free()
	_terrain_chunks.clear()
	_feature_chunks.clear()
	_fog_chunks.clear()
	var groups := {}  # Chunk key -> Array[Vector2i].
	for h in map.tiles:
		var key := _chunk_key(h)
		if not groups.has(key):
			var list: Array[Vector2i] = []
			groups[key] = list
		groups[key].append(h)
	var keys := groups.keys()
	keys.sort()
	# Every terrain chunk first, so all features draw over all terrain, and
	# the fog over both.
	for layer in [HexMapChunk.Layer.TERRAIN, HexMapChunk.Layer.FEATURES, HexMapChunk.Layer.FOG]:
		for key: Vector2i in keys:
			var chunk := HexMapChunk.new()
			chunk.map = map
			chunk.layer = layer
			chunk.hexes = groups[key]
			map.add_child(chunk)
			match layer:
				HexMapChunk.Layer.TERRAIN:
					_terrain_chunks[key] = chunk
				HexMapChunk.Layer.FEATURES:
					_feature_chunks[key] = chunk
				_:
					_fog_chunks[key] = chunk


func _chunk_key(h: Vector2i) -> Vector2i:
	var o := Hex.axial_to_offset(h)
	return Vector2i(floori(o.x / float(CHUNK_TILES)), floori(o.y / float(CHUNK_TILES)))


## Redraws the whole map (after generating or loading it).
func redraw_all() -> void:
	for chunk: HexMapChunk in _terrain_chunks.values() + _feature_chunks.values() + _fog_chunks.values():
		chunk.queue_redraw()


## Something on `h` changed: redraws the chunks holding it and its
## neighbours (belts, foundations and bridges draw links into the map.tiles
## around them). `terrain` also redraws the ground there.
func mark_dirty(h: Vector2i, terrain := false) -> void:
	var around := Hex.neighbors(h)
	around.append(h)
	for n in around:
		var key := _chunk_key(n)
		if _feature_chunks.has(key):
			_feature_chunks[key].queue_redraw()
		if terrain and _terrain_chunks.has(key):
			_terrain_chunks[key].queue_redraw()


func mark_fog_dirty(h: Vector2i) -> void:
	var key := _chunk_key(h)
	if _fog_chunks.has(key):
		_fog_chunks[key].queue_redraw()
	if map.get_tile(h).structure != Structure.Type.NONE:
		mark_dirty(h)  # Its owner's colour shows, or doesn't.


## Keeps drawing `h` as it looks now, whatever changes on it, until
## show_now(h) - so a change can appear when the player sees it happen.
func show_as_before(h: Vector2i) -> void:
	var tile := map.get_tile(h)
	if tile == null or _shown_before.has(h):
		return
	var copy := HexTile.new(h, tile.terrain)
	copy.deposit = tile.deposit
	copy.structure = tile.structure
	copy.structure_owner = tile.structure_owner
	copy.structure_health = tile.structure_health
	copy.control_point = tile.control_point
	_shown_before[h] = copy


## Draws what the map shows on `h` over its ground colour - the terrain's
## details (rubble, rocks...), a foundation or bridge, a deposit - onto
## `canvas` in map coordinates, from map.tiles as they are now. For replays
## (ReplayMap), which lend the map the tiles as they were.
func draw_tile_details(canvas: CanvasItem, h: Vector2i) -> void:
	var old := _canvas
	_canvas = canvas
	var tile: HexTile = map.tiles[h]
	var c := Hex.to_pixel(h, map.hex_size)
	_draw_decoration(tile.terrain, c, h)
	if tile.terrain == Terrain.Type.BRIDGE:
		_BRIDGE.draw(canvas, map, h)
	elif tile.terrain == Terrain.Type.FOUNDATION:
		_FOUNDATION.draw(canvas, map, h)
	if tile.has_deposit():
		_draw_deposit(tile.deposit, c)
		if tile.terrain == Terrain.Type.RUBBLE:
			_draw_rubble_on_deposit(c)
	_canvas = old


## Whether `h` is drawn as it was (see show_as_before()).
func is_shown_before(h: Vector2i) -> bool:
	return _shown_before.has(h)


## Draws `h` as it really is again (see show_as_before()).
func show_now(h: Vector2i) -> void:
	if _shown_before.erase(h):
		mark_dirty(h, true)


## Draws every tile as it really is again (see show_as_before()).
func show_all_now() -> void:
	for h: Vector2i in _shown_before.keys():
		show_now(h)


## Draws one chunk's map.tiles onto it (HexMapChunk._draw() calls this). Tiles
## held by show_as_before() are swapped in just while drawing.
func draw_chunk(chunk: HexMapChunk) -> void:
	_canvas = chunk
	_swap_shown_tiles()
	match chunk.layer:
		HexMapChunk.Layer.TERRAIN:
			_draw_terrain(chunk.hexes)
		HexMapChunk.Layer.FEATURES:
			_draw_features(chunk.hexes)
		_:
			_draw_fog(chunk.hexes)
	_swap_shown_tiles()
	_canvas = null


## Swaps the real map.tiles and their held looks (see show_as_before()); called
## twice, it puts everything back.
func _swap_shown_tiles() -> void:
	for h: Vector2i in _shown_before:
		var real: HexTile = map.tiles[h]
		map.tiles[h] = _shown_before[h]
		_shown_before[h] = real


## Greys out the map.tiles in the fog of war.
func _draw_fog(hexes: Array[Vector2i]) -> void:
	if map.fog_faction == Faction.NONE:
		return
	var shade := Color(0.42, 0.42, 0.44, 0.62)
	for h in hexes:
		if map.is_fogged(h):
			_canvas.draw_colored_polygon(Hex.corners(Hex.to_pixel(h, map.hex_size), map.hex_size), shade)


func _draw_terrain(hexes: Array[Vector2i]) -> void:
	var outline := Color(0.2, 0.08, 0.03, 0.35)
	for h in hexes:
		var tile: HexTile = map.tiles[h]
		var center := Hex.to_pixel(h, map.hex_size)
		var points := Hex.corners(center, map.hex_size)
		_canvas.draw_colored_polygon(points, Terrain.get_color(tile.terrain))
		points.append(points[0])
		_canvas.draw_polyline(points, outline, 1.0)
		_draw_decoration(tile.terrain, center, h)


func _draw_features(hexes: Array[Vector2i]) -> void:
	for h in hexes:
		if map.tiles[h].terrain == Terrain.Type.BRIDGE:
			_BRIDGE.draw(_canvas, map, h)
		elif map.tiles[h].terrain == Terrain.Type.FOUNDATION:
			_FOUNDATION.draw(_canvas, map, h)
	for h in hexes:
		var tile: HexTile = map.tiles[h]
		if tile.has_deposit():
			_draw_deposit(tile.deposit, Hex.to_pixel(h, map.hex_size))
			if tile.terrain == Terrain.Type.RUBBLE:
				_draw_rubble_on_deposit(Hex.to_pixel(h, map.hex_size))
	# Belt links, then extractor rigs on top of their deposits.
	for h in hexes:
		var owner_faction := map.belt_owner(h)
		if owner_faction == Faction.NONE:
			continue
		# Belts and extractors always draw (linking to whatever's next to them,
		# hub included); a hub tile only draws its half of links to belts.
		if Structure.carries_resources(map.tiles[h].structure) or map.has_belt_neighbour(h, owner_faction):
			ConveyorBuildable.draw_belt_links(_canvas, map, h, owner_faction)
	for h in hexes:
		if map.tiles[h].structure == Structure.Type.EXTRACTOR:
			Structure.get_buildable(Structure.Type.EXTRACTOR).draw(_canvas, map, h)
		elif map.tiles[h].structure == Structure.Type.FOB:
			Structure.get_buildable(Structure.Type.FOB).draw(_canvas, map, h)
		elif map.tiles[h].structure == Structure.Type.SUPPLY_DEPOT:
			Structure.get_buildable(Structure.Type.SUPPLY_DEPOT).draw(_canvas, map, h)
	for h in hexes:
		if not map.tiles[h].control_point:
			continue
		if map.tiles[h].structure == Structure.Type.COMMAND_POINT:
			Structure.get_buildable(Structure.Type.COMMAND_POINT).draw(_canvas, map, h)
		else:
			CommandPointBuildable.draw_control_point(_canvas, map, h)


func _draw_decoration(terrain: Terrain.Type, c: Vector2, h: Vector2i) -> void:
	var s := map.hex_size
	# Stable per-tile pseudo-random value so details don't all line up.
	var hash_value := absi(hash(h))
	var jitter := Vector2(((hash_value % 7) - 3) * 0.04, (((hash_value >> 3) % 7) - 3) * 0.04) * s
	match terrain:
		Terrain.Type.REGOLITH:
			if hash_value % 3 == 0:
				# Small impact crater.
				_canvas.draw_circle(c + jitter, 0.2 * s, Color(0.6, 0.28, 0.13, 0.6))
				_canvas.draw_arc(c + jitter, 0.2 * s, 0, TAU, 14, Color(1.0, 0.7, 0.45, 0.45), 1.5)
			else:
				_canvas.draw_circle(c + jitter + Vector2(-0.2, 0.15) * s, 0.05 * s, Color(0.45, 0.2, 0.1, 0.6))
				_canvas.draw_circle(c + jitter + Vector2(0.18, -0.1) * s, 0.04 * s, Color(0.45, 0.2, 0.1, 0.6))
		Terrain.Type.DUST_PLAINS:
			var speck := Color(1.0, 0.8, 0.6, 0.35)
			for offset in [Vector2(-0.3, -0.1), Vector2(0.05, 0.25), Vector2(0.3, -0.2)]:
				_canvas.draw_circle(c + jitter + offset * s, 0.035 * s, speck)
		Terrain.Type.DUNES:
			var ridge := Color(1.0, 0.78, 0.5, 0.7)
			var shade := Color(0.7, 0.38, 0.17, 0.7)
			for y in [-0.25, 0.1]:
				var base := c + Vector2(0, y * s) + jitter * 0.5
				_canvas.draw_arc(base, 0.35 * s, PI * 1.15, PI * 1.85, 10, ridge, 2.0)
				_canvas.draw_arc(base + Vector2(0, 0.06 * s), 0.35 * s, PI * 1.15, PI * 1.85, 10, shade, 1.5)
		Terrain.Type.HIGHLANDS:
			var rock := Color(0.42, 0.2, 0.1)
			for offset in [Vector2(-0.25, 0.15), Vector2(0.22, 0.05), Vector2(-0.02, -0.25)]:
				var b: Vector2 = c + offset * s
				_canvas.draw_colored_polygon(PackedVector2Array([
					b + Vector2(-0.14, 0.08) * s, b + Vector2(-0.05, -0.12) * s,
					b + Vector2(0.08, -0.08) * s, b + Vector2(0.14, 0.08) * s,
				]), rock)
		Terrain.Type.RUBBLE:
			# Broken concrete slabs and twisted metal.
			_draw_rubble(c + jitter * 0.5, [Vector3(-0.25, 0.12, 0.13), Vector3(0.2, 0.18, 0.11),
					Vector3(0.05, -0.2, 0.15), Vector3(-0.1, -0.02, 0.08), Vector3(0.3, -0.1, 0.07)])
			var rebar := Color(0.25, 0.2, 0.2)
			_canvas.draw_line(c + Vector2(-0.35, -0.15) * s, c + Vector2(-0.15, -0.32) * s, rebar, 1.5)
			_canvas.draw_line(c + Vector2(0.1, 0.32) * s, c + Vector2(0.32, 0.28) * s, rebar, 1.5)
		Terrain.Type.CHASM, Terrain.Type.BRIDGE:
			if chasm_walls:
				_draw_chasm_walls(c, h)


## Whether chasms draw their walls (rock lit at the lip, fading down into
## the dark) on every side that meets open ground, or are just black.
static var chasm_walls := true


## A chasm's walls: on each side where it meets open ground, a band of rock
## from the lip down into the black, so it reads as a bottomless pit. Sides
## shared with more chasm stay open, so a crack runs on unbroken.
func _draw_chasm_walls(c: Vector2, h: Vector2i) -> void:
	var s := map.hex_size
	var lip := Color(0.42, 0.2, 0.1)
	var deep := Color(0.0, 0.0, 0.0)
	for n in Hex.neighbors(h):
		var tile := map.get_tile(n)
		if tile == null or tile.terrain == Terrain.Type.CHASM or tile.terrain == Terrain.Type.BRIDGE:
			continue
		var angle := (Hex.to_pixel(n, s) - c).angle()
		var a := c + Vector2.from_angle(angle - PI / 6.0) * s
		var b := c + Vector2.from_angle(angle + PI / 6.0) * s
		# Bands, each a step deeper and darker, down from the lip.
		var bands := 4
		for i in bands:
			var t0 := 0.42 * i / bands
			var t1 := 0.42 * (i + 1) / bands
			var colour := lip.lerp(deep, float(i) / bands)
			_canvas.draw_colored_polygon(PackedVector2Array([
				a.lerp(c, t0), b.lerp(c, t0), b.lerp(c, t1), a.lerp(c, t1)]), colour)
		_canvas.draw_line(a, b, Color(0.75, 0.42, 0.22), 1.5)  # The sunlit edge.


## Concrete slabs round `c`, one for each Vector3 (x, y: where, z: how big -
## in hex sizes).
func _draw_rubble(c: Vector2, chunks: Array) -> void:
	var s := map.hex_size
	var slab := Color(0.62, 0.58, 0.55)
	var slab_dark := Color(0.35, 0.3, 0.28)
	for chunk: Vector3 in chunks:
		var b := c + Vector2(chunk.x, chunk.y) * s
		var r := chunk.z * s
		var poly := PackedVector2Array([
			b + Vector2(-r, r * 0.4), b + Vector2(-r * 0.6, -r * 0.7),
			b + Vector2(r * 0.7, -r * 0.5), b + Vector2(r, r * 0.5),
		])
		_canvas.draw_colored_polygon(poly, slab_dark)
		_canvas.draw_colored_polygon(PackedVector2Array([poly[0], poly[1], poly[2]]), slab)


## Rubble on a deposit (a demolished extractor's): the deposit's disc would
## hide the ground's rubble, so slabs and twisted metal are strewn over its
## rim too, leaving the icon readable.
func _draw_rubble_on_deposit(c: Vector2) -> void:
	var s := map.hex_size
	_draw_rubble(c, [Vector3(-0.46, 0.18, 0.17), Vector3(0.44, 0.26, 0.14), Vector3(0.1, -0.5, 0.15),
			Vector3(0.48, -0.22, 0.12), Vector3(-0.34, -0.38, 0.13), Vector3(-0.06, 0.5, 0.14)])
	var rebar := Color(0.25, 0.2, 0.2)
	_canvas.draw_line(c + Vector2(-0.52, -0.05) * s, c + Vector2(-0.3, 0.38) * s, rebar, 1.5)
	_canvas.draw_line(c + Vector2(0.24, 0.42) * s, c + Vector2(0.5, 0.12) * s, rebar, 1.5)

func _draw_deposit(deposit: ResourceDeposit, c: Vector2) -> void:
	var s := map.hex_size
	var color := deposit.get_color()
	# Dark backing disc + coloured ring so every deposit stands out from the
	# terrain, whatever shade of orange it sits on.
	_canvas.draw_circle(c, 0.44 * s, Color(0.15, 0.06, 0.03, 0.55))
	_canvas.draw_circle(c, 0.44 * s, Color(color, 0.12))
	_canvas.draw_arc(c, 0.44 * s, 0, TAU, 24, Color(color, 0.9), 2.0, true)
	# The icon itself is drawn by the resource's own file (scripts/resources/).
	ResourceDeposit.get_info(deposit.type).draw_icon(_canvas, c, s)

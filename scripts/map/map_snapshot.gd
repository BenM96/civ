class_name MapSnapshot
extends Node2D
## A picture of the map taken while a turn resolves, once every unit's move
## has played out on the map and before any battle is fought (capture(),
## see TurnManager.before_battles), so nothing a battle changes can show
## before its replay has played. (In a network game, where the turn
## resolves in one go, it's taken just before the turn resolves.)
##
## Once the turn has resolved, the game freezes the tiles each replay will
## play on (freeze()): those are drawn from the picture - the tiles, the
## units standing there, their health - over the live map, whatever has
## really happened there. After a run of replays has played, the game
## releases its tiles (release()) and the map shows them as they are now.
## Tiles no replay plays on are never covered: their moves play out on the
## map as usual.
##
## The picture is the whole map's world canvas (the tiles, units and map
## overlay - not the HUD), rendered once in a SubViewport. It's drawn in
## world space, so it stays put as the camera moves between replays.

## The largest the picture may be, in pixels, either way.
const MAX_SIZE := 4096

## The picture, or null before the first capture.
var _texture: Texture2D = null
## The part of the world the picture covers.
var _rect := Rect2()
## Frozen tiles: hex -> how many runs of replays still to play there.
var _frozen := {}
var _map: HexMap = null


func setup(map: HexMap) -> void:
	_map = map
	z_index = 4000  # Over the tiles, units and map overlay.


## Takes the picture of the map as it is now. Takes a frame or two: the
## caller waits for it before resolving the turn.
func capture() -> void:
	_frozen.clear()
	queue_redraw()
	visible = false  # Not in its own picture.
	_rect = _world_rect()
	var view_zoom := get_viewport().get_canvas_transform().get_scale().x
	var scale_by := clampf(view_zoom, 1.0, MAX_SIZE / maxf(_rect.size.x, _rect.size.y))
	var sub := SubViewport.new()
	sub.world_2d = get_viewport().world_2d
	sub.size = Vector2i(ceili(_rect.size.x * scale_by), ceili(_rect.size.y * scale_by))
	sub.transparent_bg = true
	sub.disable_3d = true
	sub.render_target_update_mode = SubViewport.UPDATE_ONCE
	var cam := Camera2D.new()
	cam.position = _rect.get_center()
	cam.zoom = Vector2(scale_by, scale_by)
	sub.add_child(cam)
	add_child(sub)
	cam.make_current()
	await RenderingServer.frame_post_draw
	_texture = ImageTexture.create_from_image(sub.get_texture().get_image())
	sub.queue_free()
	visible = true


## Covers tiles `hexes` with the picture (see release()), once for every
## call: a tile in several runs of replays stays covered until all of them
## have played.
func freeze(hexes: Array) -> void:
	if _texture == null:
		return
	for h: Vector2i in hexes:
		_frozen[h] = _frozen.get(h, 0) + 1
	queue_redraw()


## A run of replays on tiles `hexes` has played: those not still waiting on
## another show as they are now.
func release(hexes: Array) -> void:
	for h: Vector2i in hexes:
		if _frozen.has(h):
			_frozen[h] -= 1
			if _frozen[h] <= 0:
				_frozen.erase(h)
	queue_redraw()


## Every tile shows as it is now.
func release_all() -> void:
	_frozen.clear()
	queue_redraw()


func is_frozen(h: Vector2i) -> bool:
	return _frozen.has(h)


func _draw() -> void:
	if _texture == null or _frozen.is_empty():
		return
	for h: Vector2i in _frozen:
		var points := PackedVector2Array(Hex.corners(_map.hex_to_world(h), _map.hex_size * _map.global_scale.x))
		var uvs := PackedVector2Array()
		for p in points:
			uvs.append((p - _rect.position) / _rect.size)
		draw_colored_polygon(points, Color.WHITE, uvs, _texture)


## The whole map in world space, with a margin for anything drawn past its
## edge tiles (unit icons, labels).
func _world_rect() -> Rect2:
	var r := Rect2(_map.hex_to_world(Vector2i.ZERO), Vector2.ZERO)
	for h: Vector2i in _map.tiles:
		r = r.expand(_map.hex_to_world(h))
	return r.grow(_map.hex_size * _map.global_scale.x * 2.0)

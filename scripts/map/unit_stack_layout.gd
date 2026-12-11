class_name UnitStackLayout
extends RefCounted
## Arranges unit icons that share a tile so they're all visible: the more
## units on a tile, the smaller their icons, set out in a pattern that fits
## inside the hex. Supports up to MAX_SHOWN units per tile; any beyond that
## are drawn on top of the last slot.
##
## A battle group's star and the units of its group on the same tile take up
## a single slot between them: the star in the middle, its units in a ring
## around it (see _arrange_group()).

const MAX_SHOWN := 6

## Units on a tile -> [icon scale, slot offsets in fractions of hex_size].
const LAYOUTS := {
	1: [1.0, [Vector2(0, 0)]],
	2: [0.7, [Vector2(-0.33, 0), Vector2(0.33, 0)]],
	3: [0.6, [Vector2(0, -0.33), Vector2(0.286, 0.165), Vector2(-0.286, 0.165)]],
	4: [0.52, [Vector2(-0.25, -0.25), Vector2(0.25, -0.25), Vector2(-0.25, 0.25), Vector2(0.25, 0.25)]],
	5: [0.46, [Vector2(0, -0.44), Vector2(0.418, -0.136), Vector2(0.259, 0.356),
		Vector2(-0.259, 0.356), Vector2(-0.418, -0.136)]],
	6: [0.46, [Vector2(-0.22, -0.381), Vector2(0.22, -0.381), Vector2(0.44, 0),
		Vector2(0.22, 0.381), Vector2(-0.22, 0.381), Vector2(-0.44, 0)]],
}


## Aircraft fly above the ground units on their tile: in a row this far up
## (in hex sizes), spread across at most AIR_ROW_WIDTH, no bigger than
## AIR_SCALE.
const AIR_ROW_Y := -0.62
const AIR_ROW_WIDTH := 1.6
const AIR_SCALE := 0.75


## Lays out every unit out on the map. Call after units move or die.
## Aircraft get a row of their own above the tile (see AIR_ROW_Y); the
## ground units share the tile as above.
static func arrange(map: HexMap) -> void:
	var by_tile := {}
	var air_by_tile := {}
	var units := map.get_units_in_world()
	# Ones the battle replays haven't shown breaking or dying yet stay where
	# they stood, so the layout doesn't give the results away.
	for faction in map.players:
		for u: Unit in map.players[faction].units:
			if u.is_held_on_map() and not u in units:
				units.append(u)
	for u in Unit.dying:
		if is_instance_valid(u) and not u in units:
			units.append(u)
	for u in units:
		if u.is_inside_fob() and not u.is_held_on_map():
			continue  # Not drawn.
		var group := air_by_tile if u.flies else by_tile
		var at := u.layout_hex()
		if not group.has(at):
			group[at] = []
		group[at].append(u)
	for h in by_tile:
		var spaces := _spaces(by_tile[h])
		if spaces.size() == 2 and (spaces[0].size() > 1) != (spaces[1].size() > 1):
			_arrange_group_and_one(map, h, spaces)
			continue
		var layout: Array = LAYOUTS[mini(spaces.size(), MAX_SHOWN)]
		var slots: Array = layout[1]
		for i in spaces.size():
			var slot: Vector2 = slots[mini(i, slots.size() - 1)] * map.hex_size
			var space: Array = spaces[i]
			if space.size() == 1:
				space[0].set_icon_layout(slot, layout[0])
			else:
				_arrange_group(map, space, slot, SPACE_RADIUS[mini(spaces.size(), MAX_SHOWN)] * map.hex_size)
	for h in air_by_tile:
		var aircraft: Array = air_by_tile[h]
		_sort(aircraft)
		var shown := mini(aircraft.size(), MAX_SHOWN)
		var spacing := minf(0.8, AIR_ROW_WIDTH / shown)
		# Sized so neighbours' wings (about 3 icon radii across) don't touch.
		var icon_scale := minf(AIR_SCALE, spacing * map.hex_size / (Unit.RADIUS * 3.2))
		for i in aircraft.size():
			var x := (mini(i, shown - 1) - (shown - 1) / 2.0) * spacing
			aircraft[i].set_icon_layout(Vector2(x, AIR_ROW_Y) * map.hex_size, icon_scale)


## A battle group's star (in the middle) and its units (in a ring) in the
## space at `centre` - kept inside the circle that space has to itself
## (SPACE_RADIUS, so it never overlaps a neighbouring space on the tile).
## The ring's icons shrink to fit however many there are.

## Spaces on a tile -> the radius each has to itself, in hex sizes: half
## the gap to the nearest other space (the whole hex, less a margin, for one).
const SPACE_RADIUS := {1: 0.8, 2: 0.33, 3: 0.286, 4: 0.25, 5: 0.258, 6: 0.22}
## How far out an icon is drawn, in Unit.RADIUS * its scale.
const ICON_REACH := 1.3
## Within a group's space (in its radius): the star's size, the ring's
## radius, and the largest a ring icon gets.
const GROUP_STAR := 0.34
const GROUP_RING := 0.66
const GROUP_MEMBER_MAX := 0.32
## A battle group sharing its tile with one lone unit: the group gets most
## of the tile - [centre, radius] for the group, then for the lone unit, in
## hex sizes.
const GROUP_AND_ONE := [[Vector2(-0.22, 0), 0.52], [Vector2(0.56, 0), 0.24]]


static func _arrange_group(map: HexMap, space: Array, centre: Vector2, room: float) -> void:
	space[0].set_icon_layout(centre, room * GROUP_STAR / (Unit.RADIUS * ICON_REACH))
	var members := space.slice(1)
	var ring := room * GROUP_RING
	# Side by side round the ring, a small gap between each - and inside the space.
	var reach := minf(room * GROUP_MEMBER_MAX, PI * ring / members.size() * 0.85)
	reach = minf(reach, room - ring)
	var member_scale := reach / (Unit.RADIUS * ICON_REACH)
	for i in members.size():
		var angle := -PI / 2 + TAU * i / members.size()  # From the top, clockwise.
		members[i].set_icon_layout(centre + Vector2(cos(angle), sin(angle)) * ring, member_scale)


## A battle group and one lone unit on a tile (see GROUP_AND_ONE).
static func _arrange_group_and_one(map: HexMap, _h: Vector2i, spaces: Array) -> void:
	var group: Array = spaces[0] if spaces[0].size() > 1 else spaces[1]
	var lone: Unit = (spaces[1] if spaces[0].size() > 1 else spaces[0])[0]
	var g: Array = GROUP_AND_ONE[0]
	var l: Array = GROUP_AND_ONE[1]
	_arrange_group(map, group, g[0] * map.hex_size, g[1] * map.hex_size)
	lone.set_icon_layout(l[0] * map.hex_size, l[1] * map.hex_size / (Unit.RADIUS * ICON_REACH))


## The tile's units as spaces, in a stable order: each a lone unit, or a
## battle group's star followed by its units on the tile.
static func _spaces(units: Array) -> Array:
	_sort(units)
	var stars := {}  # Group id -> its space.
	for u: Unit in units:
		if u is BattleGroupUnit:
			stars[u.id] = [u]
	var spaces := []
	for u: Unit in units:
		if u is BattleGroupUnit:
			spaces.append(stars[u.id])
		elif u.battle_group_id != 0 and stars.has(u.battle_group_id):
			stars[u.battle_group_id].append(u)
		else:
			spaces.append([u])
	return spaces


## Keeps each colony's units together, in a stable order.
static func _sort(units: Array) -> void:
	units.sort_custom(func(a: Unit, b: Unit) -> bool:
		if a.player.id != b.player.id:
			return a.player.id < b.player.id
		return a.display_name < b.display_name)

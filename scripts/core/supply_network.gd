class_name SupplyNetwork
extends RefCounted
## A colony's supply network (Player.network): which tiles its belts link to
## the hub, which extractors produce, and the command points that count.

var player: Player
## Supply network: hex -> next hex towards the hub, for every tile linked
## to the hub through conveyors/extractors (the hub maps to itself).
var _network: Dictionary = {}
## Extractor hexes that were producing last time the network was checked.
var _producing: Dictionary = {}
## Our Supply Depots linked to the hub (see get_build_distance()), as of
## the last update_network().
var _depots: Array[Vector2i] = []


func _init(p_player: Player) -> void:
	player = p_player


## Tiles linked to the hub by belts: the hub, and the belts, extractors,
## FOBs, command points and Supply Depots on its network (see update_network()).
func get_network_tiles() -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for h: Vector2i in _network:
		result.append(h)
	return result


## Flood-fills out from the hub through this player's own conveyors and
## extractors (a rival's belts never carry our resources). Called
## whenever a tile changes.
func update_network() -> void:
	var network := {player.hex: player.hex}
	var frontier: Array[Vector2i] = [player.hex]
	while not frontier.is_empty():
		var current: Vector2i = frontier.pop_front()
		for n in Hex.neighbors(current):
			if network.has(n):
				continue
			var tile := player.map.get_tile(n)
			if tile and Structure.carries_resources(tile.structure) and tile.structure_owner == player.id:
				network[n] = current
				frontier.append(n)
	# Redraw only the tiles whose link to the hub changed (lights, flow arrows).
	for h in network:
		if _network.get(h) != network[h]:
			player.map.mark_dirty(h)
	for h in _network:
		if not network.has(h):
			player.map.mark_dirty(h)
	_network = network
	_depots.clear()
	for h: Vector2i in network:
		if player.map.get_tile(h).structure == Structure.Type.SUPPLY_DEPOT:
			_depots.append(h)

	var producing := {}
	for h in get_producing_extractors():
		producing[h] = true
		if not _producing.has(h):
			var deposit := player.map.get_tile(h).deposit
			player.extractor_connected.emit(h, deposit.type)
			player.unit_event.emit("Extractor at (%d, %d) is connected: %s %s per turn"
				% [h.x, h.y, ResourceDeposit.format_change(player.get_extractor_output(deposit.type)), deposit.get_display_name()])
	for h in _producing:
		if not producing.has(h) and player.map.get_tile(h).has_deposit():
			player.unit_event.emit("Extractor at (%d, %d) lost its connection to the hub" % [h.x, h.y])
	_producing = producing
	player.network_changed.emit()


## The next tile from `h` towards the hub along the supply network (`h`
## itself if it isn't on the network, or is the hub).
func get_network_parent(h: Vector2i) -> Vector2i:
	return _network.get(h, h)


## Whether `h` is linked to the hub by conveyor belts.
func is_supply_connected(h: Vector2i) -> bool:
	return _network.has(h)


## The distance foundations and belts at `h` are priced by (see
## FoundationBuildable.sediment_at()): to the nearest of the hub and our
## Supply Depots linked to it - each depot is a new start point.
func get_build_distance(h: Vector2i) -> int:
	var best := Hex.distance(h, player.hex)
	for depot in _depots:
		best = mini(best, Hex.distance(h, depot))
	return best


## Our Supply Depots linked to the hub.
func get_linked_depots() -> Array[Vector2i]:
	return _depots.duplicate()


## How many of the map's control points have one of our command points on
## them, linked to the hub by belts (only those count towards victory).
func count_linked_command_points() -> int:
	var count := 0
	for h in player.map.control_points:
		var tile := player.map.get_tile(h)
		if tile.structure == Structure.Type.COMMAND_POINT and tile.structure_owner == player.id and is_supply_connected(h):
			count += 1
	return count


## The win condition: linked command points on a majority of the control
## points (CommandPointBuildable.needed_to_win()).
func holds_winning_command_points() -> bool:
	var total := player.map.control_points.size()
	return total > 0 and count_linked_command_points() >= CommandPointBuildable.needed_to_win(total)


## Extractors linked to the hub that still have something to mine.
func get_producing_extractors() -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for h in _network:
		var tile := player.map.get_tile(h)
		if tile.structure == Structure.Type.EXTRACTOR and tile.has_deposit():
			result.append(h)
	return result

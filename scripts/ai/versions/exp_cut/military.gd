extends "res://scripts/ai/versions/exp_hunt/military.gd"
## "Cutting" raids: hunting raids (exp_hunt) where a rival belt is worth 1
## plus 2.5 for every one of that rival's structures it alone links to
## their hub - so a choke point feeding a whole cluster is worth more than
## any single extractor. Worked out every CUT_EVERY turns (a search per
## belt).

const CUT_EVERY := 10

## Hex -> how many of its owner's structures that belt alone links up.
var _cuts := {}
var _cuts_on := -1000


func plan_attack_wave() -> void:
	var turn: int = ai._turn
	if turn - _cuts_on >= CUT_EVERY:
		_cuts_on = turn
		_cuts = {}
		for faction in ai.map.players:
			var rival: Player = ai.map.players[faction]
			if rival != ai.player and not rival.collapsed and ai.player.is_enemy(rival):
				_count_cuts(rival)
	super()


func target_value(type: Structure.Type, h: Vector2i) -> float:
	if type == Structure.Type.CONVEYOR:
		return 1.0 + 2.5 * _cuts.get(h, 0) - 0.3 * Hex.distance(ai.player.hex, h)
	return super(type, h)


## For each of `rival`'s belts, how many of its structures would lose their
## way back to its hub (along its own structures) without it.
func _count_cuts(rival: Player) -> void:
	var owned := {}
	for h in ai.map.tiles:
		var tile: HexTile = ai.map.tiles[h]
		if tile.structure != Structure.Type.NONE and tile.structure_owner == rival.id:
			owned[h] = true
	var total := _reached(rival.hex, owned, null)
	for h: Vector2i in owned:
		if ai.map.get_tile(h).structure != Structure.Type.CONVEYOR:
			continue
		var lost := total - 1 - _reached(rival.hex, owned, h)
		if lost > 0:
			_cuts[h] = lost


## How many of `owned` link to `hub` through each other, leaving out `skip`.
func _reached(hub: Vector2i, owned: Dictionary, skip: Variant) -> int:
	var seen := {hub: true}
	var queue: Array[Vector2i] = [hub]
	var count := 0
	while not queue.is_empty():
		var current: Vector2i = queue.pop_back()
		for n in Hex.neighbors(current):
			if seen.has(n) or not owned.has(n) or n == skip:
				continue
			seen[n] = true
			count += 1
			queue.append(n)
	return count

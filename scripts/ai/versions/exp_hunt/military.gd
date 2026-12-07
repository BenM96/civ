extends "res://scripts/ai/versions/exp_all/military.gd"
## "Hunting" raids: instead of only the nearest structure of the nearest
## rival, every structure of every rival is weighed (target_value()), and
## the party goes for the best one it outnumbers the defenders of. The
## whole army at home goes, as in exp_all.


func plan_attack_wave() -> void:
	var party := _raid_party()
	var infantry := party.filter(func(u: Unit) -> bool: return u.can_take("demolish"))
	if infantry.is_empty():
		return
	var network := ai.player.get_network_tiles()
	var best := {}
	var best_value := -INF
	for h in ai.map.tiles:
		var tile: HexTile = ai.map.tiles[h]
		if tile.structure == Structure.Type.NONE or tile.structure_owner == ai.player.id:
			continue
		if not ai.map.players.has(tile.structure_owner):
			continue
		var rival: Player = ai.map.players[tile.structure_owner]
		if rival.collapsed or not ai.player.is_enemy(rival):
			continue
		var value := target_value(tile.structure, h)
		if value <= best_value:
			continue
		var defenders := defenders_near(rival, h)
		if party.size() <= defenders * defender_factor(tile.structure):
			continue
		var buildable := Structure.get_buildable(tile.structure)
		var near := network.any(func(n: Vector2i) -> bool: return Hex.distance(n, h) <= QrfMission.RANGE)
		var kind := "capture" if near and buildable.can_be_captured else "demolish"
		if kind == "demolish" and not buildable.can_be_demolished:
			kind = "capture"
			if not buildable.can_be_captured:
				continue
		if not _valid_order(infantry[0], kind, h):
			continue
		best_value = value
		best = {"hex": h, "kind": kind, "what": "base" if tile.structure == Structure.Type.FOB else "structure"}
	if not best.is_empty():
		_send_raid(party, infantry, best)


## What hitting a structure of `type` at `h` is worth: depots and FOBs most
## (dear to replace, and they hold an area), then extractors and command
## points, then belts - less 0.3 for every tile from our hub.
func target_value(type: Structure.Type, h: Vector2i) -> float:
	var worth := 0.0
	match type:
		Structure.Type.SUPPLY_DEPOT, Structure.Type.FOB:
			worth = 8.0
		Structure.Type.EXTRACTOR, Structure.Type.COMMAND_POINT:
			worth = 5.0
		Structure.Type.CONVEYOR:
			worth = 1.0
		_:
			return -INF
	return worth - 0.3 * Hex.distance(ai.player.hex, h)


## How many times the defenders we want: twice for an FOB (its Guards fight
## from inside), else once.
func defender_factor(type: Structure.Type) -> int:
	return 2 if type == Structure.Type.FOB else 1

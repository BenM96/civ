class_name StructureStrikes
extends RefCounted
## Hits on hubs, FOBs and Supply Depots this turn - besiegers blasting
## (SiegeMission) and Bombers bombing (CarpetBombMission) - kept on the
## map (HexMap.strikes) as they happen, then turned into a report each for
## the replay (StrikeView): every unit that hit the same structure the same
## way this turn shares one.
##
## A report: {"kind": "demolish" or "bomb", "core": [hex], "hexes": [the
## hex and every tile around it], "units": Combat.describe_units() of the
## attackers and everyone else standing by on those tiles, "events": [],
## "actors": [attacker ids], "attacker": faction, "hub": bool,
## "structure": Structure.Type (NONE for a hub), "owner": faction,
## "health_before", "health_after", "max", "destroyed": bool (flattened -
## only our own base, demolished; besieged ones stop at 0 health and are
## stormed - see SiegeMission), "message"}.
##
## Only a record for the replays: nothing here changes the game.


## What's on `h` that takes hits a bit at a time - a hub, FOB or depot - as
## {"hub", "structure", "owner", "health", "max"}, or {} if nothing.
static func snapshot(map: HexMap, h: Vector2i) -> Dictionary:
	var hub := map.get_player_at(h)
	if hub:
		return {"hub": true, "structure": Structure.Type.NONE, "owner": hub.id, "health": hub.hub_health,
			"max": Hub.MAX_HEALTH}
	var tile := map.get_tile(h)
	if tile == null or not DemolitionBuildable.has_health(tile):
		return {}
	return {"hub": false, "structure": tile.structure, "owner": tile.structure_owner,
		"health": tile.structure_health, "max": FobBuildable.MAX_HEALTH}


## A conveyor belt at `h` as a snapshot() - one hit flattens it - for a
## besieger blowing up the belts round its target (SiegeMission), or {}.
static func snapshot_belt(map: HexMap, h: Vector2i) -> Dictionary:
	var tile := map.get_tile(h)
	if tile == null or tile.structure != Structure.Type.CONVEYOR:
		return {}
	return {"hub": false, "structure": tile.structure, "owner": tile.structure_owner, "health": 1, "max": 1}


## `actor` just hit `h` (`kind`: "demolish" or "bomb"); `before` was
## snapshot() just before. Does nothing if it wasn't a hub, FOB or depot.
static func record(map: HexMap, kind: String, h: Vector2i, actor: Unit, before: Dictionary) -> void:
	if before.is_empty():
		return
	var after := snapshot(map, h)
	var health := 0
	var gone := true  # Flattened (our own base, demolished in one go).
	if not after.is_empty() and after["owner"] == before["owner"] and after["hub"] == before["hub"]:
		health = after["health"]
		gone = false
	map.strikes.append({"kind": kind, "hex": h, "actor": actor, "before": before, "after": health, "gone": gone})


## This turn's strikes (see the top of this file) as reports, in the order
## they happened.
static func reports(map: HexMap) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var by_key := {}
	for strike: Dictionary in map.strikes:
		var key := "%s %s" % [strike["kind"], strike["hex"]]
		if not by_key.has(key):
			var actors: Array[Unit] = []
			by_key[key] = {"first": strike, "actors": actors, "after": strike["after"], "gone": false}
			result.append({"key": key})
		var group: Dictionary = by_key[key]
		var actor: Unit = strike["actor"]
		if not actor in group["actors"]:
			group["actors"].append(actor)
		group["after"] = strike["after"]
		group["gone"] = strike["gone"]
	for i in result.size():
		var group: Dictionary = by_key[result[i]["key"]]
		result[i] = _make_report(map, group["first"], group["actors"], group["after"], group["gone"])
	return result


static func _make_report(map: HexMap, first: Dictionary, actors: Array[Unit], health_after: int, gone: bool) -> Dictionary:
	var h: Vector2i = first["hex"]
	var before: Dictionary = first["before"]
	var hexes: Array[Vector2i] = [h]
	for n in Hex.neighbors(h):
		if map.has_tile(n):
			hexes.append(n)
	var shown: Array[Unit] = actors.duplicate()
	for u in map.get_units_in_world():
		if u in shown or not u.hex in hexes or u.is_inside_fob() or u.health <= 0 or u is BattleGroupUnit:
			continue
		if map.get_player_at(u.hex) != null:
			continue  # Safe inside a hub.
		shown.append(u)
	var core: Array[Vector2i] = [h]
	var attacker: int = actors[0].player.id
	var what := name_of(before)
	var owner_name := Faction.get_display_name(before["owner"])
	var verb := "bombed" if first["kind"] == "bomb" else "demolished" if gone else "blasted"
	var outcome := "destroyed" if gone else "%d/%d health left%s" % [health_after, before["max"],
		" - they'll storm it" if health_after <= 0 else ""]
	var units := Combat.describe_units(shown)
	# An attacker further off (a besieger posted two tiles from the belt it
	# blew up) is shown on the nearest tile of the replay's.
	for u in actors:
		if u.hex in hexes:
			continue
		var nearest: Vector2i = hexes[1] if hexes.size() > 1 else h
		for n in hexes:
			if n != h and Hex.distance(n, u.hex) < Hex.distance(nearest, u.hex):
				nearest = n
		units[u.id]["hex"] = nearest
	return {
		"kind": first["kind"], "core": core, "hexes": hexes, "units": units,
		"events": [], "actors": actors.map(func(u: Unit) -> int: return u.id), "attacker": attacker,
		"hub": before["hub"], "structure": before["structure"], "owner": before["owner"],
		"health_before": before["health"], "health_after": health_after, "max": before["max"],
		"destroyed": gone,
		"message": "%s's %s at (%d, %d) %s by %s: %s" % [owner_name, what, h.x, h.y, verb,
			Faction.get_display_name(attacker).to_lower(), outcome],
	}


## "Central Hub", "FOB" or "Supply Depot", for a snapshot() or report.
static func name_of(info: Dictionary) -> String:
	if info["hub"]:
		return Player.HUB_NAME
	return Structure.get_display_name(info["structure"])

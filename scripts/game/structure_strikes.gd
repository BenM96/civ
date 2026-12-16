class_name StructureStrikes
extends RefCounted
## Hits on hubs, FOBs and Supply Depots this turn - besiegers blasting
## (SiegeMission) and Bombers bombing (CarpetBombMission) - and on other
## colonies' belts and extractors (blown up by besiegers, demolished or
## captured - see snapshot_line()) and anything else a Bomber flattens
## (snapshot_flattened()), kept on the
## map (HexMap.strikes) as they happen, then turned into a report each for
## the replay (StrikeView): every unit that hit the same structure the same
## way this turn shares one.
##
## A report: {"kind": "demolish", "bomb" or "capture", "core": [hex], "hexes": [the
## hex and every tile around it, or snapshot_line()'s], "units": Combat.describe_units() of the
## attackers and everyone else standing by on those tiles, "events": [],
## "actors": [attacker ids], "attacker": faction, "hub": bool,
## "structure": Structure.Type (NONE for a hub), "owner": faction,
## "health_before", "health_after", "max", "destroyed": bool (flattened -
## only our own base, demolished; besieged ones stop at 0 health and are
## stormed - see SiegeMission), "hits": units the bombs hurt
## [{"id", "damage", "hp" (left), "died"}], "area": snapshot_area() of the hexes as
## they were (belts and extractors only, else {}), "siege": the besieged
## hub, FOB or depot a belt was blown up next to (see snapshot_line()) or
## {}, "area_after": the same tiles as the strike left them (else {}),
## "message"}.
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


## Whether `h` is another colony's conveyor belt or extractor, which one
## hit flattens and gets a replay of its own (see snapshot_line()).
static func is_line_target(map: HexMap, h: Vector2i, attacker: int) -> bool:
	var tile := map.get_tile(h)
	return tile != null and tile.structure in [Structure.Type.CONVEYOR, Structure.Type.EXTRACTOR] \
		and tile.structure_owner != attacker and tile.structure_owner != Faction.NONE


## A conveyor belt or extractor at `h` as a snapshot() - one hit flattens it
## - or {}: a besieger blowing up the belts round `siege_target`
## (SiegeMission), or a Demolish order (null). It also keeps the replay's
## tiles ("hexes": the belt's and, in a siege, the target's, with the tiles
## round them) as they look now, belts and all ("area" - see
## snapshot_area()), and the besieged hub, FOB or depot as a snapshot()
## plus its "hex" ("siege", or {}).
static func snapshot_line(map: HexMap, h: Vector2i, siege_target: Variant = null) -> Dictionary:
	var tile := map.get_tile(h)
	if tile == null or not tile.structure in [Structure.Type.CONVEYOR, Structure.Type.EXTRACTOR]:
		return {}
	var hexes: Array[Vector2i] = [h]
	var centres: Array[Vector2i] = [h]
	if siege_target != null:
		centres.append(siege_target)
	for c in centres:
		for n in [c] + Hex.neighbors(c):
			if map.has_tile(n) and not n in hexes:
				hexes.append(n)
	var siege := {}
	if siege_target != null:
		siege = snapshot(map, siege_target)
		siege["hex"] = siege_target
	return {"hub": false, "structure": tile.structure, "owner": tile.structure_owner, "health": 1, "max": 1,
		"hexes": hexes, "area": snapshot_area(map, hexes), "siege": siege}


## Anything else man-made on `h` a Bomber flattens (a belt, an extractor, a
## foundation, a bridge...) as a snapshot() that one hit destroys, with the
## tile and every tile round it as they look now ("hexes", "area" - as
## snapshot_line()) and "name" (what's there, e.g. "Extractor and
## Foundation"), or {} if there's nothing.
static func snapshot_flattened(map: HexMap, h: Vector2i) -> Dictionary:
	var tile := map.get_tile(h)
	if tile == null or not DemolitionBuildable.is_man_made(tile):
		return {}
	var hexes: Array[Vector2i] = [h]
	for n in Hex.neighbors(h):
		if map.has_tile(n):
			hexes.append(n)
	return {"hub": false, "structure": tile.structure, "owner": tile.structure_owner, "health": 1, "max": 1,
		"hexes": hexes, "area": snapshot_area(map, hexes), "siege": {}, "name": DemolitionBuildable.describe(tile)}


## A battle report's tiles (its hexes and every tile round its first core
## hex) as snapshot_area(), taken when the battle is fought: its replay
## (BattleView) draws them as they were then, not after this turn's
## bombing, blasts and building (which happen later in the turn).
static func snapshot_battle(map: HexMap, report: Dictionary) -> Dictionary:
	var hexes: Array[Vector2i] = []
	for h: Vector2i in report["hexes"] + Hex.neighbors(report["core"][0]):
		if map.has_tile(h) and not h in hexes:
			hexes.append(h)
	return snapshot_area(map, hexes)


## `hexes` as the map draws them now, for a replay to draw later as they
## were: hex -> {"tile": a copy of the HexTile, "hub": the faction whose hub
## is there or Faction.NONE, "belt": ConveyorBuildable.belt_picture() if the
## map draws belt links there, else {}}.
static func snapshot_area(map: HexMap, hexes: Array[Vector2i]) -> Dictionary:
	var area := {}
	for h in hexes:
		var tile := map.get_tile(h)
		var copy := HexTile.new(h, tile.terrain)
		copy.deposit = tile.deposit
		copy.structure = tile.structure
		copy.structure_owner = tile.structure_owner
		copy.structure_health = tile.structure_health
		copy.control_point = tile.control_point
		var hub := map.get_player_at(h)
		var belt := {}
		var owner := map.drawn_belt_owner(h)
		if owner != HexMap.NO_BELT:
			belt = ConveyorBuildable.belt_picture(map, h, owner)
		area[h] = {"tile": copy, "hub": hub.id if hub else Faction.NONE, "belt": belt}
	return area


## `actor` just hit `h` (`kind`: "demolish", "bomb" or "capture"); `before` was
## snapshot() just before. Does nothing if it wasn't a hub, FOB or depot.
## hits: units its bombs hurt (see CarpetBombMission._bomb_units()).
static func record(map: HexMap, kind: String, h: Vector2i, actor: Unit, before: Dictionary,
		hits: Array[Dictionary] = []) -> void:
	if before.is_empty():
		return
	if before.has("hexes") and not before.has("area_after"):
		before["area_after"] = snapshot_area(map, before["hexes"])  # As it leaves them.
	elif not before.has("hexes") and not before.has("around"):
		# A hub, FOB or depot: the tiles round it as they are now (its
		# extractors and belts...), for its replay to draw ("around").
		var round_it: Array[Vector2i] = []
		for n in Hex.neighbors(h):
			if map.has_tile(n):
				round_it.append(n)
		before["around"] = snapshot_area(map, round_it)
	var after := snapshot(map, h)
	var health := 0
	var gone := true  # Flattened (our own base, demolished in one go).
	if not after.is_empty() and after["owner"] == before["owner"] and after["hub"] == before["hub"]:
		health = after["health"]
		gone = false
	map.strikes.append({"kind": kind, "hex": h, "actor": actor, "before": before, "after": health, "gone": gone,
		"hits": hits})


## "Cyan colony's FOB", or just "Foundation" for something nobody owns.
static func owned_name(info: Dictionary) -> String:
	if int(info["owner"]) == Faction.NONE:
		return name_of(info)
	return "%s's %s" % [Faction.get_display_name(info["owner"]), name_of(info)]


## This turn's strikes (see the top of this file) as reports, in the order
## they happened.
static func reports(map: HexMap) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var by_key := {}
	for strike: Dictionary in map.strikes:
		var key := "%s %s" % [strike["kind"], strike["hex"]]
		if not by_key.has(key):
			var actors: Array[Unit] = []
			var hits: Array[Dictionary] = []
			by_key[key] = {"first": strike, "actors": actors, "after": strike["after"], "gone": false, "hits": hits}
			result.append({"key": key})
		var group: Dictionary = by_key[key]
		var actor: Unit = strike["actor"]
		if not actor in group["actors"]:
			group["actors"].append(actor)
		group["after"] = strike["after"]
		group["gone"] = strike["gone"]
		group["hits"].append_array(strike["hits"])
	for i in result.size():
		var group: Dictionary = by_key[result[i]["key"]]
		result[i] = _make_report(map, group["first"], group["actors"], group["after"], group["gone"], group["hits"])
	return merge_demolitions(result)


## How close (in tiles) belts and extractors one colony blows up in a turn
## must be to share a replay (see merge_demolitions()).
const SAME_AREA := 2


## Belts and extractors one colony blew up close together this turn
## (within SAME_AREA of another, or round the same besieged base) are one
## replay: every unit runs up to its own target, and they all go up at once.
## Captures close together are merged the same way (never with blasts):
## every flag changes at once.
## The merged report has every target in "core" and "targets" (hex -> the
## ids of the units that blew it up), and each one's own message in
## "messages"; the rest as the first one's, with the tiles, units and
## snapshots of them all (the earliest snapshot of a tile wins, so it shows
## as it was before any of them went up).
static func merge_demolitions(reports: Array[Dictionary]) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for report in reports:
		var merged := false
		if _is_line_demolition(report):
			for other in result:
				if _is_line_demolition(other) and _same_area(other, report):
					_absorb(other, report)
					merged = true
					break
		if not merged:
			if _is_line_demolition(report):
				report["targets"] = {report["core"][0]: report["actors"].duplicate()}
				report["messages"] = [report["message"]]
			result.append(report)
	return result


static func _is_line_demolition(report: Dictionary) -> bool:
	return report["kind"] in ["demolish", "capture"] and report["destroyed"] and not report["area"].is_empty() \
			and int(report["max"]) == 1


static func _same_area(a: Dictionary, b: Dictionary) -> bool:
	if a["attacker"] != b["attacker"] or a["kind"] != b["kind"]:
		return false
	if not a["siege"].is_empty() and not b["siege"].is_empty() and a["siege"]["hex"] == b["siege"]["hex"]:
		return true
	for x: Vector2i in a["core"]:
		for y: Vector2i in b["core"]:
			if Hex.distance(x, y) <= SAME_AREA:
				return true
	return false


## Folds line demolition `other` into `into` (see merge_demolitions()).
static func _absorb(into: Dictionary, other: Dictionary) -> void:
	var h: Vector2i = other["core"][0]
	into["core"].append(h)
	into["targets"][h] = other["actors"].duplicate()
	for x: Vector2i in other["hexes"]:
		if not x in into["hexes"]:
			into["hexes"].append(x)
	for x in other["area"]:
		if not into["area"].has(x):
			into["area"][x] = other["area"][x]
	for x in other["area_after"]:  # The latest after-look wins: every capture shows done.
		into["area_after"][x] = other["area_after"][x]
	for id in other["units"]:
		# A unit that blew this one up stands where this replay put it.
		if not into["units"].has(id) or id in other["actors"]:
			into["units"][id] = other["units"][id]
	for id: int in other["actors"]:
		if not id in into["actors"]:
			into["actors"].append(id)
	if into["siege"].is_empty():
		into["siege"] = other["siege"]
	into["messages"].append(other["message"])
	into["message"] = "\n".join(into["messages"])


static func _make_report(map: HexMap, first: Dictionary, actors: Array[Unit], health_after: int, gone: bool,
		hits: Array[Dictionary]) -> Dictionary:
	var h: Vector2i = first["hex"]
	var before: Dictionary = first["before"]
	var hexes: Array[Vector2i] = [h]
	if before.has("hexes"):
		hexes.assign(before["hexes"])
	else:
		for n in Hex.neighbors(h):
			if map.has_tile(n):
				hexes.append(n)
	var siege: Dictionary = before.get("siege", {})
	var shown: Array[Unit] = actors.duplicate()
	for hit in hits:
		if not hit["unit"] in shown:
			shown.append(hit["unit"])  # The dead too, to be seen dying.
	for u in map.get_units_in_world():
		if u in shown or not u.hex in hexes or u.is_inside_fob() or u.health <= 0 or u is BattleGroupUnit:
			continue
		if map.get_player_at(u.hex) != null:
			continue  # Safe inside a hub.
		shown.append(u)
	var core: Array[Vector2i] = [h]
	var attacker: int = actors[0].player.id
	var verb := "bombed" if first["kind"] == "bomb" else ("blown up" if not siege.is_empty() else "demolished") if gone else "blasted"
	if first["kind"] == "capture":
		verb = "captured"
	var outcome := "destroyed" if gone else "%d/%d health left%s" % [health_after, before["max"],
		" - they'll storm it" if health_after <= 0 else ""]
	var units := Combat.describe_units(shown)
	# Each unit hit as it was before the first bomb, then every hit on it.
	var hit_list: Array[Dictionary] = []
	var killed := 0
	for hit in hits:
		var u: Unit = hit["unit"]
		if not hit_list.any(func(e: Dictionary) -> bool: return e["id"] == u.id):
			units[u.id]["hp"] = hit["hp_before"]
		hit_list.append({"id": u.id, "damage": hit["damage"], "hp": hit["hp_before"] - hit["damage"], "died": hit["died"]})
		if hit["died"]:
			killed += 1
	var hit_text := ""
	if not hits.is_empty():
		var hurt := {}
		for hit in hits:
			hurt[hit["unit"]] = true
		hit_text = ", hitting %d unit%s%s" % [hurt.size(), "" if hurt.size() == 1 else "s",
			" (%d killed)" % killed if killed > 0 else ""]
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
	var message := "%s at (%d, %d)%s %s by %s: %s" % [owned_name(before), h.x, h.y,
		"" if siege.is_empty() else " outside their besieged %s" % name_of(siege), verb,
		Faction.get_display_name(attacker).to_lower(), outcome + hit_text]
	if first["kind"] == "capture":
		message = "%s at (%d, %d) captured by %s" % [owned_name(before), h.x, h.y, Faction.get_display_name(attacker).to_lower()]
	return {
		"kind": first["kind"], "core": core, "hexes": hexes, "units": units,
		"events": [], "actors": actors.map(func(u: Unit) -> int: return u.id), "attacker": attacker,
		"hub": before["hub"], "structure": before["structure"], "owner": before["owner"],
		"health_before": before["health"], "health_after": health_after, "max": before["max"],
		"destroyed": gone, "area": before.get("area", {}), "area_after": before.get("area_after", {}),
		"around": before.get("around", {}),
		"siege": siege, "hits": hit_list,
		"name": before.get("name", ""),
		"message": message,
	}


## "Central Hub", "FOB" or "Supply Depot" (or what was bombed - see
## snapshot_flattened()), for a snapshot() or report.
static func name_of(info: Dictionary) -> String:
	if info.get("name", "") != "":
		return info["name"]
	if info["hub"]:
		return Player.HUB_NAME
	return Structure.get_display_name(info["structure"])

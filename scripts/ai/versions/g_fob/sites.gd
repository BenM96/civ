extends AiSites
## The "g_fob" version's sites: FOBs (which need no belt) can go on any
## open land tile, not only our belt tiles; covering 2 things is enough
## (the base AI wants 3); and among equally good sites the one nearest the
## nearest rival's hub wins (a front line), not the one nearest our hub.

const MIN_COVER := 2


func pick_fob_site() -> Variant:
	var player := ai.player
	var map := ai.map
	var fob := player.get_buildable(FobBuildable.ID)
	var bases: Array[Vector2i] = [player.hex]
	bases.append_array(player.fobs.get_fob_bases())
	var covered := func(h: Vector2i) -> bool:
		return bases.any(func(b: Vector2i) -> bool: return Hex.distance(b, h) <= QrfMission.RANGE)
	var exposed: Array[Vector2i] = []
	for h in player.get_producing_extractors():
		if not covered.call(h):
			exposed.append(h)
	if exposed.is_empty():
		return null
	var items: Array[Vector2i] = []
	for h in map.tiles:
		if covered.call(h):
			continue
		var tile: HexTile = map.tiles[h]
		var ours := tile.structure_owner == player.id
		if ours and tile.structure in [Structure.Type.EXTRACTOR, Structure.Type.COMMAND_POINT, Structure.Type.SUPPLY_DEPOT]:
			items.append(h)
		elif tile.structure == Structure.Type.NONE and (tile.has_deposit() or tile.control_point):
			items.append(h)
	var rival: Player = ai._nearest_rival()
	var front: Vector2i = rival.hex if rival else player.hex
	# Every tile within QRF range of an exposed extractor.
	var candidates := {}
	for e in exposed:
		for h in Hex.within(e, QrfMission.RANGE):
			candidates[h] = true
	var scored: Array = []
	for h: Vector2i in candidates:
		if h == player.hex or not map.tiles.has(h) or fob.get_site_reason(map, h) != "":
			continue
		var count := items.filter(func(i: Vector2i) -> bool: return Hex.distance(i, h) <= QrfMission.RANGE).size()
		if count >= MIN_COVER:
			scored.append([count, -Hex.distance(h, front), h])
	scored.sort_custom(func(a: Array, b: Array) -> bool:
		return a[0] > b[0] or (a[0] == b[0] and (a[1] > b[1] or (a[1] == b[1] and Hex.less(a[2], b[2])))))
	# The best one a Builder can walk to.
	for entry in scored.slice(0, 8):
		if not map.find_path(player.hex, entry[2], player.id).is_empty():
			return entry[2]
	return null

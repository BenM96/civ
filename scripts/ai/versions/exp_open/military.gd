extends AiMilitary
## The expansion versions' military: while we're expanding against a rival
## (AiController.target_rival), raids go for that rival's structures in the
## region first - captured if they can be (our depot's belts link them up),
## else demolished.


func _pick_raid_target(rival: Player, strength: int, infantry: Unit) -> Dictionary:
	var target: Variant = ai.expansion_target
	if target != null and ai.target_rival == rival:
		var structures: Array[Vector2i] = []
		for h in Hex.within(target, ai.REGION_RADIUS + 1):
			var tile := ai.map.get_tile(h)
			if tile and tile.structure_owner == rival.id and tile.structure != Structure.Type.NONE \
					and tile.structure != Structure.Type.FOB:
				structures.append(h)
		structures.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
			var da := Hex.distance(a, target)
			var db := Hex.distance(b, target)
			return da < db or (da == db and Hex.less(a, b)))
		for h in structures:
			var buildable := Structure.get_buildable(ai.map.get_tile(h).structure)
			var kind := "capture" if buildable.can_be_captured else "demolish"
			if kind == "demolish" and not buildable.can_be_demolished:
				continue
			if _valid_order(infantry, kind, h):
				return {"hex": h, "kind": kind, "what": "structure"}
	return super(rival, strength, infantry)

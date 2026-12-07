extends "res://scripts/ai/versions/exp_open/controller.gd"
## AI version "exp_raid": "exp_open" turned aggressive - its second base
## goes where a rival already has extractors, so it can take them. A
## region is worth its open deposits plus 3 for each of one rival's
## extractors there, less a little for the distance and for how big that
## rival's army is. Its raids then go for that rival's structures in the
## region (captured where they can be - see military.gd), and the FOB and
## depot go up there to hold and link them.


## The rival with the most extractors in the region, and how many: [faction, count].
func _main_rival(stats: Dictionary) -> Array:
	var best := [-1, 0]
	for faction in stats["rival_extractors"]:
		var count: int = stats["rival_extractors"][faction]
		if count > best[1] or (count == best[1] and faction < best[0]):
			best = [faction, count]
	return best


func max_distance() -> int:
	return 18


func region_value(stats: Dictionary) -> float:
	if stats["rival_hub"] < 6:
		return -INF  # Not right on top of their hub.
	var main := _main_rival(stats)
	if main[0] < 0:
		return -INF
	var rival: Player = map.players[main[0]]
	var army := 0
	for u in rival.units:
		if u.fights and u.unit_type != Unit.UnitType.CIVILIAN:
			army += 1
	return stats["open"] + 3.0 * main[1] - 0.4 * stats["distance"] - 0.3 * army


func region_rival(stats: Dictionary) -> Player:
	var main := _main_rival(stats)
	return map.players[main[0]] if main[0] >= 0 else null

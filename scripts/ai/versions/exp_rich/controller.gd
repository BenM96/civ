extends "res://scripts/ai/versions/exp_open/controller.gd"
## AI version "exp_rich": "exp_open" that goes for the richest region it
## can - Electrum and Gold count for much more, distance counts for less,
## and contested land is allowed (each rival structure there only takes a
## little off, and only a rival hub right next to it rules it out).


func deposit_weight(type: ResourceDeposit.Type) -> float:
	match type:
		ResourceDeposit.Type.ELECTRUM:
			return 4.0
		ResourceDeposit.Type.GOLD:
			return 3.0
		ResourceDeposit.Type.BIOMASS:
			return 1.0
	return 1.5


func max_distance() -> int:
	return 20


func region_value(stats: Dictionary) -> float:
	if stats["rival_hub"] < 7 or stats["open_count"] < 2:
		return -INF
	var rival := 0
	for faction in stats["rival_structures"]:
		rival += stats["rival_structures"][faction]
	return stats["open"] - 0.3 * stats["distance"] - 1.0 * rival

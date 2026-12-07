extends "res://scripts/ai/versions/exp_early/controller.gd"
## AI version "exp_cluster": "exp_early" that only sets up a second base
## where there's a real cluster - 3 or more open deposits - and values each
## deposit more the bigger the cluster is (an FOB and a depot are only worth
## it for a lot of extractors).


func region_value(stats: Dictionary) -> float:
	if not stats["rival_structures"].is_empty() or stats["rival_hub"] < RIVAL_HUB_KEEP_OFF:
		return -INF
	if stats["open_count"] < 3:
		return -INF
	return stats["open"] * (1.0 + 0.1 * stats["open_count"]) - 0.6 * stats["distance"]

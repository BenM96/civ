extends "res://scripts/ai/versions/tk/controller.gd"
## AI version "tk_soft": "tk" that picks the softest areas - each defender
## nearby counts 3 against an area (1.5 in "tk"), distance counts less,
## and it starts with a smaller army (4).

const SOFT_ARMY := 4


func area_value(center: Vector2i, rival: Player) -> float:
	var value := super(center, rival)
	if value == -INF:
		return value
	# super() took off 1.5 per defender and 0.4 per tile: make those 3 and 0.25.
	return value - 1.5 * area_defenders(center, rival) + 0.15 * Hex.distance(player.hex, center)


func takeover_army() -> int:
	return SOFT_ARMY

extends "res://scripts/ai/versions/tk_army/military.gd"
## The "tk_elec" military: as "tk_army", but it trains the best unit it can
## afford now - the one doing most damage to the army of the rival it's
## after, the dearer on a tie. If it can't afford any, it saves up for the
## best of them all.


func _next_army_unit() -> UnitBlueprint:
	var trainable: Array = []
	var affordable: Array = []
	for bp in ai.player.blueprints:
		if bp.unit_type == Unit.UnitType.CIVILIAN or ai.player.get_training_refusal(bp) != "":
			continue
		trainable.append(bp)
		if ai.budget.affordable(ai.player.get_training_cost(bp)):
			affordable.append(bp)
	if trainable.is_empty():
		return null
	return _strongest(affordable if not affordable.is_empty() else trainable)


## Of `choices`, the one doing the most damage against the army of the
## rival we're after (as _best_counter()), the dearer on a tie.
func _strongest(choices: Array) -> UnitBlueprint:
	var enemy_types := {}
	var rival := ai._target_rival()
	if rival:
		for u in rival.units:
			if u.unit_type != Unit.UnitType.CIVILIAN:
				enemy_types[u.unit_type] = enemy_types.get(u.unit_type, 0) + 1
		if enemy_types.is_empty():
			for u in rival.units:
				enemy_types[u.unit_type] = enemy_types.get(u.unit_type, 0) + 1
	var best: UnitBlueprint = null
	var best_score := -1
	var best_price := 0
	for bp: UnitBlueprint in choices:
		var score := 0
		for type in enemy_types:
			score += enemy_types[type] * bp.get_damage(type)
		var price := Cost.total(bp.base_cost)
		if score > best_score or (score == best_score and price > best_price):
			best = bp
			best_score = score
			best_price = price
	return best

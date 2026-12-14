extends "res://scripts/ai/versions/tk/military.gd"
## The "tk_army" military (see the controller): an even mix of every
## unit it can train, units before more hub buildings, and a raid whenever
## its whole army is at full health even with no target it can beat.

## The smallest party sent on a raid it can't expect to win.
const MIN_LONG_SHOT := 2


## Trains first, then orders hub buildings with what's left (see
## economy.gd's aim_buildings()).
func aim_army() -> void:
	super()
	ai.economy.aim_buildings_after_army()


## The unit we have fewest of (counting any in training) among every
## fighting unit we can train - affordable now or once we've saved up -
## so the army keeps an even mix. Ties go to the first in the training list.
func _next_army_unit() -> UnitBlueprint:
	var counts := {}
	for u in ai.player.units:
		counts[u.unit_name] = counts.get(u.unit_name, 0) + 1
	for t in ai.player.training_queue:
		counts[t.blueprint.unit_name] = counts.get(t.blueprint.unit_name, 0) + 1
	var best: UnitBlueprint = null
	var fewest := 0
	for bp in ai.player.blueprints:
		if bp.unit_type == Unit.UnitType.CIVILIAN:
			continue
		var reason := ai.player.get_training_refusal(bp)
		if reason != "" and not reason.begins_with("need "):
			continue  # Locked (a tech or building missing), or at its limit.
		var have: int = counts.get(bp.unit_name, 0)
		if best == null or have < fewest:
			best = bp
			fewest = have
	return best


## Raids as "tk" does; and if that sent nobody, with the whole army at full
## health (so nothing's threatening us) and no takeover gathering, the
## party at home goes anyway - at the target with the fewest defenders.
func plan_attack_wave() -> void:
	super()
	if ai.takeover_area != null and ai.staging_fob() != null:
		return  # Gathering for a takeover.
	if not ai.army_at_full_health():
		return
	var party := _raid_party()
	var infantry := party.filter(func(u: Unit) -> bool: return u.can_take("demolish"))
	if party.size() < MIN_LONG_SHOT or infantry.is_empty():
		return
	var best: Dictionary = {}
	var fewest := 0
	for rival in ai._rivals_by_distance():
		var target := _pick_raid_target(rival, party.size(), infantry[0])
		if target.is_empty():
			continue
		var defenders := defenders_near(rival, target["hex"])
		if best.is_empty() or defenders < fewest:
			best = target
			fewest = defenders
	if not best.is_empty():
		_send_raid(party, infantry, best)

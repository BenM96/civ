class_name RepairMission
extends BuildMission
## A Builder's repair: take FobRepairBuildable.COST (5 Titanium, 5
## Sediment) to one of our damaged FOBs or Supply Depots, work there a turn
## and restore 1 of its health, then come home - and go again, until it's
## back to full health (see complete()). If it is
## already back to full (or gone) when it gets there, it brings the
## materials home again.


func _init(p_target: Vector2i) -> void:
	super(p_target, FobRepairBuildable.new())


static func kind_name() -> String:
	return "repair"


static func create(_player: Player, _kind: String, p_target: Vector2i) -> Mission:
	return RepairMission.new(p_target)


## Only on offer while one of our FOBs or Supply Depots is damaged (and we
## can pay).
static func menu_choices(player: Player, _unit: Unit) -> Array:
	var damaged := player.fobs.has_damaged()
	var affordable := player.can_afford(FobRepairBuildable.COST)
	var why := "" if damaged and affordable else ("None of your FOBs or Supply Depots is damaged." if not damaged \
		else "Can't afford: needs %s." % Cost.format(FobRepairBuildable.COST))
	return [["repair", "Repair (%s)" % Cost.format(FobRepairBuildable.COST),
		"Pick one of your damaged FOBs or Supply Depots: takes the materials there, works a turn and restores 1 of its %d health, then comes home - and goes again until it's fully repaired (waiting while you can't pay)." % FobBuildable.MAX_HEALTH,
		damaged and affordable, why]]


static func needs_target(_player: Player, _kind: String) -> bool:
	return true


static func target_hint(_player: Player, _kind: String) -> String:
	return "one of your damaged FOBs or Supply Depots to repair"


func get_display_name() -> String:
	return "Repair"


## What's being repaired: "the FOB" or "the Supply Depot".
func _what() -> String:
	var tile := unit.map.get_tile(target) if unit else null
	if tile and tile.structure == Structure.Type.SUPPLY_DEPOT:
		return "the Supply Depot"
	return "the FOB"


func get_kind() -> String:
	return "repair"


func get_description() -> String:
	return "Repair %s at (%d, %d)" % [_what(), target.x, target.y]


func get_progress_text() -> String:
	if is_working():
		return "Repairing %s at (%d, %d)" % [_what(), target.x, target.y]
	return "Heading to repair %s at (%d, %d) (%d turn(s) to arrive)" % [
		_what(), target.x, target.y, unit.estimate_turns(unit.get_remaining_path())]


func get_completion_text() -> String:
	var owner := unit.player if unit else null
	if owner:
		return "repaired %s at (%d, %d) (%d/%d health)" % [
			_what(), target.x, target.y, owner.fobs.get_health(target), FobBuildable.MAX_HEALTH]
	return "repaired %s at (%d, %d)" % [_what(), target.x, target.y]


func get_invalid_reason(u: Unit) -> String:
	var tile := u.map.get_tile(target)
	if tile == null or not DemolitionBuildable.has_health(tile) or tile.structure_owner != u.player.id:
		return "pick one of your FOBs or Supply Depots"
	if u.player.fobs.is_besieged(target):
		return "it's under siege - Builders wait until the siege is lifted"
	return super(u)


## Builders keep away from a siege: if the FOB or depot comes under siege
## while one is on the way (or working), it turns back - and goes again
## once the siege is lifted (see UnitDuties.repeat_orders()).
func prepare() -> void:
	if unit.player.fobs.is_besieged(target):
		if unit.repeats_left == 0:
			unit.set_repeats(target, 1)
		fail("%s came under siege - back once it's lifted" % unit.player.fobs.place_name(target))
		return
	super()


## Done a repair: if the FOB or depot still isn't back to full, the Builder
## goes again once home (one more repeat each time - see
## UnitDuties.repeat_orders(), which waits until we can pay), and so on
## until it's fully repaired.
func complete() -> void:
	super()
	if unit and unit.repeats_left == 0 and _still_damaged():
		unit.set_repeats(target, 1)


func _still_damaged() -> bool:
	var tile := unit.map.get_tile(target)
	return tile != null and tile.structure_owner == unit.player.id and DemolitionBuildable.has_health(tile) \
		and tile.structure_health < FobBuildable.MAX_HEALTH

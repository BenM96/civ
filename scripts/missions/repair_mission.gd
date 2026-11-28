class_name RepairMission
extends BuildMission
## A Builder's FOB repair: take FobRepairBuildable.COST (5 Titanium, 5
## Sediment) to one of our damaged FOBs, work there a turn and restore 1 of
## its health, then come home. Repeat it to restore more. If the FOB is
## already back to full (or gone) when it gets there, it brings the
## materials home again.


func _init(p_target: Vector2i) -> void:
	super(p_target, FobRepairBuildable.new())


static func kind_name() -> String:
	return "repair"


static func create(_player: Player, _kind: String, p_target: Vector2i) -> Mission:
	return RepairMission.new(p_target)


static func menu_choices(player: Player, _unit: Unit) -> Array:
	return [["repair", "Repair FOB (%s)" % ResourceDeposit.format_cost(FobRepairBuildable.COST),
		"Pick one of your damaged FOBs: takes the materials there, works a turn and restores 1 of its %d health, then comes home. Repeat it to restore more." % Player.FOB_MAX_HEALTH,
		player.can_afford(FobRepairBuildable.COST)]]


static func needs_target(_player: Player, _kind: String) -> bool:
	return true


static func target_hint(_player: Player, _kind: String) -> String:
	return "one of your damaged FOBs to repair"


func get_display_name() -> String:
	return "Repair FOB"


func get_kind() -> String:
	return "repair"


func get_description() -> String:
	return "Repair the FOB at (%d, %d)" % [target.x, target.y]


func get_progress_text() -> String:
	if is_working():
		return "Repairing the FOB at (%d, %d)" % [target.x, target.y]
	return "Heading to repair the FOB at (%d, %d) (%d turn(s) to arrive)" % [
		target.x, target.y, unit.estimate_turns(unit.get_remaining_path())]


func get_completion_text() -> String:
	var owner := unit.player if unit else null
	if owner:
		return "repaired the FOB at (%d, %d) (%d/%d health)" % [
			target.x, target.y, owner.get_fob_health(target), Player.FOB_MAX_HEALTH]
	return "repaired the FOB at (%d, %d)" % [target.x, target.y]


func get_invalid_reason(u: Unit) -> String:
	var tile := u.map.get_tile(target)
	if tile == null or tile.structure != Structure.Type.FOB or tile.structure_owner != u.player.id:
		return "pick one of your FOBs"
	return super(u)

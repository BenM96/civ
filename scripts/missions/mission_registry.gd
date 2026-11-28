class_name MissionRegistry
extends RefCounted
## Every kind of mission, and the lookups that go through them: making a
## mission from an order kind (orders, saves, repeats), Mission Briefing's
## dropdown, and whether (and what) the player picks on the map. Each mission
## holds its own info (see "Mission info" in Mission); this only lists them.
##
## A kind is the mission's kind_name(), sometimes with more after a ":"
## ("build:<buildable id>", "escort:<unit id>").
##
## To add a mission: add its script to all(). Which units can do it is in
## each unit's allowed_missions.


## Every mission, in the order Mission Briefing lists them. (A Battle Group
## unit's own mission is never offered - no unit lists it as allowed.)
static func all() -> Array[GDScript]:
	return [MoveMission, EscortMission, SortieMission, InterceptMission, CarpetBombMission,
		QrfMission, RegroupMission, CaptureMission, HarvestMission, ResearchMission, BuildMission,
		RepairMission, DemolishMission, BattleGroupMission]


## The mission script for order kind `kind`, or null if there's none.
static func find(kind: String) -> GDScript:
	var first := kind.get_slice(":", 0)
	for script in all():
		if script.kind_name() == first:
			return script
	return null


## Makes the mission for order kind `kind` aimed at `target` (ignored by
## missions with no target tile). Returns null for an unknown kind.
static func create(player: Player, kind: String, target: Vector2i) -> Mission:
	var script := find(kind)
	return script.create(player, kind, target) if script else null


## Every mission `unit` may be given, as Mission Briefing's dropdown entries
## (see Mission.menu_choices()), in dropdown order.
static func menu_choices(player: Player, unit: Unit) -> Array:
	var choices := []
	for script in all():
		if unit.can_take(script.kind_name()):
			choices.append_array(script.menu_choices(player, unit))
	return choices


## Whether order kind `kind` needs a tile picked on the map.
static func needs_target(player: Player, kind: String) -> bool:
	var script := find(kind)
	return script.needs_target(player, kind) if script else true


## What the player picks on the map for `kind`, as in "Choose <this> for
## Infantry 1".
static func target_hint(player: Player, kind: String) -> String:
	var script := find(kind)
	return script.target_hint(player, kind) if script else "a destination"

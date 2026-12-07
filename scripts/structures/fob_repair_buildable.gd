class_name FobRepairBuildable
extends Buildable
## Not something you build, but it works exactly like a build job: a Builder
## brings COST to a damaged FOB or Supply Depot, works there a turn and
## restores 1 of its health (see Player.fobs.repair()). Used by RepairMission.

const ID := "fob_repair"
const COST := {ResourceDeposit.Type.TITANIUM: 5, ResourceDeposit.Type.SEDIMENT: 5}


func _init() -> void:
	id = ID
	display_name = "FOB Repair"
	cost = COST.duplicate()
	build_turns = 1
	site_name = "a damaged FOB or Supply Depot"


func get_invalid_reason(map: HexMap, h: Vector2i) -> String:
	var tile := map.get_tile(h)
	if tile == null or not DemolitionBuildable.has_health(tile):
		return "there's no FOB or Supply Depot there"
	var owner: Player = map.players.get(tile.structure_owner)
	if owner == null or owner.fobs.get_health(h) >= FobBuildable.MAX_HEALTH:
		return "that %s isn't damaged" % Structure.get_display_name(tile.structure)
	return ""


func apply(map: HexMap, h: Vector2i, _owner_faction: int) -> void:
	var owner: Player = map.players.get(map.get_tile(h).structure_owner)
	if owner:
		owner.fobs.repair(h)

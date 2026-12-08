class_name Visibility
extends RefCounted
## Fog of war: which tiles a colony can see. Everything else is in the fog,
## where the player still sees the ground and structures - in the colour of
## whoever owned them when last seen, or NEUTRAL_COLOR if never seen (see
## HexMap.shown_owner()) - and no units. The map shows the local player's
## view (HexMap.set_seen(), refreshed by Game every turn).
##
## What gives vision (a colony sees what its allies see too):
##   - every unit out on the map: its tile and the tiles around it;
##   - the hub: its tile and the tiles around it;
## and, once the colony has CCTV (tier 1 - see Tech.structure_vision):
##   - every FOB: its tile and the tiles around it;
##   - every extractor linked to the hub: its tile and the tiles around it;
##   - every belt linked to the hub: its own tile.
## Radar Masts (Tech.vision_bonus, see Player.get_vision_bonus()) adds 1 to
## the range of every structure, the hub's included.
##
## Only what the player is shown is fogged: the AI still sees everything,
## except that its aircraft only go for targets in its own view (see
## AiController.seen). Patrols (anyone's) only chase enemies their colony
## can see (see PatrolMission).

## How far each thing sees (0 = just its own tile).
const UNIT_RANGE := 1
const HUB_RANGE := 1
const FOB_RANGE := 1
const EXTRACTOR_RANGE := 1
const BELT_RANGE := 0
## Structures, hubs and units of colonies the player can't see are drawn in
## this instead of their owner's colour.
const NEUTRAL_COLOR := Color(0.62, 0.6, 0.58)


## Every tile `viewer` (and its allies) can see: Vector2i -> true.
static func compute(map: HexMap, viewer: Player) -> Dictionary:
	var seen := {}
	for colony: Player in map.players.values():
		if colony.collapsed or not viewer.is_ally(colony):
			continue
		var bonus := colony.get_vision_bonus()
		_see(map, seen, colony.hex, HUB_RANGE + bonus)
		for u in colony.units:
			if u.is_in_world():
				_see(map, seen, u.hex, UNIT_RANGE)
		if not colony.has_structure_vision():
			continue  # No CCTV yet: only the hub and units see.
		for h in colony.fobs.get_fob_bases():  # FOBs see whether linked or not.
			_see(map, seen, h, FOB_RANGE + bonus)
		for h in colony.get_network_tiles():
			var tile := map.get_tile(h)
			if tile == null or tile.structure == Structure.Type.FOB:
				continue
			if tile.structure == Structure.Type.EXTRACTOR:
				_see(map, seen, h, EXTRACTOR_RANGE + bonus)
			elif Structure.carries_resources(tile.structure):
				_see(map, seen, h, BELT_RANGE + bonus)
	return seen


static func _see(map: HexMap, seen: Dictionary, center: Vector2i, radius: int) -> void:
	for h in Hex.within(center, radius):
		if map.has_tile(h):
			seen[h] = true

class_name Sallies
extends RefCounted
## Sallying out of a besieged hub, FOB or Supply Depot (see SiegeMission):
## the defenders' answer to a siege. The player orders it in the hub's or
## base's panel (Fobs.set_sally()); next turn, once everyone has moved (see
## TurnManager), everyone inside who fights - but not
## aircraft - comes out and fights everyone on the tiles around it, as a
## normal battle (Combat.resolve_sally()). Survivors go back inside;
## besiegers that break run home, dropping the siege. If it's a draw (both
## sides still have someone fighting), the colony's units that were already
## out there go inside with them - into the hub, or on Garrison in an FOB or
## depot (units that can't Garrison, like Builders, stay out). If no besiegers are
## left, the siege is over. Units of ours (or an ally's) that walked onto
## the tiles round it this turn fight beside the garrison.
##
## If a battle in the movement phase reaches the base's ring, the ordered
## sally is fought there instead (see Combat.resolve()): one battle, and the
## order is used up before resolve() runs.
##
## Each comes back as a report for the replay (BattleView), with "kind":
## "sally": the garrison bursts out of the base one at a time, each as it's
## first in the fight.


## Fights every sally ordered for this turn on `map`, in a fixed order (the
## same on every computer), and clears the orders. Returns their reports.
static func resolve(map: HexMap, turn: int) -> Array[Dictionary]:
	var reports: Array[Dictionary] = []
	var factions: Array = map.players.keys()
	factions.sort()
	for faction: int in factions:
		var player: Player = map.players[faction]
		var bases: Array = player.fobs.sallies.keys()
		player.fobs.sallies.clear()
		bases.sort_custom(Hex.less)
		for h: Vector2i in bases:
			if player.fobs.get_sally_refusal(h) != "":
				continue  # The siege ended, say, or nobody's left inside.
			var report := Combat.resolve_sally(map, h, player, player.fobs.get_sally_units(h), turn)
			report["tiles"] = StructureStrikes.snapshot_battle(map, report)  # For the replay.
			reports.append(report)
	return reports

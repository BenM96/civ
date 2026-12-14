extends "res://scripts/ai/versions/tk_army/controller.gd"
## AI version "hop": "tk_army" (tk with its army changes) with a different
## way of growing.
##
## Growing (economy.gd): it takes every deposit within the cheapest price
## band of the hub or a depot of ours (build distance up to CHEAP_BAND -
## foundations and belts cost 1 there), cheapest first. With none left there,
## it puts a Supply Depot on a tile in the next band (cost 3) where it brings
## the most deposits into the cheap band - Electrum counting
## ELECTRUM_WEIGHT - then takes those, and hops on again. It doesn't pick
## regions with an FOB first, as "exp_open" does (a takeover's captured
## area still gets its depot and links that way).
##
## Deposits of a resource it has PLENTY of in store aren't worth anything to
## it, near or far, until it's used some.

## The build distance of the cheapest price band (FoundationBuildable).
const CHEAP_BAND := 5
## The furthest build distance of the next band, where a hop's depot goes.
const HOP_BAND := 10
## What an Electrum deposit counts as, against 1 for any other.
const ELECTRUM_WEIGHT := 4.0
## A depot hop must bring at least this much (weighted) into the cheap band.
const MIN_HOP_VALUE := 2.0
## With this much of a resource in store, its deposits aren't wanted.
const PLENTY := 30
## Hops stay at least this far from a rival's hub.
const HOP_RIVAL_KEEP_OFF := 7

## The tile our next hop's depot goes on (kept so the Builders finish it), or null.
var hop_site: Variant = null


func _init(p_player: Player, p_map: HexMap, p_orders: Orders) -> void:
	super(p_player, p_map, p_orders)
	economy = preload("economy.gd").new(self)


## Whether deposits of `type` are worth building on: not while we've
## PLENTY of it in store.
func values_deposit(type: ResourceDeposit.Type) -> bool:
	return player.get_resource(type) < PLENTY


func deposit_weight(type: ResourceDeposit.Type) -> float:
	if not values_deposit(type):
		return 0.0
	if type == ResourceDeposit.Type.ELECTRUM:
		return ELECTRUM_WEIGHT
	return 1.0


## Only a takeover's captured area is ever an expansion target here (see
## tk's update_takeover()): it's dropped once there's nothing left in it
## for us, and no region is picked otherwise - the depot hops do that.
func update_expansion() -> void:
	if expansion_target == null:
		return
	var stats := region_stats(expansion_target)
	if stats["open_count"] == 0 and (target_rival == null or not stats["rival_structures"].has(target_rival.id)):
		expansion_target = null
		target_rival = null
		depot_site = null

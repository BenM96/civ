class_name Hub
extends RefCounted
## A colony's central hub as a base with health (Player.hub), like its FOBs
## (see Fobs): enemy Infantry demolish it from next door and Bombers bomb it,
## 1 health at a time (see DemolitionBuildable); at 0 it can be stormed, which
## knocks the colony out (Player.is_wiped_out()). The colony can repair it, 1 health a turn for
## REPAIR_COST. Drawn by HubView; Player passes calls on to it.

## What the hub is called on the map.
const NAME := "Central Hub"
## Health when undamaged.
const MAX_HEALTH := 10
## What repairing 1 health costs (see repair()).
const REPAIR_COST := {ResourceDeposit.Type.TITANIUM: 10, ResourceDeposit.Type.SEDIMENT: 10}

var player: Player
var health := MAX_HEALTH
## Repaired this turn already (only once a turn). Cleared by new_turn().
var repaired_this_turn := false
## The colony that last damaged it, or null.
var last_attacker: Player = null


func _init(p_player: Player) -> void:
	player = p_player


## `attacker`'s besiegers blew a hole in the hub (or a Bomber hit it): 1
## health off, never below `floor_health`. At 0 it's stormed (see Assaults).
func damage(attacker: Player, floor_health := 0) -> void:
	if health <= floor_health:
		return
	health -= 1
	last_attacker = attacker
	player.redraw_hub()
	player.hub_damaged.emit(attacker, health)


## Why the hub can't be repaired right now, or "" if it can.
func get_repair_refusal() -> String:
	if health >= MAX_HEALTH:
		return "the hub isn't damaged"
	if repaired_this_turn:
		return "already repaired this turn"
	if not player.can_afford(REPAIR_COST):
		return "need %s" % Cost.format(REPAIR_COST)
	return ""


## Pays REPAIR_COST to restore 1 health, straight away (once a turn).
## Returns "" on success, otherwise why not.
func repair() -> String:
	var reason := get_repair_refusal()
	if reason != "":
		return reason
	player.pay(REPAIR_COST)
	health += 1
	repaired_this_turn = true
	player.redraw_hub()
	player.hub_repaired.emit(health)
	return ""


## A new turn: it can be repaired again.
func new_turn() -> void:
	repaired_this_turn = false


## Our part of the Player's saved data (merged into Player.to_dict()).
func to_dict() -> Dictionary:
	return {"hub_health": health, "hub_repaired_this_turn": repaired_this_turn}


func load_dict(data: Dictionary) -> void:
	health = int(data["hub_health"])
	repaired_this_turn = bool(data["hub_repaired_this_turn"])

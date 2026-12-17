class_name TurnManager
extends Node
## Runs the turns. During a turn every colony gives its orders; ending the
## turn then resolves it for all colonies at once, in this order:
##
##   1. Orders      - computer players decide (the player already has).
##                    Most have already: while a turn waits, one AI plans
##                    each frame (see _process()), so the frame that ends
##                    the turn doesn't stall planning them all at once.
##   2. Set out     - deployed units leave their hubs; units already out
##                    re-plan their routes and start work if they've arrived.
##   3. Movement    - aircraft fly straight to their targets first (sorties
##                    and carpet bombings, then interceptors); then every
##                    ground unit moves at the same time; units of opposing
##                    colonies that meet start battles and stop. QRF
##                    units move last, once everyone else has. The
##                    movement phase then passes the battles (each an array
##                    of hexes) to Combat (see Movement). Then the sallies
##                    ordered last turn are fought (see Sallies).
##   4. Air return  - every aircraft still out finishes its trip (a Carpet
##                    Bomb drops its bombs) and flies home, to refit in
##                    the Hangar (see Movement.return_aircraft()).
##   5. Layout      - units sharing a tile are laid out side by side.
##   6. Work        - units that spent the turn at their site build,
##                    harvest or demolish. Units killed in combat don't, and
##                    a siege or demolition doesn't move on for a unit that
##                    fought this turn.
##   7. Production  - extractors deliver, hub buildings make resources
##                    (Greenhouse biomass).
##   8. Hub         - buildings ordered this turn are finished, training
##                    progresses and the hub rooms work on their units
##                    (the Med Bay and Garage heal, the Hangar refits), and
##                    units back in Mission Briefing with a repeating order
##                    are given it again; then everything settles (see
##                    Player.settle(), which also runs after every order).
##   9. Starvation  - a colony whose biomass production is below zero (it
##                    makes less than its units eat) has one unit lose 1 HP:
##                    the most injured first, Builders and the Miner last;
##                    at 0 HP it dies (see PlayerEconomy.starve()).
##  10. Victory     - the first colony with a command point on every
##                    control point on the map, each linked to its hub by
##                    belts, wins (once per game; play can carry on
##                    afterwards). A colony with no units left and none in
##                    training is eliminated (the player loses; a rival
##                    collapses, and outlasting every rival wins).
##  11. Next turn   - refresh supply networks, advance the turn counter and
##                    decide whether the next turn can be auto-skipped.
##
## To add something that happens every turn, add it as a step in resolve().
##
## In a network game (see NetGame) end_turn() only tells the host this
## player is done; once everyone is, the host has every computer call
## resolve() together. Everything resolve() does must come out the same on
## every computer: no randomness that isn't seeded from the map and turn,
## and nothing that depends on which colony is played here.

## About to resolve the turn (e.g. so the game can cancel targeting).
signal turn_ending
## The turn has been resolved; `turn` is the new turn number.
signal turn_started(turn: int)
## A message for the event log (battles, etc.).
signal event_logged(message: String)
## Battles were fought this turn: one report each (see Combat), for the game
## to replay. Emitted after the turn has fully resolved.
signal battles_fought(reports: Array[Dictionary])
## A unit starved this turn (see PlayerEconomy.starve() for `report`).
## Emitted after the turn has fully resolved, after battles_fought.
signal unit_starved(player: Player, report: Dictionary)
## Colonies with no units left and none in training. The game decides what
## happens (see remove_colony() and stop()).
signal colonies_eliminated(eliminated: Array[Player])
## The team holding a majority of the control points with linked command
## points (see _winners()). Only ever happens once per game.
signal win_goal_reached(winners: Array[Player])

## Seconds to wait after units finish moving before the next skipped turn runs.
const SKIP_PAUSE := 0.5

var turn := 1
## Skip straight past turns where every unit is already busy when the turn
## starts (nobody needs orders). Turns where the player acts are never skipped.
var auto_skip := true

var map: HexMap
## The colony played from this computer (used to decide when to auto-skip).
var local_player: Player
## Every colony, the player's included.
var players: Array[Player] = []
var ais: Array[AiController] = []
## Set in a network game: ending the turn asks the host (see NetGame).
var lockstep: NetGame = null
## What the local player could still do this turn (set by the game; see
## Attention). While it has an open issue, turns aren't auto-skipped.
var attention: Attention

## Someone has already won (so it isn't announced again).
## Part of the saved game.
var win_goal_reached_already := false
## While true (e.g. a popup is open) turns can't be ended.
var paused := false
## While true (battles are being replayed) turns can't be ended.
var showing_battles := false
## Waited on before a turn is ended, if set. (In a network game the game
## takes its picture of the map then - see MapSnapshot.)
var before_resolve := Callable()
## Waited on in the middle of resolve(), once every unit has moved and
## before any battle is fought, if set: the game lets the moves play out on
## the map and takes its picture of it then (see MapSnapshot), so the
## replays' tiles show everyone where they fought. Not in a network game
## (every computer resolves the turn in one go there).
var before_battles := Callable()

var _ending := false  # Waiting on before_resolve or before_battles.

var _stopped := false
var _skip_this_turn := false
var _skip_wait := 0.0
## AIs that have already given this turn's orders (planned in an earlier
## frame - see _plan_next_ai()).
var _planned: Array[AiController] = []


func setup(p_map: HexMap, p_local_player: Player, p_players: Array[Player], p_ais: Array[AiController]) -> void:
	map = p_map
	local_player = p_local_player
	players = p_players
	ais = p_ais


## Lets one AI that hasn't yet give this turn's orders. Run once a frame,
## so the AIs' thinking is spread over the frames while a turn waits. Their
## orders only depend on their own colony and the map as it stands, and
## everything still resolves together when the turn ends.
func _plan_next_ai() -> void:
	if (_stopped and lockstep == null) or _ending:
		return
	for ai in ais:
		if not ai in _planned:
			ai.take_turn(turn)
			_planned.append(ai)
			return


## Whether the turn is being ended (waiting on before_resolve or
## before_battles): no orders until it's done.
func is_ending() -> bool:
	return _ending


## Lets every AI that hasn't yet give this turn's orders.
func plan_remaining_ais() -> void:
	for ai in ais:
		if not ai in _planned:
			ai.take_turn(turn)
			_planned.append(ai)


## Stops all further turns (the game is over).
func stop() -> void:
	_stopped = true
	_skip_this_turn = false


## Takes an eliminated colony (and the AI playing it) out of the turns.
func remove_colony(player: Player) -> void:
	players.erase(player)
	for ai in ais.duplicate():
		if ai.player == player:
			ais.erase(ai)


## The player is done with this turn: resolve it - or in a network game,
## tell the host (it resolves the turn once everyone is done).
func end_turn() -> void:
	if _stopped or paused or showing_battles or _ending:
		return
	if before_resolve.is_valid():
		_ending = true
		await before_resolve.call()
		_ending = false
		if _stopped or paused or showing_battles:
			return
	if lockstep != null:
		lockstep.request_end_turn()
		return
	resolve()


## Plays out the turn for every colony (the steps above).
func resolve() -> void:
	turn_ending.emit()
	map.strikes.clear()
	map.sallied_from.clear()

	# 1. Orders (from any AI that hasn't planned yet).
	plan_remaining_ais()
	_planned.clear()

	# 2. Set out
	for player in players:
		player.start_units_turn()

	# 3. Movement, then the combat it leads to (the game may first let the
	# moves play out and take its picture of the map - see before_battles).
	# Each battle's message (report["message"]) is logged by the game, after
	# its replay (see battles_fought).
	var outbreaks := Movement.move_units(map)
	if before_battles.is_valid() and lockstep == null:
		UnitStackLayout.arrange(map)  # Shared tiles laid out as the moves play.
		_ending = true
		await before_battles.call()
		_ending = false
	var battles := Combat.resolve(map, outbreaks, turn)
	# 3b. Sallies: besieged garrisons ordered out fight the besiegers (unless
	# a battle on their ring already took them in - see Combat).
	battles.append_array(Sallies.resolve(map, turn))
	# 4. Air return - lay out the aircraft over their targets first, for
	# their flight there.
	UnitStackLayout.arrange(map)
	Movement.return_aircraft(map)

	# 5. Layout - now we know who's standing where, fit shared tiles' icons
	# side by side.
	UnitStackLayout.arrange(map)

	# 6. Work
	for player in players:
		player.units_work()

	# 6b. Bombing and demolition of hubs, FOBs and depots this turn (for the
	# replays), then FOBs and depots stormed (see Assaults).
	battles.append_array(StructureStrikes.reports(map))
	battles.append_array(Assaults.resolve(map, turn))

	# 7. Production
	for player in players:
		player.produce()

	# 8. Hub
	for player in players:
		player.run_hub()

	# 9. Starvation
	var starvations: Array = []  # [player, report] pairs.
	for player in players:
		if player.collapsed:
			continue
		var rng := RandomNumberGenerator.new()
		rng.seed = hash([map.last_seed, turn, player.id, "starve"])  # Repeatable.
		var report := player.economy.starve(rng)
		if not report.is_empty():
			starvations.append([player, report])
			player.settle()  # A unit hurt or lost: e.g. its battle group isn't all home and healed any more.

	# 10. Victory
	var winners := _winners()
	var eliminated: Array[Player] = []
	for player in players:
		if player.is_wiped_out():
			eliminated.append(player)

	# 11. Next turn
	for player in players:
		player.finish_turn()
	turn += 1
	if attention != null:
		attention.new_turn()  # Anything still waiting blocks the new turn.
	turn_started.emit(turn)
	if not battles.is_empty():
		battles_fought.emit(battles)
	for entry: Array in starvations:
		unit_starved.emit(entry[0], entry[1])
	if not winners.is_empty():
		win_goal_reached_already = true  # Game state: set on every computer, game over here or not.
	if not eliminated.is_empty():
		colonies_eliminated.emit(eliminated)  # May end the game (stop()).
	if _stopped:
		return
	if not winners.is_empty():
		win_goal_reached.emit(winners)  # The game shows who won.
	if _stopped or paused:
		return
	_skip_this_turn = auto_skip and _no_units_need_orders()
	_skip_wait = 0.0


## The team that wins this turn - the one whose colonies between them have
## command points on a majority of the control points
## (CommandPointBuildable.needed_to_win()), each linked to the hub of the
## colony that owns it (see Player.team) - as its colonies still in the
## game, or an empty array if no team has done it, or one already did
## earlier in the game. (Only one team can hold a majority, so there are no
## ties.)
func _winners() -> Array[Player]:
	var winners: Array[Player] = []
	if win_goal_reached_already or map.control_points.is_empty():
		return winners
	var teams := {}
	for player in players:
		teams[player.team] = true
	var needed := CommandPointBuildable.needed_to_win(map.control_points.size())
	for team: int in teams:
		if _team_command_points(team) >= needed:
			for player in players:
				if player.team == team and not player.collapsed:
					winners.append(player)
			return winners
	return winners


## How many control points have a command point owned by a colony on
## `team`, linked to that colony's hub.
func _team_command_points(team: int) -> int:
	var count := 0
	for h in map.control_points:
		var tile := map.get_tile(h)
		if tile.structure != Structure.Type.COMMAND_POINT:
			continue
		var owner: Player = map.players.get(tile.structure_owner)
		if owner != null and owner.team == team and not owner.collapsed and owner.is_supply_connected(h):
			count += 1
	return count


# --- Auto-skip -------------------------------------------------------------

## The player did something this turn, so it's theirs to end. (Pressing
## Space while a turn is about to be skipped does this too - see
## is_skipping().) Skipping starts again from the next turn.
func player_acted() -> void:
	_skip_this_turn = false


## Whether this turn is about to be skipped (Skip idle turns), so Space
## stops on it instead of ending it (see Game).
func is_skipping() -> bool:
	return _skip_this_turn and auto_skip and not paused and not showing_battles and not _stopped and not _ending


func set_auto_skip(enabled: bool) -> void:
	auto_skip = enabled
	if not enabled:
		_skip_this_turn = false


## True when nothing needs the player (no unit needs orders, nothing new
## to train or research that they haven't dismissed - see Attention; and no
## contact with the enemy - see _in_contact()) and
## letting time pass would actually change something (units out, training
## in progress, or a hub room at work - units healing, refitting or off duty
## for a set time).
func _no_units_need_orders() -> bool:
	if local_player.units.is_empty():
		return false
	if attention != null:
		if attention.first_active() != Attention.Issue.NONE:
			return false
	elif not local_player.get_units_needing_orders().is_empty():
		return false
	if _in_contact():
		return false
	if not local_player.get_field_units().is_empty() or not local_player.training_queue.is_empty():
		return true
	return local_player.rooms.any(func(room: Room) -> bool: return room.has_work(local_player))


func _process(delta: float) -> void:
	_plan_next_ai()
	if not _skip_this_turn or paused or showing_battles or _ending:
		return
	if not auto_skip or not _no_units_need_orders():
		_skip_this_turn = false
		return
	# Let this turn's movement play out before moving on.
	for player in players:
		for unit in player.units:
			if unit.is_animating():
				_skip_wait = 0.0
				return
	_skip_wait += delta
	if _skip_wait >= SKIP_PAUSE:
		end_turn()


## Whether our units and the enemy's are in each other's territory (see
## get_contacts()), or a siege involving us is on (see get_sieges()).
## Turns aren't skipped then, so the player can react.
func _in_contact() -> bool:
	return not get_contacts().is_empty() or not get_sieges().is_empty()


## Every siege going on (see SiegeMission) that involves the local player:
## ours on an enemy's hub, FOB or depot, or theirs on ours. Each is
## {"at": hex, "owner": faction under siege, "by": besieging faction,
## "count": besiegers in place, "health": the target's health left}, in a
## fixed order.
func get_sieges() -> Array[Dictionary]:
	var by_key := {}
	for colony in players:
		for u in colony.units:
			if not u.mission is SiegeMission or not (u.mission as SiegeMission).is_besieging():
				continue
			var at: Vector2i = (u.mission as SiegeMission).target
			var hub := map.get_player_at(at)
			var owner := hub.id if hub else map.get_tile(at).structure_owner
			if colony != local_player and owner != local_player.id:
				continue
			var key := "%d %s" % [colony.id, at]
			if not by_key.has(key):
				by_key[key] = {"at": at, "owner": owner, "by": colony.id, "count": 0,
					"health": SiegeMission.get_target_health(map, at)}
			by_key[key]["count"] += 1
	var keys := by_key.keys()
	keys.sort()
	var result: Array[Dictionary] = []
	for key in keys:
		result.append(by_key[key])
	return result


## Every unit in enemy territory (a tile with a structure the colony owns,
## or its hub) that involves the local player: ours on theirs, or theirs on
## ours. Enemies on one of our structures that isn't linked to our hub by
## belts don't count. Each is {"unit": Unit, "owner": faction whose
## territory it is, "ours": true if it's our unit}.
func get_contacts() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for colony in players:
		for u in colony.units:
			if not u.is_in_world():
				continue
			var tile := map.get_tile(u.hex)
			var owner := tile.structure_owner if tile and tile.structure != Structure.Type.NONE else Faction.NONE
			var hub := map.get_player_at(u.hex)
			if hub and not hub.collapsed:
				owner = hub.id
			if owner == Faction.NONE or map.are_allied(owner, colony.id):
				continue
			if owner == local_player.id and hub == null and not local_player.is_supply_connected(u.hex):
				continue  # On one of our structures cut off from the hub.
			if colony == local_player or owner == local_player.id:
				result.append({"unit": u, "owner": owner, "ours": colony == local_player})
	return result

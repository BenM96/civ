class_name NetGame
extends RefCounted
## A network game in progress (see NetSession for the connection and the
## lobby). Made by Game when Net is in a game.
##
## Every computer runs the whole game itself ("lockstep"): only orders cross
## the network, never units or the map. That works because the game only
## changes in two ways, both plain data that every computer can repeat:
##   - Orders (see Orders): a player's orders take effect on their own
##     computer at once and go to the host, which checks them, carries them
##     out too and sends them on to everyone else. Orders only touch the
##     ordering colony, so it doesn't matter that they arrive in a different
##     order on different computers.
##     The host also plays the AI colonies and sends their orders the same way.
##   - Ending the turn (see TurnManager.resolve()): End Turn tells the host
##     this player is done. Once everyone still playing is, the host has
##     every computer resolve the turn; resolving uses only seeded
##     randomness, so it comes out the same everywhere. It pauses part-way
##     on each computer while the moves play out there (nothing changes in
##     the pause); messages that arrive meanwhile wait until it's done.
## After each turn everyone sends the host a checksum of their game. If
## one differs (a bug), the host re-sends its whole game (a save, see
## SaveGame) and everyone else loads it: resync().
##
## Once a player has ended the turn they can't give more orders until the
## next one - or until they take the turn back and the host agrees (so no
## order is ever made after the host has resolved the turn without it).
##
## A player who leaves is replaced by the computer. If the host leaves, the
## game ends for everyone.

## Who has ended the turn changed (for the End Turn button).
signal ready_changed

var game: Game
var net: NetSession

## The colonies whose players have ended this turn: the host's word (a
## player's own request is _want_ready until the host confirms it).
var ready_factions: Array[int] = []
var _want_ready := false
## True while carrying out an order from another computer (so it isn't sent
## back out).
var _remote := false
## The host's checksum after each recent turn: turn -> sum.
var _sums: Dictionary = {}
## Resolving a turn (see _resolve()).
var _resolving := false


func _init(p_game: Game, p_net: NetSession) -> void:
	game = p_game
	net = p_net
	game.orders.carried_out.connect(_on_carried_out)
	net.attach(self)


## Stop handling messages (the game scene is going).
func close() -> void:
	net.detach(self)


func turn() -> int:
	return game.turns.turn


## Whether this player has ended the turn (so can't give orders now).
func is_locked() -> bool:
	return _want_ready or game.local_player.id in ready_factions


## The colonies whose players are still giving orders this turn, as labels
## ("Cyan colony (Sam)").
func waiting_for() -> PackedStringArray:
	var names: PackedStringArray = []
	for faction in _required():
		if not faction in ready_factions and faction != game.local_player.id:
			names.append(net.faction_label(faction))
	return names


# --- Ending the turn ---------------------------------------------------------

## End Turn was pressed (see TurnManager.end_turn()).
func request_end_turn() -> void:
	set_ready(true)


## Ends this player's turn, or (false) takes it back.
func set_ready(on: bool) -> void:
	if on == _want_ready or _resolving:
		return
	_want_ready = on
	if not on:
		game.turns.player_acted()  # Don't let auto-skip end it straight away again.
	if net.is_host():
		_host_set_ready(game.local_player.id, on)
	else:
		net._net_ready.rpc_id(1, net.epoch, turn(), on)
	ready_changed.emit()


## The host: who has to end the turn before it can be resolved - every
## colony played by someone still here and still in the game.
func _required() -> Array[int]:
	var result: Array[int] = []
	var connected := Array(net.multiplayer.get_peers())
	connected.append(1)
	for faction: int in net.faction_peers:
		var player := game.players[faction]
		if net.faction_peers[faction] in connected and player in game.turns.players:
			result.append(faction)
	return result


func _host_set_ready(faction: int, on: bool) -> void:
	if on and not faction in ready_factions:
		ready_factions.append(faction)
	elif not on:
		ready_factions.erase(faction)
	net._net_ready_states.rpc(net.epoch, turn(), ready_factions)
	ready_changed.emit()
	_resolve_if_everyone_ready.call_deferred()


func _resolve_if_everyone_ready() -> void:
	if not net.is_host() or _resolving:
		return
	var required := _required()
	if required.is_empty() or not required.all(func(f: int) -> bool: return f in ready_factions):
		return
	# The AIs give any orders they haven't yet now, so they reach everyone
	# before the turn is resolved.
	game.turns.plan_remaining_ais()
	net._net_resolve.rpc(net.epoch, turn())
	_resolve()


## Resolves the turn here. It pauses part-way while the moves play out (see
## TurnManager.before_battles) - for longer on some computers than others -
## so the checksum is only taken once it's done, and messages that arrive
## meanwhile wait until then (see NetSession.flush()): they may already be
## from the next turn.
func _resolve() -> void:
	ready_factions.clear()
	_want_ready = false
	var at_epoch := net.epoch
	_resolving = true
	await game.turns.resolve()
	_resolving = false
	if net.epoch == at_epoch:
		if net.is_host():
			_sums[turn()] = checksum()
			_sums.erase(turn() - 10)
		else:
			net._net_checksum.rpc_id(1, net.epoch, turn(), checksum())
	ready_changed.emit()
	net.flush()


## Whether a turn is being resolved here (see _resolve()).
func is_resolving() -> bool:
	return _resolving


# --- Orders ------------------------------------------------------------------

## An order was carried out here: send it on, unless it came from elsewhere.
func _on_carried_out(faction: int, order: Dictionary) -> void:
	if _remote:
		return
	if net.is_host():
		net._net_apply.rpc(net.epoch, turn(), faction, order)
	elif faction == game.local_player.id:
		net._net_order.rpc_id(1, net.epoch, turn(), order)


## Carries out another computer's order. Returns why it was refused, or "".
func _apply(faction: int, order: Dictionary) -> String:
	_remote = true
	var reason := game.orders.submit(faction, order)
	_remote = false
	return reason


# --- Messages (see NetSession) -------------------------------------------------
# Each starts with the peer it came from and the epoch it was sent in.

## The host: a player's order. They've carried it out already, so the host
## must too, then pass it on.
func on_order(sender: int, at_epoch: int, at_turn: int, order: Dictionary) -> void:
	if at_epoch != net.epoch:
		return
	var faction := net.faction_of(sender)
	if at_turn != turn():
		resync("an order arrived for turn %d during turn %d" % [at_turn, turn()])
		return
	var reason := _apply(faction, order)
	if reason != "":
		resync("the host refused %s's order (%s)" % [net.faction_label(faction), reason])
		return
	for peer in net.multiplayer.get_peers():
		if peer != sender:
			net._net_apply.rpc_id(peer, net.epoch, at_turn, faction, order)


## Everyone else: an order from another colony, from the host.
func on_apply(_sender: int, at_epoch: int, at_turn: int, faction: int, order: Dictionary) -> void:
	if at_epoch != net.epoch:
		return
	if at_turn != turn():
		_report_desync("an order for turn %d arrived during turn %d" % [at_turn, turn()])
		return
	var reason := _apply(faction, order)
	if reason != "":
		_report_desync("%s's order was refused here (%s)" % [Faction.get_colony_name(faction), reason])


## The host: a player ended the turn (or took it back).
func on_ready(sender: int, at_epoch: int, at_turn: int, is_ready: bool) -> void:
	if at_epoch == net.epoch and at_turn == turn():
		_host_set_ready(net.faction_of(sender), is_ready)


func on_ready_states(_sender: int, at_epoch: int, at_turn: int, factions: Array) -> void:
	if at_epoch != net.epoch or at_turn != turn():
		return
	for faction: int in factions:
		if not faction in ready_factions and faction != game.local_player.id:
			game.hud.log_event("%s has ended the turn." % net.faction_label(faction))
	ready_factions.assign(factions)
	ready_changed.emit()


func on_resolve(_sender: int, at_epoch: int, at_turn: int) -> void:
	if at_epoch != net.epoch:
		return
	if at_turn != turn():
		_report_desync("told to resolve turn %d during turn %d" % [at_turn, turn()])
		return
	_resolve()  # Sends the host its checksum once the turn has resolved.


## The host: a player's game after resolving the turn.
func on_checksum(sender: int, at_epoch: int, at_turn: int, sum: String) -> void:
	if at_epoch != net.epoch or not _sums.has(at_turn):
		return
	if _sums[at_turn] != sum:
		resync("%s's game didn't match after turn %d" % [net.faction_label(net.faction_of(sender)), at_turn - 1])


func on_desync(sender: int, at_epoch: int, why: String) -> void:
	if at_epoch == net.epoch:
		resync("%s: %s" % [net.faction_label(net.faction_of(sender)), why])


func _report_desync(why: String) -> void:
	push_warning("Out of sync: " + why)
	net._net_desync.rpc_id(1, net.epoch, why)


## The host: someone left. The computer plays their colony from now on.
func on_peer_left(peer: int, _unused := 0) -> void:
	var faction := net.faction_of(peer)
	if faction < 0:
		return
	net._net_seat_to_ai.rpc(net.epoch, faction)
	_seat_to_ai(faction)
	game.add_ai(game.players[faction])
	ready_factions.erase(faction)
	_resolve_if_everyone_ready.call_deferred()


func on_seat_to_ai(_sender: int, at_epoch: int, faction: int) -> void:
	if at_epoch == net.epoch:
		_seat_to_ai(faction)


func _seat_to_ai(faction: int) -> void:
	var player := game.players[faction]
	if not player.collapsed:
		game.hud.log_event("%s has left - the computer plays the %s from now on." % [
			net.faction_label(faction), Faction.get_colony_name(faction).to_lower()])
	player.is_ai = true  # Part of the game (and its checksum), so changed on every computer.
	net.faction_peers.erase(faction)
	ready_changed.emit()


# --- Staying in step ---------------------------------------------------------

## The whole game as one string: the same on two computers only if their
## games are the same.
func checksum() -> String:
	var data := SaveGame.capture(game.map, game.players, turn(), game.turns.win_goal_reached_already)
	var context := HashingContext.new()
	context.start(HashingContext.HASH_MD5)
	context.update(var_to_bytes(data))
	return context.finish().hex_encode()


## The host: someone's game has drifted from the host's. Sends everyone the
## host's game, to load in place of theirs; orders sent before then are
## dropped (see NetSession.epoch).
func resync(why: String) -> void:
	if not net.is_host():
		return
	push_warning("Out of sync (%s) - re-sending the game." % why)
	game.hud.log_event("The games had drifted apart - everyone has been sent the host's game.")
	net.epoch += 1
	_sums.clear()
	ready_factions.clear()
	_want_ready = false
	net.send_state(SaveGame.capture(game.map, game.players, turn(),
		game.turns.win_goal_reached_already, game.tutorials.to_dict()))
	ready_changed.emit()

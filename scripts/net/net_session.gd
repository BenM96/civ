class_name NetSession
extends Node
## Network play: the connection, the lobby, and every message a network game
## sends. Runs all the time as the autoload "Net" (project settings), so it
## lives on while the scene changes from the menu to the game.
##
## How a network game works:
##   - One player hosts; everyone else connects to them. The connection is a
##     Godot MultiplayerPeer: ENet (an IP address and port) or, with the
##     GodotSteam add-on, a Steam lobby (see SteamLink). Everything else is
##     the same either way.
##   - The lobby: the host keeps the GameSetup (who plays which colony, the
##     colours and teams, the map size) and sends it to everyone after each
##     change. Players change their own colour and team; the host adds and
##     removes AIs, picks the map and can move anyone to another team.
##   - Start: the host picks a world seed and sends the setup; every
##     computer builds the same world from it.
##   - Playing: see NetGame. Orders go through the host; when everyone has
##     ended the turn, every computer resolves it the same way.
##
## Messages only ever carry plain data (numbers, strings, arrays,
## dictionaries), sent reliably and in order.

## The connection, the lobby or the game's seats changed.
signal changed
## The connection is gone, or never came: the session is over. `reason`
## says why.
signal session_ended(reason: String)

## Bump when the messages change, so different versions can't meet.
const PROTOCOL_VERSION := 1
const DEFAULT_PORT := 24680
## Most people who can join a host (the biggest map holds 10 colonies).
const MAX_CLIENTS := 9
const NAME_LENGTH := 24
## The game is re-sent in pieces this big: Steam caps a reliable message at
## 512 KB.
const STATE_CHUNK := 200_000
const GAME_SCENE := "res://scenes/main.tscn"

enum State {
	OFFLINE,     ## A single player game, or the menu.
	CONNECTING,  ## Waiting to reach the host.
	LOBBY,       ## Setting up the game.
	IN_GAME,     ## Playing.
}

var state := State.OFFLINE
## What other players see us as. Steam's name when Steam is running.
var player_name := "Commander"
## Whether this computer shows tutorial tips in network games (each player
## decides for themselves; tips change nothing in the game).
var tutorial_tips := true
## The lobby's setup (the host's is the real one; others get copies).
var setup: GameSetup
## The game in progress: faction -> peer id of the person playing it.
## A player who leaves is taken out (the computer plays their colony).
var faction_peers: Dictionary = {}
## Faction -> that person's name.
var faction_names: Dictionary = {}
## Bumped by the host each time it re-sends the whole game (see
## NetGame.resync()); messages from before then are dropped.
var epoch := 0
## True while the game scene reloads to take the host's copy of the game.
var reloading := false
## Steam lobbies and invites (does nothing without GodotSteam).
var steam: SteamLink

## The session (the autoload). Scripts reach it through here rather than by
## the autoload's name, so they also compile in test scripts run with -s.
static var main: NetSession

## The game being played here, once its scene is up.
var _game: NetGame
## Game messages that arrived before the game was up, or while it was
## resolving a turn (see NetGame.is_resolving()): [method, sender, args].
var _queued: Array = []
## The host's game, re-sent while ours was resolving a turn: [epoch, data],
## loaded once the turn has resolved (see flush()), or null.
var _pending_state: Variant = null
## The pieces of a re-sent game so far (see _net_state_chunk()).
var _chunks: Array = []


func _init() -> void:
	main = self


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	steam = SteamLink.new()
	steam.name = "SteamLink"
	add_child(steam)
	steam.hosted.connect(_start_host)
	steam.joined.connect(_start_client)
	steam.failed.connect(_end)
	steam.invite_accepted.connect(_on_steam_invite)
	if steam.available:
		player_name = _clean_name(steam.persona_name())
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected)
	multiplayer.connection_failed.connect(func() -> void: _end("Couldn't reach the host."))
	multiplayer.server_disconnected.connect(func() -> void: _end("The connection to the host was lost."))


# --- Questions ---------------------------------------------------------------

## Whether a network game (or its lobby) is under way.
func is_active() -> bool:
	return state != State.OFFLINE


func in_game() -> bool:
	return state == State.IN_GAME


## Whether this computer is the host (the one the others connect to).
func is_host() -> bool:
	return is_active() and multiplayer.is_server()


func my_peer() -> int:
	return multiplayer.get_unique_id()


## The colony played from this computer, or -1.
func local_faction() -> int:
	return faction_of(my_peer())


## The colony `peer` plays, or -1.
func faction_of(peer: int) -> int:
	for faction: int in faction_peers:
		if faction_peers[faction] == peer:
			return faction
	return -1


## "Cyan colony (Sam)" - the colony's name and, if a person plays it, theirs.
func faction_label(faction: int) -> String:
	var colony := Faction.get_colony_name(faction)
	return "%s (%s)" % [colony, faction_names[faction]] if faction_names.has(faction) else colony


## Whether `peer` may make `action` (see lobby_action()) to the colony at
## `index` in the lobby: their own colony's colour and team; the host also
## AIs' colours, anyone's team, and removing AIs.
func can_edit(peer: int, index: int, action: String) -> bool:
	if setup == null or index < 0 or index >= setup.players.size():
		return false
	var entry := setup.players[index]
	var own := not entry.is_ai and entry.peer_id == peer
	match action:
		"colour":
			return own or (peer == 1 and entry.is_ai)
		"team":
			return own or peer == 1
		"remove":
			return peer == 1 and entry.is_ai
	return false


# --- Hosting and joining -------------------------------------------------------

## Hosts a game others join by this computer's IP address. Returns "" or
## what went wrong.
func host_direct(port := DEFAULT_PORT) -> String:
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_server(port, MAX_CLIENTS)
	if err != OK:
		return "Couldn't open port %d (error %d) - is a game already hosted on this computer?" % [port, err]
	_start_host(peer)
	return ""


## Joins a game hosted at `address`. Returns "" (then wait for `changed`) or
## what went wrong.
func join_direct(address: String, port := DEFAULT_PORT) -> String:
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_client(address.strip_edges(), port)
	if err != OK:
		return "Couldn't connect to %s (error %d)." % [address, err]
	_start_client(peer)
	return ""


## Hosts a game in a Steam lobby that friends join from Steam (see SteamLink).
func host_steam() -> void:
	state = State.CONNECTING
	changed.emit()
	steam.host_lobby(MAX_CLIENTS + 1)


## Joins a friend's Steam lobby.
func join_steam(lobby_id: int) -> void:
	state = State.CONNECTING
	changed.emit()
	steam.join_lobby(lobby_id)


## Leaves the network game or lobby (everyone else is told).
func leave() -> void:
	if state != State.OFFLINE:
		_reset()
		changed.emit()


func _start_host(peer: MultiplayerPeer) -> void:
	multiplayer.multiplayer_peer = peer
	var scene_multiplayer := multiplayer as SceneMultiplayer
	if scene_multiplayer:
		scene_multiplayer.server_relay = false  # Clients only ever talk to the host.
	state = State.LOBBY
	setup = GameSetup.new()
	setup.add_human(1, player_name)
	setup.add_ai()  # Someone to play against until friends join.
	changed.emit()


func _start_client(peer: MultiplayerPeer) -> void:
	multiplayer.multiplayer_peer = peer
	state = State.CONNECTING
	changed.emit()


func _on_connected() -> void:
	_hello.rpc_id(1, PROTOCOL_VERSION, player_name)


func _on_steam_invite(lobby_id: int) -> void:
	# Only from the main menu: an invite can't pull anyone out of a game.
	if state == State.OFFLINE and get_tree().current_scene is MainMenu:
		join_steam(lobby_id)


## A joining player introduces themselves to the host.
@rpc("any_peer", "call_remote", "reliable")
func _hello(version: int, name_given: String) -> void:
	if not multiplayer.is_server():
		return
	var peer := multiplayer.get_remote_sender_id()
	var refusal := ""
	if version != PROTOCOL_VERSION:
		refusal = "The host is running a different version of the game."
	elif state != State.LOBBY:
		refusal = "That game has already started."
	elif setup.index_of_peer(peer) >= 0:
		return
	elif not setup.add_human(peer, _clean_name(name_given)):
		refusal = "That game is full."
	if refusal != "":
		_refuse.rpc_id(peer, refusal)
		get_tree().create_timer(1.0).timeout.connect(func() -> void:
			if multiplayer.multiplayer_peer and peer in multiplayer.get_peers():
				multiplayer.multiplayer_peer.disconnect_peer(peer))
		return
	_broadcast_lobby()


@rpc("authority", "call_remote", "reliable")
func _refuse(reason: String) -> void:
	_end(reason)


func _on_peer_disconnected(peer: int) -> void:
	if not multiplayer.is_server():
		return
	match state:
		State.LOBBY:
			setup.remove_peer(peer)
			_broadcast_lobby()
		State.IN_GAME:
			_deliver("on_peer_left", peer, [])


## Ends the session, telling whoever's listening why.
func _end(reason: String) -> void:
	var was_active := state != State.OFFLINE
	_reset()
	if was_active:
		session_ended.emit(reason)
	changed.emit()


func _reset() -> void:
	var peer := multiplayer.multiplayer_peer
	if peer != null and not peer is OfflineMultiplayerPeer:
		peer.close()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	steam.leave_lobby()
	state = State.OFFLINE
	setup = null
	faction_peers.clear()
	faction_names.clear()
	_queued.clear()
	_chunks.clear()
	_pending_state = null
	_game = null
	reloading = false


static func _clean_name(text: String) -> String:
	var cleaned := text.strip_edges().replace("\n", " ").left(NAME_LENGTH)
	return cleaned if cleaned != "" else "Commander"


# --- The lobby -------------------------------------------------------------

## A change to the lobby, from anyone (the host checks it - see can_edit()):
##   "colour" / "team"  the colony at `index` takes the next free colour / team
##   "remove"           takes out the AI at `index` (host)
##   "add_ai"           (host)
##   "map_size"         to MapSize `index` (host)
func lobby_action(action: String, index := 0) -> void:
	if is_host():
		_apply_lobby_action(1, action, index)
	elif state == State.LOBBY:
		_lobby_request.rpc_id(1, action, index)


@rpc("any_peer", "call_remote", "reliable")
func _lobby_request(action: String, index: int) -> void:
	if multiplayer.is_server():
		_apply_lobby_action(multiplayer.get_remote_sender_id(), action, index)


func _apply_lobby_action(peer: int, action: String, index: int) -> void:
	if state != State.LOBBY or setup.index_of_peer(peer) < 0:
		return
	match action:
		"add_ai":
			if peer != 1:
				return
			setup.add_ai()
		"map_size":
			if peer != 1:
				return
			setup.map_size = clampi(index, 0, MapSize.count() - 1)
		"colour":
			if not can_edit(peer, index, action):
				return
			setup.players[index].colour = setup.next_free_colour(setup.players[index].colour)
		"team":
			if not can_edit(peer, index, action):
				return
			setup.players[index].team = setup.players[index].team % setup.team_count() + 1
		"remove":
			if not can_edit(peer, index, action):
				return
			setup.remove(index)
		_:
			return
	_broadcast_lobby()


func _broadcast_lobby() -> void:
	_lobby_state.rpc(setup.to_dict())
	changed.emit()


@rpc("authority", "call_remote", "reliable")
func _lobby_state(data: Dictionary) -> void:
	if state != State.CONNECTING and state != State.LOBBY:
		return
	setup = GameSetup.from_dict(data)
	state = State.LOBBY
	changed.emit()


## The host starts the game set up in the lobby.
func start_game() -> void:
	if not is_host() or state != State.LOBBY or setup.problem() != "":
		return
	setup.world_seed = randi_range(1, 2_000_000_000)
	var data := setup.to_dict()
	_start.rpc(data)
	_begin(data)


@rpc("authority", "call_remote", "reliable")
func _start(data: Dictionary) -> void:
	if state == State.LOBBY:
		_begin(data)


func _begin(data: Dictionary) -> void:
	setup = GameSetup.from_dict(data)
	faction_peers.clear()
	faction_names.clear()
	for faction in setup.players.size():
		var entry := setup.players[faction]
		if not entry.is_ai:
			faction_peers[faction] = entry.peer_id
			faction_names[faction] = entry.player_name
	epoch = 0
	_queued.clear()
	_pending_state = null
	state = State.IN_GAME
	var game_setup := GameSetup.from_dict(data)
	game_setup.tutorial_tips = tutorial_tips
	Game.pending_setup = game_setup
	changed.emit()
	get_tree().change_scene_to_file(GAME_SCENE)


# --- The game ----------------------------------------------------------------
# The messages of a game in progress. Each one is handed to the NetGame as
# on_<message>(sender peer, ...) - or kept until the game is up, or until
# it has finished resolving a turn: the turn pauses part-way to let the moves
# play (see TurnManager.before_battles), for longer on some computers than
# others, and a message from a computer that's already on the next turn
# must wait until this one is too.

## The game scene is up: its NetGame takes the messages from here on.
func attach(game: NetGame) -> void:
	_game = game
	reloading = false
	flush()


func detach(game: NetGame) -> void:
	if _game == game:
		_game = null


## Hands the game the messages kept for it, once it's up and not resolving
## a turn - or, if the host re-sent its game meanwhile, loads that.
func flush() -> void:
	if _game == null or _game.is_resolving():
		return
	if _pending_state != null:
		var pending: Array = _pending_state
		_pending_state = null
		_load_state(pending[0], pending[1])
		return
	var game := _game
	while not _queued.is_empty() and _game == game and not game.is_resolving():
		var message: Array = _queued.pop_front()
		_game.callv(message[0], [message[1]] + message[2])


func _deliver(method: String, sender: int, args: Array) -> void:
	if _game == null or _game.is_resolving() or _pending_state != null:
		_queued.append([method, sender, args])
	else:
		_game.callv(method, [sender] + args)


## A message from a player in the game, to the host.
func _from_player(method: String, args: Array) -> void:
	var sender := multiplayer.get_remote_sender_id()
	if multiplayer.is_server() and state == State.IN_GAME and faction_of(sender) >= 0:
		_deliver(method, sender, args)


func _from_host(method: String, args: Array) -> void:
	if state == State.IN_GAME:
		_deliver(method, 1, args)


# Player -> host.

## An order the sender's colony carried out (see NetGame.on_order()).
@rpc("any_peer", "call_remote", "reliable")
func _net_order(at_epoch: int, turn: int, order: Dictionary) -> void:
	_from_player("on_order", [at_epoch, turn, order])


## The sender has ended the turn (or taken it back).
@rpc("any_peer", "call_remote", "reliable")
func _net_ready(at_epoch: int, turn: int, is_ready: bool) -> void:
	_from_player("on_ready", [at_epoch, turn, is_ready])


## The sender's game after resolving the turn (see NetGame.checksum()).
@rpc("any_peer", "call_remote", "reliable")
func _net_checksum(at_epoch: int, turn: int, sum: String) -> void:
	_from_player("on_checksum", [at_epoch, turn, sum])


## The sender's game no longer matches the host's.
@rpc("any_peer", "call_remote", "reliable")
func _net_desync(at_epoch: int, why: String) -> void:
	_from_player("on_desync", [at_epoch, why])


# Host -> players.

## Another colony's order, for every computer to carry out.
@rpc("authority", "call_remote", "reliable")
func _net_apply(at_epoch: int, turn: int, faction: int, order: Dictionary) -> void:
	_from_host("on_apply", [at_epoch, turn, faction, order])


## The colonies whose players have ended the turn.
@rpc("authority", "call_remote", "reliable")
func _net_ready_states(at_epoch: int, turn: int, factions: Array) -> void:
	_from_host("on_ready_states", [at_epoch, turn, factions])


## Everyone is done: resolve the turn.
@rpc("authority", "call_remote", "reliable")
func _net_resolve(at_epoch: int, turn: int) -> void:
	_from_host("on_resolve", [at_epoch, turn])


## A player left: the computer plays their colony from now on.
@rpc("authority", "call_remote", "reliable")
func _net_seat_to_ai(at_epoch: int, faction: int) -> void:
	_from_host("on_seat_to_ai", [at_epoch, faction])


## Sends everyone the host's whole game (see NetGame.resync()), to load in
## place of theirs. Bump `epoch` first.
func send_state(data: Dictionary) -> void:
	var raw := var_to_bytes(data)
	var packed := raw.compress(FileAccess.COMPRESSION_ZSTD)
	var count := maxi(1, ceili(packed.size() / float(STATE_CHUNK)))
	for i in count:
		_net_state_chunk.rpc(epoch, i, count, raw.size(), packed.slice(i * STATE_CHUNK, (i + 1) * STATE_CHUNK))


## One piece of the host's game. The last one loads it, by reloading the game
## scene (see Game.pending_load).
@rpc("authority", "call_remote", "reliable")
func _net_state_chunk(at_epoch: int, index: int, count: int, size: int, piece: PackedByteArray) -> void:
	if state != State.IN_GAME:
		return
	if index == 0:
		_chunks.clear()
	_chunks.append(piece)
	if index < count - 1:
		return
	var packed := PackedByteArray()
	for chunk: PackedByteArray in _chunks:
		packed.append_array(chunk)
	_chunks.clear()
	var data: Variant = bytes_to_var(packed.decompress(size, FileAccess.COMPRESSION_ZSTD))
	if not data is Dictionary:
		_end("The game sent by the host couldn't be read.")
		return
	_queued.clear()  # All from before the host's copy.
	if _game != null and _game.is_resolving():
		# Loaded once our turn has resolved (see flush()); the host's messages
		# from now on wait for it.
		_pending_state = [at_epoch, data]
		return
	_pending_state = null
	_load_state(at_epoch, data)


## Loads the host's game `data` (see _net_state_chunk()), from epoch
## `at_epoch`, by reloading the game scene. Messages sent since it was sent
## are kept for the new game.
func _load_state(at_epoch: int, data: Dictionary) -> void:
	epoch = at_epoch
	if _game != null:
		data["tutorials"] = _game.game.tutorials.to_dict()  # Ours, not the host's.
		_game = null
	Game.pending_load = data
	reloading = true
	get_tree().reload_current_scene()

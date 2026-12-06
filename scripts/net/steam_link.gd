class_name SteamLink
extends Node
## Steam lobbies, invites and connections, for network games over Steam.
## Belongs to NetSession (Net.steam).
##
## Needs the GodotSteam add-on (https://godotsteam.com) with its
## SteamMultiplayerPeer, built for this Godot version, and the game's Steam
## App ID (a steam_appid.txt next to the game while developing). Without
## them `available` is false and nothing here does anything: the game still
## runs, and network games connect by IP address instead.
##
## Steam is only reached through Engine.get_singleton("Steam") and
## ClassDB, never by name, so this file loads with or without the add-on.
## Calls are written for GodotSteam 4.x; its API has changed a little between
## versions, and the places that differ are handled both ways below.
##
## How it plays out:
##   Host:  host_lobby() -> Steam makes a friends-only lobby -> a
##          SteamMultiplayerPeer hosts on it -> `hosted`.
##   Join:  a friend clicks Join Game in Steam, or accepts an invite
##          (`invite_accepted`, or the game is started with +connect_lobby)
##          -> join_lobby() -> a SteamMultiplayerPeer connects to the
##          lobby's owner -> `joined`.
## Steam carries the traffic through its relays, so nobody needs to open
## ports on their router.

## A lobby is up and this peer hosts it: hand it to the multiplayer API.
signal hosted(peer: MultiplayerPeer)
## Joined a lobby: this peer connects to its host.
signal joined(peer: MultiplayerPeer)
signal failed(reason: String)
## The player accepted a Steam invite (or clicked Join Game on a friend).
signal invite_accepted(lobby_id: int)

## Steam's k_ELobbyTypeFriendsOnly.
const LOBBY_FRIENDS_ONLY := 1
## Steam's k_EResultOK (lobby_created) and k_EChatRoomEnterResponseSuccess (lobby_joined).
const RESULT_OK := 1
## Tags our lobbies, so we never join some other game's.
const LOBBY_KEY := "game"
const LOBBY_VALUE := "extracting_mars"

## Whether Steam is up and the add-on has what network games need.
var available := false
## The lobby we're in, or 0.
var lobby_id := 0

var _steam: Object


func _ready() -> void:
	if not Engine.has_singleton("Steam") or not ClassDB.class_exists("SteamMultiplayerPeer"):
		return
	_steam = Engine.get_singleton("Steam")
	# Newer GodotSteam versions can start Steam themselves (a project
	# setting); starting it again is harmless.
	var result: Variant = _steam.call("steamInitEx")
	var started := result is Dictionary and int(result.get("status", -1)) == 0
	if not started and not bool(_steam.call("loggedOn")):
		push_warning("Steam isn't running (%s) - network games will connect by IP address." % str(result))
		return
	available = true
	_steam.connect("lobby_created", _on_lobby_created)
	_steam.connect("lobby_joined", _on_lobby_joined)
	_steam.connect("join_requested", _on_join_requested)
	_check_command_line.call_deferred()


func _process(_delta: float) -> void:
	if available:
		_steam.call("run_callbacks")


## The player's Steam name.
func persona_name() -> String:
	return str(_steam.call("getPersonaName")) if available else ""


## Makes a friends-only lobby with room for `members` (see `hosted`).
func host_lobby(members: int) -> void:
	if not available:
		failed.emit("Steam isn't running.")
		return
	_steam.call("createLobby", LOBBY_FRIENDS_ONLY, members)


func join_lobby(id: int) -> void:
	if not available:
		failed.emit("Steam isn't running.")
		return
	_steam.call("joinLobby", id)


## Opens Steam's invite-a-friend window for our lobby.
func invite_friends() -> void:
	if available and lobby_id != 0:
		_steam.call("activateGameOverlayInviteDialog", lobby_id)


func leave_lobby() -> void:
	if available and lobby_id != 0:
		_steam.call("leaveLobby", lobby_id)
	lobby_id = 0


func _on_lobby_created(result: int, id: int) -> void:
	if result != RESULT_OK:
		failed.emit("Steam couldn't make a lobby (error %d)." % result)
		return
	lobby_id = id
	_steam.call("setLobbyData", id, LOBBY_KEY, LOBBY_VALUE)
	_steam.call("setLobbyJoinable", id, true)
	var peer: Object = ClassDB.instantiate("SteamMultiplayerPeer")
	var err: int
	if peer.has_method("host_with_lobby"):
		err = peer.call("host_with_lobby", id)
	else:
		err = peer.call("create_host", 0)
	if err != OK:
		leave_lobby()
		failed.emit("Couldn't host on Steam (error %d)." % err)
		return
	hosted.emit(peer as MultiplayerPeer)


func _on_lobby_joined(id: int, _permissions: int, _locked: bool, response: int) -> void:
	var owner: int = _steam.call("getLobbyOwner", id)
	if owner == int(_steam.call("getSteamID")):
		return  # Our own lobby, just made (see _on_lobby_created()).
	if response != RESULT_OK:
		failed.emit("Couldn't join that Steam lobby (it may be full, or the game has started).")
		return
	if str(_steam.call("getLobbyData", id, LOBBY_KEY)) != LOBBY_VALUE:
		_steam.call("leaveLobby", id)
		failed.emit("That isn't an Extracting Mars lobby.")
		return
	lobby_id = id
	var peer: Object = ClassDB.instantiate("SteamMultiplayerPeer")
	var err: int
	if peer.has_method("connect_to_lobby"):
		err = peer.call("connect_to_lobby", id)
	else:
		err = peer.call("create_client", owner, 0)
	if err != OK:
		leave_lobby()
		failed.emit("Couldn't connect to the host on Steam (error %d)." % err)
		return
	joined.emit(peer as MultiplayerPeer)


func _on_join_requested(id: int, _friend_id: int) -> void:
	invite_accepted.emit(id)


## Steam starts the game with "+connect_lobby <id>" when an invite is
## accepted while the game isn't running.
func _check_command_line() -> void:
	var args := OS.get_cmdline_args()
	var at := args.find("+connect_lobby")
	if at >= 0 and at + 1 < args.size() and args[at + 1].is_valid_int():
		invite_accepted.emit(int(args[at + 1]))

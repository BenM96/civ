class_name GameSetup
extends RefCounted
## How a new game is set up: the map size and who plays. The main menu fills
## one in and hands it to Game (Game.pending_setup); Game._new_world() makes
## a colony for each entry in `players`.
##
## In a network game the host's lobby holds one (see NetSession) and sends it
## to everyone as plain data (to_dict()), with a map seed so every computer
## builds the same world.

## One colony to be: who plays it, its colour and its team.
class Entry:
	extends RefCounted
	## Played by the computer (see AiController), not a person.
	var is_ai := true
	## Which Faction.PALETTE colour it has (no two colonies share one).
	var colour := 0
	## Its team number, 1 and up (see Player.team): same number, allies.
	var team := 1
	## In a network game, the multiplayer peer id of the person playing it
	## (1 = the host); 0 for an AI, or in a single player game.
	var peer_id := 0
	## In a network game, the name of the person playing it.
	var player_name := ""
	## Which AI plays it, if the computer does (see AiVersions).
	var ai_version := AiVersions.GAME_AI

	func _init(p_is_ai: bool, p_colour: int, p_team: int) -> void:
		is_ai = p_is_ai
		colour = p_colour
		team = p_team


## Which MapSize the map is.
var map_size := MapSize.DEFAULT
## The colonies. In a single player game the human at this computer first.
var players: Array[Entry] = []
## Whether tutorial tips are on (see Tutorials).
var tutorial_tips := true
## The seed the world is built from (see Game._new_world()); 0 = a random
## world. A network game picks one so every computer builds the same world.
var world_seed := 0


## A new game's starting setup: a Large map, you against four AIs, every
## colony on a team of its own (a free-for-all).
static func default_setup() -> GameSetup:
	var setup := GameSetup.new()
	setup.players.append(Entry.new(false, 0, 1))
	for i in 4:
		setup.add_ai()  # On a new team of its own.
	return setup


## The ready-made games on the Single player menu, by name: the size of each
## team, yours first. "1v2" is you alone against two allied AIs.
const PRESETS := {
	"1v1": [1, 1],
	"1v2": [1, 2],
	"1v3": [1, 3],
	"1v4": [1, 4],
	"1v5": [1, 5],
	"1v2v2v2v2": [1, 2, 2, 2, 2],
	"1v3v3v3": [1, 3, 3, 3],
}


## A ready-made game (see PRESETS): you alone on team 1, then each AI team
## in turn, on the smallest map best suited to that many colonies (or, past
## every size's best, the smallest that holds them).
static func preset(team_sizes: Array) -> GameSetup:
	var setup := GameSetup.new()
	var total := 0
	for n: int in team_sizes:
		total += n
	setup.map_size = map_size_for(total)
	for team in team_sizes.size():
		for i: int in team_sizes[team]:
			var is_ai := setup.players.size() > 0
			setup.players.append(Entry.new(is_ai, setup.next_free_colour(-1), team + 1))
	return setup


## The smallest MapSize best with at least `colonies`, or else the smallest
## that holds them (the biggest if none does).
static func map_size_for(colonies: int) -> int:
	for i in MapSize.count():
		if MapSize.recommended_players(i) >= colonies:
			return i
	for i in MapSize.count():
		if MapSize.max_players(i) >= colonies:
			return i
	return MapSize.count() - 1


## Whether another colony fits on the map.
func can_add_ai() -> bool:
	return players.size() < MapSize.max_players(map_size) and players.size() < Faction.PALETTE.size()


## Adds an AI with the first free colour, on a team of its own. Does nothing
## if can_add_ai() is false.
func add_ai() -> void:
	if not can_add_ai():
		return
	players.append(Entry.new(true, next_free_colour(-1), _new_team()))


## Adds a person joining a network game, on a team of their own: in a free
## seat, or else in place of the last AI. Returns false if every seat is
## already a person's.
func add_human(peer_id: int, player_name: String) -> bool:
	var entry: Entry
	if can_add_ai():
		entry = Entry.new(false, next_free_colour(-1), _new_team())
		players.append(entry)
	else:
		for i in range(players.size() - 1, -1, -1):
			if players[i].is_ai:
				entry = players[i]
				break
		if entry == null:
			return false
		entry.is_ai = false
	entry.peer_id = peer_id
	entry.player_name = player_name
	return true


## The entry `peer_id` plays, or -1.
func index_of_peer(peer_id: int) -> int:
	for i in players.size():
		if players[i].peer_id == peer_id and not players[i].is_ai:
			return i
	return -1


## Removes the AI at `index` in `players` (never a person), and pulls any
## team number now past team_count() back into range.
func remove(index: int) -> void:
	if index < 0 or index >= players.size() or not players[index].is_ai:
		return
	_remove_at(index)


## Takes out the seat of someone who left a network game's lobby.
func remove_peer(peer_id: int) -> void:
	var index := index_of_peer(peer_id)
	if index >= 0:
		_remove_at(index)


func _remove_at(index: int) -> void:
	players.remove_at(index)
	for entry in players:
		entry.team = mini(entry.team, team_count())


## The first team number nobody is on yet.
func _new_team() -> int:
	var team := 1
	for entry in players:
		team = maxi(team, entry.team + 1)
	return team


## The highest team number on offer: one per colony, so everyone can be on a
## team of their own.
func team_count() -> int:
	return players.size()


## The next Faction.PALETTE colour after `after` that nobody has taken
## (wrapping round); `after` itself if every other one is taken.
func next_free_colour(after: int) -> int:
	var taken := players.map(func(e: Entry) -> int: return e.colour)
	for step in range(1, Faction.PALETTE.size() + 1):
		var colour := posmod(after + step, Faction.PALETTE.size())
		if colour not in taken:
			return colour
	return after


## Why the game can't start like this, or "" if it can.
func problem() -> String:
	var most := MapSize.max_players(map_size)
	if players.size() > most:
		return "A %s map holds at most %d colonies - remove %d or pick a bigger map." % [
				MapSize.label(map_size), most, players.size() - most]
	if players.size() < 2:
		return "Add at least one AI player."
	var first_team := players[0].team
	if players.all(func(e: Entry) -> bool: return e.team == first_team):
		return "Everyone is on one team - change someone's team."
	return ""


# --- Sending it over the network -------------------------------------------

func to_dict() -> Dictionary:
	var entries := []
	for e in players:
		entries.append({"is_ai": e.is_ai, "colour": e.colour, "team": e.team,
			"peer_id": e.peer_id, "name": e.player_name, "ai_version": e.ai_version})
	return {"map_size": map_size, "tutorial_tips": tutorial_tips, "world_seed": world_seed,
		"players": entries}


static func from_dict(data: Dictionary) -> GameSetup:
	var setup := GameSetup.new()
	setup.map_size = clampi(int(data.get("map_size", MapSize.DEFAULT)), 0, MapSize.count() - 1)
	setup.tutorial_tips = bool(data.get("tutorial_tips", true))
	setup.world_seed = int(data.get("world_seed", 0))
	for d: Dictionary in data.get("players", []):
		var e := Entry.new(bool(d.get("is_ai", true)), int(d.get("colour", 0)), int(d.get("team", 1)))
		e.peer_id = int(d.get("peer_id", 0))
		e.player_name = str(d.get("name", ""))
		e.ai_version = str(d.get("ai_version", AiVersions.GAME_AI))
		setup.players.append(e)
	return setup

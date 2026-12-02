class_name GameSetup
extends RefCounted
## How a new game is set up: the map size and who plays. The main menu fills
## one in and hands it to Game (Game.pending_setup); Game._new_world() makes
## a colony for each entry in `players`.

## One colony to be: who plays it, its colour and its team.
class Entry:
	extends RefCounted
	## Played by the computer (see AiController), not the person at this computer.
	var is_ai := true
	## Which Faction.PALETTE colour it has (no two colonies share one).
	var colour := 0
	## Its team number, 1 and up (see Player.team): same number, allies.
	var team := 1

	func _init(p_is_ai: bool, p_colour: int, p_team: int) -> void:
		is_ai = p_is_ai
		colour = p_colour
		team = p_team


## Which MapSize the map is.
var map_size := MapSize.DEFAULT
## The colonies, the human at this computer first.
var players: Array[Entry] = []
## Whether tutorial tips are on (see Tutorials).
var tutorial_tips := true


## A new game's starting setup: a Large map, you alone on team 1 against
## four AIs in two pairs (teams 2 and 3).
static func default_setup() -> GameSetup:
	var setup := GameSetup.new()
	setup.players.append(Entry.new(false, 0, 1))
	for i in 4:
		setup.add_ai()
		setup.players[-1].team = 2 + i / 2
	return setup


## Whether another AI fits on the map.
func can_add_ai() -> bool:
	return players.size() < MapSize.max_players(map_size) and players.size() < Faction.PALETTE.size()


## Adds an AI with the first free colour, on a team of its own. Does nothing
## if can_add_ai() is false.
func add_ai() -> void:
	if not can_add_ai():
		return
	var team := 1
	for entry in players:
		team = maxi(team, entry.team + 1)
	players.append(Entry.new(true, next_free_colour(-1), team))


## Removes the AI at `index` in `players` (never the human), and pulls any
## team number now past team_count() back into range.
func remove(index: int) -> void:
	if index <= 0 or index >= players.size():
		return
	players.remove_at(index)
	for entry in players:
		entry.team = mini(entry.team, team_count())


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

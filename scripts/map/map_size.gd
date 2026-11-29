class_name MapSize
extends RefCounted
## The map sizes a new game can be played on, each with how many colonies
## it's meant for and the most it holds.
##
## Large (the default) is the size the game was balanced on: 5 colonies.
## The others keep about the same room per colony (~210 tiles). `max_players`
## came from trial runs of MapGenerator: the most colonies for which a new
## world almost always fits every hub, control point and Electrum deposit
## without bending the placement rules (one more and it mostly can't).

## [name, width, height, recommended colonies, most colonies]
const SIZES := [
	["Small", 28, 18, 2, 3],
	["Medium", 34, 22, 3, 4],
	["Large", 40, 26, 5, 6],
	["Huge", 52, 34, 8, 10],
]
## The size a new game starts on (Large).
const DEFAULT := 2


static func count() -> int:
	return SIZES.size()


static func label(index: int) -> String:
	return SIZES[index][0]


static func width(index: int) -> int:
	return SIZES[index][1]


static func height(index: int) -> int:
	return SIZES[index][2]


static func recommended_players(index: int) -> int:
	return SIZES[index][3]


static func max_players(index: int) -> int:
	return SIZES[index][4]


## The most colonies any size holds.
static func most_players() -> int:
	var most := 0
	for i in count():
		most = maxi(most, max_players(i))
	return most

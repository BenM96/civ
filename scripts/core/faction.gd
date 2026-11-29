class_name Faction
extends RefCounted
## Who owns a hub, its units and the structures they build.
##
## Factions are just numbers, 0 and up, one per colony. Which one is played
## from this computer is `local_faction` (set by the game); everything else
## treats all factions the same. Each colony picks one of the PALETTE
## colours at the start (see GameSetup, Player.colour), and its name comes
## with the colour ("Pink colony"). The game passes the picks to
## set_colours() when it starts or loads.

const NONE := -1
## The colony the human at this computer plays, unless the game says otherwise.
const PLAYER := 0

## The colony played from this computer: shown as "Your colony", followed by
## the camera and HUD. Set by the game when it starts or loads.
static var local_faction := PLAYER

## [name, colour] for each colour a colony can pick. Colours are chosen to
## stand out against the orange terrain and from each other. As many as the
## biggest map holds colonies (see MapSize).
const PALETTE := [
	["Cyan colony", Color(0.4, 0.85, 1.0)],
	["Pink colony", Color(1.0, 0.45, 0.85)],
	["Violet colony", Color(0.62, 0.45, 1.0)],
	["Lime colony", Color(0.6, 1.0, 0.3)],
	["White colony", Color(0.97, 0.97, 0.97)],
	["Blue colony", Color(0.25, 0.45, 1.0)],
	["Gold colony", Color(1.0, 0.88, 0.2)],
	["Teal colony", Color(0.1, 0.7, 0.62)],
	["Black colony", Color(0.12, 0.12, 0.14)],
	["Grey colony", Color(0.6, 0.62, 0.68)],
]

## The PALETTE entry each faction picked, indexed by faction. A faction
## missing from it uses the entry with its own number.
static var _colours: Array[int] = []


## Sets which PALETTE entry each faction uses, indexed by faction.
static func set_colours(colours: Array[int]) -> void:
	_colours = colours.duplicate()


## The PALETTE entry `faction` uses (may be past the end of PALETTE).
static func palette_index(faction: int) -> int:
	return _colours[faction] if faction < _colours.size() else faction


## "Your colony" for the local faction, otherwise e.g. "Pink colony".
static func get_display_name(faction: int) -> String:
	if faction == local_faction:
		return "Your colony"
	return get_colony_name(faction)


## The colony's own name, the same on every computer, e.g. "Cyan colony".
static func get_colony_name(faction: int) -> String:
	if faction < 0:
		return "Nobody"
	return colour_name(palette_index(faction))


static func get_color(faction: int) -> Color:
	if faction < 0:
		return Color(0.6, 0.6, 0.6)
	return palette_color(palette_index(faction))


## The colony name that goes with PALETTE entry `index`, e.g. "Pink colony".
static func colour_name(index: int) -> String:
	if index < PALETTE.size():
		return PALETTE[index][0]
	return "Colony %d" % (index + 1)


## PALETTE entry `index`'s colour.
static func palette_color(index: int) -> Color:
	if index < PALETTE.size():
		return PALETTE[index][1]
	# Spread extra colours around the colour wheel (golden-angle steps), but
	# skip the oranges and reds the terrain is made of.
	var hue := fposmod(0.15 + index * 0.618034, 1.0)
	hue = lerpf(0.13, 0.95, hue)
	return Color.from_hsv(hue, 0.55, 1.0)

class_name Notices
extends RefCounted
## Every event that gets a banner at the top of the screen and stops
## "Skip idle turns" - all in one place. To add one: give it a Kind and an
## entry in LIST, then have the game call notify() when it happens (see
## Game._notify()).
##
## Each entry:
##   "good":  true for good news (gold banner with a flash and punch-in),
##            false for a warning (red banner that shakes, red screen edges);
##   "alert": (optional) true for a milder heads-up instead of a warning:
##            an amber banner that just fades in and out;
##   "title": the banner's headline;
##   "body":  the text under it, with {placeholders} filled from the values
##            the game passes (String.format()).
## Several of the same kind in one turn are shown as one banner (the game
## gathers them up first - e.g. "3 enemy units...").

enum Kind { HUB_BREACHED, HUB_ATTACKED, ENEMY_SIGHTED, STRUCTURE_LOST }

const LIST := {
	# Our Infantry or Bombers knocked health off a rival's hub.
	# {other}: their colony, {left}: "4/10 health left", {cheer}: a closing line.
	Kind.HUB_BREACHED: {
		"good": true,
		"title": "HUB BREACHED!",
		"body": "Our forces tore into the {other}'s hub - {left}.\n{cheer}",
	},
	# Enemy Infantry or Bombers knocked health off our hub.
	# {other}: their colony, {left}: "4/10 health left".
	Kind.HUB_ATTACKED: {
		"good": false,
		"title": "YOUR HUB IS UNDER ATTACK!",
		"body": "The {other} is attacking your hub - {left}.\nAt 0 your colony is lost. Drive them off and repair the hub (Central Hub).",
	},
	# Enemy units came into view out of the fog of war (see Visibility) -
	# once when they're first seen, not every turn they stay in sight. A
	# milder banner than the warnings: no shake, no red screen edges.
	# {who}: e.g. "The pink colony's Infantry 2", {where}: e.g. "at (4, 7)".
	Kind.ENEMY_SIGHTED: {
		"good": false,
		"alert": true,
		"title": "Enemy sighted",
		"body": "{who} {where}.",
	},
	# An enemy demolished or captured one of our structures.
	# {what}: e.g. "An extractor was demolished by the Pink colony".
	Kind.STRUCTURE_LOST: {
		"good": false,
		"title": "STRUCTURE LOST!",
		"body": "{what}.",
	},
}


## The banner for `kind`, filled in: {"good": bool, "title", "body", "at"}.
## `at`: the tile it happened on (the camera moves there when the banner
## shows), or null.
static func make(kind: Kind, values: Dictionary, at: Variant = null) -> Dictionary:
	var entry: Dictionary = LIST[kind]
	return {"good": entry["good"], "alert": entry.get("alert", false), "title": entry["title"], "body": String(entry["body"]).format(values), "at": at}

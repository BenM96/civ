class_name AiVersions
extends RefCounted
## The different AIs a computer colony can be played by, so they can play
## against each other (see tools/ai_tournament.gd). Each colony has one
## (Player.ai_version, from GameSetup.Entry.ai_version) - GAME_AI unless set.
##
## DEFAULT is the AI in scripts/ai/ (AiController and its parts). Every
## other version is a folder in VERSIONS_DIR named for it, holding its own
## scripts: controller.gd extends AiController and, in its _init(), swaps
## in its own versions of the parts it changes (each extending the base
## part, e.g. AiEconomy) - so a version only holds what it does differently.

## The base AI: the one in scripts/ai/ itself.
const DEFAULT := "base"
## The AI computer colonies get unless told otherwise (GameSetup.Entry,
## Player): the best one so far in the tests (see scripts/ai/README.md).
const GAME_AI := "tk_elec"
const VERSIONS_DIR := "res://scripts/ai/versions"


## Every version: DEFAULT, then the folders in VERSIONS_DIR, by name.
static func names() -> Array[String]:
	var result: Array[String] = [DEFAULT]
	var found: Array[String] = []
	for folder in DirAccess.get_directories_at(VERSIONS_DIR):
		if ResourceLoader.exists("%s/%s/controller.gd" % [VERSIONS_DIR, folder]):
			found.append(folder)
	found.sort()
	result.append_array(found)
	return result


## A new AI of version `version` (DEFAULT if there's no such version) to
## play `player`.
static func create(version: String, player: Player, map: HexMap, orders: Orders) -> AiController:
	var path := "%s/%s/controller.gd" % [VERSIONS_DIR, version]
	if version != DEFAULT and ResourceLoader.exists(path):
		var script: GDScript = load(path)
		return script.new(player, map, orders)
	return AiController.new(player, map, orders)

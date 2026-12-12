class_name TurnEvents
extends RefCounted
## What the local player is told happened during a turn (Game.events):
## enemy units coming into view through the fog of war (see Visibility),
## hits on our hub or theirs, our structures demolished or captured - in
## the event log at once and as banners (see Notices) after the battle
## replays. Also refreshes the fog of war each turn.

var game: Game
## Hub hits this turn involving us, for the banners at the start of the
## next: "attacker id:defender id" -> health left (the latest).
var hub_hits: Dictionary = {}
## Our structures an enemy took this turn, for the next turn's banner:
## [[Structure.Type, by faction, captured?, hex]].
var lost_structures: Array = []
## Enemy units we could see last we looked: unit id -> true. Only newly
## sighted ones get a banner (see _check_sightings()).
var sighted: Dictionary = {}
## Only the first MAX_SIGHTED_BANNERS sightings get an Enemy sighted banner;
## after that they're only logged.
const MAX_SIGHTED_BANNERS := 5
var sighted_banners := 0
## Banners waiting for the battle replays to finish (see Notices).
var pending_notices: Array[Dictionary] = []


func _init(p_game: Game) -> void:
	game = p_game


## A hub lost health: log it if we're involved, and remember it for this
## turn's banner (see _show_notices()).
func on_hub_damaged(attacker: Player, health: int, defender: Player) -> void:
	if attacker != game.local_player and defender != game.local_player:
		return
	hub_hits["%d:%d" % [attacker.id if attacker else -1, defender.id]] = health
	if defender == game.local_player:
		game.hud.log_event("Enemy Infantry damaged our hub: %d/%d health left!" % [health, Player.HUB_MAX_HEALTH])


## Another colony demolished or captured one of our structures: log it and
## remember it for this turn's banner.
func on_structure_lost(h: Vector2i, type: Structure.Type, owner_faction: int, by_faction: int) -> void:
	if owner_faction != game.local_player.id:
		return
	var captured := game.map.get_tile(h).structure_owner == by_faction
	lost_structures.append([type, by_faction, captured, h])
	game.hud.log_event("The %s %s our %s at (%d, %d)" % [colony(by_faction), "captured" if captured else "demolished",
		Structure.get_display_name(type).to_lower(), h.x, h.y])


## Shows the map as the local player sees it through the fog of war (see
## Visibility): which tiles are greyed out, whose structures and hubs show,
## and which enemy units are drawn.
func update_fog() -> void:
	game.map.set_seen(game.local_player.id, Visibility.compute(game.map, game.local_player))
	for colony in game.players:
		colony.redraw_hub()
		for u in colony.units:
			if not u.is_animating():  # Moving ones check at each step.
				u.refresh_visibility()


## Looks for enemy units that have just come into view (out of the fog of
## war) and queues a banner for them, unless `announce` is false. Enemies on
## one of our structures that isn't linked to the hub by belts aren't
## announced (nor counted as seen, so they are if they move on).
func check_sightings(announce := true) -> void:
	var now := {}
	var newcomers: Array[Unit] = []
	for colony in game.players:
		if game.local_player.is_ally(colony) or colony.collapsed:
			continue
		for u in colony.units:
			if not u.is_in_world() or not u.fights or u.is_inside_fob() or game.map.is_fogged(u.hex):
				continue
			if _on_unlinked_structure(u.hex):
				continue
			now[u.id] = true
			if not sighted.has(u.id):
				newcomers.append(u)
	sighted = now
	if newcomers.is_empty() or not announce:
		return
	var first := newcomers[0]
	var who := "The %s's %s" % [colony(first.player.id), first.display_name]
	var where := "at (%d, %d)" % [first.hex.x, first.hex.y]
	if Hex.distance(first.hex, game.local_player.hex) <= 1:
		where = "next to your hub"
	elif game.map.get_tile(first.hex).structure_owner == game.local_player.id:
		where = "on your " + Structure.get_display_name(game.map.get_tile(first.hex).structure).to_lower()
	if newcomers.size() > 1:
		who = "%d enemy units" % newcomers.size()
		where = "- the nearest %s" % where
	if sighted_banners < MAX_SIGHTED_BANNERS:
		sighted_banners += 1
		notify(Notices.Kind.ENEMY_SIGHTED, {"who": who, "where": where}, first.hex)
	game.tutorials.on_event(Tutorials.ENEMY_SIGHTED)
	game.hud.log_event("Enemy sighted: %s %s" % [who, where])


## Whether `h` has one of our structures on it that isn't linked to the hub
## by belts (and isn't next to the hub).
func _on_unlinked_structure(h: Vector2i) -> bool:
	var tile := game.map.get_tile(h)
	return tile != null and tile.structure != Structure.Type.NONE and tile.structure_owner == game.local_player.id \
		and Hex.distance(h, game.local_player.hex) > 1 and not game.local_player.is_supply_connected(h)


## Queues an event banner (see Notices) for after any battle replays. `at`:
## where it happened (the camera moves there), or null.
func notify(kind: Notices.Kind, values: Dictionary, at: Variant = null) -> void:
	pending_notices.append(Notices.make(kind, values, at))


## Shows this turn's event banners (after the battle replays, if there are
## any) and stops Skip idle turns so the player sees what happened.
func show_notices() -> void:
	if game.turns.showing_battles or game._game_over:
		return  # Shown once the battles have been replayed.
	for key: String in hub_hits:
		var attacker := int(key.get_slice(":", 0))
		var defender := int(key.get_slice(":", 1))
		var health: int = hub_hits[key]
		if health <= 0:
			continue  # Knocked out: the elimination handles it.
		var left := "%d/%d health left" % [health, Player.HUB_MAX_HEALTH]
		if defender == game.local_player.id:
			notify(Notices.Kind.HUB_ATTACKED, {"other": colony(attacker) if attacker >= 0 else "enemy", "left": left}, game.local_player.hex)
		else:
			game.hud.log_event("Our forces damaged the %s's hub: %s" % [colony(defender), left])  # No banner.
	hub_hits = {}
	if not lost_structures.is_empty():
		var what: String
		if lost_structures.size() == 1:
			var lost: Array = lost_structures[0]
			what = "Your %s was %s by the %s" % [Structure.get_display_name(lost[0]).to_lower(),
				"captured" if lost[2] else "demolished", colony(lost[1])]
		else:
			var by := {}
			for lost: Array in lost_structures:
				by[colony(lost[1])] = true
			what = "%d of your structures were demolished or captured by the %s" % [
				lost_structures.size(), " and the ".join(by.keys())]
		notify(Notices.Kind.STRUCTURE_LOST, {"what": what}, lost_structures[0][3])
		lost_structures = []
	if pending_notices.is_empty():
		return
	for notice in pending_notices:
		game.hud.show_notice(notice)
	pending_notices = []
	game.turns.player_acted()  # Don't skip past it.


## A colony's name for messages, e.g. "pink colony".
static func colony(faction: int) -> String:
	return Faction.get_display_name(faction).to_lower()

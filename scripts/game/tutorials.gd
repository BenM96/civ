class_name Tutorials
extends RefCounted
## The tutorial tips (Game.tutorials): popups that explain things the first
## time they come up, each a Tutorial (see Registry.tutorials()).
##
## Game passes events on with on_event(); every tip whose trigger is that
## event, and whose matches() agrees, waits its turn. update() (every frame)
## shows the next one once nothing else is going on - no battle replay, no
## other popup - and holds the turn until it's closed. Each tip shows once
## per game. Only the local player gets tips.
##
## Whether tips are on, and which have been seen, are part of the saved game.

## The events tips are triggered by, and what comes with each (`data`).
## A new game has started. {}
const GAME_START := "game_start"
## A tip was closed. {"id": its id}
const TIP_CLOSED := "tip_closed"
## A unit finished training. {"unit": Unit}
const UNIT_TRAINED := "unit_trained"
## A tech was researched. {"tech": Tech}
const TECH_RESEARCHED := "tech_researched"
## An extractor was linked to the hub. {"type": ResourceDeposit.Type}
const EXTRACTOR_CONNECTED := "extractor_connected"
## Enemy units came into view. {}
const ENEMY_SIGHTED := "enemy_sighted"
## Our units fought a battle (its replay is about to play). {}
const BATTLE := "battle"
## Our hub was damaged. {"health": int}
const HUB_DAMAGED := "hub_damaged"
## A turn started. {"turn": int}
const TURN_STARTED := "turn_started"
## One of our Guards was killed. {"unit": Unit}
const GUARD_LOST := "guard_lost"
## A siege involving us is going on (checked each turn - see
## TurnManager.get_sieges()). {}
const SIEGE_STARTED := "siege_started"
## A HUD panel was opened. {"section": Hud.Section}
const PANEL_OPENED := "panel_opened"

var game: Game
## Whether tips are shown. Turning them off drops any waiting.
var enabled := true
## Every tip, in Registry order.
var _all: Array[Tutorial] = []
## Ids of the tips already shown (id -> true).
var _seen: Dictionary = {}
## Tips triggered but not yet shown, first first.
var _waiting: Array[Tutorial] = []
## The tip on screen, or null.
var _showing: Tutorial = null


func _init(p_game: Game) -> void:
	game = p_game
	for script in Registry.tutorials():
		_all.append(script.new())


## Something happened that tips may be waiting for (see the event names
## above for `event` and its `data`).
func on_event(event: String, data: Dictionary = {}) -> void:
	if not enabled:
		return
	for tip in _all:
		if tip.trigger == event and not _seen.has(tip.id) and tip != _showing and not tip in _waiting \
				and tip.matches(data, game.local_player):
			_waiting.append(tip)


## Shows the next waiting tip, if the screen is free. Called every frame.
func update() -> void:
	if _waiting.is_empty() or _showing != null or not enabled:
		return
	if game.turns.showing_battles or game.hud.is_popup_open() or game.hud.popups.game_over:
		return
	_showing = _waiting.pop_front()
	_seen[_showing.id] = true
	game.targeting.cancel()
	game.turns.paused = true  # Until it's closed (see Game: popup_closed).
	game.hud.popups.show_tip(_showing, _on_closed)


func set_enabled(on: bool) -> void:
	enabled = on
	if not on:
		_waiting.clear()
	game.hud.game_menu.tips_on = on


## Whether the tip with this id has been shown this game.
func has_seen(tip_id: String) -> bool:
	return _seen.has(tip_id)


## The tip on screen was closed; `turn_off`: with "Turn off tips".
func _on_closed(turn_off: bool) -> void:
	var closed := _showing
	_showing = null
	if turn_off:
		set_enabled(false)
	else:
		on_event(TIP_CLOSED, {"id": closed.id})


# --- Saving -----------------------------------------------------------------

func to_dict() -> Dictionary:
	return {"enabled": enabled, "seen": _seen.keys()}


func load_dict(data: Dictionary) -> void:
	_seen.clear()
	for tip_id: String in data["seen"]:
		_seen[tip_id] = true
	set_enabled(bool(data["enabled"]))

class_name BaseAlerts
extends RefCounted
## Popups about the local player's hub, FOBs and Supply Depots (Game.alerts),
## checked at the start of every turn (check()) and shown, like tutorial
## tips, once the battle replays are over and no other popup is up
## (update()). Each holds the turn until it's closed.
##
##   - Under siege: enemy units have started besieging one (see
##     Fobs.is_besieged(), SiegeMission). Once per siege.
##
## It has Acknowledge, Show me (opens the base's panel, FobPanel) and, if
## anyone inside can fight, Sally out (see Sallies). (Hurt
## units a base can't treat go to the hub to heal by themselves - see
## Fobs.heal_all() - so there's no alert for them.)

var game: Game
## Bases we've warned about a siege of, until the siege ends: hex -> true.
var _sieges: Dictionary = {}
## Alerts waiting to be shown: [{"kind": "siege", "at": hex}].
var _waiting: Array[Dictionary] = []
var _showing := false


func _init(p_game: Game) -> void:
	game = p_game


## Looks for something new to tell the player about (each turn's start).
func check() -> void:
	var fobs := game.local_player.fobs
	var bases := fobs.get_bases()
	bases.push_front(game.local_player.hex)
	for h: Vector2i in _sieges.keys():
		if not h in bases or not fobs.is_besieged(h):
			_sieges.erase(h)
	for h in bases:
		if fobs.is_besieged(h) and not _sieges.has(h):
			_sieges[h] = true
			_waiting.append({"kind": "siege", "at": h})


## Shows the next waiting alert, if the screen is free. Called every frame.
func update() -> void:
	if _waiting.is_empty() or _showing:
		return
	if game.turns.showing_battles or game.hud.is_popup_open() or game.hud.popups.game_over:
		return
	var alert: Dictionary = _waiting.pop_front()
	var h: Vector2i = alert["at"]
	var fobs := game.local_player.fobs
	if not fobs.is_valid_base(h):
		return  # Gone since.
	var buttons: Array = []
	var title := ""
	var message := ""
	var place := fobs.place_name(h)
	if not fobs.is_besieged(h):
		return
	var count := fobs.get_besiegers(h).size()
	var hub := h == game.local_player.hex
	title = "%s Under Siege" % ("Hub" if hub else "Supply Depot" if fobs.is_depot(h) else "FOB")
	message = ("%d enemy unit(s) are besieging %s: every %d turns their Infantry blast 1 health off it, and at 0 they storm it%s.\n\n" +
		"Nobody inside can leave until they're gone - not even QRF. Sally out to fight them next turn, " +
		"send more units in to help, or drive them off from outside.") % [count, place, SiegeMission.BLAST_TURNS,
		" - if it falls, your colony is lost" if hub else ""]
	if fobs.get_sally_refusal(h) == "" and not fobs.is_sallying(h):
		buttons.push_front(["Sally out", func() -> void:
			var reason := game.submit(Orders.sally_out(h, true))
			if reason != "":
				game.hud.log_event("Can't sally out: %s" % reason)])
	buttons.push_front(["Show me", func() -> void:
		game.camera.focus_on(game.map.hex_to_world(h))
		if hub:
			game.hud.open_section(Hud.Section.HUB)
		else:
			game.hud.show_fob(game.local_player, h)])
	buttons.push_front(["Acknowledge", Callable()])
	_showing = true
	game.targeting.cancel()
	game.turns.paused = true  # Until it's closed (see Game: popup_closed).
	game.hud.popups.show_alert(title, message, buttons, func() -> void: _showing = false, "warning")


# --- Saving -----------------------------------------------------------------

func to_dict() -> Dictionary:
	return {}


func load_dict(_data: Dictionary) -> void:
	pass

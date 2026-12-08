class_name BaseAlerts
extends RefCounted
## Popups about the local player's FOBs and Supply Depots (Game.alerts),
## checked at the start of every turn (check()) and shown, like tutorial
## tips, once the battle replays are over and no other popup is up
## (update()). Each holds the turn until it's closed.
##
##   - Under attack: enemy Infantry have started waiting next to one to
##     storm it (see Fobs.is_besieged()). Once per siege.
##   - Hurt units not healing: units inside that are hurt but aren't being
##     healed - infantry with no Medic there, or armour with no Mechanic
##     there. Once per base, until none there are left hurt and
##     not healing; "Don't tell me again" turns these off for the game. Hurt
##     a "Heal at hub" button sends them all to the hub to be healed or
##     repaired, then back (see HealAtHubMission).
##
## Both have Acknowledge and Show me (opens the base's panel, FobPanel).
## Whether the hurt-unit alerts are off is saved with the tutorial tips (see
## Game.save_game()), the other thing only the local player sees.

var game: Game
## "Don't tell me again" was pressed on a hurt-unit alert.
var hurt_alerts_off := false
## Bases we've warned about a siege of, until the siege ends: hex -> true.
var _sieges: Dictionary = {}
## Bases we've warned about hurt units at, until there are none: hex -> true.
var _hurt: Dictionary = {}
## Alerts waiting to be shown: [{"kind": "siege" or "hurt", "at": hex}].
var _waiting: Array[Dictionary] = []
var _showing := false


func _init(p_game: Game) -> void:
	game = p_game


## Looks for something new to tell the player about (each turn's start).
func check() -> void:
	var fobs := game.local_player.fobs
	var bases := fobs.get_bases()
	for h: Vector2i in _sieges.keys():
		if not h in bases or not fobs.is_besieged(h):
			_sieges.erase(h)
	for h: Vector2i in _hurt.keys():
		if not h in bases or get_unhealed(h).is_empty():
			_hurt.erase(h)
	for h in bases:
		if fobs.is_besieged(h) and not _sieges.has(h):
			_sieges[h] = true
			_waiting.append({"kind": "siege", "at": h})
		if not hurt_alerts_off and not _hurt.has(h) and not get_unhealed(h).is_empty():
			_hurt[h] = true
			_waiting.append({"kind": "hurt", "at": h})


## Units based at our FOB or depot at `h`, inside it, that are hurt and
## not being healed (or waiting to be): infantry with no Medic there, and
## any armour.
func get_unhealed(h: Vector2i) -> Array[Unit]:
	var fobs := game.local_player.fobs
	var result: Array[Unit] = []
	for u in fobs.get_units_inside(h):
		if u.base == h and u.is_injured() and not fobs.heals(u):
			result.append(u)
	return result


## Shows the next waiting alert, if the screen is free. Called every frame.
func update() -> void:
	if _waiting.is_empty() or _showing:
		return
	if game.turns.showing_battles or game.hud.is_popup_open() or game.hud.popups.game_over:
		return
	var alert: Dictionary = _waiting.pop_front()
	var h: Vector2i = alert["at"]
	var fobs := game.local_player.fobs
	if not h in fobs.get_bases():
		return  # Gone since.
	var buttons: Array = []
	var title := ""
	var message := ""
	var place := fobs.place_name(h)
	if alert["kind"] == "siege":
		if not fobs.is_besieged(h):
			return
		var count := fobs.get_besiegers(h).size()
		title = "%s Under Attack" % ("Supply Depot" if fobs.is_depot(h) else "FOB")
		message = ("%d enemy Infantry are waiting next to %s to storm it in %d turns.\n\n" +
			"Nobody inside can leave until they're gone or it's been stormed - QRF units stay in to defend it. " +
			"Everyone inside fights, and can't break; armour can't fight in there. Send more units in to help " +
			"(Rebase), or drive the attackers off from outside.") % [count, place, CaptureMission.CAPTURE_TURNS]
	else:
		var hurt := get_unhealed(h)
		if hurt.is_empty():
			return
		var armour := hurt.filter(func(u: Unit) -> bool: return u.unit_type == Unit.UnitType.ARMOUR)
		var infantry := hurt.filter(func(u: Unit) -> bool: return u.unit_type != Unit.UnitType.ARMOUR)
		title = "Hurt Units Not Healing"
		var parts: PackedStringArray = []
		if not infantry.is_empty():
			parts.append("%s %s hurt at %s with no Medic there to heal %s. Send a Builder there on Medic duty (Field Medicine), or send %s to the hub to heal." % [
				_names(infantry), "is" if infantry.size() == 1 else "are", place, "it" if infantry.size() == 1 else "them",
				"it" if infantry.size() == 1 else "them"])
		if not armour.is_empty():
			parts.append("%s %s damaged at %s with no Mechanic there to repair %s. Send a Builder there on Mechanic duty (Field Medicine), or send %s to the hub to be repaired." % [
				_names(armour), "is" if armour.size() == 1 else "are", place, "it" if armour.size() == 1 else "them",
				"it" if armour.size() == 1 else "them"])
		parts.append("Heal at hub sends %s to the hub; %s back here afterwards." % [
			"it" if hurt.size() == 1 else "them", "it comes" if hurt.size() == 1 else "they come"])
		buttons.append(["Heal at hub", func() -> void:
			var groups_sent := {}
			for u: Unit in hurt:
				if u.battle_group_id != 0:
					if not groups_sent.has(u.battle_group_id):
						groups_sent[u.battle_group_id] = true
						game.hud.heal_at_hub_requested.emit(game.local_player.battle_groups.get_group_of(u))
				else:
					game.hud.heal_at_hub_requested.emit(u)])
		message = "\n\n".join(parts)
		buttons.append(["Don't tell me again", func() -> void: hurt_alerts_off = true])
	buttons.push_front(["Show me", func() -> void:
		game.camera.focus_on(game.map.hex_to_world(h))
		game.hud.show_fob(game.local_player, h)])
	buttons.push_front(["Acknowledge", Callable()])
	_showing = true
	game.targeting.cancel()
	game.turns.paused = true  # Until it's closed (see Game: popup_closed).
	# A siege is urgent; hurt units not healing come up a lot, so get the
	# milder heads-up sound.
	var sound := "warning" if alert["kind"] == "siege" else "alert"
	game.hud.popups.show_alert(title, message, buttons, func() -> void: _showing = false, sound)


static func _names(units: Array) -> String:
	var names: PackedStringArray = []
	for u: Unit in units:
		names.append(u.display_name)
	if names.size() == 1:
		return names[0]
	return ", ".join(names.slice(0, names.size() - 1)) + " and " + names[names.size() - 1]


# --- Saving -----------------------------------------------------------------

func to_dict() -> Dictionary:
	return {"hurt_alerts_off": hurt_alerts_off}


func load_dict(data: Dictionary) -> void:
	hurt_alerts_off = bool(data["hurt_alerts_off"])

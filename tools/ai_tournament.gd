extends SceneTree
## Plays one game between AI versions (see AiVersions), headless, and
## writes how each did as JSON. Run with:
##   godot --headless --path . -s res://tools/ai_tournament.gd -- \
##       versions=base,v2,v3,base,v2 game=0 seed=1001 turns=1500 out=C:/path/result.json
##
## Every colony is played by an AI, each on a team of its own. The seats
## (the hub spots) are dealt the versions in order, rotated by `game`, so
## over several games every version starts from every spot. The game stops
## when someone wins - the win goal, or every rival collapsed - or after
## `turns` turns. For each colony it records the score used to compare
## AIs: producing extractors and units at the end, and the damage it dealt
## other colonies (HP of their units, and health off their hubs, FOBs and
## depots - see Player.damage_dealt).

var game: Game
var args := {}
var eliminated_on := {}  # faction -> turn it collapsed
var fell_by := {}  # faction -> "hub" (hub destroyed) or "units" (every unit lost)
var winners: Array = []
var stopped := false


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		var parts := a.split("=", true, 1)
		if parts.size() == 2:
			args[parts[0]] = parts[1]
	var versions: PackedStringArray = str(args.get("versions", "base,base,base,base,base")).split(",")
	var game_index := int(args.get("game", 0))
	var max_turns := int(args.get("turns", 1500))
	var out_path := str(args.get("out", ""))
	var started := Time.get_ticks_msec()

	var setup := GameSetup.new()
	setup.tutorial_tips = false
	setup.world_seed = int(args.get("seed", 1000 + game_index))
	for i in versions.size():
		# Colony 0 is "the player at this computer" as far as the game is
		# concerned (it needs one), but an AI plays it too.
		var entry := GameSetup.Entry.new(i != 0, i, i + 1)
		entry.ai_version = versions[(i + game_index) % versions.size()]
		setup.players.append(entry)
	Game.pending_setup = setup
	game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	await process_frame
	await process_frame
	var turns := game.turns
	for s in ["battles_fought", "unit_starved", "win_goal_reached", "colonies_eliminated"]:
		for c in turns.get_signal_connection_list(s):
			turns.disconnect(s, c.callable)
	turns.colonies_eliminated.connect(_on_eliminated)
	turns.win_goal_reached.connect(func(w: Array[Player]) -> void:
		winners = w.map(func(p: Player) -> int: return p.id)
		stopped = true)
	game.tutorials.set_enabled(false)
	game.alerts.hurt_alerts_off = true
	game.add_ai(game.local_player)
	print("seats: ", game.players.map(func(p: Player) -> String: return "%d:%s" % [p.id, p.ai_version]))

	while not stopped and turns.turn < max_turns:
		game.alerts._waiting.clear()
		if game.hud.popups.is_popup_open():
			game.hud.popups.popup.queue_free()
			game.hud.popups.close_popup()
		turns.paused = false
		turns.showing_battles = false
		turns.end_turn()
		await process_frame
		var alive := turns.players.filter(func(p: Player) -> bool: return not p.collapsed)
		if alive.size() <= 1:
			winners = alive.map(func(p: Player) -> int: return p.id)
			stopped = true
		if turns.turn % 100 == 0:
			print("turn ", turns.turn, " ", _summary())

	var result := {
		"game": game_index, "seed": setup.world_seed, "turns": turns.turn,
		"seconds": (Time.get_ticks_msec() - started) / 1000.0, "winners": winners, "colonies": [],
	}
	for p in game.players:
		var takeovers := [0, 0]
		for ai in game.ais:
			if ai.player == p and "takeovers_started" in ai:
				takeovers = [ai.takeovers_started, ai.takeovers_done]
		result["colonies"].append({
			"takeovers_started": takeovers[0], "takeovers_done": takeovers[1],
			"faction": p.id, "version": p.ai_version, "extractors": _extractors(p),
			"units": p.units.size(), "damage": p.damage_dealt,
			"fobs": p.fobs_built, "depots": p.depots_built, "fobs_held": p.fobs.get_fob_bases().size(), "depots_held": p.fobs.get_bases().size() - p.fobs.get_fob_bases().size(), "structure_damage": p.structure_damage,
			"collapsed": p.collapsed, "eliminated_on": eliminated_on.get(p.id, -1), "fell_by": fell_by.get(p.id, ""),
			"winner": p.id in winners,
		})
	var text := JSON.stringify(result)
	print("RESULT ", text)
	if out_path != "":
		var f := FileAccess.open(out_path, FileAccess.WRITE)
		f.store_string(text)
		f.close()
	quit()


func _on_eliminated(eliminated: Array[Player]) -> void:
	for colony in eliminated:
		eliminated_on[colony.id] = game.turns.turn
		fell_by[colony.id] = "hub" if colony.hub_health <= 0 else "units"
		game.turns.remove_colony(colony)
		colony.collapse()


func _extractors(p: Player) -> int:
	return 0 if p.collapsed else p.get_producing_extractors().size()


func _summary() -> String:
	var parts: PackedStringArray = []
	for p in game.players:
		var tag := ""
		for ai in game.turns.ais:
			if ai.player == p and "expansion_target" in ai and ai.expansion_target != null:
				tag = " e%s%s" % [ai.expansion_target, "!" if ai.target_rival else ""]
		parts.append("%s[x%d u%d d%d s%d f%d dp%d%s]" % [p.ai_version, _extractors(p), p.units.size(), p.damage_dealt,
			p.structure_damage, p.fobs_built, p.depots_built, tag + (" dead" if p.collapsed else "")])
	return " ".join(parts)

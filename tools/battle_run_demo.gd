extends SceneTree
## Watch real battle replays as the game shows them (see Game._show_battles()):
## the camera glides to each place, the replay grows out of the map, and
## replays in one place play as one run, back to back in the same area.
##
## Every colony - ours too - is played by the AI (with extra resources
## every few turns, so the fighting starts early), turns are ended as fast
## as they'll go with the replays held back, and the first `count` turns
## with replays that involve us (a run of several in one place when one
## comes up - rare in an AI game) are
## shown in full, in the window, as the game would show them.
##   Godot --path . -s tools/battle_run_demo.gd [-- seed=3 count=3 turns=400]

var game: Game
var _reports: Array[Dictionary] = []


func _initialize() -> void:
	_run()


func _run() -> void:
	var opts := {"seed": "3", "count": "3", "turns": "400"}
	for arg in OS.get_cmdline_user_args():
		if "=" in arg:
			opts[arg.get_slice("=", 0)] = arg.get_slice("=", 1)
	var setup := GameSetup.default_setup()
	setup.world_seed = int(opts["seed"])
	setup.tutorial_tips = false
	Game.pending_setup = setup
	seed(int(opts["seed"]))
	game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	await process_frame
	await process_frame
	game.turns.ais.append(AiController.new(game.local_player, game.map, game.orders))
	# Replays are held back (collected here) until a turn worth watching.
	for sig in ["battles_fought", "unit_starved", "win_goal_reached", "colonies_eliminated"]:
		for c in game.turns.get_signal_connection_list(sig):
			game.turns.disconnect(sig, c["callable"])
	game.turns.battles_fought.connect(func(reports: Array[Dictionary]) -> void: _reports = reports)
	var shown := 0
	for t in int(opts["turns"]):
		if t % 5 == 0:
			for pl: Player in game.players:
				game.orders.submit(pl.id, Orders.debug_resources())
		_reports = []
		game.hud.set_hint("Battle replay demo: looking for battles... (turn %d)" % game.turns.turn)
		game.turns.paused = false
		game.turns.showing_battles = false
		game.turns.end_turn()
		await process_frame
		while game.turns.is_ending():  # The moves play out before the battles (see TurnManager.before_battles).
			await process_frame
		var ours: Array = game.merge_bombing(game.group_by_place(_reports)).filter(game._involves_us)
		var runs := Game.split_runs(ours)
		var longest := 0
		for run: Array in runs:
			longest = maxi(longest, run.size())
		if ours.is_empty():
			continue
		shown += 1
		var sizes := runs.map(func(run: Array) -> int: return run.size())
		print("turn %d: %d replay(s) in %d place(s) %s" % [game.turns.turn, ours.size(), runs.size(), sizes])
		game.hud.set_hint("Battle replay demo %d of %s: turn %d - %d replay(s) in %d place(s)" % [
			shown, opts["count"], game.turns.turn, ours.size(), runs.size()])
		await game._show_battles(_reports)
		await create_timer(1.0).timeout
		if shown >= int(opts["count"]):
			break
	if shown == 0:
		print("no turn with replays of ours found")
	game.hud.set_hint("Battle replay demo: done")
	await create_timer(1.5).timeout
	quit()

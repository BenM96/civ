class_name Game
extends Node2D
## Main game controller: builds (or loads) the world, routes input and
## connects the HUD.
##
## The local player opens their hub and gives orders to units at home, then
## presses End Turn. Every action goes through Orders; how the turn is then
## resolved lives in TurnManager. Nothing here assumes which colony is the
## local one, or how many colonies there are - see local_player.
##
## F5 saves the game, F9 loads it (see SaveGame); so does the Escape menu
## (see GameMenu).

## A saved game to load instead of starting a new one. Set it, then reload
## the scene (see load_game()).
static var pending_load: Dictionary = {}
## How to set up the next new game (the main menu fills it in - see
## GameSetup). Null: GameSetup.default_setup(), e.g. when main.tscn is run
## on its own.
static var pending_setup: GameSetup = null

## This turn's battle replays are over and the map shows their results (see
## _show_battles()). The turn's outcome - a colony knocked out, a win - is
## only shown after.
signal battles_shown

## Skip straight past turns where every unit is already busy when the turn
## starts (nobody needs orders). Turns where the player acts are never skipped.
@export var auto_skip_turns := true
## Hubs are never placed closer together than this many tiles.
@export var min_player_distance := 10
## Hubs are at least this many tiles in from the edge of the map (a hub in
## column 5 has 5 tiles between it and the edge).
@export var min_edge_distance := 5
## Most seconds the battle replays wait for this turn's moves to play first.
const MAX_MOVE_WAIT := 5.0

@onready var map: HexMap = $HexMap
@onready var players_root: Node2D = $Players
@onready var overlay: HexOverlay = $HexOverlay
@onready var camera: CameraController = $Camera
@onready var hud: Hud = $Hud

## Every player in the game, indexed by Player.id. Those with is_ai set
## get an AiController; the rest are played by humans (in a network game,
## one at each computer).
var players: Array[Player] = []
## The AI playing each computer-controlled colony (in a network game, only
## on the host).
var ais: Array[AiController] = []
## The player at this computer: the first human player, or in a network game
## the one this computer plays (see NetSession).
var local_player: Player
## The network game, if this is one (see NetGame); null otherwise.
var net_game: NetGame
## The network session (the autoload "Net" - see NetSession).
var net: NetSession
var orders: Orders
var turns: TurnManager
## The map as it was before the turn resolved, over the tiles still to be
## replayed (see _show_battles()).
var snapshot: MapSnapshot
## What the player could still do this turn - drives the Next button and
## stops auto-skip (see Attention).
var attention: Attention
## The mouse on the map: hover info and picking targets (see TargetingController).
var targeting := TargetingController.new(self)
## What the player is told happened each turn (see TurnEvents).
var events := TurnEvents.new(self)
## The tutorial tips (see Tutorials).
var tutorials: Tutorials
## Popups about our FOBs and depots: under attack, hurt units not healing.
var alerts: BaseAlerts
## Whether a new game starts with tutorial tips on (from its GameSetup).
var _tips_on_start := true
## Seconds between refreshes of the Next button and the blockers list.
const BLOCKERS_REFRESH := 0.2
var _blockers_wait := 0.0

## Set once someone wins or loses; stops input.
var _game_over := false
## A starvation report (see PlayerEconomy.starve()) waiting for this turn's
## battle replays to finish before its popup shows; {} if none.
var _pending_starvation: Dictionary = {}
## The last turn one of our units starved (the popup shows when starving
## starts again and when a unit dies of it, not every turn).
var _last_starved_turn := -10
## Space stopped Skip idle turns on this turn (see _pause_skipping()).
var _skip_paused := false
## Whether the round End Turn button shows Pause (idle turns being skipped).
var _showing_skipping := false

func _ready() -> void:
	overlay.map = map
	var save := pending_load
	pending_load = {}
	var start_turn := 1
	if save.is_empty():
		_new_world()
	else:
		start_turn = _load_world(save)
	var colours: Array[int] = []
	for player in players:
		colours.append(player.colour)
	Faction.set_colours(colours)
	# One set of tech trees for everyone, shuffled from the map's seed (so a
	# loaded game gets the same ones back).
	var tech_trees := TechTrees.new(map.last_seed)
	for player in players:
		player.tech_trees = tech_trees
	net = NetSession.main
	var network := net != null and net.in_game()
	if network:
		local_player = players[net.local_faction()]
	else:
		for player in players:
			if not player.is_ai:
				local_player = player
				break
	Faction.local_faction = local_player.id
	orders = Orders.new(map, players)
	# In a network game only the host runs the AIs (and sends their orders).
	if not network or net.is_host():
		for player in players:
			if player.is_ai and not player.collapsed:
				ais.append(AiVersions.create(player.ai_version, player, map, orders))
	_setup_turns(start_turn)
	if network:
		net_game = NetGame.new(self, net)
		turns.lockstep = net_game
		net.session_ended.connect(_on_session_ended)
		hud.game_menu.network_game = true
	turns.win_goal_reached_already = bool(save.get("win_goal_reached", false))  # A new game has no save.
	UnitStackLayout.arrange(map)

	for player in players:
		player.hub_damaged.connect(events.on_hub_damaged.bind(player))
	map.structure_lost.connect(events.on_structure_lost)
	local_player.unit_event.connect(hud.log_event)
	local_player.units_changed.connect(_refresh_markers)
	hud.end_turn_requested.connect(_on_end_turn_pressed)
	hud.section_closed.connect(attention.dismiss_section)
	hud.mission_requested.connect(targeting.begin)
	hud.mission_choice_changed.connect(targeting.change_order)
	hud.cancel_mission_requested.connect(func(unit: Unit) -> void:
		if submit(Orders.cancel_mission(unit)) == "":
			hud.log_event("%s's mission was cancelled" % unit.display_name))
	hud.focus_requested.connect(func(unit: Unit) -> void: camera.focus_on(map.hex_to_world(unit.hex)))
	hud.room_move_requested.connect(func(unit: Unit, room_id: String, wait_turns: int) -> void:
		var reason := submit(Orders.move_room(unit, room_id, wait_turns))
		if reason != "":
			hud.log_event("Can't move %s: %s" % [unit.display_name, reason]))
	hud.hub_panel_closed.connect(targeting.cancel)
	hud.recall_all_requested.connect(func() -> void:
		targeting.cancel()
		submit(Orders.recall_all()))
	hud.air_duty_requested.connect(func(unit: Unit, duty: String) -> void:
		var reason := submit(Orders.air_duty(unit, duty))
		if reason != "":
			hud.log_event("Can't move %s: %s" % [unit.display_name, reason]))
	hud.recall_requested.connect(func(unit: Unit) -> void:
		var reason := submit(Orders.recall(unit))
		if reason != "":
			hud.log_event("Can't recall %s: %s" % [unit.display_name, reason]))
	hud.location_requested.connect(func(h: Vector2i) -> void: camera.focus_on(map.hex_to_world(h)))
	hud.notice_shown.connect(func(notice: Dictionary) -> void:
		if notice.get("at") != null:
			camera.focus_on(map.hex_to_world(notice["at"])))
	hud.regroup_requested.connect(func() -> void:
		var reason := submit(Orders.start_regroup())
		if reason != "":
			hud.log_event("Can't regroup: %s" % reason)
		hud.refresh())
	hud.battle_group_join_requested.connect(func(unit: Unit, number: int) -> void:
		var reason := submit(Orders.join_battle_group(unit, number))
		if reason != "":
			hud.log_event("Can't put %s in Battle Group %d: %s" % [unit.display_name, number, reason])
		hud.refresh())
	hud.battle_group_leave_requested.connect(func(unit: Unit) -> void:
		var reason := submit(Orders.leave_battle_group(unit))
		if reason != "":
			hud.log_event("Can't take %s out of its battle group: %s" % [unit.display_name, reason])
		hud.refresh())
	hud.auto_end_toggled.connect(turns.set_auto_skip)
	hud.train_requested.connect(func(bp: UnitBlueprint) -> void:
		submit(Orders.train(bp.unit_name)))
	hud.cancel_training_requested.connect(func(index: int) -> void:
		submit(Orders.cancel_training(index)))
	hud.build_building_requested.connect(func(building_id: String) -> void:
		var reason := submit(Orders.build_building(building_id))
		if reason != "":
			hud.log_event("Can't build that: %s" % reason))
	hud.cancel_building_requested.connect(func(index: int) -> void:
		submit(Orders.cancel_building(index)))
	hud.research_requested.connect(func(tech_id: String) -> void:
		var reason := submit(Orders.research(tech_id))
		if reason != "":
			hud.log_event("Can't research that: %s" % reason))
	hud.cancel_research_requested.connect(func(tech_id: String) -> void:
		submit(Orders.cancel_research(tech_id)))
	hud.repair_hub_requested.connect(func() -> void:
		var reason := submit(Orders.repair_hub())
		if reason == "":
			hud.log_event("Repaired the hub (%d/%d health)." % [local_player.hub_health, Player.HUB_MAX_HEALTH])
		else:
			hud.log_event("Can't repair the hub: %s" % reason)
		hud.refresh())
	hud.repair_request_requested.connect(func(h: Vector2i, on: bool) -> void:
		var reason := submit(Orders.request_repair(h, on))
		if reason != "":
			hud.log_event("Can't request repairs: %s" % reason)
		hud.refresh())
	hud.sally_requested.connect(func(h: Vector2i, on: bool) -> void:
		var reason := submit(Orders.sally_out(h, on))
		if reason != "":
			hud.log_event("Can't sally out: %s" % reason)
		hud.refresh())
	hud.heal_at_hub_requested.connect(func(unit: Unit) -> void:
		var reason := submit(Orders.heal_at_hub(unit))
		if reason != "":
			hud.log_event("Can't send %s to the hub: %s" % [unit.display_name, reason])
		hud.refresh())
	hud.skip_regroup_requested.connect(func(group: Unit) -> void:
		var reason := submit(Orders.skip_regroup(group))
		if reason != "":
			hud.log_event("Can't skip %s's regroup: %s" % [group.display_name, reason])
		hud.refresh())
	hud.skip_healing_requested.connect(func(unit: Unit) -> void:
		var reason := submit(Orders.skip_healing(unit))
		if reason != "":
			hud.log_event("Can't skip healing for %s: %s" % [unit.display_name, reason])
		hud.refresh())
	hud.heal_order_requested.connect(func(unit: Unit, index: int) -> void:
		var reason := submit(Orders.heal_order(unit, index))
		if reason != "":
			hud.log_event("Can't reorder %s: %s" % [unit.display_name, reason])
		hud.refresh())
	# TESTING ONLY - remove before release.
	hud.debug_resources_requested.connect(func() -> void:
		if submit(Orders.debug_resources()) == "":
			hud.log_event("Testing: added %d of every resource." % Orders.DEBUG_RESOURCE_AMOUNT))
	hud.debug_all_techs_requested.connect(func() -> void:
		if submit(Orders.debug_all_techs()) == "":
			hud.log_event("Testing: every tech researched."))
	hud.save_requested.connect(save_game)
	hud.load_requested.connect(load_game)
	tutorials = Tutorials.new(self)
	alerts = BaseAlerts.new(self)
	if save.is_empty():
		tutorials.set_enabled(_tips_on_start)
	else:
		tutorials.load_dict(save["tutorials"])
		alerts.load_dict(save["tutorials"]["alerts"])
	hud.tips_toggled.connect(tutorials.set_enabled)
	local_player.unit_trained.connect(func(unit: Unit) -> void:
		tutorials.on_event(Tutorials.UNIT_TRAINED, {"unit": unit}))
	local_player.tech_researched.connect(func(tech_id: String) -> void:
		tutorials.on_event(Tutorials.TECH_RESEARCHED, {"tech": TechList.get_tech(tech_id)}))
	hud.section_opened.connect(func(section: Hud.Section) -> void:
		tutorials.on_event(Tutorials.PANEL_OPENED, {"section": section}))
	local_player.extractor_connected.connect(func(_h: Vector2i, type: ResourceDeposit.Type) -> void:
		tutorials.on_event(Tutorials.EXTRACTOR_CONNECTED, {"type": type}))
	local_player.hub_damaged.connect(func(_attacker: Player, health: int) -> void:
		tutorials.on_event(Tutorials.HUB_DAMAGED, {"health": health}))
	local_player.unit_lost.connect(func(unit: Unit) -> void:
		if unit is GuardUnit:
			tutorials.on_event(Tutorials.GUARD_LOST, {"unit": unit}))
	hud.game_menu.visibility_changed.connect(func() -> void:
		turns.paused = hud.game_menu.is_open()  # No turns skipped behind the menu...
		if hud.game_menu.is_open():
			_pause_skipping())  # ...nor once it's closed: this turn is the player's.
	hud.section_opened.connect(func(_section: Hud.Section) -> void:
		_pause_skipping())  # Opening a panel stops Skip idle turns on this turn too.
	local_player.inventory_changed.connect(_update_inventory)
	local_player.network_changed.connect(_update_inventory)
	# Unit count changes biomass upkeep, so the per-turn figure must refresh.
	local_player.units_changed.connect(_update_inventory)

	camera.set_bounds(map.get_world_rect())
	camera.focus_on(local_player.global_position)

	hud.set_turn(turns.turn)
	_update_inventory()
	hud.set_player(local_player)
	_refresh_markers()
	events.update_fog()
	events.check_sightings(false)  # Enemies already in view aren't news.
	if save.is_empty():
		hud.log_event("Your colony hub has landed on Mars. Open Mission Briefing (bottom bar) to give orders, or Central Hub to see its rooms.")
		tutorials.on_event(Tutorials.GAME_START)
	else:
		hud.log_event("Game loaded (turn %d)." % turns.turn)


## Sends one of the local player's orders. Returns "" if it was carried out,
## otherwise why not. (In a network game NetGame sends it on to the host.)
## With Mission Briefing open, giving the last unit waiting there its orders
## closes it (opening it with nobody waiting doesn't).
func submit(order: Dictionary) -> String:
	if net_game != null and net_game.is_locked():
		return "you've ended your turn (press End Turn again to take it back)"
	if turns.is_ending():
		return "the turn is ending"
	turns.player_acted()
	var briefing_had_units := hud.get_open_section() == Hud.Section.BRIEFING \
		and not local_player.get_units_needing_orders().is_empty()
	var reason := orders.submit(local_player.id, order)
	if reason == "" and order.get("order", "") == "mission":
		GameAudio.play("order")  # The unit's radio acknowledging.
	if reason == "" and briefing_had_units and local_player.get_units_needing_orders().is_empty() \
			and hud.get_open_section() == Hud.Section.BRIEFING:
		hud.close_section()
	return reason


# --- Saving and loading ----------------------------------------------------

func save_game() -> void:
	if net_game != null:
		hud.log_event("Network games can't be saved yet.")
		return
	if _game_over:
		hud.log_event("The game is over - nothing to save.")
		return
	if turns.is_ending():
		hud.log_event("Can't save while the turn is ending.")
		return
	var tips := tutorials.to_dict()
	tips["alerts"] = alerts.to_dict()  # Also only the local player's.
	var data := SaveGame.capture(map, players, turns.turn, turns.win_goal_reached_already, tips)
	var err := SaveGame.write_file(data)
	hud.log_event("Game saved (turn %d)." % turns.turn if err == OK else "Couldn't save the game (error %d)." % err)


## Replaces the current game with the saved one, by reloading the scene.
func load_game() -> void:
	if net_game != null:
		hud.log_event("Can't load a saved game during a network game.")
		return
	var data := SaveGame.read_file()
	if data.is_empty():
		hud.log_event("No saved game to load.")
		return
	pending_load = data
	get_tree().reload_current_scene()


## Rebuilds a saved game. Returns the turn it was saved on.
func _load_world(data: Dictionary) -> int:
	map.load_dict(data["map"])
	for player_data: Dictionary in data["players"]:
		var player := Player.new()
		player.id = int(player_data["id"])
		player.is_ai = bool(player_data["is_ai"])
		player.colour = int(player_data["colour"])
		players_root.add_child(player)
		player.place(map, SaveGame.hex_from_data(player_data["hex"]))
		player.load_dict(player_data)
		players.append(player)
	return int(data["turn"])


# --- World -----------------------------------------------------------------

## A fresh game, set up as pending_setup says: a new world of its map size
## (see MapGenerator.create_world()) with a colony on each of its hub spots.
## If the map has fewer spots than the setup has colonies, the last AIs are
## left out.
func _new_world() -> void:
	var setup := pending_setup if pending_setup != null else GameSetup.default_setup()
	pending_setup = null
	_tips_on_start = setup.tutorial_tips
	if setup.world_seed != 0:
		seed(setup.world_seed)  # The same world on every computer of a network game.
	map.width = MapSize.width(setup.map_size)
	map.height = MapSize.height(setup.map_size)
	var generator := MapGenerator.new(map)
	generator.colony_count = setup.players.size()
	generator.min_player_distance = min_player_distance
	generator.min_edge_distance = min_edge_distance
	var spots := generator.create_world()
	for faction in spots.size():
		players.append(_create_player(faction, spots[faction], setup.players[faction]))


## A new player with id `faction`, set up as `entry` says, and its hub at
## `spot`, with the starting units and buildings. Players start with an
## empty stockpile.
func _create_player(faction: int, spot: Vector2i, entry: GameSetup.Entry) -> Player:
	var new_player := Player.new()
	new_player.id = faction
	new_player.is_ai = entry.is_ai
	new_player.team = entry.team
	new_player.colour = entry.colour
	new_player.ai_version = entry.ai_version
	players_root.add_child(new_player)
	new_player.place(map, spot)
	map.remove_deposit(spot)
	new_player.add_unit(Miner.new())  # Every colony starts with its Miner, but no Builder.
	new_player.add_building(Greenhouse.new())
	# And its Guards, on QRF duty with no time limit (see GuardUnit).
	for i in GuardUnit.GUARDS_AT_START:
		var guard := GuardUnit.new()
		new_player.add_unit(guard)
		new_player.assign_mission(guard, QrfMission.new())
	return new_player


# --- Turns -----------------------------------------------------------------
# The turn order itself is in TurnManager; this just connects it up.

func _setup_turns(start_turn: int) -> void:
	turns = TurnManager.new()
	turns.name = "TurnManager"
	add_child(turns)
	var active: Array[Player] = []
	for colony in players:
		if not colony.collapsed:
			active.append(colony)
	turns.setup(map, local_player, active, ais.duplicate())
	attention = Attention.new(local_player)
	turns.attention = attention
	turns.turn = start_turn
	turns.auto_skip = auto_skip_turns
	turns.turn_ending.connect(targeting.cancel)
	snapshot = MapSnapshot.new()
	snapshot.name = "MapSnapshot"
	add_child(snapshot)
	snapshot.setup(map)
	if DisplayServer.get_name() != "headless":  # Nothing to see (tests, AI games).
		turns.before_resolve = func() -> void:
			targeting.cancel()  # Not in the picture.
			if turns.lockstep != null:  # Resolved in one go: no picture after the moves.
				await snapshot.capture()
		# The picture of the map is taken once this turn's moves have played
		# out, before any battle is fought (see MapSnapshot).
		turns.before_battles = func() -> void:
			await _moves_shown(MAX_MOVE_WAIT)
			await snapshot.capture()
	turns.turn_ending.connect(func() -> void:
		_skip_paused = false)
	turns.event_logged.connect(hud.log_event)
	turns.turn_started.connect(func(turn: int) -> void:
		hud.set_turn(turn)
		events.update_fog()
		events.check_sightings()
		events.show_notices.call_deferred()  # After any battles start (see there).
		tutorials.on_event(Tutorials.TURN_STARTED, {"turn": turn})
		if not turns.get_sieges().is_empty():
			tutorials.on_event(Tutorials.SIEGE_STARTED)
		alerts.check()
		_update_inventory()
		_refresh_markers())
	turns.battles_fought.connect(_show_battles)
	turns.unit_starved.connect(_on_unit_starved)
	turns.colonies_eliminated.connect(_on_colonies_eliminated)
	turns.win_goal_reached.connect(_on_win_goal_reached)
	hud.popup_closed.connect(func() -> void: turns.paused = false)


## Replays this turn's battles that our units were in, one after another,
## moving the camera to each (the rest are only in the event log). Turns
## can't be ended until they've finished (or been skipped).
func _show_battles(reports: Array[Dictionary]) -> void:
	var all := merge_bombing(group_by_place(reports))
	var ours := all.filter(_involves_us)
	for report: Dictionary in all:
		if not report in ours:
			_log_report(report)
	if ours.is_empty():
		snapshot.release_all()
		_reveal_battle_results()
		return
	var runs := split_runs(ours)
	# Where each run plays stays as it was before the turn until its
	# replays have played (see MapSnapshot).
	var run_tiles: Array = []
	for run: Array in runs:
		run_tiles.append(_run_shown_tiles(run))
		snapshot.freeze(run_tiles[-1])
	tutorials.on_event(Tutorials.BATTLE)  # Shown once the replays are over.
	# Keep the results (health, the dead) off the map until the replays.
	Unit.hold_battle_results = true
	turns.showing_battles = true
	targeting.cancel()
	# Let this turn's moves play out on the map first; aircraft then hang
	# over their targets until the replays are over (see Unit.hold_air_return).
	Unit.hold_air_return = true
	await _moves_shown(MAX_MOVE_WAIT)
	var skipping := false
	for r in runs.size():
		var run: Array = runs[r]
		var area := _run_area(run) if run.size() > 1 else []
		if not skipping and not _game_over:
			# Over to where it happened on the map, then it grows into the replay.
			var shown: Array = area if not area.is_empty() else run[0]["hexes"]
			var bounds := Rect2(map.hex_to_world(shown[0]), Vector2.ZERO)
			for h: Vector2i in shown:
				bounds = bounds.expand(map.hex_to_world(h))
			await camera.glide_to(bounds.get_center())
			await get_tree().create_timer(BATTLE_LOOK_TIME).timeout
		for i in run.size():
			var report: Dictionary = run[i]
			if not skipping and not _game_over:
				skipping = await hud.play_battle(report, map, area, _run_tiles(run, i, area), i == 0)
			_log_report(report)  # After its replay (or once skipped).
		snapshot.release(run_tiles[r])
	snapshot.release_all()
	Unit.hold_air_return = false
	for colony: Player in map.players.values():
		for u in colony.units:
			u.release_return()
	_reveal_battle_results()
	turns.showing_battles = false
	battles_shown.emit()
	_show_pending_starvation()
	events.show_notices()


## One of the local player's units starved (see PlayerEconomy.starve()):
## the first turn of starving, and any death from it, get a popup
## explaining why (after this turn's battle replays); other turns only
## the event log line.
func _on_unit_starved(player: Player, report: Dictionary) -> void:
	if player != local_player:
		return
	var started := _last_starved_turn != turns.turn - 1
	_last_starved_turn = turns.turn
	if not started and not report["died"]:
		return
	_pending_starvation = report
	if not turns.showing_battles:
		_show_pending_starvation()


func _show_pending_starvation() -> void:
	if _pending_starvation.is_empty() or _game_over:
		_pending_starvation = {}
		return
	var report := _pending_starvation
	_pending_starvation = {}
	targeting.cancel()
	turns.paused = true  # Until the popup is closed.
	camera.focus_on(local_player.global_position)
	hud.show_starvation(report)


## The replays are over: units show their real health and the dead fade out,
## and blasted, demolished and stormed structures show as they are now (see
## HexMap.show_as_before(), Player.hold_hub_health()).
func _reveal_battle_results() -> void:
	Unit.hold_battle_results = false
	map.show_all_now()
	Unit.dying.clear()  # They fade out now (see Unit.die()).
	for colony: Player in map.players.values():
		colony.show_hub_health()
		for u in colony.units:
			u.reveal_battle_results()
	UnitStackLayout.arrange(map)  # Where everyone really is now.


## eports in replay order, grouped by where they happened: each replay
## straight after the first one before it whose tiles it happened on (e.g.
## a Bomber's fight over a tile, then its bombing run there; a siege battle,
## then the belt blasts round it, then the storming). Groups keep the order
## of their first replay, and replays in a group the order they happened.
## Only the order they're shown in - the turn is already resolved.
static func group_by_place(reports: Array) -> Array:
	var groups: Array = []  # [[report, ...], ...]
	for report: Dictionary in reports:
		var group_found: Variant = null
		for group: Array in groups:
			if group.any(func(other: Dictionary) -> bool: return _same_place(other, report)):
				group_found = group
				break
		if group_found == null:
			groups.append([report])
		else:
			(group_found as Array).append(report)
	var result: Array = []
	for group: Array in groups:
		result.append_array(group)
	return result


## How long the camera rests on a battle's place before its replay grows out
## of the map.
const BATTLE_LOOK_TIME := 0.3


## Replays (in replay order - see group_by_place()) split into runs: each
## run the replays in a row that happened in one place (see _same_place()),
## which play as one - one area on the screen, one after another, without
## closing in between (see Hud.play_battle()).
static func split_runs(reports: Array) -> Array:
	var runs: Array = []
	for report: Dictionary in reports:
		if not runs.is_empty() and (runs.back() as Array).any(func(other: Dictionary) -> bool: return _same_place(other, report)):
			(runs.back() as Array).append(report)
		else:
			runs.append([report])
	return runs


## Every tile a run of replays shows: each one's tiles and the tiles round
## where it happened.
func _run_area(run: Array) -> Array:
	var area: Array = []
	for report: Dictionary in run:
		var parts: Array = [report]
		if report.has("bombing"):
			parts.append(report["bombing"])
		for part: Dictionary in parts:
			for h: Vector2i in part["hexes"] + Hex.neighbors(part["core"][0]):
				if map.has_tile(h) and not h in area:
					area.append(h)
	return area


## What stands on the run's tiles that replay `index` has no snapshot of:
## as the latest replay before it with one left them (a belt blown up just
## before stays gone), else as the first after it saw them, else as the map
## has them now (see StructureStrikes.snapshot_area()).
func _run_tiles(run: Array, index: int, area: Array) -> Dictionary:
	var result := {}
	if area.is_empty():
		return result
	var own := _snapshot_of(run[index])
	var order: Array = []
	for j in range(index - 1, -1, -1):
		order.append(j)
	for j in range(index + 1, run.size()):
		order.append(j)
	var missing: Array[Vector2i] = []
	for h: Vector2i in area:
		if own.has(h):
			continue
		for j: int in order:
			var other := _snapshot_of(run[j], j < index)
			if other.has(h):
				result[h] = other[h]
				break
		if not result.has(h):
			missing.append(h)
	var now := StructureStrikes.snapshot_area(map, missing)
	for h in now:
		result[h] = now[h]
	return result


## A replay's own snapshot of its tiles: a battle's "tiles", a strike's
## "area" (with a bombing run's), or {}. `after`: a strike's tiles as it
## left them ("area_after"), where it has them.
static func _snapshot_of(report: Dictionary, after := false) -> Dictionary:
	var result: Dictionary = report.get("tiles", report.get("area", {})).duplicate()
	if after:
		for h in report.get("area_after", {}):
			result[h] = report["area_after"][h]
	if report.has("bombing"):
		var bombed: Dictionary = report["bombing"].get("area", {})
		for h in bombed:
			if not result.has(h):
				result[h] = bombed[h]
	return result


## Each battle with aircraft in it (see BattleView.is_air_fight()) followed
## by its Bombers'
## bombing run takes the run with it (as its "bombing"), so they play as
## one replay: the fight as the Bombers fly over, then their bombs.
static func merge_bombing(reports: Array) -> Array:
	var result: Array = []
	var taken := {}
	for i in reports.size():
		if taken.has(i):
			continue
		var report: Dictionary = reports[i]
		if BattleView.is_air_fight(report):
			for j in range(i + 1, reports.size()):
				var strike: Dictionary = reports[j]
				if taken.has(j) or strike.get("kind", "") != "bomb":
					continue
				if strike["actors"].any(func(id: int) -> bool: return report["units"].has(id)):
					report["bombing"] = strike
					taken[j] = true
					break
		result.append(report)
	return result


## A replay's result in the event log (and its bombing run's - see
## merge_bombing()).
func _log_report(report: Dictionary) -> void:
	for message: String in report.get("messages", [report["message"]]):  # Several demolitions in one replay.
		hud.log_event(message)
	if report.has("bombing"):
		hud.log_event(report["bombing"]["message"])


## Whether one replay happened where the other did: either's core tiles (where
## the fighting, bombing or blasting was) among the other's tiles.
static func _same_place(a: Dictionary, b: Dictionary) -> bool:
	for h: Vector2i in b["core"]:
		if h in a["hexes"]:
			return true
	for h: Vector2i in a["core"]:
		if h in b["hexes"]:
			return true
	return false


## Every tile a run of replays plays on (each replay's own tiles - see
## Combat's report - and its run's shared area).
func _run_shown_tiles(run: Array) -> Array:
	var tiles := {}
	for h in _run_area(run) if run.size() > 1 else []:
		tiles[h] = true
	for report: Dictionary in run:
		for h in report["hexes"]:
			tiles[h] = true
		if report.has("bombing"):
			for h in report["bombing"]["hexes"]:
				tiles[h] = true
	return tiles.keys()


## Waits until no unit is still playing its move (or `limit` seconds).
func _moves_shown(limit: float) -> void:
	var waited := 0.0
	while waited < limit:
		var moving := false
		for colony: Player in map.players.values():
			for u in colony.units:
				if u.is_animating():
					moving = true
					break
			if moving:
				break
		if not moving:
			return
		await get_tree().process_frame
		waited += get_process_delta_time()


## Whether a replay plays for us: any battle our units fought in (see
## Combat's report). An assault, bombing or demolition (see Assaults,
## StructureStrikes) also plays when it's our structure, or we can see it
## happen.
func _involves_us(report: Dictionary) -> bool:
	if report.has("bombing") and _involves_us(report["bombing"]):
		return true
	for info: Dictionary in report["units"].values():
		if int(info["faction"]) == local_player.id:
			return true
	if report.get("kind", "battle") == "battle":
		return false
	if int(report["owner"]) == local_player.id:
		return true
	var core: Vector2i = report["core"][0]
	return not map.is_fogged(core)


## Someone holds a majority of the control points (see
## TurnManager._winners()): say who won. Play can carry on.
func _on_win_goal_reached(winners: Array[Player]) -> void:
	if turns.showing_battles:
		await battles_shown  # The replays that led to it come first.
	targeting.cancel()
	turns.paused = true  # Until the popup is closed.
	var winner := winners[0]
	var total := map.control_points.size()
	var goal := "command points on %d of the %d control points, every one linked to its hub" \
		% [CommandPointBuildable.needed_to_win(total), total]
	var title: String
	var message: String
	if local_player in winners:
		title = "You Win!"
		message = "Your %s the first to hold %s." % ["colony was" if winners.size() == 1 else "team was", goal]
	elif winners.size() == 1:
		var name := Faction.get_display_name(winner.id)
		title = "%s Wins" % name
		message = "The %s was the first to hold %s." % [name.to_lower(), goal]
	else:
		var names: PackedStringArray = []
		for w in winners:
			names.append(Faction.get_display_name(w.id).to_lower())
		title = "The Enemy Team Wins"
		message = "Together, the %s were the first to hold %s." % [", ".join(names), goal]
	var color := winner.get_color()
	message += "\n\nYou can keep playing, or start a new game."
	hud.log_event("%s (turn %d)" % [title, turns.turn])
	camera.focus_on(winner.global_position)
	hud.show_winner(title, message, color)


## Having its hub stormed knocks a colony out, and it collapses (losing every
## unit doesn't - see Player.is_wiped_out()). For the local player that's a loss (even if
## others went on the same turn). For any other colony there's a triumphant
## popup if our Infantry knocked its hub out; once only the local player's
## team is left, they win.
## Every colony knocked out collapses on every computer of a network game,
## the loser's included, so the games stay the same.
func _on_colonies_eliminated(eliminated: Array[Player]) -> void:
	if turns.showing_battles:
		await battles_shown  # The replays that led to it (the assault, say) come first.
	if local_player in eliminated:
		var by := Faction.get_display_name(local_player.last_attacker.id).to_lower() if local_player.last_attacker else "enemy"
		for colony in eliminated:
			turns.remove_colony(colony)
			colony.collapse()
		camera.focus_on(local_player.global_position)
		_end_game("Hub Stormed",
			"The %s's Infantry have stormed your hub (turn %d) - it's their FOB now. Your colony is lost." % [by, turns.turn],
			Color(1.0, 0.25, 0.2))
		hud.log_event("Your hub has been stormed - your colony is lost.")
		return
	for colony in eliminated:
		turns.remove_colony(colony)
		colony.collapse()
		var colony_name := Faction.get_display_name(colony.id).to_lower()
		var by := colony.last_attacker
		if by == local_player:
			hud.log_event("We stormed the %s's hub - it has collapsed: the hub is our FOB now, and everything they had left is ours!" % colony_name)
			events.hub_hits.erase("%d:%d" % [local_player.id, colony.id])  # The popup says it all.
			turns.paused = true  # Until the popup is closed.
			camera.focus_on(colony.global_position)
			hud.show_colony_destroyed(colony_name)
		else:
			hud.log_event("The %s's hub was stormed%s - it has collapsed%s." % [colony_name,
				" by the %s" % Faction.get_display_name(by.id).to_lower() if by else "",
				", and everything it had left is theirs" if by else ""])
	if local_player in turns.players and turns.players.all(local_player.is_ally):
		_end_game("Victory",
			"Every rival colony has collapsed. Mars is yours (turn %d)." % turns.turn,
			Color(0.45, 0.95, 0.4), true)


func _end_game(title: String, message: String, color: Color, won := false) -> void:
	_game_over = true
	turns.stop()
	targeting.cancel()
	hud.show_game_over(title, message, color, won)


# --- Input -----------------------------------------------------------------

func _process(delta: float) -> void:
	_blockers_wait -= delta
	if attention and turns.is_skipping() != _showing_skipping:
		_blockers_wait = 0.0  # The round button shows Pause at once, and back.
	if attention and _blockers_wait <= 0.0:
		_blockers_wait = BLOCKERS_REFRESH
		var issue := attention.first_active()
		if net_game != null and net_game.is_locked():
			hud.set_waiting(net_game.waiting_for())
		else:
			_showing_skipping = turns.is_skipping()
			hud.set_next_turn_hint(issue != Attention.Issue.NONE, attention.describe(issue), _showing_skipping)
		hud.set_blockers(_skip_blockers(), "Nothing - idle turns are skipped while something's under way." if turns.auto_skip
			else "Nothing. (Skip idle turns is off, so every turn waits for you.)")
	hud.top_bar.set_blocked(_turn_controls_blocked())
	tutorials.update()
	alerts.update()
	targeting.update_hover(get_global_mouse_position())
	if hud.unit_popup.is_open():
		# Keep the unit popup beside its units as the camera and units move.
		var anchor := map.hex_to_world(hud.unit_popup.get_anchor_hex())
		hud.unit_popup.place(get_viewport().get_canvas_transform() * anchor)


## What's stopping idle turns being skipped, for the list down the right
## (see Hud.set_blockers()): each open Attention issue (opening its panel),
## then every tile where our units and the enemy's are in each other's
## territory (centring the map there - see TurnManager.get_contacts()).
func _skip_blockers() -> Array:
	var entries := []
	for issue: Attention.Issue in Attention.ORDER:
		var active := attention.is_active(issue)
		if not active and not attention.is_dismissed(issue):
			continue
		var text := attention.describe(issue)
		if issue == Attention.Issue.ORDERS:
			text = "%d unit(s) need orders" % local_player.get_units_needing_orders().filter(
				func(u: Unit) -> bool: return u.repeats_left == 0).size()
		# Dismissed ones stay, greyed out: they don't stop auto-skip.
		var entry := {"text": text, "section": Attention.SECTIONS[issue], "dimmed": not active}
		entries.append(entry)
	var by_hex := {}  # Hex -> [ours?, owner, unit names].
	for contact: Dictionary in turns.get_contacts():
		var u: Unit = contact["unit"]
		if not by_hex.has(u.hex):
			by_hex[u.hex] = [contact["ours"], contact["owner"], []]
		by_hex[u.hex][2].append(u.display_name)
	for h: Vector2i in by_hex:
		var info: Array = by_hex[h]
		var names := ", ".join(info[2])
		var text := "Your %s in %s territory at (%d, %d)" % [names, events.colony(info[1]), h.x, h.y] if info[0] \
			else "Enemy %s in your territory at (%d, %d)" % [names, h.x, h.y]
		entries.append({"text": text, "at": h})
	for siege: Dictionary in turns.get_sieges():
		var at: Vector2i = siege["at"]
		var ours: bool = siege["by"] == local_player.id
		var what := Player.HUB_NAME if map.get_player_at(at) else Structure.get_display_name(map.get_tile(at).structure)
		var place := "the %s's %s" % [events.colony(siege["owner"]), what] if ours else "our %s" % what
		var text := ("Our %d unit(s) besieging %s at (%d, %d) - %d health left" if ours
			else "Siege! %d enemy unit(s) outside %s at (%d, %d) - %d health left") % [
			siege["count"], place, at.x, at.y, siege["health"]]
		entries.append({"text": text, "at": at})
	return entries


## The round End Turn button, and Space - exactly the same: while idle
## turns are being skipped it stops on this one (Pause); while something
## wants the player's attention (see Attention) it opens the panel for it
## (Next); otherwise it ends the turn. In a network game, once the turn is
## ended (waiting for the others), it takes the turn back.
func _on_end_turn_pressed() -> void:
	if _turn_controls_blocked():
		return
	if _take_turn_back():
		return
	if turns.is_skipping():
		_pause_skipping()
		return
	var issue := attention.first_active() if attention else Attention.Issue.NONE
	if issue == Attention.Issue.NONE:
		turns.end_turn()
		return
	targeting.cancel()
	hud.open_section(Attention.SECTIONS[issue])


## Enter: ends the turn without stopping at Next.
func _end_turn_skipping_next() -> void:
	if _turn_controls_blocked():
		return
	if not _take_turn_back():
		turns.end_turn()


## In a network game, if this player has ended the turn: takes it back (see
## NetGame.set_ready()) and returns true.
func _take_turn_back() -> bool:
	if net_game == null or not net_game.is_locked():
		return false
	net_game.set_ready(false)
	_blockers_wait = 0.0
	return true


# --- Network games -----------------------------------------------------------

## The computer takes over `player` (someone left a network game - see
## NetGame.on_peer_left()). Only on the host, which runs the AIs.
func add_ai(player: Player) -> void:
	if player.collapsed or ais.any(func(ai: AiController) -> bool: return ai.player == player):
		return
	var ai := AiVersions.create(player.ai_version, player, map, orders)
	ais.append(ai)
	turns.ais.append(ai)


## The connection is gone (the host left, or we lost it).
func _on_session_ended(reason: String) -> void:
	if _game_over:
		return
	_end_game("Disconnected", reason + "\n\nThe network game is over.", Color(1.0, 0.6, 0.35))


func _exit_tree() -> void:
	if net_game == null:
		return
	net_game.close()
	if net.session_ended.is_connected(_on_session_ended):
		net.session_ended.disconnect(_on_session_ended)
	if not net.reloading:
		net.leave()  # Left the game (Main menu, Quit...).


## Whether a panel (Central Hub, Mission Briefing...), the menu or a popup
## is open: End Turn (and Next) wait until it's closed.
func _turn_controls_blocked() -> bool:
	return hud.get_open_section() != Hud.Section.NONE or hud.is_popup_open()


## Space while idle turns are being skipped: stop on this turn so the player
## can give orders. Ending it (End Turn, or Space again) carries on skipping.
func _pause_skipping() -> void:
	turns.player_acted()
	_skip_paused = true  # (The round button shows End Turn again.)


func _unhandled_input(event: InputEvent) -> void:
	if _game_over or hud.is_popup_open():
		return
	if event is InputEventMouseButton and event.pressed:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			targeting.on_left_click()
		elif mb.button_index == MOUSE_BUTTON_RIGHT:
			targeting.cancel()
	elif event is InputEventKey and event.pressed and not event.echo:
		var key := event as InputEventKey
		if key.keycode == KEY_ENTER or key.keycode == KEY_KP_ENTER:
			_end_turn_skipping_next()
		elif key.keycode == KEY_SPACE:
			_on_end_turn_pressed()  # Just as clicking the round button.
		elif key.keycode == KEY_F5:
			save_game()
		elif key.keycode == KEY_F9:
			load_game()
		elif key.keycode == KEY_ESCAPE:
			if targeting.is_targeting():
				targeting.cancel()
			elif hud.unit_popup.is_open():
				hud.hide_unit_popup()
			elif hud.get_open_section() != Hud.Section.NONE:
				hud.hide_hub()
			else:
				hud.game_menu.open()


# --- Targeting -------------------------------------------------------------

func _update_inventory() -> void:
	hud.set_inventory(local_player.inventory, local_player.get_net_income(), local_player.get_gold_cap())
	hud.set_command_points(local_player.count_linked_command_points(), map.control_points.size(), local_player.get_initiative())


func _refresh_markers() -> void:
	var markers: Array[Vector2i] = []
	for unit in local_player.units:
		if unit.mission:
			var target: Variant = unit.mission.get_target_hex()
			if target != null:
				markers.append(target)
	overlay.set_markers(markers)
	# A red cross for each Medic, a wrench for each Mechanic, on our bases.
	var carers := {}
	for h in local_player.fobs.get_bases():
		var medics := local_player.fobs.get_medics(h).size()
		var mechanics := local_player.fobs.get_mechanics(h).size()
		if medics + mechanics > 0:
			carers[h] = [medics, mechanics]
	overlay.set_carers(carers)

extends SceneTree
## Plays a whole game headless: the AI colonies play as normal while the
## local colony is given random orders of every kind between turns. After
## every order, and at the start of every turn for every colony (the AIs'
## too), it checks for units and battle groups stuck in a state they
## shouldn't be in. Run with:
##   godot --headless --path . -s res://tools/fuzz_ready.gd -- seed=1 turns=200
## Options: ais=0 (no AI colonies: no real fighting, a faster run), rich=0
## (the AIs get no free resources - by default they do, so they build armies
## sooner and fight), verbose=1 (print each order and flag as it happens, and
## each colony's units every 10 turns).
##
## The orders go through Orders.submit(), like the HUD's: every mission each
## unit's Mission Briefing offers (aimed at hubs, bases, deposits and random
## tiles), battle groups (join, leave, orders, rebase, recall, Regroup, skip regroup), room
## drags, healing (skip, heal at hub, the healing queue), Air Command duties,
## training, buildings, research, sallies, FOB repairs, the hub's repair. Most
## are refused, as you'd expect clicking at random. The local colony starts
## with every tech and building, a mixed army, Builders, Miners and aircraft
## (no upkeep), an FOB 3 tiles out, and more resources every few turns so it
## keeps going. Units of ours out on the map now and then take damage too, so
## healing is busy even when nobody's fighting.
##
## Prints, for each check, how often it was seen straight after an order
## (mid-turn), at the start of a turn, and how many times something stayed
## stuck for STUCK_TURNS turn starts in a row - with the orders and the
## unit's log leading up to it. Exits with 1 if any check was seen - except
## watch-only ones (a long regroup), and a unit held up (stalled) that got
## going again within STUCK_TURNS turns.
##
## Each check is a state the game should never leave behind (see Player.settle()
## and the Hub step). A deliberate player choice isn't flagged: a unit dragged
## off duty until moved, one that skipped healing.

const STUCK_TURNS := 3
## Turn starts in a row a unit that should be moving can sit on the same tile
## before it's flagged (fights and blocked paths hold units up for a turn or two).
const STALL_TURNS := 5
## Missions whose units should be on the move each turn, not working in place.
const MOVING_KINDS := ["move", "patrol", "rebase", "heal_at_hub"]

var game: Game
var p: Player
var rng := RandomNumberGenerator.new()
var verbose := false
var rich := true  # The AI colonies get resources every 10 turns too.
var history: Array[String] = []  # Recent orders, for context.
var events: Array[String] = []  # Every colony's log, with the orders.
var parked := {}  # Unit ids put off duty in their quarters until moved.
var fob: Variant = null
var turn_no := 0
var ok_count := 0
var refused_count := 0
var ok_by_order := {}  # order label -> carried out
## check -> {mid, start, stuck, examples, stuck_examples}
var stats := {}
## "check|colony|unit id" -> turn starts in a row it's been seen
var streak := {}
## "colony|unit id" -> [hex, state, mission kind, turn starts unchanged]
var still := {}
## "check|colony|unit id" -> turn starts in a row a slow check's held
var long_count := {}
## Turn starts a regroup can go on before it's flagged as taking too long.
const LONG_REGROUP := 40
## Checks that may be fine (a long job the player chose holding up a
## regroup): printed, but they don't fail the run.
const WATCH_CHECKS := ["regroup_long"]


func _initialize() -> void:
	var args := {"seed": "1", "turns": "200", "ais": "1", "rich": "1", "verbose": "0"}
	for a in OS.get_cmdline_user_args():
		var kv := a.split("=", true, 1)
		if kv.size() == 2:
			args[kv[0]] = kv[1]
	verbose = args["verbose"] == "1"
	rich = args["rich"] == "1"
	_run(int(args["seed"]), int(args["turns"]), args["ais"] == "1")


func _run(s: int, turns: int, ais: bool) -> void:
	rng.seed = s
	seed(s)
	game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	await process_frame
	await process_frame
	if not ais:
		game.turns.ais.clear()
	for sig in ["battles_fought", "unit_starved", "win_goal_reached", "colonies_eliminated"]:
		for c in game.turns.get_signal_connection_list(sig):
			game.turns.disconnect(sig, c["callable"])
	p = game.local_player
	for pl: Player in game.players:
		var who := _colony(pl)
		pl.unit_event.connect(func(m: String) -> void: events.append("t%d %s %s" % [turn_no, who, m]))
	_setup()
	var played := 0
	for t in turns:
		turn_no = t
		if p.collapsed or p.is_wiped_out():
			print("The local colony was knocked out on turn %d." % t)
			break
		if t % 5 == 0:
			game.orders.submit(p.id, Orders.debug_resources())
		if rich and t % 10 == 0:
			for pl: Player in game.players:
				if pl != p and not pl.collapsed:
					game.orders.submit(pl.id, Orders.debug_resources())  # Armies sooner, so more fighting.
		for i in rng.randi_range(0, 8):
			_random_action()
			_check_colony(p, "mid")
		_damage_units_out()
		game.turns.paused = false
		game.turns.showing_battles = false
		game.turns.end_turn()
		await process_frame
		history.append("--- END TURN %d ---" % t)
		var seen := {}
		for pl: Player in game.players:
			if not pl.collapsed:
				_check_colony(pl, "start", seen)
		_track_streaks(seen)
		played += 1
		if verbose and t % 10 == 0:
			for pl: Player in game.players:
				var kinds := {}
				for u in pl.units:
					kinds[u.unit_name] = kinds.get(u.unit_name, 0) + 1
				print("t%d %s %s: %s training %d" % [t, _colony(pl), "out" if pl.collapsed else "in", kinds, pl.training_queue.size()])
	_report(s, played)
	quit(1 if stats.keys().any(_fails) else 0)


func _setup() -> void:
	game.orders.submit(p.id, Orders.debug_all_techs())
	game.orders.submit(p.id, Orders.debug_resources())
	for b in Building.create_all():
		if p.count_buildings(b.id) == 0:
			p.add_building(b)
	for i in 6:
		_add(Infantry.new())
	for u: Unit in [AssaultInfantry.new(), AtInfantry.new(), StingerInfantry.new(), Tank.new(), Tank.new(),
			Apc.new(), TankDestroyer.new(), AntiAircraftGun.new(), Builder.new(), Builder.new(), Miner.new(),
			Fighter.new(), Bomber.new(), Chopper.new(), FighterBomber.new()]:
		_add(u)
	for q in range(-4, 5):
		for r in range(-4, 5):
			var h: Vector2i = p.hex + Vector2i(q, r)
			var tile := p.map.get_tile(h)
			if fob != null or tile == null or Hex.distance(h, p.hex) != 3:
				continue
			if tile.structure != Structure.Type.NONE or p.map.get_player_at(h) != null:
				continue
			p.map.set_structure(h, Structure.Type.FOB, p.id, p.id)
			if p.fobs.is_valid_base(h):
				fob = h
			else:
				p.map.set_structure(h, Structure.Type.NONE, -1)
	p.settle()


func _add(u: Unit) -> void:
	u.upkeep = 0
	p.add_unit(u)


func _colony(pl: Player) -> String:
	return "c%d" % pl.id


# --- Orders ----------------------------------------------------------------

func _military() -> Array[Unit]:
	var result: Array[Unit] = []
	for u in p.units:
		if BattleGroups.can_be_grouped(u):
			result.append(u)
	return result


func _orderable() -> Array[Unit]:
	var result: Array[Unit] = []
	for u in p.units:
		if not u is GuardUnit:
			result.append(u)
	return result


func _pick(arr: Array) -> Variant:
	return arr[rng.randi_range(0, arr.size() - 1)] if not arr.is_empty() else null


func _random_tile(center: Vector2i, spread := 6) -> Vector2i:
	for i in 20:
		var h := center + Vector2i(rng.randi_range(-spread, spread), rng.randi_range(-spread, spread))
		if p.map.get_tile(h) and Hex.distance(h, center) >= 1:
			return h
	return center


## Tiles worth aiming at: hubs, bases and other structures, deposits.
func _places() -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for pl: Player in game.players:
		if not pl.collapsed:
			result.append(pl.hex)
	for h: Vector2i in p.map.tiles:
		if Hex.distance(h, p.hex) > 14:
			continue
		var tile: HexTile = p.map.tiles[h]
		if tile.structure != Structure.Type.NONE or tile.deposit != null:
			result.append(h)
	return result


func _target_for(kind: String) -> Vector2i:
	if not MissionRegistry.needs_target(p, kind):
		return p.hex
	var roll := rng.randf()
	if roll < 0.5:
		return _pick(_places())
	if roll < 0.6 and fob != null:
		return fob
	return _random_tile(p.hex, 8)


func _submit(label: String, order: Dictionary) -> void:
	var reason: String = game.orders.submit(p.id, order)
	var what: String = order["order"] + (":" + str(order["kind"]).get_slice(":", 0) if order.has("kind") else "")
	if reason == "":
		ok_count += 1
		ok_by_order[what] = ok_by_order.get(what, 0) + 1
	else:
		refused_count += 1
		ok_by_order[what] = ok_by_order.get(what, 0)
	history.append(label + ("" if reason == "" else "  [refused: %s]" % reason))
	if history.size() > 12:
		history.pop_front()
	events.append("t%d %s ACTION %s%s" % [turn_no, _colony(p), label, "" if reason == "" else " [refused]"])
	if verbose:
		print(events.back())


## A mission from what Mission Briefing offers `u`, aimed somewhere it would
## be accepted if we can find such a place in a few tries.
func _mission_order(u: Unit) -> void:
	var choices := MissionRegistry.menu_choices(p, u)
	if choices.is_empty():
		return
	var kind: String = _pick(choices)[0]
	var target := _target_for(kind)
	for i in 8:
		var m := MissionRegistry.create(p, kind, target)
		if m != null and Orders.get_invalid_reason(p, u, m) == "":
			break
		target = _target_for(kind)
	var repeats := 1
	if u.unit_type == Unit.UnitType.CIVILIAN and not u is BattleGroupUnit:
		repeats = _pick([1, 1, 2, Orders.REPEAT_FOREVER])
	elif u is BattleGroupUnit:
		repeats = _pick([1, 1, 1, 2])
	var order := Orders.mission(u, kind, target, repeats, u is Builder and rng.randf() < 0.5)
	_submit("%s order %s at %s x%d" % [u.display_name, kind, target, repeats], order)


func _random_action() -> void:
	var roll := rng.randi_range(0, 99)
	var u: Unit = _pick(_military())
	var any: Unit = _pick(_orderable())
	var star: BattleGroupUnit = _pick(p.battle_groups.get_all())
	var air: Unit = _pick(p.units.filter(func(x: Unit) -> bool: return x.flies))
	if roll < 14 and u:
		var n := rng.randi_range(1, 3)
		_submit("join %s -> group %d" % [u.display_name, n], Orders.join_battle_group(u, n))
	elif roll < 19 and u and u.battle_group_id != 0:
		_submit("leave %s" % u.display_name, Orders.leave_battle_group(u))
	elif roll < 30 and star:
		_mission_order(star)
	elif roll < 44 and any:
		_mission_order(any)
	elif roll < 52 and any:
		var room: Room = _pick(p.rooms)
		var turns := rng.randi_range(0, 3) if room is QuartersRoom else 0
		var before := any.room_id
		_submit("drag %s to %s (%d turns)" % [any.display_name, room.id, turns], Orders.move_room(any, room.id, turns))
		if any.room_id != before and room is QuartersRoom and turns == 0 and any.battle_group_id == 0:
			parked[any.id] = true  # Off duty until moved: the player's choice.
	elif roll < 55 and any and any.is_injured():
		_submit("skip healing %s" % any.display_name, Orders.skip_healing(any))
	elif roll < 57 and any:
		_submit("heal at hub %s" % any.display_name, Orders.heal_at_hub(any))
	elif roll < 58 and any:
		_submit("heal queue %s" % any.display_name, Orders.heal_order(any, rng.randi_range(0, 2)))
	elif roll < 62 and star:
		_submit("recall %s" % star.display_name, Orders.recall(star))
	elif roll < 65 and any:
		_submit("recall %s" % any.display_name, Orders.recall(any))
	elif roll < 67 and any:
		_submit("cancel %s" % any.display_name, Orders.cancel_mission(any))
	elif roll < 69 and star and star.regrouping:
		_submit("skip regroup %s" % star.display_name, Orders.skip_regroup(star))
	elif roll < 71 and star:
		var at: Vector2i = _pick(p.fobs.get_bases() + [p.hex])
		_submit("rebase %s to %s" % [star.display_name, at], Orders.rebase_group(star, at))
	elif roll < 73 and star:
		_submit("cancel %s" % star.display_name, Orders.cancel_mission(star))
	elif roll < 78 and air:
		var duty: String = _pick([AirUnit.INTERCEPT, AirUnit.STANDBY, UnitDuties.REFIT])
		_submit("air duty %s %s" % [air.display_name, duty], Orders.air_duty(air, duty))
	elif roll < 85:
		var bp: UnitBlueprint = _pick(p.blueprints)
		_submit("train %s" % bp.unit_name, Orders.train(bp.unit_name))
	elif roll < 87:
		var b: Building = _pick(p.building_types)
		_submit("build %s" % b.id, Orders.build_building(b.id))
	elif roll < 88:
		_submit("cancel training", Orders.cancel_training(0))
	elif roll < 89:
		_submit("cancel building", Orders.cancel_building(0))
	elif roll < 93:
		var at: Vector2i = _pick(p.fobs.get_bases() + [p.hex])
		_submit("sally %s" % at, Orders.sally_out(at, rng.randf() < 0.7))
	elif roll < 95 and not p.fobs.get_bases().is_empty():
		var at: Vector2i = _pick(p.fobs.get_bases())
		_submit("request repair %s" % at, Orders.request_repair(at, rng.randf() < 0.7))
	elif roll < 97:
		_submit("repair hub", Orders.repair_hub())
	elif roll < 98 and rng.randf() < 0.3:
		_submit("start regroup", Orders.start_regroup())
	elif roll < 99 and rng.randf() < 0.2:
		_submit("recall all", Orders.recall_all())


## Units of ours out on the map sometimes get hurt (never killed), so healing
## keeps busy even with nobody to fight.
func _damage_units_out() -> void:
	for u in p.units:
		if u.is_in_world() and not u is BattleGroupUnit and rng.randf() < 0.05 and u.health > 2:
			u.health -= rng.randi_range(1, u.health - 1)


# --- Checks ----------------------------------------------------------------

func _idle_home(u: Unit) -> bool:
	return u.state == Unit.State.IN_HUB and u.mission == null


## Runs every check on colony `pl`'s units. "mid" (straight after one of our
## orders) skips those that only hold once a turn has been played.
func _check_colony(pl: Player, when: String, seen := {}) -> void:
	var start := when == "start"
	if pl == p:
		for id: int in parked.keys():
			var pu := p.get_unit(id)
			if pu == null or pu.battle_group_id != 0 or not pl.get_room(pu.room_id) is QuartersRoom:
				parked.erase(id)
	var bg := pl.battle_groups
	for star in bg.get_all():
		_check_group(pl, when, seen, star)
	for u in pl.units:
		_check_unit(pl, when, seen, u)
		if start:
			_check_turn_start(pl, seen, u)
	if pl.regroup_active:
		var progress := pl.get_regroup_progress()
		if progress[0] >= progress[1]:
			_flag(when, seen, "army_regroup_done", pl, null, "the army's regroup is on but %d/%d are home" % progress)
	# A regroup waiting on a unit that's home, healed and free.
	var waiting_on := []  # [unit, whose regroup]
	if pl.is_regrouping():
		for u in pl.get_regroup_units():
			waiting_on.append([u, "the army's"])
	for star in pl.battle_groups.get_all():
		if star.regrouping and _idle_home(star):
			for u in pl.battle_groups.get_members(star):
				waiting_on.append([u, star.display_name + "'s"])
	for pair: Array in waiting_on:
		var u: Unit = pair[0]
		if pl.is_regrouped(u) or not u.is_garrisoned() or u.hex != u.home_hex() or u.refit_turns_left > 0 \
				or pl.needs_healing(u) or u.mission is HealAtHubMission:
			if start and pl.is_regrouped(u) == false:
				_long(seen, "regroup_long", pl, u, LONG_REGROUP, "%s regroup is still waiting for it: state %d, %s, at %s (base %s), %d/%d HP, room %s, healing %s" % [
					pair[1], u.state, u.mission.get_kind() if u.mission else "no mission", u.hex, u.home_hex(), u.health, u.max_health, u.room_id, pl.get_room(u.room_id).get_healing_text(u) if pl.get_room(u.room_id) and pl.get_room(u.room_id).has_method("get_healing_text") else pl.fobs.get_healing_text(u)])
			continue
		_flag(when, seen, "regroup_waits_on_home_unit", pl, u, "%s regroup waits for it, but it's home and healed (%s, room %s)" % [
			pair[1], u.mission.get_kind() if u.mission else "no mission", u.room_id])
	if start and not pl.duties.builder_group_order.is_empty():
		for u in pl.units:
			if u is Builder and u.needs_orders() and u.repeats_left == 0 and not u.stood_down \
					and _builder_group_has_room(pl):
				_flag(when, seen, "builder_group_idle", pl, u, "a Builder idles in Mission Briefing while the Builders' job %s has work" % pl.duties.builder_group_order)


func _check_group(pl: Player, when: String, seen: Dictionary, star: BattleGroupUnit) -> void:
	var bg := pl.battle_groups
	if bg.get_members(star).is_empty():
		_flag(when, seen, "empty_group", pl, star, "star with no members")
		return
	var all_home := bg.is_everyone_home(star)
	if _idle_home(star) and star.room_id != MissionBriefingRoom.ID and all_home and not pl.is_regrouping():
		_flag(when, seen, "star_not_ready", pl, star, "every member home and healed but the star isn't in Mission Briefing (room %s)" % star.room_id)
	if star.needs_orders() and not all_home and not star.regroup_skipped:
		_flag(when, seen, "star_ready_early", pl, star, "star in Mission Briefing while %s" % bg.get_waiting_text(star))
	if _idle_home(star) and star.room_id != MissionBriefingRoom.ID and not star.regrouping and not pl.is_regrouping():
		_flag(when, seen, "star_limbo", pl, star, "star at home with no orders, not regrouping, not in Mission Briefing (room %s)" % star.room_id)
	if when == "start" and star.state == Unit.State.ON_MISSION and star.mission is BattleGroupMission \
			and bg.get_main_units(star).is_empty():
		_long(seen, "star_out_alone", pl, star, 2, "out on %s with none of its units on the mission" % star.mission.get_kind())
	for m in bg.get_members(star):
		if when == "start" and m.mission is EscortMission and m.state == Unit.State.ON_MISSION \
				and star.state == Unit.State.IN_HUB and (m.mission as EscortMission).get_kind() == "escort:%d" % star.id:
			_long(seen, "escorting_star_at_home", pl, m, 2, "still escorting %s, which is home" % star.display_name)
		if _idle_home(star) and _idle_home(m) and m.base != star.base:
			_flag(when, seen, "group_base_mismatch", pl, m, "based at %s, but %s is based at %s" % [m.home_hex(), star.display_name, star.home_hex()])


func _check_unit(pl: Player, when: String, seen: Dictionary, u: Unit) -> void:
	var bg := pl.battle_groups
	var group := bg.get_group_of(u)
	if u.health <= 0:
		_flag(when, seen, "dead_unit", pl, u, "still in the colony with %d health" % u.health)
	if u.mission and u.mission.unit != u:
		_flag(when, seen, "mission_not_its_own", pl, u, "its %s mission belongs to someone else" % u.mission.get_kind())
	if u.battle_group_id != 0 and group == null and not u is BattleGroupUnit:
		_flag(when, seen, "orphan_member", pl, u, "battle_group_id %d has no star" % u.battle_group_id)
	if (u.state == Unit.State.DEPLOYING or u.state == Unit.State.ON_MISSION) and u.mission == null:
		_flag(when, seen, "no_mission", pl, u, "state %d with no mission" % u.state)
	if u.base != null and not pl.fobs.is_valid_base(u.base):
		_flag(when, seen, "bad_base", pl, u, "based at %s, not a valid base" % u.base)
	if u.state == Unit.State.IN_HUB and u.hex != pl.hex and not pl.fobs.is_valid_base(u.hex) and not u.is_inside_fob():
		_flag(when, seen, "home_in_lost_base", pl, u, "waiting at %s, which isn't one of our bases" % u.hex)
	if u.state == Unit.State.IN_HUB and u.hex == pl.hex:
		var room := pl.get_room(u.room_id)
		if room == null or not pl.is_room_open(room):
			_flag(when, seen, "bad_room", pl, u, "in room '%s', which the hub doesn't have open" % u.room_id)
	if u is GuardUnit:
		return
	if u.flies:
		_check_aircraft(pl, when, seen, u)
		return
	if not _idle_home(u) or u.refit_turns_left > 0:
		return
	var at_base := u.hex == u.home_hex()
	var healing := pl.needs_healing(u)
	if u.room_id == AirlockRoom.ID:
		_flag(when, seen, "idle_in_airlock", pl, u, "at home with no mission in the Airlock")
	if not u.is_injured() and (u.room_id == MedBayRoom.ID or u.room_id == Fobs.WORKSHOP \
			or (pl.get_room(u.room_id) and pl.get_room(u.room_id).heals_unit(u) and not pl.get_room(u.room_id) is QuartersRoom)):
		_flag(when, seen, "healthy_in_healing", pl, u, "full health in %s" % u.room_id)
	if group and u.needs_orders():
		_flag(when, seen, "grouped_in_briefing", pl, u, "in %s but waiting in Mission Briefing" % group.display_name)
	if not at_base and not healing and u.wait_turns_left == 0 and not pl.fobs.is_locked_in(u) \
			and u.room_id == pl.get_ready_room(u) and u.repeats_left == 0 and u.rejoin_mission == null:
		_flag(when, seen, "idle_away_from_base", pl, u, "idle at %s, based at %s" % [u.hex, u.home_hex()])
	if not at_base and u.hex != pl.hex and not pl.fobs.is_locked_in(u) and u.repeats_left == 0 and u.rejoin_mission == null:
		_flag(when, seen, "stranded", pl, u, "waiting at %s (room %s, %d/%d HP), which isn't its base %s - nothing there treats it or gives it orders" % [
			u.hex, u.room_id, u.health, u.max_health, u.home_hex()])
	if group and at_base and not healing and not u.joining_group and _group_out_joinable(pl, group):
		_flag(when, seen, "should_join_group", pl, u, "%s is out (%s) but this member idles at its base" % [
			group.display_name, (group.mission as BattleGroupMission).group_kind])
	var off_duty := pl.get_room(u.room_id) is QuartersRoom and (parked.has(u.id) or (pl != p and u.wait_turns_left == 0))
	if group == null and not u is BattleGroupUnit and not off_duty and u.wait_turns_left == 0 and not healing \
			and u.room_id != MissionBriefingRoom.ID and u.room_id != QrfRoom.ID and at_base:
		_flag(when, seen, "ungrouped_not_ready", pl, u, "in no group, idle and healed, but in %s" % u.room_id)


func _check_aircraft(pl: Player, when: String, seen: Dictionary, u: Unit) -> void:
	var quarters := pl.get_quarters_for(u)
	if quarters == null:
		return
	if u.state == Unit.State.IN_HUB and u.hex == pl.hex and u.mission == null and u.room_id != quarters.id \
			and u.room_id != AirlockRoom.ID:
		_flag(when, seen, "aircraft_out_of_hangar", pl, u, "at home in %s, not the %s" % [u.room_id, quarters.display_name])
	if u.refit_turns_left > 0 and u.state == Unit.State.IN_HUB and u.room_id != quarters.id:
		_flag(when, seen, "refitting_out_of_hangar", pl, u, "refitting in %s" % u.room_id)
	if when != "start":
		return
	if u.hex != pl.hex and u.state != Unit.State.DEPLOYING:
		_flag(when, seen, "aircraft_away", pl, u, "at %s at the start of the turn (state %d)" % [u.hex, u.state])
	if u.air_duty == AirUnit.INTERCEPT and u.can_take(InterceptMission.kind_name()) and _idle_home(u) \
			and u.refit_turns_left == 0 and u.room_id == quarters.id:
		_flag(when, seen, "intercept_not_taken_up", pl, u, "on Intercept duty, idle in the Hangar")


## Checks that only hold once a turn's been played.
func _check_turn_start(pl: Player, seen: Dictionary, u: Unit) -> void:
	if u.needs_orders() and u.repeats_left != 0 and not u is BattleGroupUnit:
		var m := MissionRegistry.create(pl, u.last_mission_kind, u.repeat_target)
		var siege_wait := m is RepairMission and pl.fobs.is_besieged((m as RepairMission).target)
		if m != null and pl.can_afford(m.get_cost()) and not siege_wait:
			_flag("start", seen, "repeat_not_given", pl, u, "%d repeat(s) of %s left, waiting in Mission Briefing" % [u.repeats_left, u.last_mission_kind])
	if u.mission and u.mission.awaiting_payment and pl.can_afford(u.mission.get_cost()):
		_flag("start", seen, "waiting_to_pay_affordable", pl, u, "waiting to pay %s for %s, which we have" % [Cost.format(u.mission.get_cost()), u.mission.get_kind()])
	if u.mission is SiegeMission and u.state == Unit.State.ON_MISSION:
		var why: String = (u.mission as SiegeMission)._check_target(pl.map, pl.id)
		if why != "":
			_flag("start", seen, "siege_without_target", pl, u, "besieging %s: %s" % [(u.mission as SiegeMission).target, why])
	# Units that should be moving but haven't for STALL_TURNS turns.
	var key := "%d|%d" % [pl.id, u.id]
	var kind := u.mission.get_kind().get_slice(":", 0) if u.mission else ""
	var now := [u.hex, u.state, kind]
	var was: Array = still.get(key, [])
	var count: int = was[3] + 1 if not was.is_empty() and was.slice(0, 3) == now else 0
	still[key] = now + [count]
	if count < STALL_TURNS or u.flies:
		return
	var walking := u.state == Unit.State.RETURNING
	var leaving := u.state == Unit.State.DEPLOYING and not u.mission.awaiting_payment \
		and not (u.hex == u.home_hex() and pl.fobs.is_besieged(u.home_hex()))
	var moving_mission := false
	if u.state == Unit.State.ON_MISSION and u.mission is EscortMission:
		# Behind an escortee that's on the move, and not at a siege post.
		var e := pl.get_unit((u.mission as EscortMission).escortee_id)
		var e_key := "%d|%d" % [pl.id, e.id] if e else ""
		moving_mission = e != null and (u.mission as EscortMission).siege_post == null \
			and Hex.distance(e.hex, u.hex) >= 2 and still.has(e_key) and still[e_key][3] == 0
	elif u.state == Unit.State.ON_MISSION and kind in MOVING_KINDS and not u.is_inside_fob():
		var target: Variant = u.mission.get_target_hex()
		if target == null:
			target = u.home_hex()
		moving_mission = u.hex != target
	if walking or moving_mission or leaving:
		_flag("start", seen, "stalled", pl, u, "%d turns on %s, state %d, mission %s, base %s, heading for %s, path %d step(s), %d/%d HP, room %s%s" % [
			count, u.hex, u.state, kind if kind != "" else "none", u.home_hex(), u.return_hex(), u.get_remaining_path().size(), u.health, u.max_health, u.room_id, _escortee_text(pl, u)])


## For an escort: where its escortee is and what it's doing.
func _escortee_text(pl: Player, u: Unit) -> String:
	if not u.mission is EscortMission:
		return ""
	var e := pl.get_unit((u.mission as EscortMission).escortee_id)
	if e == null:
		return ", escortee gone"
	return ", escorting %s at %s (state %d, %s, path %d)" % [e.display_name, e.hex, e.state,
		e.mission.get_kind() if e.mission else "no mission", e.get_remaining_path().size()]


## Flags `check` once it's held for `limit` turn starts in a row.
func _long(seen: Dictionary, check: String, pl: Player, u: Unit, limit: int, msg: String) -> void:
	var key := "%s|%d|%d" % [check, pl.id, u.id]
	if long_count.get(key + "|seen", -1) != turn_no:
		long_count[key] = long_count.get(key, 0) + 1
	long_count[key + "|seen"] = turn_no
	if long_count[key] >= limit:
		_flag("start", seen, check, pl, u, "%d turns: %s" % [long_count[key], msg])


func _builder_group_has_room(pl: Player) -> bool:
	var order := pl.duties.builder_group_order
	var target := Vector2i(int(order["target"][0]), int(order["target"][1]))
	var plan := MissionRegistry.create(pl, order["kind"], target)
	if not plan is LineBuildMission:
		return false
	var room_for: int = plan.get_next_jobs(pl, pl.map, pl.hex).size()
	for u in pl.units:
		if u.mission is LineBuildMission and u.mission.get_kind() == order["kind"] and u.mission.target == target:
			room_for -= 1
	return room_for > 0


## Counts what's stayed flagged turn after turn.
func _track_streaks(seen: Dictionary) -> void:
	for key: String in long_count.keys():
		if not key.ends_with("|seen") and long_count.get(key + "|seen", -1) != turn_no:
			long_count.erase(key)
			long_count.erase(key + "|seen")
	for key: String in streak.keys():
		if not seen.has(key):
			streak.erase(key)
	for key: String in seen:
		streak[key] = streak.get(key, 0) + 1
		if streak[key] != STUCK_TURNS:
			continue
		var st: Dictionary = stats[key.split("|")[0]]
		st["stuck"] += 1
		if st["stuck_examples"].size() < 3:
			var who: String = seen[key].split(":")[0]
			var log := events.filter(func(e: String) -> bool: return e.contains(who + " ") or e.contains(who + "'"))
			st["stuck_examples"].append("turn %d: %s\n      recent orders: %s\n      its log:\n        %s" % [
				turn_no, seen[key], " / ".join(history.slice(-6)), "\n        ".join(log.slice(-16))])


func _group_out_joinable(pl: Player, group: BattleGroupUnit) -> bool:
	if group.state != Unit.State.ON_MISSION or not group.mission is BattleGroupMission or pl.is_regrouping():
		return false
	var kind := (group.mission as BattleGroupMission).group_kind
	return kind != RebaseMission.kind_name() and kind != "regroup" and group.mission.result == Mission.Result.IN_PROGRESS


func _flag(when: String, seen: Dictionary, check: String, pl: Player, u: Unit, msg: String) -> void:
	var who := _colony(pl) + (" " + u.display_name if u else " army")
	var text := "%s: %s" % [who, msg]
	seen["%s|%d|%d" % [check, pl.id, u.id if u else 0]] = text
	if not stats.has(check):
		stats[check] = {"mid": 0, "start": 0, "stuck": 0, "examples": [], "stuck_examples": []}
	var st: Dictionary = stats[check]
	st[when] += 1
	if verbose:
		print("t%d %s %s %s" % [turn_no, when, check, text])
	if st["examples"].size() < 2:
		var log := events.filter(func(e: String) -> bool: return e.contains(who + " ") or e.contains(who + "'"))
		st["examples"].append("turn %d (%s): %s\n      after: %s\n      its log:\n        %s" % [
			turn_no, when, text, " / ".join(history.slice(-3)), "\n        ".join(log.slice(-10))])


## Whether check `k` fails the run: not a watch-only one, and a unit held up
## (stalled) only if it stayed that way STUCK_TURNS more turns - a fight or a
## blocked road can hold one up for a while.
func _fails(k: String) -> bool:
	return not k in WATCH_CHECKS and (k != "stalled" or stats[k]["stuck"] > 0)


func _report(s: int, played: int) -> void:
	print("==== fuzz_ready seed %d: %d turns, %d orders carried out, %d refused ====" % [s, played, ok_count, refused_count])
	var kinds := ok_by_order.keys()
	kinds.sort()
	var parts: PackedStringArray = []
	for k: String in kinds:
		parts.append("%s %d" % [k, ok_by_order[k]])
	print("carried out: " + ", ".join(parts))
	var alive: PackedStringArray = []
	for pl: Player in game.players:
		alive.append("%s %s (%d units)" % [_colony(pl), "out" if pl.collapsed else "in", pl.units.size()])
	print("colonies: " + ", ".join(alive))
	if not stats.keys().any(_fails):
		print("No stuck states found.")
	var keys := stats.keys()
	keys.sort()
	for k: String in keys:
		var st: Dictionary = stats[k]
		print("%-26s mid-turn %4d   turn start %4d   stuck %d+ turns %3d%s" % [k, st["mid"], st["start"], STUCK_TURNS, st["stuck"], "   (watch only)" if k in WATCH_CHECKS else ""])
		for e: String in st["examples"]:
			print("    SEEN  " + e)
		for e: String in st["stuck_examples"]:
			print("    STUCK " + e)

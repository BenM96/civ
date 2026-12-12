extends SceneTree
## Plays the local colony with random player actions between turns and
## checks, after every action and at the start of every turn, for units and
## battle groups stuck in a state they shouldn't be in (a star still waiting
## when every unit is ready, a unit idling away from its base, a group member
## left behind while its group is out...). Headless. Run with:
##   godot --headless --path . -s res://tools/fuzz_ready.gd -- seed=1 turns=200
##
## The actions go through Orders.submit(), like the HUD's: join and leave
## battle groups, give groups and units orders (Patrol, Move, QRF, Garrison),
## drag units between rooms, skip healing, recall, rebase groups, call off a
## group's orders, heal at the hub, Regroup. About half are refused, as you'd
## expect clicking at random. The colony gets a Med Bay, Barracks and Garage,
## 8 Infantry and 3 Tanks (no upkeep), and an FOB 3 tiles out. The AIs don't
## play; units out on the map now and then take damage instead of fighting.
##
## Prints, for each check, how often it was seen straight after an action
## (mid-turn), at the start of a turn, and how many times something stayed
## stuck for STUCK_TURNS turns in a row - with the actions and the unit's log
## leading up to it. Exits with 1 if any check was seen at all.
##
## Each check is a state that settling (Player.settle()) should never leave
## behind. A deliberate player choice isn't flagged: a unit dragged off duty
## until moved, one that skipped healing.

const STUCK_TURNS := 3

var game: Game
var p: Player
var rng := RandomNumberGenerator.new()
var history: Array[String] = []  # Recent actions, for context.
var events: Array[String] = []  # The colony's log, with the actions.
var parked := {}  # Unit ids put off duty in their quarters until moved.
var fob: Variant = null
var turn_no := 0
var ok_count := 0
var refused_count := 0
## check -> {mid, start, stuck, examples, stuck_examples}
var stats := {}
## "check|unit id" -> turn starts in a row it's been seen
var streak := {}


func _initialize() -> void:
	var args := {"seed": "1", "turns": "200"}
	for a in OS.get_cmdline_user_args():
		var kv := a.split("=", true, 1)
		if kv.size() == 2:
			args[kv[0]] = kv[1]
	_run(int(args["seed"]), int(args["turns"]))


func _run(s: int, turns: int) -> void:
	rng.seed = s
	seed(s)
	game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	await process_frame
	await process_frame
	game.turns.ais.clear()
	for sig in ["battles_fought", "unit_starved", "win_goal_reached", "colonies_eliminated"]:
		for c in game.turns.get_signal_connection_list(sig):
			game.turns.disconnect(sig, c["callable"])
	p = game.local_player
	p.unit_event.connect(func(m: String) -> void: events.append("t%d %s" % [turn_no, m]))
	_setup()
	for t in turns:
		turn_no = t
		for i in rng.randi_range(0, 5):
			_random_action()
			_check_all("mid")
		_damage_units_out()
		game.turns.paused = false
		game.turns.showing_battles = false
		game.turns.end_turn()
		await process_frame
		history.append("--- END TURN %d ---" % t)
		_check_all("start")
	_report(s)
	quit(1 if not stats.is_empty() else 0)


func _setup() -> void:
	for b: Building in [MedBayBuilding.new(), BarracksBuilding.new(), GarageBuilding.new()]:
		p.add_building(b)
	game.orders.submit(p.id, Orders.debug_resources())
	for i in 8:
		_add(Infantry.new())
	for i in 3:
		_add(Tank.new())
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


func _add(u: Unit) -> void:
	u.upkeep = 0
	p.add_unit(u)


# --- Actions ---------------------------------------------------------------

func _military() -> Array[Unit]:
	var result: Array[Unit] = []
	for u in p.units:
		if BattleGroups.can_be_grouped(u):
			result.append(u)
	return result


func _pick(arr: Array) -> Variant:
	return arr[rng.randi_range(0, arr.size() - 1)] if not arr.is_empty() else null


func _random_tile(center: Vector2i) -> Vector2i:
	for i in 20:
		var h := center + Vector2i(rng.randi_range(-6, 6), rng.randi_range(-6, 6))
		if p.map.get_tile(h) and Hex.distance(h, center) >= 2:
			return h
	return center


func _submit(label: String, order: Dictionary) -> void:
	var reason: String = game.orders.submit(p.id, order)
	if reason == "":
		ok_count += 1
	else:
		refused_count += 1
	history.append(label + ("" if reason == "" else "  [refused: %s]" % reason))
	if history.size() > 12:
		history.pop_front()
	events.append("t%d ACTION %s%s" % [turn_no, label, "" if reason == "" else " [refused]"])


func _random_action() -> void:
	var roll := rng.randi_range(0, 99)
	var u: Unit = _pick(_military())
	var star: BattleGroupUnit = _pick(p.battle_groups.get_all())
	if roll < 20 and u:
		var n := rng.randi_range(1, 3)
		_submit("join %s -> group %d" % [u.display_name, n], Orders.join_battle_group(u, n))
	elif roll < 28 and u and u.battle_group_id != 0:
		_submit("leave %s" % u.display_name, Orders.leave_battle_group(u))
	elif roll < 45 and star:
		var kind: String = _pick(["patrol", "patrol", "move", "qrf", "guard"])
		var target := _random_tile(star.home_hex())
		if kind == "qrf":
			target = star.home_hex()
		elif kind == "guard":
			target = fob if fob != null else p.hex
		_submit("%s order %s at %s" % [star.display_name, kind, target], Orders.mission(star, kind, target))
	elif roll < 55 and u and u.battle_group_id == 0:
		var kind: String = _pick(["patrol", "move", "qrf"])
		var target := _random_tile(u.home_hex()) if kind != "qrf" else u.home_hex()
		_submit("%s order %s at %s" % [u.display_name, kind, target], Orders.mission(u, kind, target))
	elif roll < 65 and u:
		var room: String = _pick([MissionBriefingRoom.ID, BarracksRoom.ID, GarageRoom.ID, MedBayRoom.ID, QrfRoom.ID])
		var quarters := room == BarracksRoom.ID or room == GarageRoom.ID
		var turns := rng.randi_range(0, 3) if quarters else 0
		var before := u.room_id
		_submit("drag %s to %s (%d turns)" % [u.display_name, room, turns], Orders.move_room(u, room, turns))
		if u.room_id != before and quarters and turns == 0 and u.battle_group_id == 0:
			parked[u.id] = true  # Off duty until moved: the player's choice.
	elif roll < 72 and u and u.is_injured():
		_submit("skip healing %s" % u.display_name, Orders.skip_healing(u))
	elif roll < 78 and star:
		_submit("recall %s" % star.display_name, Orders.recall(star))
	elif roll < 82 and u:
		_submit("recall %s" % u.display_name, Orders.recall(u))
	elif roll < 88 and star:
		var at: Vector2i = _pick([p.hex, fob] if fob != null else [p.hex])
		_submit("rebase %s to %s" % [star.display_name, at], Orders.rebase_group(star, at))
	elif roll < 92 and star:
		_submit("cancel %s" % star.display_name, Orders.cancel_mission(star))
	elif roll < 95 and u:
		_submit("heal at hub %s" % u.display_name, Orders.heal_at_hub(u))
	elif roll < 96 and rng.randf() < 0.25:
		_submit("start regroup", Orders.start_regroup())


## Stands in for combat: units out on the map sometimes get hurt (never killed).
func _damage_units_out() -> void:
	for u in _military():
		if u.is_in_world() and not u.is_in_hub() and rng.randf() < 0.08 and u.health > 2:
			u.health -= rng.randi_range(1, u.health - 1)


# --- Checks ----------------------------------------------------------------

func _idle_home(u: Unit) -> bool:
	return u.state == Unit.State.IN_HUB and u.mission == null


func _check_all(when: String) -> void:
	for id: int in parked.keys():
		var pu := p.get_unit(id)
		if pu == null or pu.battle_group_id != 0 or not (pu.room_id == BarracksRoom.ID or pu.room_id == GarageRoom.ID):
			parked.erase(id)
	var seen := {}
	var bg := p.battle_groups
	for star in bg.get_all():
		if bg.get_members(star).is_empty():
			_flag(when, seen, "empty_group", star, "star with no members")
			continue
		var all_home := bg.is_everyone_home(star)
		if _idle_home(star) and star.room_id != MissionBriefingRoom.ID and all_home and not p.is_regrouping():
			_flag(when, seen, "star_not_ready", star, "every member home and healed but the star isn't in Mission Briefing (room %s)" % star.room_id)
		if star.needs_orders() and not all_home:
			_flag(when, seen, "star_ready_early", star, "star in Mission Briefing while %s" % bg.get_waiting_text(star))
		if _idle_home(star) and star.room_id != MissionBriefingRoom.ID and not star.regrouping and not p.is_regrouping():
			_flag(when, seen, "star_limbo", star, "star at home with no orders, not regrouping, not in Mission Briefing (room %s)" % star.room_id)
	for u in _military():
		var group := bg.get_group_of(u)
		if u.battle_group_id != 0 and group == null:
			_flag(when, seen, "orphan_member", u, "battle_group_id %d has no star" % u.battle_group_id)
		if (u.state == Unit.State.DEPLOYING or u.state == Unit.State.ON_MISSION) and u.mission == null:
			_flag(when, seen, "no_mission", u, "state %d with no mission" % u.state)
		if u.base != null and not p.fobs.is_valid_base(u.base):
			_flag(when, seen, "bad_base", u, "based at %s, not a valid base" % u.base)
		if not _idle_home(u) or u.refit_turns_left > 0:
			continue
		var at_base := u.hex == u.home_hex()
		var healing := p.needs_healing(u)
		if u.room_id == AirlockRoom.ID:
			_flag(when, seen, "idle_in_airlock", u, "at home with no mission in the Airlock")
		if not u.is_injured() and (u.room_id == MedBayRoom.ID or u.room_id == Fobs.WORKSHOP):
			_flag(when, seen, "healthy_in_healing", u, "full health in %s" % u.room_id)
		if group and u.needs_orders():
			_flag(when, seen, "grouped_in_briefing", u, "in %s but waiting in Mission Briefing" % group.display_name)
		if not at_base and not healing and u.wait_turns_left == 0 and not p.fobs.is_locked_in(u) \
				and u.room_id == p.get_ready_room(u):
			_flag(when, seen, "idle_away_from_base", u, "idle at %s, based at %s" % [u.hex, u.home_hex()])
		if group and at_base and not healing and not u.joining_group and _group_out_joinable(group):
			_flag(when, seen, "should_join_group", u, "%s is out (%s) but this member idles at its base" % [
				group.display_name, (group.mission as BattleGroupMission).group_kind])
		if group == null and not parked.has(u.id) and u.wait_turns_left == 0 and not healing \
				and u.room_id != MissionBriefingRoom.ID and u.room_id != QrfRoom.ID:
			_flag(when, seen, "ungrouped_not_ready", u, "in no group, idle and healed, but in %s" % u.room_id)
	if p.regroup_active:
		var progress := p.get_regroup_progress()
		if progress[0] >= progress[1]:
			_flag(when, seen, "army_regroup_done", null, "the army's regroup is on but %d/%d are home" % progress)
	if when == "start":
		_track_streaks(seen)


## Counts what's stayed flagged turn after turn.
func _track_streaks(seen: Dictionary) -> void:
	for key: String in streak.keys():
		if not seen.has(key):
			streak.erase(key)
	for key: String in seen:
		streak[key] = streak.get(key, 0) + 1
		if streak[key] != STUCK_TURNS:
			continue
		var st: Dictionary = stats[key.split("|")[0]]
		st["stuck"] += 1
		if st["stuck_examples"].size() < 2:
			var who: String = seen[key].split(":")[0]
			var log := events.filter(func(e: String) -> bool: return e.contains(who + " ") or e.contains(who + "'"))
			st["stuck_examples"].append("turn %d: %s\n      recent: %s\n      its log:\n        %s" % [
				turn_no, seen[key], " / ".join(history.slice(-8)), "\n        ".join(log.slice(-14))])


func _group_out_joinable(group: BattleGroupUnit) -> bool:
	if group.state != Unit.State.ON_MISSION or not group.mission is BattleGroupMission or p.is_regrouping():
		return false
	var kind := (group.mission as BattleGroupMission).group_kind
	return kind != RebaseMission.kind_name() and kind != "regroup" and group.mission.result == Mission.Result.IN_PROGRESS


func _flag(when: String, seen: Dictionary, check: String, u: Unit, msg: String) -> void:
	var text := "%s: %s" % [u.display_name if u else "army", msg]
	seen["%s|%d" % [check, u.id if u else 0]] = text
	if not stats.has(check):
		stats[check] = {"mid": 0, "start": 0, "stuck": 0, "examples": [], "stuck_examples": []}
	var st: Dictionary = stats[check]
	st[when] += 1
	if st["examples"].size() < 2:
		st["examples"].append("turn %d (%s): %s\n      after: %s" % [turn_no, when, text, " / ".join(history.slice(-3))])


func _report(s: int) -> void:
	print("==== fuzz_ready seed %d: %d actions carried out, %d refused ====" % [s, ok_count, refused_count])
	if stats.is_empty():
		print("No stuck states found.")
	var keys := stats.keys()
	keys.sort()
	for k: String in keys:
		var st: Dictionary = stats[k]
		print("%-22s mid-turn %4d   turn start %4d   stuck %d+ turns %3d" % [k, st["mid"], st["start"], STUCK_TURNS, st["stuck"]])
		for e: String in st["examples"]:
			print("    SEEN  " + e)
		for e: String in st["stuck_examples"]:
			print("    STUCK " + e)

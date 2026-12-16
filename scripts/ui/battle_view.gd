class_name BattleView
extends Control
## Replays one battle on a screen of its own (see Hud.play_battle()): the
## battle's hexes - where enemies met (outlined) and every tile around them,
## with what stands on them drawn as the map draws it (see ReplayMap) -
## blown up to fill the screen with every unit standing on them, then each shot in the order Combat fired it - the shooter pulses, a
## bullet flies, the target flashes and loses HP. Units that break run
## to the tile they actually ran to (off the screen by the nearest edge if
## they stayed put); units that die burst and fade away.
## Aircraft fly in a row above their hex (their shadows on the ground
## below), turning to face whoever they shoot at; shot down, they spin down
## into the ground and burn there for the rest of the replay.
##
## Everything comes from the battle's report (see Combat), so this only
## draws - the battle has already been fought by the time it plays.
##
## An assault on an FOB or Supply Depot (report "kind": "assault" - see
## Assaults) starts outside - the structure on its tile, the attackers
## walking up to it from where they stood - then cuts inside: a room with the defenders
## along the far wall, each with a shield for Unbreakable; the attackers burst
## in through the door, then the fight plays out as usual, and it ends with
## the structure Captured (a flag in the attacker's colour) or Held.
##
## A battle with aircraft in it (see is_air_fight() - a Bomber's run, a
## sortie, interceptors, or aircraft over a fight on the ground) plays as a
## fly-past: the ground units are on their tiles and fight there as in any
## battle (running off when they break, falling when they die), and the
## aircraft fly in
## one at a time from the way of their base, each as it first shoots or is
## shot at (any that never do come last), and keep flying across the screen,
## coming round again while they're still in the fight (see _process()),
## shooting and being shot at as they go.
## If it was a Bomber's run and it came through (the report's "bombing" - a
## StructureStrikes report, see Game.merge_bombing()), the Bombers pass over
## the tile dropping their bombs as soon as they're in and the units the
## bombs hit are done with the fight (see _bomb_moment()) - the rest of the
## fight carries on after: the big blast, the tile flattened (or
## the hub's, FOB's or depot's health bar dropping), and the health bars of
## the units on it dropping, the dead fading away. Then the aircraft fly on
## off the screen (the Bombers onwards, the rest home).
##
## A sally (report "kind": "sally" - see Sallies) plays as a normal battle
## round the besieged hub or base, drawn on its tile: friendly forces outside
## it (whose arrival set the sally off) walk into frame first, then the
## garrison, which starts inside it, bursts out one at a time, each as it's
## first in the fight. At the end the garrison runs back in - and after a
## draw, so do the friendly forces that were out there ("went_in").

## Emitted when the replay ends. `skip_rest` is true if the player asked to
## skip every remaining battle this turn.
signal finished(skip_rest: bool)

## Seconds for each part of a shot at normal speed.
const PULSE_TIME := 0.15
const BULLET_TIME := 0.25
## How long each kind of shot (Unit.shot) is in flight; others take BULLET_TIME.
const PROJECTILE_TIMES := {"spray": 0.4, "shell": 0.3, "missile": 0.5}
const HIT_TIME := 0.3
const FLEE_TIME := 0.7
const DIE_TIME := 0.6
const CRASH_TIME := 0.9
## How long the attackers wait outside the door before an assault's breach.
const STACK_UP_TIME := 1.2
## How long an attacker takes to run in from the door to its place.
const RUN_IN_TIME := 0.8
## How long friendly forces take to walk into frame at the start of a sally
## they set off (see _relief_arrives()).
const RELIEF_TIME := 1.6
## In an air fight, aircraft keep flying across the battle at this speed (hex
## sizes a second), each along its own level line through its place over the
## fight, from AIR_MARGIN hexes outside the battle's tiles on one side to as
## far outside them on the other (see _hide_aircraft()), then round again.
## They fade in and out over AIR_FADE hexes at the ends, and only shoot or
## are shot at while fully in view.
const AIR_SPEED := 0.8
const AIR_MARGIN := 0.15
const AIR_FADE := 0.4
## A broken aircraft in an air fight speeds up to this many times AIR_SPEED
## (over BREAK_SPEED_UP seconds) and veers up to BREAK_VEER radians upwards,
## away from the fight, until it's out of sight.
const BREAK_SPEED := 1.7
const BREAK_SPEED_UP := 1.2
const BREAK_VEER := 0.3
## Where a Bomber lets each bomb go, in hexes along its line from the
## middle of the target (see _bomb_run()), and each bomb's fall in seconds.
const BOMB_RELEASES := [-0.35, 0.0, 0.35]
const BOMB_FALL := 0.55
const BOMBS_EACH := 3
const BLAST_TIME := 1.2
## How far above its hex's centre an aircraft flies, in hex sizes.
const AIR_HEIGHT := 1.05
## Big battles play faster, so no replay runs much longer than this many
## shots' worth of time.
const MAX_SHOTS_AT_FULL_TIME := 12
## Space kept clear for the title and the buttons.
const MARGIN_TOP := 178.0
## Size of the initiative icon on each side's badge at the top.
const INITIATIVE_ICON_SIZE := 56.0
const MARGIN_BOTTOM := 90.0
const MARGIN_SIDE := 40.0
## The sound of each kind of shot (Unit.shot - see GameAudio): what's fired,
## not who fires it, so an APC's bullets sound like an Infantry's.
const KIND_SOUNDS := {"bullet": "shot_rifle", "spray": "shot_spray", "shell": "shot_cannon", "missile": "shot_missile"}

var _report: Dictionary
var _map: HexMap
## Unit id -> what's drawn for it: {"base": Vector2 (its spot in its hex, or
## in the air above it), "offset": Vector2 (running away, or falling),
## "scale", "alpha", "flash" (0..1 white), "hp" (float, animated),
## "dead": bool, "radius": float; aircraft also "air": true, "ground":
## Vector2 (its shadow - where it crashes), "heading" (radians, 0 = nose
## up) and "burning": bool (crashed)}.
var _units := {}
var _hex_size := 1.0
var _origin := Vector2.ZERO
## The shot in flight: {"from", "to", "t", "kind" (Unit.shot)}, or empty.
var _bullet := {}
## Floating text: [{"text", "pos", "color", "t"}].
var _popups: Array[Dictionary] = []
var _speed := 1.0
var _skip := false
var _skip_rest := false
var _footer: Label
## An assault (see the top of this file), its room (the floor inside the
## walls) and door (the middle of the doorway, in the right-hand wall).
var _assault := false
var _room := Rect2()
var _door := Vector2.ZERO
## Shown over the room during an assault: {"text" (the big word at the
## end - "Captured!" or "Held!"), "color", "t" (0..1, growing in), "flash"
## (0..1, the door blown in), "won"}, or empty.
var _banner := {}
## The door: -1 while it's shut, then 0..1 as it's blown in (its two halves
## spinning into the room, where they stay lying at 1).
var _door_blown := -1.0
## The start of an assault, seen from outside (see _walk_up()).
var _exterior := false
## Attackers coming in through the door one at a time during an assault:
## unit id -> the tween running it in (see _run_in()). Ids of those still
## outside aren't here.
var _running_in := {}
## A sally (see the top of this file): the garrison coming out of the base
## one at a time, as for _running_in.
var _sally := false

## What stands on the battle's tiles (belts, extractors, FOBs...) as the map
## drew them when the battle was fought (the report's "tiles" - so a tile
## bombed or blown up later that turn still shows as it was), else as it
## draws them when the replay opens (see StructureStrikes.snapshot_battle(),
## ReplayMap).
var _area := {}
## Part of a run of replays in one place (see Hud.play_battle()): every
## tile shown in the run, so each replay of it draws the same area laid out
## the same way; and what stands on the tiles this replay's own snapshot
## doesn't cover (as the run's other replays saw them). Empty for a replay
## on its own.
var shown_area: Array = []
var extra_tiles: Dictionary = {}

## An air fight, played as a fly-past (see the top of this file).
var _air_fight := false
## The bombing run that followed it over the same tile (a StructureStrikes
## report), or {}.
var _bombing := {}
## Aircraft id -> the way it flies (from its base towards the fight).
var _fly_dir := {}
## The fight's over: aircraft flying off don't come round again.
var _leaving := false
## Bombs falling: [Vector2], and blasts going off: [{"pos", "t", "size"}]
## (see StrikeView.draw_blast()).
var _bombs: Array[Vector2] = []
var _blasts: Array[Dictionary] = []
## The bombed tile has been flattened to rubble.
var _rubble := false
## The bombed hub's, FOB's or depot's health as shown, or -1 if it has none.
var _base_health := -1.0


## Whether a battle report (see Combat) has aircraft in it, so it plays as
## a fly-past (see the top of this file) - not storming or a sally.
static func is_air_fight(report: Dictionary) -> bool:
	if report.get("kind", "battle") != "battle":
		return false
	for info: Dictionary in report["units"].values():
		if int(info["unit_type"]) == Unit.UnitType.AIR:
			return true
	return false


## Whether the fighting in a battle report is all with aircraft: no more than
## one colony has ground units in it.
static func is_all_air(report: Dictionary) -> bool:
	var ground := {}
	for info: Dictionary in report["units"].values():
		if int(info["unit_type"]) != Unit.UnitType.AIR:
			ground[int(info["faction"])] = true
	return ground.size() <= 1


func setup(report: Dictionary, map: HexMap) -> void:
	_report = report
	_map = map
	if report.has("tiles"):
		_area = report["tiles"]
	elif map:
		_area = StructureStrikes.snapshot_battle(map, report)
	_area = _area.duplicate()
	for h in extra_tiles:
		if not _area.has(h):
			_area[h] = extra_tiles[h]
	_air_fight = is_air_fight(report)
	_bombing = report.get("bombing", {}) if _air_fight else {}
	if not _bombing.is_empty():
		if int(_bombing["max"]) > 1:
			_base_health = float(_bombing["health_before"])
		for hit: Dictionary in _bombing["hits"]:  # Anyone bombed who wasn't in the fight.
			if not report["units"].has(hit["id"]):
				report["units"][hit["id"]] = _bombing["units"][hit["id"]]
	for id in report["units"]:
		var u: Dictionary = report["units"][id]
		_units[id] = {"base": Vector2.ZERO, "offset": Vector2.ZERO, "scale": 1.0, "alpha": 1.0,
			"flash": 0.0, "hp": float(u["hp"]), "dead": false, "radius": 20.0,
			"air": int(u["unit_type"]) == Unit.UnitType.AIR, "ground": Vector2.ZERO,
			"heading": 0.0, "burning": false}
	_assault = report.get("kind", "battle") == "assault"
	_sally = report.get("kind", "battle") == "sally"
	if _assault:
		_start_outside()
	elif _sally:
		_start_unseen()
	var shots: int = report["events"].size()
	_speed = clampf(float(MAX_SHOTS_AT_FULL_TIME) / maxf(shots, 1.0), 0.35, 1.0)


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP  # Nothing reaches the map.
	set_process(false)  # Until something's burning (see _crash()).

	var title := Label.new()
	title.text = "Battle at %s" % _hexes_text()
	if _assault:
		title.text = "Assault on %s at %s" % [_structure_name(), _hexes_text()]
	elif _sally:
		title.text = "Sally out from %s at %s" % [_structure_name(), _hexes_text()]
	elif not _bombing.is_empty():
		var at: Vector2i = _bombing["core"][0]
		title.text = "Bombing run on %s at (%d, %d)" % [StructureStrikes.owned_name(_bombing), at.x, at.y]
	elif _air_fight and is_all_air(_report):
		title.text = "Air battle at %s" % _hexes_text()
	title.add_theme_font_size_override("font_size", 28)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.set_anchors_preset(Control.PRESET_TOP_WIDE)
	title.offset_top = 12
	add_child(title)

	add_child(_make_sides_row())

	var bottom := VBoxContainer.new()
	bottom.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	bottom.offset_top = -MARGIN_BOTTOM + 8
	bottom.grow_vertical = Control.GROW_DIRECTION_BEGIN
	add_child(bottom)
	_footer = Label.new()
	_footer.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_footer.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	bottom.add_child(_footer)
	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 12)
	bottom.add_child(buttons)
	buttons.add_child(_make_button("Skip", func() -> void: _skip = true))
	buttons.add_child(_make_button("Skip all battles (Space)", func() -> void:
		_skip = true
		_skip_rest = true))

	resized.connect(_layout)
	_layout()


func _enter_tree() -> void:
	GameAudio.duck(true)  # The music steps back for the battle.


func _exit_tree() -> void:
	GameAudio.duck(false)


## Space skips every remaining battle this turn (like "Skip all battles").
func _input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key and key.pressed and not key.echo and key.keycode == KEY_SPACE:
		_skip = true
		_skip_rest = true
		get_viewport().set_input_as_handled()


## Plays the whole battle, then emits `finished`.
func play() -> void:
	await get_tree().process_frame  # So callers can always await `finished`.
	var relief := {}
	if _sally:  # Before anything's seen: the garrison inside, the relief off the screen.
		_hide_garrison()
		relief = _relief_off_screen()
	if _air_fight:
		_hide_aircraft()
	if _assault:
		await _walk_up()
		await _storm_in()
	elif _air_fight:
		_sound("bomber_drone" if not _bombing.is_empty() else "battle_start")
	else:
		GameAudio.play("battle_start")
	await _wait(0.2 if _assault else 0.5)
	# In an assault the attackers come in one at a time: each as it first
	# fires or is shot at (still running in while it does).
	if _sally:
		await _relief_walks_in(relief)
	var entries := _entry_order(int(_report["attacker"])) if _assault \
		else _entry_order(int(_report["owner"]), _report["sallying"]) if _sally \
		else _air_entry_order() if _air_fight else {}
	var bomb_after := _bomb_moment(entries)
	var bombed := false
	for k in _report["events"].size():
		if _skip:
			break
		if _air_fight:
			# Aircraft set off a shot early, so they're in view when it's theirs
			# (those first in the next shot - or, during the last, those never in
			# one).
			_launch(entries.get(k, []))
			_launch(entries.get(k + 1 if k + 1 < _report["events"].size() else -1, []))
			await _in_view([_report["events"][k]["from"], _report["events"][k]["to"]])
		for id in entries.get(k, []):
			if _sally:
				_burst_out(id)
			elif _assault:
				_run_in(id)
		await _shoot(_report["events"][k])
		if _air_fight and k == bomb_after and not _skip:
			await _bomb_run()
			bombed = true
	if _air_fight:  # Anyone who never fired or was shot at comes in last.
		await _fly_in(entries.get(-1, []))
		if not _bombing.is_empty() and not bombed:
			await _bomb_run()
		_fly_off()
	if _sally:  # Anyone who never fired or was shot at comes out last.
		for id in entries.get(-1, []):
			_burst_out(id)
		await _wait(RUN_IN_TIME if not _skip else 0.0)
		if not _skip:  # Then the garrison goes back inside.
			await _wait(0.5 / _speed)
			# (After a draw, those who were out there already go in too.)
			var back: Array = (_report["sallying"] + _report.get("went_in", [])).filter(func(id: int) -> bool:
				return not _units[id]["dead"] and _units[id]["alpha"] > 0.0)
			for id in back:
				_run_back_in(id)
			if not back.is_empty():
				await _wait(RUN_IN_TIME + 0.1)
	if _assault:
		# Anyone who never fired or was shot at comes in last.
		for id in entries.get(-1, []):
			if _skip:
				break
			_run_in(id)
			await _wait(0.25)
		await _wait(RUN_IN_TIME if not _skip else 0.0)
		await _assault_result()
	if not _skip:
		_footer.text = _report["message"]
		if not _bombing.is_empty():
			_footer.text += "\n" + _bombing["message"]
		await _wait(1.6 / _speed)  # Time to read the result (not sped up).
	finished.emit(_skip_rest)


# --- Animation steps -------------------------------------------------------

## The tiles drawn: the battle's - or, for an assault seen from outside,
## the structure's tile and every tile around it.
func _shown_hexes() -> Array:
	if not shown_area.is_empty():
		return shown_area  # The whole run's area (it takes in the structure's neighbours).
	if not _exterior:
		return _report["hexes"]
	var core: Vector2i = _report["core"][0]
	var hexes: Array = [core]
	for n in Hex.neighbors(core):
		if _map == null or _map.has_tile(n):
			hexes.append(n)
	return hexes


## An assault is seen from outside from its very first frame (set up
## before it's first laid out or drawn), so the room it cuts to never
## shows early: the defenders on the structure's tile are inside, unseen.
func _start_outside() -> void:
	_exterior = true
	var core: Vector2i = _report["core"][0]
	for id in _units:
		if _report["units"][id]["hex"] == core:
			_units[id]["alpha"] = 0.0  # Inside.


## A sally is set up before it's first laid out or drawn with the garrison
## and the relief unseen (see _sally_relief()), so they never show in their
## places before they come out and walk in (play() then hides the garrison
## inside and puts the relief off the screen).
func _start_unseen() -> void:
	for id in _report["sallying"]:
		_units[id]["alpha"] = 0.0
	for id in _sally_relief():
		_units[id]["alpha"] = 0.0


## In a sally, those outside the base on the garrison's side (its own
## units and its allies'): they walk into frame first (see
## _relief_off_screen()).
func _sally_relief() -> Array:
	var owner := int(_report["owner"])
	var relief: Array = []
	for id in _units:
		var faction := int(_report["units"][id]["faction"])
		if id in _report["sallying"] or (faction != owner and (_map == null or not _map.are_allied(faction, owner))):
			continue
		relief.append(id)
	return relief


## An assault, from outside: the structure on its tile and the attackers
## around it; they walk up to it from where they stood, like Infantry going
## to lay dynamite (see StrikeView), and gather at its door. Then it cuts
## inside (_storm_in()). Anyone inside an FOB isn't seen out here.
func _walk_up() -> void:
	_start_outside()
	var core: Vector2i = _report["core"][0]
	_layout()
	var c := _hex_center(core)
	var attackers := _side_ids(int(_report["attacker"]))
	var targets := {}
	for i in attackers.size():
		var v: Dictionary = _units[attackers[i]]
		var away: Vector2 = v["base"] - c
		var dir := away.normalized() if away.length() > 1.0 else Vector2.RIGHT
		dir = dir.rotated((i % 5 - 2) * 0.12)
		targets[attackers[i]] = c + dir * _hex_size * 0.62 - v["base"]
	await _wait(0.5 / _speed)
	_sound("flee")
	await _animate(1.4 / _speed, func(t: float) -> void:
		var e := t * t * (3.0 - 2.0 * t)
		for id in attackers:
			_units[id]["offset"] = (targets[id] as Vector2) * e)
	await _wait(0.4 / _speed)
	# Cut inside: only those in the fight are in there.
	_exterior = false
	for id in _units:
		_units[id]["offset"] = Vector2.ZERO
		_units[id]["alpha"] = 0.0 if id in _report.get("bystanders", []) else 1.0
	_layout()


## An assault starts: the attackers stack up outside the door and wait a
## moment, then the door's blown in and they rush in to their places.
func _storm_in() -> void:
	var attackers := _side_ids(int(_report["attacker"]))
	# Stacked in a column or two along the wall outside the door.
	var r: float = _units[attackers[0]]["radius"]
	var per_column := maxi(1, floori(_room.size.y * 0.9 / (r * 3.4)))
	for i in attackers.size():
		var v: Dictionary = _units[attackers[i]]
		var column := i / per_column
		var in_column := mini(attackers.size() - column * per_column, per_column)
		var row := i % per_column
		var spot := Vector2(minf(_room.end.x + r * (2.6 + 3.0 * column), size.x - r * 1.2),
			_door.y + (row - (in_column - 1) / 2.0) * r * 3.4)
		v["offset"] = spot - v["base"]
	queue_redraw()
	await _wait(STACK_UP_TIME / _speed)  # The pause before the breach (not sped up).
	_sound("breach")
	_banner = {"text": "", "color": Color.WHITE, "t": 0.0, "flash": 1.0}
	await _animate(0.45, func(t: float) -> void:
		_banner["flash"] = 1.0 - t
		_door_blown = t)
	_door_blown = 1.0
	_banner = {}
	if _side_ids(int(_report["owner"])).is_empty():
		_popup("Nobody inside", attackers[0], Color(0.85, 0.85, 0.85))
	else:
		_sound("battle_start")


## When each of `side`'s units (only those in `only`, if given) comes in
## through the door (or out of the base, in a sally), by the shot it first
## takes part in: shot index -> [unit ids], and -1 -> those never in a shot.
func _entry_order(attacker: int, only: Array = []) -> Dictionary:
	var first := {}
	var events: Array = _report["events"]
	for k in events.size():
		for id in [events[k]["from"], events[k]["to"]]:
			if int(_report["units"][id]["faction"]) == attacker and not first.has(id):
				first[id] = k
	var order := {}
	for id in _side_ids(attacker):
		if not only.is_empty() and not id in only:
			continue
		var k: int = first.get(id, -1)
		if not order.has(k):
			order[k] = []
		order[k].append(id)
	return order


## Sends an attacker waiting outside the door running in to its place,
## without waiting for it: the fight goes on while it runs.
func _run_in(id: int) -> void:
	if _running_in.has(id):
		return
	var v: Dictionary = _units[id]
	var start: Vector2 = v["offset"]
	var via: Vector2 = _door - v["base"]  # Through the doorway, then to its place.
	_sound("flee")
	var tween := create_tween()
	tween.tween_method(func(t: float) -> void:
		var e := 1.0 - (1.0 - t) * (1.0 - t)
		v["offset"] = start.lerp(via, minf(e * 3.0, 1.0)).lerp(Vector2.ZERO, clampf((e - 0.33) / 0.67, 0.0, 1.0))
		queue_redraw(), 0.0, 1.0, RUN_IN_TIME * _speed)
	_running_in[id] = tween


## A sally starts: the garrison is inside the base, out of sight, at the
## middle of its tile (see _burst_out()).
func _hide_garrison() -> void:
	var c := _hex_center(_report["core"][0])
	for id in _report["sallying"]:
		var v: Dictionary = _units[id]
		v["offset"] = c - v["base"]
		v["alpha"] = 0.0
	queue_redraw()


## A sally sparked by friendly forces walking into the siege (see Sallies):
## those outside the base on the garrison's side walk into frame to their
## places first, from off the screen beyond them, before anyone fires (see
## _relief_walks_in()). This puts them off the screen: returns unit id -> how
## far off.
func _relief_off_screen() -> Dictionary:
	var c := _hex_center(_report["core"][0])
	var relief := _sally_relief()
	var starts := {}
	for id in relief:
		var v: Dictionary = _units[id]
		var pos := _unit_pos(v)
		var dir := (pos - c).normalized() if pos.distance_to(c) > 1.0 else Vector2.LEFT
		# From just past the edge of the screen, straight in.
		var tx := (size.x - pos.x) / dir.x if dir.x > 0.001 else (-pos.x / dir.x if dir.x < -0.001 else INF)
		var ty := (size.y - pos.y) / dir.y if dir.y > 0.001 else (-pos.y / dir.y if dir.y < -0.001 else INF)
		starts[id] = dir * (minf(tx, ty) + v["radius"] * 3.0 + 60.0)
		if v["air"]:
			v["heading"] = (-dir).angle() + PI / 2.0
		v["offset"] = starts[id]
		v["alpha"] = 1.0  # Unseen until now (see _start_unseen()); off the screen now.
	queue_redraw()
	return starts


## The relief (see _relief_off_screen() for `starts`) walks in to its places.
func _relief_walks_in(starts: Dictionary) -> void:
	if starts.is_empty():
		return
	_sound("flee")
	await _animate(RELIEF_TIME, func(t: float) -> void:
		var e := 1.0 - (1.0 - t) * (1.0 - t)  # Slowing as they get there.
		for id in starts:
			_units[id]["offset"] = (starts[id] as Vector2) * (1.0 - e))
	await _wait(0.3)


## Sends one of the garrison bursting out of the base to its place, without
## waiting for it: the fight goes on while it runs.
func _burst_out(id: int) -> void:
	if _running_in.has(id):
		return
	var v: Dictionary = _units[id]
	var start: Vector2 = v["offset"]
	_sound("flee")
	var tween := create_tween()
	tween.tween_method(func(t: float) -> void:
		var e := 1.0 - (1.0 - t) * (1.0 - t)
		v["offset"] = start.lerp(Vector2.ZERO, e)
		if not v["dead"]:
			v["alpha"] = minf(t * 4.0, 1.0)
		queue_redraw(), 0.0, 1.0, RUN_IN_TIME * _speed)
	_running_in[id] = tween


## The end of an assault: Captured (a flag in the attacker's colour goes
## up) or Held.
func _assault_result() -> void:
	var won: bool = _report["won"]
	if won:  # Armour that sheltered inside breaks and gets out.
		for id in _report.get("sheltering", []):
			if _skip:
				break
			_popup("Breaks!", id, Color(1.0, 0.85, 0.4))
			_flee(id)
			await _wait(0.2)
	var colour := Faction.get_color(int(_report["attacker"] if won else _report["owner"]))
	_sound("captured" if won else "held")
	_banner = {"text": "Captured!" if won else "Held!", "color": colour, "t": 0.0, "flash": 0.0, "won": won}
	await _animate(1.0, func(t: float) -> void: _banner["t"] = t)
	set_process(true)  # The flag flutters.

## In an air fight, each aircraft by the first shot it fires or takes: shot
## index -> [ids], -1 for those never in it (see _entry_order()).
func _air_entry_order() -> Dictionary:
	var first := {}
	var events: Array = _report["events"]
	for k in events.size():
		for id in [events[k]["from"], events[k]["to"]]:
			if _units[id]["air"] and not first.has(id):
				first[id] = k
	var order := {}
	var ids := _units.keys()
	ids.sort()
	for id in ids:
		if not _units[id]["air"]:
			continue
		var k: int = first.get(id, -1)
		if not order.has(k):
			order[k] = []
		order[k].append(id)
	return order


## The shot after which a Bomber's run drops its bombs (or -1: at the end,
## once everyone's in): as soon as every Bomber in it has flown in and the
## units the bombs hit have done all their shooting and being shot at -
## the bombs come after the fight, so none of them can be shown hurt (or
## dead) while they still have a part in it. entries: _air_entry_order().
func _bomb_moment(entries: Dictionary) -> int:
	if _bombing.is_empty():
		return -1
	var moment := -1
	for id in _bombing["actors"]:
		if entries.get(-1, []).has(id):
			return -1  # Never in the shooting: flies in at the end.
		for k in entries:
			if (entries[k] as Array).has(id):
				moment = maxi(moment, k)
	var hit_ids := {}
	for hit: Dictionary in _bombing["hits"]:
		hit_ids[hit["id"]] = true
	var events: Array = _report["events"]
	for k in events.size():
		if hit_ids.has(events[k]["from"]) or hit_ids.has(events[k]["to"]):
			moment = maxi(moment, k)
	return moment


## Before an air fight: every aircraft out of sight, back along its line
## the way its base lies (see _process()).
func _hide_aircraft() -> void:
	var left := INF
	var right := -INF
	var top := INF
	var bottom := -INF
	for h: Vector2i in _shown_hexes():
		for corner in Hex.corners(_hex_center(h), _hex_size):
			left = minf(left, corner.x)
			right = maxf(right, corner.x)
			top = minf(top, corner.y)
			bottom = maxf(bottom, corner.y)
	_air_lanes(left, right, top, bottom)
	for id in _units:
		var v: Dictionary = _units[id]
		if not v["air"]:
			continue
		# Level, each in its own lane: ours and our allies' from the left, the
		# rest from the right.
		var dir := Vector2.RIGHT if _on_our_side(int(_report["units"][id]["faction"])) else Vector2.LEFT
		_fly_dir[id] = dir
		v["heading"] = dir.angle() + PI / 2.0
		# Its line runs across the battle's tiles, from just outside one edge to
		# just outside the other: "start" to "end", in hexes along it from its place.
		var base_x: float = v["base"].x
		var ahead := (right - base_x) if dir.x > 0.0 else (base_x - left)
		var behind := (base_x - left) if dir.x > 0.0 else (right - base_x)
		v["start"] = -behind / _hex_size - AIR_MARGIN
		v["end"] = ahead / _hex_size + AIR_MARGIN
		v["along"] = v["start"]  # Hexes along its line from its place.
		v["moving"] = false
		v["offset"] = dir * v["along"] * _hex_size
		v["alpha"] = 0.0
	set_process(true)


## Whether a colony is the one played here or allied to it.
func _on_our_side(faction: int) -> bool:
	return faction == Faction.local_faction \
		or (_map != null and _map.are_allied(faction, Faction.local_faction))


## Gives each aircraft of an air fight its own lane (height on the screen),
## evenly spaced over the battle (bounded by left/right/top/bottom): ours
## and our allies' on top, the rest below, each in order of colony and id.
## Its place is then in the middle of the battle, in its lane.
func _air_lanes(left: float, right: float, top: float, bottom: float) -> void:
	var air: Array = _units.keys().filter(func(id: int) -> bool: return _units[id]["air"])
	if air.is_empty():
		return
	air.sort_custom(func(a: int, b: int) -> bool:
		var fa: int = _report["units"][a]["faction"]
		var fb: int = _report["units"][b]["faction"]
		var oa := _on_our_side(fa)
		if oa != _on_our_side(fb):
			return oa
		return fa < fb or (fa == fb and a < b))
	var mid_y := 0.0
	for id in air:
		mid_y += (_units[id]["base"] as Vector2).y
	mid_y /= air.size()
	var radius: float = _units[air[0]]["radius"]
	top -= _hex_size * 0.7  # Up over the tiles drawn round the battle too.
	var gap := minf(radius * 4.2, (bottom - top - _hex_size * 0.4) / air.size())
	radius = minf(radius, gap / 2.6)
	var first := clampf(mid_y - gap * (air.size() - 1) / 2.0, top + gap * 0.5,
		maxf(top + gap * 0.5, bottom - gap * (air.size() - 0.5)))
	for i in air.size():
		var v: Dictionary = _units[air[i]]
		v["base"] = Vector2((left + right) / 2.0, first + gap * i)
		v["ground"].x = v["base"].x
		v["radius"] = radius


## Aircraft come into the fight: they start flying in from the far end of
## their lines - and the fight waits until they're in view.
func _fly_in(ids: Array) -> void:
	_launch(ids)
	await _in_view(ids)


## Aircraft set off into the fight from the far end of their lines, without
## waiting for them (see _in_view()).
func _launch(ids: Array) -> void:
	var coming: Array = ids.filter(func(id: int) -> bool:
		return not _units[id]["moving"] and not _units[id]["dead"] and not _units[id].has("launched"))
	if coming.is_empty():
		return
	for id in coming:
		_units[id]["moving"] = true
		_units[id]["launched"] = true
	_sound("shot_air" if _bombing.is_empty() else "bomber_drone")


## Waits until every aircraft among `ids` that's still flying is fully in
## view (not fading in or out at the ends of its line).
func _in_view(ids: Array) -> void:
	while not _skip:
		var waiting := false
		for id in ids:
			var v: Dictionary = _units[id]
			if v.get("moving", false) and v["alpha"] < 0.99:
				waiting = true
		if not waiting:
			return
		await get_tree().process_frame


## Keeps the aircraft of an air fight flying across the screen, each along
## its line: past its end it comes round again from the start (or, the
## fight over, is gone), fading out and in at the ends. Also keeps burning
## wrecks flickering.
func _process(delta: float) -> void:
	if _air_fight:
		for id in _units:
			var v: Dictionary = _units[id]
			if not v.get("moving", false):
				continue
			if v.has("breaking"):
				_break_away(id, v, delta)
				continue
			v["along"] += AIR_SPEED * delta
			if v["along"] > v["end"]:
				if _leaving:
					v["moving"] = false
					v["alpha"] = 0.0
					continue
				v["along"] = v["start"] + v["along"] - v["end"]
			v["offset"] = (_fly_dir[id] as Vector2) * v["along"] * _hex_size
			v["alpha"] = clampf(minf(v["along"] - v["start"], v["end"] - v["along"]) / AIR_FADE, 0.0, 1.0)
			if v["flash"] <= 0.0:
				v["heading"] = (_fly_dir[id] as Vector2).angle() + PI / 2.0
	queue_redraw()


## A broken aircraft in an air fight ("breaking": seconds since it broke)
## carries on its way, veering a little upwards and speeding up, and fades
## out as it leaves (no coming round again).
func _break_away(id: int, v: Dictionary, delta: float) -> void:
	v["breaking"] += delta
	var dir: Vector2 = _fly_dir[id]
	var share := minf(v["breaking"] / BREAK_SPEED_UP, 1.0)
	var way := dir.rotated(BREAK_VEER * share * (-1.0 if dir.x > 0.0 else 1.0))  # Upwards.
	v["offset"] += way * AIR_SPEED * lerpf(1.0, BREAK_SPEED, share) * _hex_size * delta
	v["heading"] = way.angle() + PI / 2.0
	var along := (v["offset"] as Vector2).dot(dir) / _hex_size
	v["alpha"] = minf(v["alpha"], clampf((v["end"] - along) / AIR_FADE, 0.0, 1.0))
	if v["alpha"] <= 0.0:
		v["moving"] = false


## The Bombers that came through drop their bombs as they next pass over the
## tile, each letting one go at each of BOMB_RELEASES along its line (onto
## the tile under it); then the big blast (see _bomb_blast()).
func _bomb_run() -> void:
	var target := _hex_center(_bombing["core"][0])
	var bombers: Array = _bombing["actors"].filter(func(id: int) -> bool:
		return _units.has(id) and not _units[id]["dead"] and _units[id].get("moving", false))
	# From wherever each Bomber is now if it's still short of the tile's far
	# side, else on its next pass.
	var drops: Array[Dictionary] = []
	for id in bombers:
		var now: float = _units[id]["along"]
		var over := (target.x - (_units[id]["base"] as Vector2).x) * (_fly_dir[id] as Vector2).x / _hex_size
		var first: float = over + BOMB_RELEASES[0]
		if now > first and now < over + BOMB_RELEASES[-1]:
			first = now + 0.05
		for k in BOMB_RELEASES.size():
			drops.append({"id": id, "at": first + k * 0.3, "fell": false})
	var landed := 0
	while not _skip and landed < drops.size():
		_bombs.clear()
		for drop in drops:
			var v: Dictionary = _units[drop["id"]]
			if not drop.has("from"):
				if v["along"] < drop["at"] or v["along"] > drop["at"] + 1.0:
					continue
				# Let go: falls from the Bomber onto the ground below it.
				var from := _unit_pos(v)
				var below: Vector2 = v["ground"] + v["offset"]
				drop["from"] = from
				drop["to"] = Vector2(clampf(below.x, target.x - _hex_size * 0.4, target.x + _hex_size * 0.4),
					clampf(below.y, target.y - _hex_size * 0.3, target.y + _hex_size * 0.3))
				drop["t"] = 0.0
				_sound("bomb_whistle")
			if drop["fell"]:
				continue
			drop["t"] += get_process_delta_time() / BOMB_FALL
			if drop["t"] < 1.0:
				_bombs.append((drop["from"] as Vector2).lerp(drop["to"], drop["t"] * drop["t"]))
			else:
				drop["fell"] = true
				landed += 1
				_small_blast(drop["to"])
		await get_tree().process_frame
	_bombs.clear()
	await _bomb_blast()

## The bombs' big blast: the tile flattened (or the base's health bar
## dropping), and the health bars of the units on it dropping - the dead
## then fade away.
func _bomb_blast() -> void:
	var c := _hex_center(_bombing["core"][0])
	var destroyed: bool = _bombing["destroyed"]
	_sound("big_blast")
	var blast := {"pos": c, "t": 0.0, "size": 1.6 if destroyed else 1.0}
	_blasts.append(blast)
	var before := _base_health
	var after := float(_bombing["health_after"])
	if destroyed:
		_popup_at("Destroyed!", c + Vector2(0, -_hex_size * 0.7), Color(1.0, 0.35, 0.3))
	elif before >= 0.0:
		_popup_at("-%d" % int(before - after), c + Vector2(0, -_hex_size * 0.7), Color(1.0, 0.35, 0.3))
	var start := {}  # id -> HP before the bombs
	var end := {}  # id -> HP after them
	var dying: Array = []
	for hit: Dictionary in _bombing["hits"]:
		var id: int = hit["id"]
		if not start.has(id):
			start[id] = float(_units[id]["hp"])
		end[id] = float(hit["hp"])
		if hit["died"] and not id in dying:
			dying.append(id)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	await _animate(BLAST_TIME, func(t: float) -> void:
		blast["t"] = t
		position = Vector2(rng.randf_range(-1, 1), rng.randf_range(-1, 1)) * (1.0 - t) * _hex_size * 0.06  # Shakes.
		var share := minf(t * 2.0, 1.0)
		if before >= 0.0:
			_base_health = lerpf(before, after, share)
		for id in start:
			_units[id]["hp"] = lerpf(start[id], end[id], share)
		if destroyed and t > 0.35:
			_rubble = true)
	position = Vector2.ZERO
	_blasts.erase(blast)
	if not start.is_empty():
		_sound("death" if not dying.is_empty() else "hit")
	for id in dying:
		_units[id]["dead"] = true
	if not dying.is_empty():
		await _animate(DIE_TIME, func(t: float) -> void:
			for id in dying:
				_units[id]["alpha"] = 1.0 - t)


## A bomb landing: a quick flash and puff.
func _small_blast(pos: Vector2) -> void:
	_sound("explosion")
	var blast := {"pos": pos, "t": 0.0, "size": 0.45}
	_blasts.append(blast)
	var tween := create_tween()
	tween.tween_method(func(t: float) -> void:
		blast["t"] = t
		queue_redraw(), 0.0, 1.0, 0.6)
	tween.tween_callback(func() -> void: _blasts.erase(blast))


## The end of an air fight: the aircraft still flying carry on off the far
## end of their lines, without coming round again - while the result shows,
## not holding the replay up.
func _fly_off() -> void:
	_leaving = true

## Floating text at `pos` (not over a unit - see _popup()).
func _popup_at(text: String, pos: Vector2, color: Color) -> void:
	var popup := {"text": text, "pos": pos, "color": color, "t": 0.0}
	_popups.append(popup)
	var tween := create_tween()
	tween.tween_method(func(t: float) -> void:
		popup["t"] = t
		queue_redraw(), 0.0, 1.0, 0.9 * _speed)
	tween.tween_callback(func() -> void: _popups.erase(popup))


func _shoot(event: Dictionary) -> void:
	var shooter: Dictionary = _units[event["from"]]
	var target: Dictionary = _units[event["to"]]
	if shooter["air"]:  # Turns to face its target.
		shooter["heading"] = (_unit_pos(target) - _unit_pos(shooter)).angle() + PI / 2.0
	# The shooter pulses (and fires)...
	var kind: String = _report["units"][event["from"]].get("shot", "bullet")
	if _assault and kind != "spray":
		kind = "bullet"  # Storming is small arms: bullets, or a burst from those that spray.
	_sound(KIND_SOUNDS.get(kind, "shot_rifle"))
	await _animate(PULSE_TIME, func(t: float) -> void: shooter["scale"] = 1.0 + 0.3 * sin(t * PI))
	# ...its shot flies (between them as they are now - they may be running)...
	await _animate(PROJECTILE_TIMES.get(kind, BULLET_TIME), func(t: float) -> void:
		_bullet = {"from": _unit_pos(shooter), "to": _unit_pos(target), "t": t, "kind": kind})
	_bullet = {}
	# ...and the target flashes and loses HP.
	var hp_before: float = target["hp"]
	var hp_after := float(event["hp"])
	if event["damage"] > 0:
		_popup("-%d" % event["damage"], event["to"], Color(1.0, 0.35, 0.3))
		_sound("hit")
	else:
		_popup("no effect", event["to"], Color(0.8, 0.8, 0.8))
		_sound("ricochet")
	await _animate(HIT_TIME, func(t: float) -> void:
		target["flash"] = 1.0 - t
		target["hp"] = lerpf(hp_before, hp_after, t))
	match event["result"]:
		"dead":
			if _assault:
				_die(event["to"])  # Falls while the shooting goes on.
			else:
				await _die(event["to"])
		"broken":
			if _air_fight and target["air"]:
				target["breaking"] = 0.0  # Just carries on out of it (see _process()).
				return
			_popup("Breaks!", event["to"], Color(1.0, 0.85, 0.4))
			if _assault:
				_flee(event["to"])  # Runs for the door while the shooting goes on.
			else:
				await _flee(event["to"])


## Runs off the screen by the nearest edge.
func _flee(id: int) -> void:
	var v: Dictionary = _units[id]
	if _sally and id in _report["sallying"]:
		await _run_back_in(id)  # The garrison breaks back into its base.
		return
	if _assault and not id in _report.get("sheltering", []):
		await _flee_through_door(v)  # Parked armour outside just drives off.
		return
	# To the tile it actually ran to (see Combat.break_off_all()), keeping
	# its place in the formation, and fading as it gets there.
	var fled_to: Dictionary = _report.get("fled_to", {})
	var from_hex: Vector2i = _report["units"][id]["hex"]
	if fled_to.has(id) and fled_to[id] != from_hex:
		var run: Vector2 = _hex_center(fled_to[id]) - _hex_center(from_hex)
		if v["air"]:
			v["heading"] = run.angle() + PI / 2.0
		var start: Vector2 = v["offset"]
		_sound("flee")
		await _animate(FLEE_TIME, func(t: float) -> void:
			v["offset"] = start + run * t * t  # Speeds up as it goes.
			v["alpha"] = 1.0 - t * 0.7)
		v["alpha"] = 0.0
		return
	# Nowhere to run to (cut off, or stayed put): straight out through the
	# nearest edge of the screen.
	var pos := _unit_pos(v)
	var exits := [
		[pos.x, Vector2.LEFT],
		[size.x - pos.x, Vector2.RIGHT],
		[pos.y, Vector2.UP],
		[size.y - pos.y, Vector2.DOWN],
	]
	var nearest: Array = exits[0]  # Left - always, for armour parked by an assault.
	if not id in _report.get("sheltering", []):
		for exit: Array in exits:
			if exit[0] < nearest[0]:
				nearest = exit
	var dir: Vector2 = nearest[1]
	if v["air"]:
		v["heading"] = dir.angle() + PI / 2.0
	_sound("flee")
	var distance: float = nearest[0] + v["radius"] * 3.0 + 60.0  # Clear of the edge, label too.
	await _animate(FLEE_TIME, func(t: float) -> void:
		v["offset"] = dir * distance * t * t  # Speeds up as it goes.
		v["alpha"] = 1.0 - t * 0.5)
	v["alpha"] = 0.0


## In a sally, one of the garrison runs back into its base (broken, or once
## the fight's over), fading as it gets there.
func _run_back_in(id: int) -> void:
	if _running_in.get(id) is Tween and (_running_in[id] as Tween).is_valid():
		(_running_in[id] as Tween).kill()  # Stop coming out, if it still was.
	_running_in[id] = null
	var v: Dictionary = _units[id]
	var start: Vector2 = v["offset"]
	var home: Vector2 = _hex_center(_report["core"][0]) - v["base"]
	var alpha: float = v["alpha"]
	_sound("flee")
	await _animate(RUN_IN_TIME, func(t: float) -> void:
		var e := t * t * (3.0 - 2.0 * t)
		v["offset"] = start.lerp(home, e)
		v["alpha"] = alpha * (1.0 - maxf(t - 0.6, 0.0) / 0.4))
	v["alpha"] = 0.0


## In an assault, a broken unit runs for the doorway and out through it,
## fading as it goes.
func _flee_through_door(v: Dictionary) -> void:
	for id in _units:  # Stop running in, if it still was.
		if _units[id] == v and _running_in.has(id) and (_running_in[id] as Tween).is_valid():
			(_running_in[id] as Tween).kill()
	_sound("flee")
	var start: Vector2 = v["offset"]
	var pos := _unit_pos(v)
	var inside := _door - Vector2(v["radius"] * 1.5, 0)
	var outside := _door + Vector2(v["radius"] * 4.0, 0)
	var first := pos.distance_to(inside)
	var total := first + inside.distance_to(outside)
	await _animate(FLEE_TIME * 1.4, func(t: float) -> void:
		var d := total * t * (0.6 + 0.4 * t)  # Speeds up as it goes.
		var at := pos.lerp(inside, d / first) if d < first else inside.lerp(outside, (d - first) / maxf(total - first, 1.0))
		v["offset"] = start + at - pos
		v["alpha"] = 1.0 if d < first else 1.0 - (d - first) / maxf(total - first, 1.0))
	v["alpha"] = 0.0


## Turns red, swells and fades away - or, for an aircraft, spins down into
## the ground and burns (see _crash()).
func _die(id: int) -> void:
	var v: Dictionary = _units[id]
	v["dead"] = true
	if v["air"]:
		await _crash(id)
		return
	_popup("Destroyed", id, Color(1.0, 0.3, 0.25))
	# Armour blows up; people fall.
	var armour := int(_report["units"][id]["unit_type"]) == Unit.UnitType.ARMOUR
	_sound("explosion" if armour else "death")
	await _animate(DIE_TIME, func(t: float) -> void:
		v["scale"] = 1.0 + t * 0.6
		v["alpha"] = 1.0 - t)


## Shot down: spins and drops (speeding up) from the sky to its shadow on
## the ground, then burns there for the rest of the replay.
func _crash(id: int) -> void:
	var v: Dictionary = _units[id]
	v["moving"] = false  # Falls from wherever it's got to.
	_popup("Shot down!", id, Color(1.0, 0.3, 0.25))
	_sound("plane_fall")
	var fall: Vector2 = v["ground"] - v["base"]
	var start: Vector2 = v["offset"]
	var start_heading: float = v["heading"]
	await _animate(CRASH_TIME, func(t: float) -> void:
		v["offset"] = start + Vector2(fall.x * t, fall.y * t * t)
		v["heading"] = start_heading + t * t * PI * 2.5
		v["scale"] = 1.0 - 0.25 * t)
	v["burning"] = true
	_sound("plane_crash")
	set_process(true)


## Plays an effect (see GameAudio), a little different each time - unless
## the player is skipping the replay.
func _sound(sound_name: String) -> void:
	if not _skip:
		GameAudio.play_varied(sound_name)


func _popup(text: String, id: int, color: Color) -> void:
	var v: Dictionary = _units[id]
	var popup := {"text": text, "pos": _unit_pos(v) - Vector2(0, v["radius"] + 10), "color": color, "t": 0.0}
	_popups.append(popup)
	var tween := create_tween()
	tween.tween_method(func(t: float) -> void:
		popup["t"] = t
		queue_redraw(), 0.0, 1.0, 0.9 * _speed)
	tween.tween_callback(func() -> void: _popups.erase(popup))


## Runs `step` with t going 0 -> 1 over `seconds` (scaled by the speed),
## redrawing as it goes. Ends at once if the player skips.
func _animate(seconds: float, step: Callable) -> void:
	var tween := create_tween()
	tween.tween_method(func(t: float) -> void:
		step.call(t)
		queue_redraw(), 0.0, 1.0, seconds * _speed)
	while tween.is_valid() and tween.is_running() and not _skip:
		await get_tree().process_frame
	if tween.is_valid():
		tween.kill()
	step.call(1.0)
	queue_redraw()


func _wait(seconds: float) -> void:
	await _animate(seconds, func(_t: float) -> void: pass)


# --- Layout and drawing ----------------------------------------------------

## Fits the battle's hexes into the space between the title and buttons, and
## places each unit in its hex.
func _layout() -> void:
	if _assault and not _exterior:
		_layout_assault()
		return
	var hexes: Array = _shown_hexes()
	var bounds := Rect2(Hex.to_pixel(hexes[0], 1.0), Vector2.ZERO)
	if not shown_area.is_empty():
		bounds = run_bounds(shown_area)  # The same for every replay of the run.
	else:
		for h: Vector2i in hexes:
			for corner in Hex.corners(Hex.to_pixel(h, 1.0), 1.0):
				bounds = bounds.expand(corner)
		# Room for aircraft flying above their hexes.
		for id in _report["units"]:
			if _units[id]["air"]:
				bounds = bounds.expand(Hex.to_pixel(_report["units"][id]["hex"], 1.0) - Vector2(0, AIR_HEIGHT + 0.45))
	var area := Rect2(MARGIN_SIDE, MARGIN_TOP, size.x - MARGIN_SIDE * 2, size.y - MARGIN_TOP - MARGIN_BOTTOM)
	if area.size.x <= 0 or area.size.y <= 0 or bounds.size.x <= 0:
		return
	_hex_size = minf(area.size.x / bounds.size.x, area.size.y / bounds.size.y)
	_origin = area.get_center() - bounds.get_center() * _hex_size

	# Units in each hex, by colony then id, in a grid; aircraft in a row
	# above it.
	var by_hex := {}
	var air_by_hex := {}
	for id in _report["units"]:
		var h: Vector2i = _report["units"][id]["hex"]
		var group := air_by_hex if _units[id]["air"] else by_hex
		if not group.has(h):
			group[h] = []
		group[h].append(id)
	var by_side := func(a: int, b: int) -> bool:
		var fa: int = _report["units"][a]["faction"]
		var fb: int = _report["units"][b]["faction"]
		return fa < fb or (fa == fb and a < b)
	for h in air_by_hex:
		var ids: Array = air_by_hex[h]
		ids.sort_custom(by_side)
		var radius := minf(minf(_hex_size * 1.9 / (ids.size() * 3.3), _hex_size * 0.24), 48.0)
		var center := _hex_center(h)
		for i in ids.size():
			var v: Dictionary = _units[ids[i]]
			var x := (i - (ids.size() - 1) / 2.0) * radius * 3.3
			v["base"] = center + Vector2(x, -AIR_HEIGHT * _hex_size)
			v["ground"] = center + Vector2(x, _hex_size * 0.66)  # Below the ground units' labels.
			v["radius"] = radius
	for h in by_hex:
		var ids: Array = by_hex[h]
		ids.sort_custom(by_side)
		var cols := ceili(sqrt(ids.size()))
		var rows := ceili(float(ids.size()) / cols)
		# Rows get extra height for the name and HP under each unit.
		var cell := minf(_hex_size * 1.15 / cols, _hex_size * 1.2 / (rows * 1.35))
		var radius := minf(minf(cell * 0.28, _hex_size * 0.2), 44.0)
		var center := _hex_center(h)
		for i in ids.size():
			var col := i % cols
			var row := i / cols
			var v: Dictionary = _units[ids[i]]
			v["base"] = center + Vector2((col - (cols - 1) / 2.0) * cell, ((row - (rows - 1) / 2.0) * 1.35 - 0.15) * cell)
			v["radius"] = radius
	_aim_aircraft()
	queue_redraw()


## An assault's room fills the space between the title and the buttons:
## the defenders in a block on the left, the attackers on the right, by the
## door.
func _layout_assault() -> void:
	var area := Rect2(MARGIN_SIDE, MARGIN_TOP, size.x - MARGIN_SIDE * 2, size.y - MARGIN_TOP - MARGIN_BOTTOM)
	if area.size.x <= 0 or area.size.y <= 0:
		return
	var w := minf(area.size.x, area.size.y * 1.9)
	_room = Rect2(area.get_center() - Vector2(w, area.size.y) / 2.0, Vector2(w, area.size.y)).grow(-14)
	_door = Vector2(_room.end.x, _room.get_center().y)
	_hex_size = _room.size.y * 0.5
	# Armour sheltering inside, out of the fight: parked outside the room, to
	# its left, in a column.
	var parked: Array = _report.get("sheltering", [])
	for i in parked.size():
		var v: Dictionary = _units[parked[i]]
		v["radius"] = minf(_room.size.y * 0.07, 34.0)
		var x := maxf(_room.position.x - maxf(10.0, _room.size.y * 0.035) - v["radius"] * 1.9, v["radius"] * 1.3)
		v["base"] = Vector2(x, _room.get_center().y + (i - (parked.size() - 1) / 2.0) * v["radius"] * 3.6)
	var halves := [
		[_side_ids(int(_report["owner"])), Rect2(_room.position + Vector2(_room.size.x * 0.06, _room.size.y * 0.2),
			Vector2(_room.size.x * 0.4, _room.size.y * 0.7))],
		[_side_ids(int(_report["attacker"])), Rect2(_room.position + Vector2(_room.size.x * 0.54, _room.size.y * 0.2),
			Vector2(_room.size.x * 0.38, _room.size.y * 0.7))],
	]
	# Both sides the same size: whichever needs the smaller cells.
	var cell_size := INF
	for half: Array in halves:
		var ids: Array = half[0]
		var box: Rect2 = half[1]
		if not ids.is_empty():
			var c := maxi(1, ceili(sqrt(ids.size() * box.size.x / box.size.y)))
			cell_size = minf(cell_size, minf(box.size.x / c, box.size.y / (ceili(float(ids.size()) / c) * 1.2)))
	var radius := minf(cell_size * 0.28, 40.0)
	for half: Array in halves:
		var ids: Array = half[0]
		var box: Rect2 = half[1]
		if ids.is_empty():
			continue
		var cols := maxi(1, ceili(sqrt(ids.size() * box.size.x / box.size.y)))
		var rows := ceili(float(ids.size()) / cols)
		var cell := minf(box.size.x / cols, box.size.y / (rows * 1.2))
		for i in ids.size():
			var v: Dictionary = _units[ids[i]]
			var col := i % cols
			var row := i / cols
			v["base"] = box.get_center() + Vector2((col - (cols - 1) / 2.0) * cell, ((row - (rows - 1) / 2.0) * 1.2 - 0.1) * cell)
			v["radius"] = radius
	queue_redraw()


## The ids of `faction`'s units in the report, lowest first.
func _side_ids(faction: int) -> Array:
	var ids: Array = []
	for id in _report["units"]:
		if int(_report["units"][id]["faction"]) == faction and not id in _report.get("bystanders", []) \
				and not id in _report.get("sheltering", []):
			ids.append(id)
	ids.sort()
	return ids


## e.g. "Pink colony's FOB", for an assault.
func _structure_name() -> String:
	var what := Player.HUB_NAME if _report.get("hub", false) else Structure.get_display_name(int(_report["structure"]))
	return "%s's %s" % [Faction.get_display_name(int(_report["owner"])), what]


## Points each aircraft, to start with, at the middle of the enemy units.
func _aim_aircraft() -> void:
	for id in _units:
		var v: Dictionary = _units[id]
		if not v["air"] or v["dead"]:
			continue
		var faction: int = _report["units"][id]["faction"]
		var sum := Vector2.ZERO
		var count := 0
		for other in _units:
			if int(_report["units"][other]["faction"]) != faction:
				sum += _units[other]["base"]
				count += 1
		if count > 0 and sum / count != v["base"]:
			v["heading"] = (sum / count - v["base"]).angle() + PI / 2.0


func _hex_center(h: Vector2i) -> Vector2:
	return _origin + Hex.to_pixel(h, 1.0) * _hex_size


## The bounds (in hex sizes) of a run's tiles `hexes`, with room above each
## for aircraft - shared by every replay in the run (BattleView and
## StrikeView), so the tiles stay put as one replay follows another.
static func run_bounds(hexes: Array) -> Rect2:
	var bounds := Rect2(Hex.to_pixel(hexes[0], 1.0), Vector2.ZERO)
	for h: Vector2i in hexes:
		for corner in Hex.corners(Hex.to_pixel(h, 1.0), 1.0):
			bounds = bounds.expand(corner)
		bounds = bounds.expand(Hex.to_pixel(h, 1.0) - Vector2(0, AIR_HEIGHT + 0.6))
	return bounds


## Where tiles `hexes` are drawn, on this view (for zooming in from the map
## - see Hud.play_battle()).
func get_area_rect(hexes: Array) -> Rect2:
	return area_rect(hexes, _origin, _hex_size)


static func area_rect(hexes: Array, origin: Vector2, hex_size: float) -> Rect2:
	var rect := Rect2(origin + Hex.to_pixel(hexes[0], 1.0) * hex_size, Vector2.ZERO)
	for h: Vector2i in hexes:
		for corner in Hex.corners(Hex.to_pixel(h, 1.0), 1.0):
			rect = rect.expand(origin + corner * hex_size)
	return rect


func _unit_pos(v: Dictionary) -> Vector2:
	return v["base"] + v["offset"]


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.05, 0.03, 0.03, 0.88))
	if _assault and not _exterior:
		_draw_room()
	# Surrounding hexes first, then the core (where enemies met) outlined on top.
	for in_core in ([] if _assault and not _exterior else [false, true]):
		for h: Vector2i in _shown_hexes():
			if (h in _report["core"]) != in_core:
				continue
			var tile: HexTile = _area[h]["tile"] if _area.has(h) else (_map.get_tile(h) if _map else null)
			var color := Terrain.get_color(tile.terrain) if tile else Color(0.82, 0.42, 0.2)
			if _rubble and h == _bombing["core"][0]:
				color = Terrain.get_color(Terrain.Type.RUBBLE)
			var corners := Hex.corners(_hex_center(h), _hex_size * 0.97)
			draw_colored_polygon(corners, color if in_core else color.darkened(0.15))
			var outline := corners.duplicate()
			outline.append(corners[0])
			if in_core:
				draw_polyline(outline, Color(1.0, 0.8, 0.35), 4.0, true)
			else:
				draw_polyline(outline, color.darkened(0.45), 3.0, true)
	if not _area.is_empty() and not (_assault and not _exterior):
		var shown := {}
		for h in _shown_hexes():
			if _area.has(h):
				shown[h] = _area[h]
		# The structure stormed or sallied out of is drawn below.
		# Once bombed flat, the tile is drawn as the map has it now (rubble).
		ReplayMap.draw_area(self, _map, shown, _origin, _hex_size, [_bombing["core"][0]] if _rubble else [],
			not (_exterior or _sally))
	if _base_health >= 0.0 and not _rubble:
		StrikeView.draw_health_bar(self, _hex_center(_bombing["core"][0]), _hex_size, _base_health, float(_bombing["max"]))

	if _exterior or _sally:  # The structure being stormed (or sallied out of), on its tile.
		_draw_structure(_hex_center(_report["core"][0]), _hex_size, Faction.get_color(int(_report["owner"])))
	# Aircraft shadows on the ground.
	for id in _units:
		var v: Dictionary = _units[id]
		if v["air"] and not v["burning"] and v["alpha"] > 0.0 and v.get("moving", false):
			_draw_ellipse(v["ground"] + v["offset"], Vector2(v["radius"] * 1.3, v["radius"] * 0.4), Color(0, 0, 0, 0.3 * v["alpha"]))
		elif v["air"] and not v["burning"] and v["alpha"] > 0.0 and v["offset"] == Vector2.ZERO:
			_draw_ellipse(v["ground"], Vector2(v["radius"] * 1.3, v["radius"] * 0.4), Color(0, 0, 0, 0.3))
	# Ground units and wrecks first, then bombs and blasts, then aircraft in
	# the air over them.
	for airborne in [false, true]:
		for id in _units:
			var v: Dictionary = _units[id]
			if (v["air"] and not v["burning"]) == airborne:
				_draw_unit(id, v)
		if not airborne:
			for bomb in _bombs:
				StrikeView.draw_bomb(self, bomb, _hex_size)
			for blast in _blasts:
				StrikeView.draw_blast(self, blast, _hex_size)

	if not _bullet.is_empty():
		_draw_shot(_bullet["from"], _bullet["to"], _bullet["t"], _bullet.get("kind", "bullet"))

	var font := ThemeDB.fallback_font
	for popup in _popups:
		var t: float = popup["t"]
		var c: Color = popup["color"]
		_draw_centered(font, popup["text"], popup["pos"] - Vector2(0, 30 * t), 22, _with_alpha(c, 1.0 - t * t))
	if not _banner.is_empty():
		_draw_banner()


## The hub, FOB or depot the battle is about (the report's "hub" and
## "structure"), centred on `c`, `s` across, in `colour`.
func _draw_structure(c: Vector2, s: float, colour: Color) -> void:
	if _report.get("hub", false):
		HubView.draw_shape(self, c, s, colour)
	elif int(_report["structure"]) == Structure.Type.FOB:
		FobBuildable.draw_shape(self, c, s, colour, true)
	else:
		SupplyDepotBuildable.draw_shape(self, c, s, colour, true)


## Inside the FOB or depot being stormed: floor, walls, the doorway on the
## right, and the owner's emblem on the far wall.
func _draw_room() -> void:
	var fob: bool = int(_report["structure"]) == Structure.Type.FOB or _report.get("hub", false)
	var floor_colour := Color(0.36, 0.38, 0.42) if fob else Color(0.45, 0.34, 0.22)
	draw_rect(_room, floor_colour)
	if fob:  # Deck plates.
		var step := _room.size.y / 6.0
		var x := _room.position.x + step
		while x < _room.end.x:
			draw_line(Vector2(x, _room.position.y), Vector2(x, _room.end.y), floor_colour.darkened(0.25), 1.0)
			x += step
		var y := _room.position.y + step
		while y < _room.end.y:
			draw_line(Vector2(_room.position.x, y), Vector2(_room.end.x, y), floor_colour.darkened(0.25), 1.0)
			y += step
	else:  # Planks, and crates in the corners.
		var y := _room.position.y
		var plank := _room.size.y / 10.0
		while y < _room.end.y:
			draw_line(Vector2(_room.position.x, y), Vector2(_room.end.x, y), floor_colour.darkened(0.3), 2.0)
			y += plank
		var crate := _room.size.y * 0.12
		for at: Vector2 in [Vector2(_room.position.x + 8, _room.end.y - crate - 8),
				Vector2(_room.position.x + crate + 12, _room.end.y - crate - 8)]:
			var r := Rect2(at, Vector2(crate, crate))
			draw_rect(r, Color(0.78, 0.6, 0.32))
			draw_rect(r, Color(0.3, 0.22, 0.1), false, 2.0)
			draw_line(r.position, r.end, Color(0.5, 0.38, 0.2), 2.0)
	# Walls, with the doorway in the right-hand one.
	var wall := Color(0.82, 0.8, 0.76) if fob else Color(0.62, 0.56, 0.46)
	var thick := maxf(10.0, _room.size.y * 0.035)
	var gap := _room.size.y * 0.13
	draw_rect(Rect2(_room.position - Vector2(thick, thick), Vector2(_room.size.x + thick * 2, thick)), wall)
	draw_rect(Rect2(Vector2(_room.position.x - thick, _room.end.y), Vector2(_room.size.x + thick * 2, thick)), wall)
	draw_rect(Rect2(_room.position - Vector2(thick, 0), Vector2(thick, _room.size.y)), wall)
	draw_rect(Rect2(Vector2(_room.end.x, _room.position.y), Vector2(thick, _door.y - gap - _room.position.y)), wall)
	draw_rect(Rect2(Vector2(_room.end.x, _door.y + gap), Vector2(thick, _room.end.y - _door.y - gap)), wall)
	# The owner's emblem on the far wall: the structure itself, small - and
	# once it's captured, a flag going up over it in the new owner's colour.
	var won: bool = not _banner.is_empty() and _banner.get("won", false)
	var owner := int(_report["attacker"]) if won else int(_report["owner"])
	var s := _room.size.y * 0.1
	var emblem := Vector2(_room.get_center().x, _room.position.y + s * 0.7)
	_draw_structure(emblem, s, Faction.get_color(owner))
	if won:
		var t: float = _banner["t"]
		var pole := emblem + Vector2(s * 0.8, s * 0.3)
		var top := pole - Vector2(0, s * 1.2)
		draw_line(pole, top, Color(0.85, 0.85, 0.85), 3.0)
		var flag_top := top.lerp(pole, (1.0 - t) * 0.6)
		var wave := sin(Time.get_ticks_msec() / 120.0) * s * 0.06
		draw_colored_polygon(PackedVector2Array([flag_top, flag_top + Vector2(s * 0.8, wave + s * 0.12),
			flag_top + Vector2(0, s * 0.42)]), Faction.get_color(owner))
	_draw_door(fob, thick, gap)
	if not _banner.is_empty() and _banner.get("flash", 0.0) > 0.0:  # The door blown in.
		var f: float = _banner["flash"]
		draw_circle(_door, gap * (1.5 + (1.0 - f)), Color(1.0, 0.85, 0.5, 0.7 * f))


## The door in the right-hand wall (`thick` deep, the doorway 2 `gap`
## high): shut - a riveted blast door with hazard stripes for an FOB, a
## plank door for a depot - or, once blown (_door_blown), its two halves
## flung into the room, spinning, ending up on the floor.
func _draw_door(fob: bool, thick: float, gap: float) -> void:
	var colour := Color(0.5, 0.53, 0.58) if fob else Color(0.55, 0.38, 0.2)
	var edge := colour.darkened(0.55)
	var half := Vector2(thick * 1.3, gap)  # Each half: the full depth, half the height.
	for k in 2:
		var side := -1.0 if k == 0 else 1.0
		var home := Vector2(_room.end.x + thick / 2.0, _door.y + side * gap / 2.0)
		var pos := home
		var angle := 0.0
		if _door_blown >= 0.0:
			var t := _door_blown
			var fly := 1.0 - (1.0 - t) * (1.0 - t)
			pos = home + Vector2(-_room.size.x * (0.1 + 0.04 * k), side * gap * 0.9) * fly
			angle = side * (1.3 + 0.4 * k) * fly
		draw_set_transform(pos, angle)
		var r := Rect2(-half / 2.0, half)
		draw_rect(r, colour)
		draw_rect(r, edge, false, 2.0)
		if fob:
			# Hazard stripes along the meeting edge, and rivets.
			var stripe_y := r.end.y - half.y * 0.18 if k == 0 else r.position.y
			draw_rect(Rect2(Vector2(r.position.x, stripe_y), Vector2(half.x, half.y * 0.18)), Color(0.95, 0.75, 0.15))
			for j in 3:
				var x := r.position.x + half.x * (0.2 + 0.3 * j)
				draw_line(Vector2(x, stripe_y), Vector2(x + half.x * 0.15, stripe_y + half.y * 0.18), Color(0.1, 0.1, 0.1), 3.0)
			for corner: Vector2 in [Vector2(0.2, 0.15), Vector2(0.8, 0.15), Vector2(0.2, 0.8), Vector2(0.8, 0.8)]:
				var at := r.position + half * corner
				if absf(at.y - stripe_y - half.y * 0.09) > half.y * 0.12:
					draw_circle(at, maxf(2.0, half.x * 0.08), edge)
		else:
			for j in range(1, 4):  # Planks.
				var x := r.position.x + half.x * j / 4.0
				draw_line(Vector2(x, r.position.y), Vector2(x, r.end.y), edge, 1.5)
	draw_set_transform(Vector2.ZERO)


## "Captured!" or "Held!" over the middle of the room, growing in.
func _draw_banner() -> void:
	if _banner["text"] == "":
		return
	var t: float = _banner["t"]
	var font_size := int(lerpf(30.0, 64.0, minf(t * 2.0, 1.0)))
	var c: Color = _banner["color"]
	var at := _room.get_center() - Vector2(0, _room.size.y * 0.05)
	_draw_centered(ThemeDB.fallback_font, _banner["text"], at + Vector2(3, 3), font_size, Color(0, 0, 0, 0.7))
	_draw_centered(ThemeDB.fallback_font, _banner["text"], at, font_size, c.lightened(0.2))


## One unit: its icon (an aircraft's outline; a crashed one charred and on
## fire), with its HP bar and name underneath.
func _draw_unit(id: int, v: Dictionary) -> void:
	if v["alpha"] <= 0.0:
		return
	var font := ThemeDB.fallback_font
	var info: Dictionary = _report["units"][id]
	var pos := _unit_pos(v)
	var r: float = v["radius"] * v["scale"]
	var a: float = v["alpha"]
	var body: Color = info["color"]
	if v["burning"]:
		body = Color(0.18, 0.16, 0.15)
	elif v["dead"]:
		body = Color(0.9, 0.2, 0.15)
	body = body.lerp(Color.WHITE, v["flash"])
	var faction := Faction.get_color(info["faction"])
	if v["air"]:
		UnitIcons.draw_aircraft(self, info.get("silhouette", ""), pos, r, faction, body, v["heading"], a)
		if v["burning"]:
			_draw_fire(pos, v["radius"])
			return  # Just the wreck: no HP or name.
	else:
		UnitIcons.draw_icon(self, info["unit_type"], pos, r, faction, body, info["short"], a)
		if v["dead"]:
			var d := r * 0.6
			draw_line(pos + Vector2(-d, -d), pos + Vector2(d, d), Color(0.1, 0, 0, a), 4.0)
			draw_line(pos + Vector2(-d, d), pos + Vector2(d, -d), Color(0.1, 0, 0, a), 4.0)
	# Unbreakable (a defender in an assault): a small shield by its head.
	if _assault and id in _report.get("unbreakable", []) and not v["dead"]:
		var sh := pos + Vector2(r * 0.85, -r * 0.85)
		var k := maxf(r * 0.38, 7.0)
		var shield := PackedVector2Array([sh + Vector2(-k, -k), sh + Vector2(k, -k), sh + Vector2(k, 0),
			sh + Vector2(0, k * 1.2), sh + Vector2(-k, 0)])
		draw_colored_polygon(shield, Color(0.95, 0.8, 0.3, a))
		shield.append(shield[0])
		draw_polyline(shield, Color(0.3, 0.2, 0.05, a), 1.5)
	# HP bar and name underneath.
	var bar := Rect2(pos + Vector2(-r, r * (1.6 if v["air"] else 1.35)), Vector2(r * 2.0, maxf(4.0, r * 0.18)))
	draw_rect(bar, Color(0, 0, 0, 0.85 * a))
	var fraction := clampf(v["hp"] / float(info["max_hp"]), 0.0, 1.0)
	var fill := Color(0.4, 0.9, 0.35) if v["hp"] >= info["max_hp"] / 2.0 else Color(0.95, 0.3, 0.25)
	draw_rect(Rect2(bar.position, Vector2(bar.size.x * fraction, bar.size.y)), _with_alpha(fill, a))
	var text_size := clampi(roundi(r * 0.4), 9, 16)
	var unit_name: String = info["name"]
	if r < 20.0:  # Small: "Tank Destroyer 2" -> "TD 2", so neighbours' labels don't collide.
		unit_name = "%s %s" % [info["short"], unit_name.get_slice(" ", unit_name.get_slice_count(" ") - 1)]
	_draw_centered(font, unit_name, Vector2(pos.x, bar.end.y + text_size * 0.9), text_size, Color(1, 1, 1, a))
	_draw_centered(font, ("HP %d/%d" if r >= 20.0 else "%d/%d") % [maxi(roundi(v["hp"]), 0), info["max_hp"]],
		Vector2(pos.x, bar.end.y + text_size * 2.1), text_size, Color(1, 1, 1, 0.75 * a))


## Flames licking up from a wreck at `pos` (about `r` across), with smoke
## rising off them. Flickers with the clock (see _process()).
## A shot `t` (0..1) of the way from `from` to `to`, drawn by `kind` (Unit.shot):
##   "bullet"  - one round with a short tail.
##   "spray"   - a machine-gun burst: a string of small tracers, a little
##               scattered either side of the line.
##   "shell"   - one big, heavy round with a thick glowing trail.
##   "missile" - a slim missile on a slight curve, nose first, with a
##               flame at the back and a trail of smoke puffs.
func _draw_shot(from: Vector2, to: Vector2, t: float, kind: String) -> void:
	var dir := (to - from).normalized()
	var side := Vector2(-dir.y, dir.x)
	match kind:
		"spray":
			const ROUNDS := 6
			const GAP := 0.09  # Of the way, between rounds.
			var span := 1.0 + GAP * (ROUNDS - 1)  # The last round lands at t = 1.
			for k in ROUNDS:
				var rt := t * span - GAP * k
				if rt < 0.0 or rt > 1.0:
					continue
				var jitter := side * (5.0 if k % 2 == 0 else -5.0) * sin(rt * PI)
				var p := from.lerp(to, rt) + jitter
				draw_line(p - dir * 16.0, p, Color(1.0, 0.85, 0.4, 0.6), 2.5)
				draw_circle(p, 3.5, Color(1.0, 0.95, 0.65))
		"shell":
			var p := from.lerp(to, t)
			var tail := from.lerp(to, maxf(t - 0.35, 0.0))
			draw_line(tail, p, Color(1.0, 0.55, 0.2, 0.45), 9.0)
			draw_line(tail.lerp(p, 0.5), p, Color(1.0, 0.8, 0.4, 0.7), 5.0)
			draw_circle(p, 10.0, Color(0.95, 0.45, 0.15))
			draw_circle(p, 6.0, Color(1.0, 0.85, 0.5))
		"missile":
			var bend := minf((to - from).length() * 0.15, 40.0)  # How far the curve bows out.
			var at := func(s: float) -> Vector2: return from.lerp(to, s) + side * bend * sin(s * PI)
			var p: Vector2 = at.call(t)
			var heading: Vector2 = (at.call(minf(t + 0.02, 1.0)) - at.call(maxf(t - 0.02, 0.0))).normalized()
			# Smoke puffs behind it, older ones bigger and fainter.
			for k in range(1, 13):
				var st := t - 0.03 * k
				if st < 0.0:
					break
				draw_circle(at.call(st), 3.0 + k * 0.6, Color(0.85, 0.85, 0.85, 0.55 - k * 0.04))
			draw_circle(p - heading * 12.0, 5.0, Color(1.0, 0.6, 0.2, 0.9))  # Flame.
			draw_line(p - heading * 11.0, p + heading * 11.0, Color(0.9, 0.92, 0.95), 6.0)  # Body.
			draw_circle(p + heading * 11.0, 3.0, Color(1.0, 0.35, 0.3))  # Nose.
		_:
			var p := from.lerp(to, t)
			var tail := from.lerp(to, maxf(t - 0.25, 0.0))
			draw_line(tail, p, Color(1.0, 0.9, 0.5, 0.6), 3.0)
			draw_circle(p, 6.0, Color(1.0, 0.95, 0.6))


func _draw_fire(pos: Vector2, r: float) -> void:
	var now := Time.get_ticks_msec() / 1000.0
	draw_circle(pos + Vector2(0, r * 0.3), r * 1.1, Color(1.0, 0.4, 0.1, 0.18))  # Glow.
	for i in 5:  # Smoke drifts up and fades.
		var t := fmod(now * 0.45 + i * 0.2, 1.0)
		var at := pos + Vector2(sin(now + i * 1.7) * r * 0.35 + r * 0.4 * t, -r * (0.6 + 3.0 * t))
		draw_circle(at, r * (0.35 + 0.7 * t), Color(0.22, 0.2, 0.2, 0.5 * (1.0 - t)))
	for i in 7:  # Flames, flickering.
		var flicker := 0.75 + 0.25 * sin(now * 13.0 + i * 2.1)
		var x := (i - 3.0) / 3.0 * r * 0.95
		var h := r * (0.9 + 0.5 * sin(now * 7.0 + i * 1.3)) * flicker * (1.2 - absf(x) / r * 0.5)
		var base := pos + Vector2(x, r * 0.45)
		draw_colored_polygon(PackedVector2Array([base + Vector2(-r * 0.3, 0), base + Vector2(0, -h - r * 0.4),
			base + Vector2(r * 0.3, 0)]), Color(1.0, 0.42, 0.08, 0.9))
		draw_colored_polygon(PackedVector2Array([base + Vector2(-r * 0.16, 0), base + Vector2(0, -h * 0.6 - r * 0.2),
			base + Vector2(r * 0.16, 0)]), Color(1.0, 0.85, 0.3, 0.95))


func _draw_ellipse(c: Vector2, radii: Vector2, color: Color) -> void:
	var points := PackedVector2Array()
	for i in 20:
		var a := TAU * i / 20.0
		points.append(c + Vector2(cos(a) * radii.x, sin(a) * radii.y))
	draw_colored_polygon(points, color)


func _draw_centered(font: Font, text: String, center: Vector2, font_size: int, color: Color) -> void:
	var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var baseline := (font.get_ascent(font_size) - font.get_descent(font_size)) / 2.0
	draw_string(font, center + Vector2(-width / 2.0, baseline), text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)


func _with_alpha(c: Color, a: float) -> Color:
	return Color(c.r, c.g, c.b, c.a * a)


func _hexes_text() -> String:
	var parts: PackedStringArray = []
	for h: Vector2i in _report["core"]:
		parts.append("(%d, %d)" % [h.x, h.y])
	return ", ".join(parts)


## The row of badges under the title: one per colony in the battle, in
## firing order (highest initiative first; allies side by side, joined by
## "&", sharing their side's initiative), each with a big initiative icon
## and number in the colony's colour, its name and unit count - and which
## fires first (or that it's a tie, settled at random).
func _make_sides_row() -> HBoxContainer:
	var counts := {}
	for id in _report["units"]:
		if id in _report.get("bystanders", []) or id in _report.get("sheltering", []):
			continue  # Watching an assault, not in it.
		var f: int = _report["units"][id]["faction"]
		counts[f] = counts.get(f, 0) + 1
	var initiative: Dictionary = _report.get("initiative", {})
	var sides: Dictionary = _report.get("sides", {})  # Allies are one side (see Combat._team_sides()).
	var side_of := func(f: int) -> int: return int(sides.get(f, f))
	var factions := counts.keys()
	factions.sort()
	# Highest initiative first, each side's colonies together.
	factions.sort_custom(func(a: int, b: int) -> bool:
		if initiative.get(a, 0) != initiative.get(b, 0):
			return initiative.get(a, 0) > initiative.get(b, 0)
		if side_of.call(a) != side_of.call(b):
			return side_of.call(a) < side_of.call(b)
		return a < b)
	var other := -1  # The first colony on another side from the first's.
	for i in factions.size():
		if side_of.call(factions[i]) != side_of.call(factions[0]):
			other = i
			break
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 16)
	row.set_anchors_preset(Control.PRESET_TOP_WIDE)
	row.offset_top = 54
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tie: bool = other > 0 and initiative.get(factions[0], 0) == initiative.get(factions[other], 0)
	for i in factions.size():
		if i > 0:
			var vs := Label.new()
			vs.text = "vs" if side_of.call(factions[i]) != side_of.call(factions[i - 1]) else "&"
			vs.add_theme_font_size_override("font_size", 22)
			vs.modulate = Color(1, 1, 1, 0.6)
			row.add_child(vs)
		var f: int = factions[i]
		var note := ""
		if i == 0 and other > 0:
			var opening := int(_report.get("opening", 1))
			if tie:
				note = "Tie - random order"
			elif opening > 1:
				note = "Fires first - %d turns in a row" % opening
			else:
				note = "Fires first"
		if _assault and f == int(_report["owner"]):
			note = (note + " - " if note != "" else "") + "Unbreakable: fights to the last"
		row.add_child(_make_side_badge(f, counts[f], initiative.get(f, 0), note))
	return row


## One colony's badge for _make_sides_row().
func _make_side_badge(faction: int, unit_count: int, initiative: int, note: String) -> PanelContainer:
	var color := Faction.get_color(faction)
	var badge := PanelContainer.new()
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := UiStyle.box_style(Color(0.12, 0.08, 0.08, 0.95), color, 3, 10)
	style.content_margin_left = 12
	style.content_margin_right = 16
	style.content_margin_top = 6
	style.content_margin_bottom = 6
	badge.add_theme_stylebox_override("panel", style)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	badge.add_child(row)
	var icon := TopBarIcon.new(TopBarIcon.Kind.INITIATIVE)
	icon.custom_minimum_size = Vector2(INITIATIVE_ICON_SIZE, INITIATIVE_ICON_SIZE)
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(icon)
	var number := Label.new()
	number.text = str(initiative)
	number.add_theme_font_size_override("font_size", 44)
	number.add_theme_color_override("font_color", color)
	row.add_child(number)
	var lines := VBoxContainer.new()
	lines.alignment = BoxContainer.ALIGNMENT_CENTER
	lines.add_theme_constant_override("separation", 0)
	row.add_child(lines)
	var name_label := Label.new()
	name_label.text = Faction.get_display_name(faction)
	name_label.add_theme_font_size_override("font_size", 18)
	lines.add_child(name_label)
	var detail := Label.new()
	detail.text = "Initiative - %d unit%s%s" % [unit_count, "" if unit_count == 1 else "s", ("
" + note) if note != "" else ""]
	detail.add_theme_font_size_override("font_size", 13)
	detail.modulate = Color(1, 1, 1, 0.7)
	lines.add_child(detail)
	return badge


func _make_button(text: String, on_pressed: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(150, 36)
	b.pressed.connect(on_pressed)
	return b

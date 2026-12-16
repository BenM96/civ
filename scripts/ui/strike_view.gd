class_name StrikeView
extends Control
## Replays a hit on a hub, FOB or Supply Depot (see StructureStrikes) on a
## screen of its own, like a battle (BattleView): the structure's tile and
## every tile around it, blown up, with everyone standing there.
##   - Demolition: the Infantry who did it run up to the structure, lay
##     dynamite against it, run back to where they stood, and it goes up.
##   - Bombing: the Bombers fly slowly across, one behind another, each
##     dropping a stick of bombs on it as it passes over.
##   - Capture (a belt or extractor): the Infantry, already on it, lower
##     the owner's flag on it and raise their own, and it turns their colour.
##     Captures close together play as one, every flag changing at once.
## Then the structure's health bar drops, or it's flattened to rubble.
## Everyone else on those tiles stands by and watches. Every unit that hit
## it this turn is in the same replay - and belts and extractors one colony
## blew up close together are one replay too (in a siege or not - see
## StructureStrikes.merge_demolitions()): each unit runs to its own, and
## they all go up at once.
##
## Everything comes from the report, so this only draws - the damage is
## already done by the time it plays.

## Emitted when the replay ends. `skip_rest` is true if the player asked to
## skip every remaining replay this turn.
signal finished(skip_rest: bool)

const RUN_TIME := 0.9
const PLANT_TIME := 0.6
const FUSE_TIME := 1.1
const BLAST_TIME := 1.2
## How long a flag takes to come down, or go up, in a capture.
const FLAG_TIME := 0.8
## How long the Bombers take to cross the screen.
const FLY_TIME := 4.8
## A bomb's fall, in seconds.
const BOMB_FALL := 0.55
## Bombs each Bomber drops.
const BOMBS_EACH := 3
## How far above its hex's centre an aircraft flies, in hex sizes.
const AIR_HEIGHT := 1.05
const MARGIN_TOP := 120.0
const MARGIN_BOTTOM := 90.0
const MARGIN_SIDE := 40.0

var _report: Dictionary
var _map: HexMap
## Unit id -> {"base": Vector2 (where it stands, or flies at the start),
## "offset": Vector2, "alpha", "radius", "air": bool, "heading": radians}.
var _units := {}
var _hex_size := 1.0
var _origin := Vector2.ZERO
## The structure's health as shown (animated), and whether it's rubble yet.
var _health := 0.0
var _rubble := false
## Shakes everything while it blows up.
var _shake := Vector2.ZERO
## Dynamite laid: [{"pos": Vector2, "lit": bool}].
var _charges: Array[Dictionary] = []
## Flags in a capture: [{"pos": Vector2 (the pole's foot), "height": 0..1, "color"}].
var _flags: Array[Dictionary] = []
## Explosions going off: [{"pos", "t" (0..1), "size" (in hex sizes)}].
var _blasts: Array[Dictionary] = []
## Bombs falling: [{"pos": Vector2}].
var _bombs: Array[Dictionary] = []
## Floating text: [{"text", "pos", "color", "t"}].
var _popups: Array[Dictionary] = []
var _skip := false
var _skip_rest := false
var _footer: Label
## Part of a run of replays in one place (see Hud.play_battle(),
## BattleView.shown_area): the run's tiles, and what stands on those the
## report doesn't cover. Empty for a replay on its own.
var shown_area: Array = []
var extra_tiles: Dictionary = {}
## What's drawn on the tiles: the report's "area", plus extra_tiles.
var _tiles := {}


func setup(report: Dictionary, map: HexMap) -> void:
	_report = report
	_map = map
	_health = float(report["health_before"])
	_tiles = _area().duplicate()
	var core: Vector2i = report["core"][0]
	for h in extra_tiles:
		# (The struck hub, FOB or depot is drawn by _draw_structure().)
		if not _tiles.has(h) and (h != core or not _area().is_empty()):
			_tiles[h] = extra_tiles[h]
	# A hub, FOB or depot hit on its own: the tiles round it as they were
	# (its extractors, belts...), so they're drawn too.
	var around: Dictionary = report.get("around", {})
	for h in around:
		if not _tiles.has(h) and h != core:
			_tiles[h] = around[h]
	for id in report["units"]:
		var u: Dictionary = report["units"][id]
		_units[id] = {"base": Vector2.ZERO, "offset": Vector2.ZERO, "alpha": 1.0, "radius": 20.0, "hp": float(u["hp"]),
			"air": int(u["unit_type"]) == Unit.UnitType.AIR, "heading": PI / 2.0}


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP  # Nothing reaches the map.
	var title := Label.new()
	var h: Vector2i = _report["core"][0]
	var what := StructureStrikes.owned_name(_report)
	var several: int = _report["core"].size()  # Blown up at once (see StructureStrikes.merge_demolitions()).
	var deed := "Capture of" if _is_capture() else "Bombing run on" if _is_bombing() else "Demolition of"
	title.text = "%s %s at (%d, %d)" % [deed, what, h.x, h.y]
	if several > 1:
		title.text = "%s %d of %s's belts and extractors" % [deed, several,
			Faction.get_display_name(_report["owner"])]
	var siege := _siege()
	if not siege.is_empty():
		var at: Vector2i = siege["hex"]
		title.text = "Siege of %s's %s at (%d, %d)" % [Faction.get_display_name(siege["owner"]),
			StructureStrikes.name_of(siege), at.x, at.y]
	title.add_theme_font_size_override("font_size", 28)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.set_anchors_preset(Control.PRESET_TOP_WIDE)
	title.offset_top = 12
	add_child(title)
	var sub := Label.new()
	var count: int = _report["actors"].size()
	sub.text = "%s - %d %s" % [Faction.get_display_name(_report["attacker"]), count,
		("Bomber" if count == 1 else "Bombers") if _is_bombing() else ("unit" if count == 1 else "units")]
	if not siege.is_empty():
		if several > 1:
			sub.text += " blowing up %d belts and extractors round it first" % several
		else:
			sub.text += " blowing up the %s at (%d, %d) first" % [StructureStrikes.name_of(_report).to_lower(), h.x, h.y]
	sub.add_theme_font_size_override("font_size", 18)
	sub.add_theme_color_override("font_color", Faction.get_color(_report["attacker"]))
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.set_anchors_preset(Control.PRESET_TOP_WIDE)
	sub.offset_top = 54
	add_child(sub)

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


## Fizzing fuses flicker, so keep redrawing while any are lit.
func _process(_delta: float) -> void:
	if not _charges.is_empty() or not _flags.is_empty():  # (Flags flutter.)
		queue_redraw()


func _enter_tree() -> void:
	GameAudio.duck(true)


func _exit_tree() -> void:
	GameAudio.duck(false)


func _input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key and key.pressed and not key.echo and key.keycode == KEY_SPACE:
		_skip = true
		_skip_rest = true
		get_viewport().set_input_as_handled()


func _is_bombing() -> bool:
	return _report["kind"] == "bomb"


func _is_capture() -> bool:
	return _report["kind"] == "capture"


## The besieged hub, FOB or depot a belt was blown up next to, or {} (see
## StructureStrikes.snapshot_line()).
func _siege() -> Dictionary:
	return _report.get("siege", {})


## The tiles as they were, belts and all, or {} (see StructureStrikes).
func _area() -> Dictionary:
	return _report.get("area", {})


## The tiles drawn: the report's - or, in a run of replays, the run's.
func _hexes() -> Array:
	return shown_area if not shown_area.is_empty() else _report["hexes"]


## Where tiles `hexes` are drawn, on this view (see BattleView.get_area_rect()).
func get_area_rect(hexes: Array) -> Rect2:
	return BattleView.area_rect(hexes, _origin, _hex_size)


## Plays the whole replay, then emits `finished`.
func play() -> void:
	await get_tree().process_frame  # So callers can always await `finished`.
	await _wait(0.4)
	if _is_capture():
		await _capture()
	elif _is_bombing():
		await _bombing_run()
	else:
		await _demolition()
	if not _is_capture():
		await _blow_up()
	if not _skip:
		_footer.text = _report["message"]
		await _wait(1.6)
	finished.emit(_skip_rest)


# --- Animation steps -------------------------------------------------------

## The Infantry run up, lay their charges, run back to where they stood and
## the fuses burn down.
func _demolition() -> void:
	var plants := _spots_at_targets()
	var actors: Array = _report["actors"].filter(func(id: int) -> bool: return plants.has(id))
	_sound("flee")
	await _animate(RUN_TIME, func(t: float) -> void:
		for id in actors:
			_units[id]["offset"] = (plants[id][0] as Vector2) * _ease(t))
	_sound("plant")
	await _animate(PLANT_TIME, func(t: float) -> void:
		for id in actors:
			_units[id]["offset"] = (plants[id][0] as Vector2) * (1.0 + 0.06 * sin(t * PI * 3.0)))
	for id in actors:
		_charges.append({"pos": plants[id][1], "lit": true})
	_sound("fuse")
	await _animate(RUN_TIME, func(t: float) -> void:
		for id in actors:
			_units[id]["offset"] = (plants[id][0] as Vector2) * (1.0 - _ease(t)))
	await _wait(FUSE_TIME - RUN_TIME * 0.5)


## Where each unit that struck goes, beside its own target (several at once
## - see StructureStrikes.merge_demolitions()): unit id -> [offset from where
## it stands to its spot, the point on the target in front of it].
func _spots_at_targets() -> Dictionary:
	var spots := {}
	var targets: Dictionary = _report.get("targets", {_report["core"][0]: _report["actors"]})
	for target: Vector2i in targets:
		var c := _hex_center(target)
		var crew: Array = targets[target]
		for i in crew.size():
			var v: Dictionary = _units[crew[i]]
			var away: Vector2 = v["base"] - c
			var dir := away.normalized() if away.length() > 1.0 else Vector2.from_angle(PI * (0.2 + 0.6 * i / maxf(crew.size(), 1.0)))
			# Round the structure, side by side if they came from the same way.
			dir = dir.rotated((i - (crew.size() - 1) / 2.0) * 0.5)
			spots[crew[i]] = [c + dir * _hex_size * 0.55 - v["base"], c + dir * _hex_size * 0.36]
	return spots


## A capture: the units are on the tiles they spent the last turns
## capturing, so they stay where they stand, lower the owner's flag on each
## and raise their own (bobbing as they work) - the belts and extractors
## turn their colour as the flags go up. One that isn't on its tile runs
## up first and back after.
func _capture() -> void:
	var spots := _spots_at_targets()
	var actors: Array = _report["actors"].filter(func(id: int) -> bool: return spots.has(id))
	var on_target := {}  # Unit id -> true for those already on their tile.
	var targets: Dictionary = _report.get("targets", {_report["core"][0]: _report["actors"]})
	for target: Vector2i in targets:
		for id in targets[target]:
			if _report["units"].has(id) and _report["units"][id]["hex"] == target:
				on_target[id] = true
	var runners: Array = actors.filter(func(id: int) -> bool: return not on_target.has(id))
	var owner := Faction.get_color(_report["owner"])
	var ours := Faction.get_color(_report["attacker"])
	for h: Vector2i in _report["core"]:
		_flags.append({"pos": _hex_center(h) + Vector2(0, _hex_size * 0.3), "height": 1.0, "color": owner})
	queue_redraw()
	if not runners.is_empty():
		_sound("flee")
		await _animate(RUN_TIME, func(t: float) -> void:
			for id in runners:
				_units[id]["offset"] = (spots[id][0] as Vector2) * _ease(t))
	var bob := func(t: float) -> void:  # Hauling on the rope.
		for id in actors:
			var at: Vector2 = Vector2.ZERO if on_target.has(id) else spots[id][0]
			_units[id]["offset"] = at + Vector2(0, -absf(sin(t * PI * 3.0)) * _hex_size * 0.04)
	await _animate(FLAG_TIME, func(t: float) -> void:
		bob.call(t)
		for flag in _flags:
			flag["height"] = 1.0 - _ease(t))
	for flag in _flags:
		flag["color"] = ours
	_sound("plant")
	await _animate(FLAG_TIME, func(t: float) -> void:
		bob.call(t)
		for flag in _flags:
			flag["height"] = _ease(t))
	var after: Dictionary = _report.get("area_after", {})
	for h in after:
		_tiles[h] = after[h]  # Ours now: their colour on the map.
	for h: Vector2i in _report["core"]:
		_popup("Captured!", _hex_center(h) + Vector2(0, -_hex_size * 0.75), ours.lightened(0.3))
	if not runners.is_empty():
		await _animate(RUN_TIME, func(t: float) -> void:
			for id in runners:
				_units[id]["offset"] = (spots[id][0] as Vector2) * (1.0 - _ease(t)))
	await _wait(0.8)


## A flag on a pole planted at `flag["pos"]` (its foot), raised `height`
## (0..1) of the way up, in `color`.
func _draw_flag(flag: Dictionary) -> void:
	var s := _hex_size
	var foot: Vector2 = flag["pos"] + _shake
	var top := foot + Vector2(0, -s * 0.75)
	draw_line(foot, top, Color(0.85, 0.85, 0.8), maxf(s * 0.025, 2.0))
	draw_circle(top, maxf(s * 0.025, 2.5), Color(0.95, 0.8, 0.3))
	var cloth_h := s * 0.2
	var y: float = lerpf(foot.y - cloth_h - s * 0.04, top.y + s * 0.02, flag["height"])
	var x := foot.x + s * 0.015
	var wave := sin(Time.get_ticks_msec() / 160.0) * s * 0.02
	var cloth := PackedVector2Array([Vector2(x, y), Vector2(x + s * 0.32, y + wave), Vector2(x + s * 0.3, y + cloth_h + wave),
		Vector2(x, y + cloth_h)])
	draw_colored_polygon(cloth, flag["color"])
	draw_polyline(cloth + PackedVector2Array([cloth[0]]), Color(flag["color"]).darkened(0.5), 1.5, true)


## The Bombers cross the screen slowly, left to right, one behind another,
## each dropping BOMBS_EACH bombs as it passes over.
func _bombing_run() -> void:
	var c := _structure_center()
	var actors: Array = _report["actors"]
	# Across the tiles shown, fading in and out at either side.
	var left := c.x - _hex_size * 3.0
	var right := c.x + _hex_size * 3.0
	var fade := _hex_size * 0.8
	var gap := _hex_size * 0.9
	var y := c.y - AIR_HEIGHT * _hex_size
	var drops: Array[Dictionary] = []  # {"t", "from": Vector2, "to": Vector2, "fell": bool}
	var span := right + gap * (actors.size() - 1) - left
	for i in actors.size():
		var v: Dictionary = _units[actors[i]]
		v["base"] = Vector2(left - gap * i, y + (i % 2) * _hex_size * 0.25)
		v["heading"] = PI / 2.0  # Nose right.
		for k in BOMBS_EACH:
			var x := c.x + (k - (BOMBS_EACH - 1) / 2.0) * _hex_size * 0.3
			var t_over: float = (x - v["base"].x) / span  # When it's over that spot.
			drops.append({"t": t_over, "from": Vector2(x, v["base"].y + _hex_size * 0.1),
				"to": c + Vector2((k - 1) * _hex_size * 0.18, _hex_size * 0.1), "fell": false, "id": actors[i]})
	_sound("bomber_drone")
	var fall_share := BOMB_FALL / FLY_TIME
	await _animate(FLY_TIME, func(t: float) -> void:
		for id in actors:
			var v: Dictionary = _units[id]
			v["offset"] = Vector2(span * t, 0)
			var x: float = v["base"].x + span * t
			v["alpha"] = clampf((x - left) / fade, 0.0, 1.0) * clampf((right - x) / fade, 0.0, 1.0)
		_bombs.clear()
		for drop in drops:
			var since: float = t - drop["t"]
			if since < 0.0:
				continue
			var f := since / fall_share
			if f < 1.0:
				_bombs.append({"pos": (drop["from"] as Vector2).lerp(drop["to"], f * f)})
				if f < 0.05 and not drop.get("whistled", false):
					drop["whistled"] = true
					_sound("bomb_whistle")
			elif not drop["fell"]:
				drop["fell"] = true
				_small_blast(drop["to"]))
	_bombs.clear()
	for id in actors:
		_units[id]["alpha"] = 0.0  # Gone off the far side.


## The big bang: the structure loses its health (or is flattened).
func _blow_up() -> void:
	var c := _structure_center()
	_charges.clear()
	var destroyed: bool = _report["destroyed"]
	_sound("big_blast")
	var before := float(_report["health_before"])
	var after := float(_report["health_after"])
	var lost := int(before - after)
	# Every target goes up at once (more than one - see
	# StructureStrikes.merge_demolitions()).
	var blasts: Array[Dictionary] = []
	for h: Vector2i in _report["core"]:
		var at := _hex_center(h)
		var blast := {"pos": at, "t": 0.0, "size": 1.6 if destroyed else 1.0}
		_blasts.append(blast)
		blasts.append(blast)
		_popup("-%d" % lost if not destroyed else "Destroyed!", at + Vector2(0, -_hex_size * 0.7), Color(1.0, 0.35, 0.3))
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	await _animate(BLAST_TIME, func(t: float) -> void:
		for blast in blasts:
			blast["t"] = t
		var strength := (1.0 - t) * _hex_size * 0.06
		_shake = Vector2(rng.randf_range(-1, 1), rng.randf_range(-1, 1)) * strength
		_health = lerpf(before, after, minf(t * 2.0, 1.0))
		if destroyed and t > 0.35:
			_rubble = true)
	for blast in blasts:
		_blasts.erase(blast)
	_shake = Vector2.ZERO
	await _bomb_hits()
	if not destroyed:
		_popup("%d/%d health%s" % [int(after), int(_report["max"]), " - storm it!" if after <= 0 else ""],
			c + Vector2(0, _hex_size * 0.55), Color(1.0, 0.85, 0.4))


## The units the bombs hurt: their health bars drop, and the dead fade away
## (see CarpetBombMission._bomb_units()).
func _bomb_hits() -> void:
	var hits: Array = _report.get("hits", [])
	if hits.is_empty():
		return
	var start := {}  # id -> HP shown now
	var end := {}  # id -> HP after every bomb
	var dying: Array = []
	for hit: Dictionary in hits:
		var id: int = hit["id"]
		if not start.has(id):
			start[id] = float(_units[id]["hp"])
		end[id] = float(hit["hp"])
		if hit["died"] and not id in dying:
			dying.append(id)
	_sound("death" if not dying.is_empty() else "hit")
	await _animate(0.6, func(t: float) -> void:
		for id in start:
			_units[id]["hp"] = lerpf(start[id], end[id], t))
	if dying.is_empty():
		await _wait(0.4)
		return
	await _animate(0.8, func(t: float) -> void:
		for id in dying:
			_units[id]["alpha"] = 1.0 - t)


## A bomb landing: a quick flash and puff (no damage shown yet).
func _small_blast(pos: Vector2) -> void:
	_sound("explosion")
	var blast := {"pos": pos, "t": 0.0, "size": 0.45}
	_blasts.append(blast)
	var tween := create_tween()
	tween.tween_method(func(t: float) -> void:
		blast["t"] = t
		queue_redraw(), 0.0, 1.0, 0.6)
	tween.tween_callback(func() -> void: _blasts.erase(blast))


func _ease(t: float) -> float:
	return t * t * (3.0 - 2.0 * t)


func _sound(sound_name: String) -> void:
	if not _skip:
		GameAudio.play_varied(sound_name)


func _popup(text: String, pos: Vector2, color: Color) -> void:
	var popup := {"text": text, "pos": pos, "color": color, "t": 0.0}
	_popups.append(popup)
	var tween := create_tween()
	tween.tween_method(func(t: float) -> void:
		popup["t"] = t
		queue_redraw(), 0.0, 1.0, 1.4)
	tween.tween_callback(func() -> void: _popups.erase(popup))


## Runs `step` with t going 0 -> 1 over `seconds`, redrawing as it goes.
## Ends at once if the player skips.
func _animate(seconds: float, step: Callable) -> void:
	var tween := create_tween()
	tween.tween_method(func(t: float) -> void:
		step.call(t)
		queue_redraw(), 0.0, 1.0, seconds)
	while tween.is_valid() and tween.is_running() and not _skip:
		await get_tree().process_frame
	if tween.is_valid():
		tween.kill()
	step.call(1.0)
	queue_redraw()


func _wait(seconds: float) -> void:
	await _animate(seconds, func(_t: float) -> void: pass)


# --- Layout and drawing ----------------------------------------------------

## Fits the tiles between the title and the buttons, and stands each unit in
## its hex (round the edge of the structure's own tile, if it's on it).
func _layout() -> void:
	var hexes: Array = _hexes()
	var bounds := Rect2(Hex.to_pixel(hexes[0], 1.0), Vector2.ZERO)
	for h: Vector2i in hexes:
		for corner in Hex.corners(Hex.to_pixel(h, 1.0), 1.0):
			bounds = bounds.expand(corner)
	bounds = bounds.expand(Hex.to_pixel(hexes[0], 1.0) - Vector2(0, AIR_HEIGHT + 0.6))
	# In a run of replays the tiles sit just where the battles' do.
	var top := MARGIN_TOP
	if not shown_area.is_empty():
		bounds = BattleView.run_bounds(shown_area)
		top = BattleView.MARGIN_TOP
	var area := Rect2(MARGIN_SIDE, top, size.x - MARGIN_SIDE * 2, size.y - top - MARGIN_BOTTOM)
	if area.size.x <= 0 or area.size.y <= 0 or bounds.size.x <= 0:
		return
	_hex_size = minf(area.size.x / bounds.size.x, area.size.y / bounds.size.y)
	_origin = area.get_center() - bounds.get_center() * _hex_size
	var cores: Array = _report["core"]
	var by_hex := {}
	var flying: Array = []
	for id in _report["units"]:
		if _units[id]["air"]:
			flying.append(id)
			continue
		var h: Vector2i = _report["units"][id]["hex"]
		if not by_hex.has(h):
			by_hex[h] = []
		by_hex[h].append(id)
	for h: Vector2i in by_hex:
		var ids: Array = by_hex[h]
		ids.sort()
		var center := _hex_center(h)
		if h in cores:  # On the structure's own tile: along its front edge.
			var radius := minf(_hex_size * 0.12, 30.0)
			for i in ids.size():
				var v: Dictionary = _units[ids[i]]
				v["base"] = center + Vector2((i - (ids.size() - 1) / 2.0) * radius * 2.6, _hex_size * 0.62)
				v["radius"] = radius
			continue
		var cols := ceili(sqrt(ids.size()))
		var rows := ceili(float(ids.size()) / cols)
		var cell := minf(_hex_size * 1.15 / cols, _hex_size * 1.2 / (rows * 1.35))
		var radius := minf(minf(cell * 0.28, _hex_size * 0.2), 40.0)
		for i in ids.size():
			var v: Dictionary = _units[ids[i]]
			v["base"] = center + Vector2((i % cols - (cols - 1) / 2.0) * cell, ((i / cols - (rows - 1) / 2.0) * 1.35 - 0.15) * cell)
			v["radius"] = radius
	# Aircraft not in the bombing run (standing by overhead) circle above
	# their tiles; the Bombers are placed by _bombing_run().
	for id in flying:
		var v: Dictionary = _units[id]
		v["radius"] = minf(_hex_size * 0.2, 40.0)
		if not id in _report["actors"]:
			v["base"] = _hex_center(_report["units"][id]["hex"]) - Vector2(0, AIR_HEIGHT * _hex_size)
	queue_redraw()


func _hex_center(h: Vector2i) -> Vector2:
	return _origin + Hex.to_pixel(h, 1.0) * _hex_size


func _structure_center() -> Vector2:
	return _hex_center(_report["core"][0])


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.05, 0.03, 0.03, 0.88))
	var cores: Array = _report["core"]
	for in_core in [false, true]:
		for h: Vector2i in _hexes():
			if (h in cores) != in_core:
				continue
			var tile: HexTile = _tiles[h]["tile"] if _tiles.has(h) else (_map.get_tile(h) if _map else null)
			var color := Terrain.get_color(tile.terrain) if tile else Color(0.82, 0.42, 0.2)
			if in_core and _rubble:
				color = Terrain.get_color(Terrain.Type.RUBBLE)
			var corners := Hex.corners(_hex_center(h) + _shake, _hex_size * 0.97)
			draw_colored_polygon(corners, color if in_core else color.darkened(0.15))
			var outline := corners.duplicate()
			outline.append(corners[0])
			draw_polyline(outline, Color(1.0, 0.8, 0.35) if in_core else color.darkened(0.45), 4.0 if in_core else 3.0, true)
	if not _tiles.is_empty():
		ReplayMap.draw_area(self, _map, _tiles, _origin + _shake, _hex_size, cores if _rubble else [])
		var siege := _siege()
		if not siege.is_empty():
			_draw_health_bar(_hex_center(siege["hex"]) + _shake, float(siege["health"]), float(siege["max"]))
	_draw_structure()
	for charge in _charges:
		_draw_charge(charge["pos"])
	for flag in _flags:
		_draw_flag(flag)
	for id in _units:
		if not _units[id]["air"]:
			_draw_unit(id, _units[id])
	for bomb in _bombs:
		draw_bomb(self, bomb["pos"], _hex_size)
	for blast in _blasts:
		draw_blast(self, blast, _hex_size)
	for id in _units:
		if _units[id]["air"]:
			_draw_unit(id, _units[id])
	var font := ThemeDB.fallback_font
	for popup in _popups:
		var t: float = popup["t"]
		var c: Color = popup["color"]
		_draw_centered(font, popup["text"], popup["pos"] - Vector2(0, 30 * t), 24, Color(c, 1.0 - t * t))


## The structure on its tile (or rubble), with its health bar.
func _draw_structure() -> void:
	var c := _structure_center() + _shake
	var s := _hex_size
	if not _area().is_empty():
		return  # A belt or extractor, drawn with the tiles (rubble too, as the map draws it); one blast flattens it, so no health bar.
	if _rubble:
		var rng := RandomNumberGenerator.new()
		rng.seed = 3
		for i in 14:
			var at := c + Vector2(rng.randf_range(-0.45, 0.45), rng.randf_range(-0.1, 0.35)) * s
			var r := rng.randf_range(0.05, 0.11) * s
			var rock := PackedVector2Array()
			for k in 6:
				rock.append(at + Vector2.from_angle(TAU * k / 6.0 + rng.randf()) * r * rng.randf_range(0.7, 1.1))
			draw_colored_polygon(rock, Color(0.35, 0.32, 0.3).lightened(rng.randf_range(0.0, 0.25)))
		return
	var colour := Faction.get_color(_report["owner"])
	if _report["hub"]:
		HubView.draw_shape(self, c, s, colour)
	elif int(_report["structure"]) == Structure.Type.FOB:
		FobBuildable.draw_shape(self, c, s, colour, true)
	else:
		SupplyDepotBuildable.draw_shape(self, c, s, colour, true)
	_draw_health_bar(c, _health, float(_report["max"]))


## A health bar under a structure centred at `c`, one notch a point.
func _draw_health_bar(c: Vector2, health: float, max_health: float) -> void:
	draw_health_bar(self, c, _hex_size, health, max_health)


## A hub's, FOB's or depot's health bar under it (centred at `c`, a hex `s`
## across) on `canvas`, one notch a point. Also used by BattleView.
static func draw_health_bar(canvas: CanvasItem, c: Vector2, s: float, health: float, max_health: float) -> void:
	var bar := Rect2(c + Vector2(-0.5, 0.5) * s, Vector2(1.0, 0.1) * s)
	canvas.draw_rect(bar.grow(2.0), Color(0.05, 0.05, 0.05))
	var share := clampf(health / max_health, 0.0, 1.0)
	var fill := Color(0.35, 0.85, 0.35) if share > 0.6 else (Color(1.0, 0.75, 0.2) if share > 0.3 else Color(1.0, 0.3, 0.25))
	canvas.draw_rect(Rect2(bar.position, Vector2(bar.size.x * share, bar.size.y)), fill)
	for i in range(1, int(max_health)):
		var x := bar.position.x + bar.size.x * i / max_health
		canvas.draw_line(Vector2(x, bar.position.y), Vector2(x, bar.end.y), Color(0, 0, 0, 0.6), 1.0)


## A falling bomb at `p` on `canvas` (sized for hexes `hex_size` across).
static func draw_bomb(canvas: CanvasItem, p: Vector2, hex_size: float) -> void:
	var k := maxf(hex_size * 0.035, 4.0)
	canvas.draw_colored_polygon(PackedVector2Array([p + Vector2(-0.8, -1.8) * k, p + Vector2(0.8, -1.8) * k,
		p + Vector2(1.0, 0.8) * k, p + Vector2(0, 2.0) * k, p + Vector2(-1.0, 0.8) * k]), Color(0.15, 0.15, 0.15))
	canvas.draw_line(p + Vector2(-1.1, -1.8) * k, p + Vector2(1.1, -1.8) * k, Color(0.15, 0.15, 0.15), 2.0)  # Fins.


## A bundle of dynamite, its fuse fizzing.
func _draw_charge(pos: Vector2) -> void:
	var w := _hex_size * 0.06
	for k in 3:
		var stick := Rect2(pos + Vector2((k - 1) * w * 1.1 - w / 2.0, -w * 1.6), Vector2(w, w * 3.2))
		draw_rect(stick, Color(0.8, 0.12, 0.1))
		draw_rect(stick, Color(0.3, 0.05, 0.05), false, 1.0)
	draw_rect(Rect2(pos + Vector2(-w * 1.7, -w * 0.3), Vector2(w * 3.4, w * 0.6)), Color(0.2, 0.15, 0.1))
	var now := Time.get_ticks_msec() / 1000.0
	var spark := pos + Vector2(w * 0.8, -w * 2.4)
	draw_line(pos + Vector2(0, -w * 1.6), spark, Color(0.25, 0.2, 0.15), 2.0)
	for i in 4:
		var a := now * 20.0 + i * 1.7
		draw_line(spark, spark + Vector2.from_angle(a) * w * (0.8 + 0.6 * sin(now * 31.0 + i)), Color(1.0, 0.85, 0.3), 2.0)


## An explosion `t` (0..1) of the way through: a flash, a fireball and smoke
## billowing out.
## An explosion on `canvas`: {"pos", "t" (0..1, how far it's gone), "size" (in
## hexes `hex_size` across)}. Also used by BattleView.
static func draw_blast(canvas: CanvasItem, blast: Dictionary, hex_size: float) -> void:
	var t: float = blast["t"]
	var pos: Vector2 = blast["pos"]
	var r: float = blast["size"] * hex_size
	canvas.draw_circle(pos, r * (0.2 + 0.9 * t), Color(0.25, 0.22, 0.2, 0.55 * (1.0 - t)))  # Smoke.
	for i in 8:
		var a := TAU * i / 8.0 + 0.4
		canvas.draw_circle(pos + Vector2.from_angle(a) * r * 0.55 * t, r * 0.22 * (1.0 - t * 0.5), Color(0.3, 0.27, 0.25, 0.5 * (1.0 - t)))
	if t < 0.6:
		var f := t / 0.6
		canvas.draw_circle(pos, r * (0.15 + 0.5 * f), Color(1.0, 0.45, 0.1, 0.9 * (1.0 - f)))  # Fireball.
		canvas.draw_circle(pos, r * (0.1 + 0.3 * f), Color(1.0, 0.85, 0.35, 1.0 - f))
	if t < 0.15:
		canvas.draw_circle(pos, r * 1.2, Color(1, 1, 0.9, 0.5 * (1.0 - t / 0.15)))  # Flash.
		for i in 10:  # Debris.
			var a := TAU * i / 10.0
			canvas.draw_line(pos + Vector2.from_angle(a) * r * 0.3, pos + Vector2.from_angle(a) * r * 0.9, Color(0.3, 0.25, 0.2), 3.0)


func _draw_unit(id: int, v: Dictionary) -> void:
	if v["alpha"] <= 0.0:
		return
	var info: Dictionary = _report["units"][id]
	var pos: Vector2 = v["base"] + v["offset"] + (_shake if not v["air"] else Vector2.ZERO)
	var r: float = v["radius"]
	var faction := Faction.get_color(info["faction"])
	if v["air"]:
		_draw_ellipse(Vector2(pos.x, _structure_center().y + _hex_size * 0.66), Vector2(r * 1.3, r * 0.4), Color(0, 0, 0, 0.25))
		UnitIcons.draw_aircraft(self, info.get("silhouette", ""), pos, r, faction, info["color"], v["heading"], v["alpha"])
	else:
		UnitIcons.draw_icon(self, info["unit_type"], pos, r, faction, info["color"], info["short"], v["alpha"])
	var text_size := clampi(roundi(r * 0.4), 9, 16)
	var unit_name: String = info["name"]
	if r < 20.0:
		unit_name = "%s %s" % [info["short"], unit_name.get_slice(" ", unit_name.get_slice_count(" ") - 1)]
	if v["air"]:
		_draw_centered(ThemeDB.fallback_font, unit_name, pos + Vector2(0, r * 1.35 + text_size), text_size, Color(1, 1, 1, v["alpha"]))
		return
	# Ground units: an HP bar (as in BattleView - it drops if bombs hit them),
	# then the name.
	var a: float = v["alpha"]
	var bar := Rect2(pos + Vector2(-r, r * 1.35), Vector2(r * 2.0, maxf(4.0, r * 0.18)))
	draw_rect(bar, Color(0, 0, 0, 0.85 * a))
	var fraction := clampf(v["hp"] / float(info["max_hp"]), 0.0, 1.0)
	var fill := Color(0.4, 0.9, 0.35) if v["hp"] >= info["max_hp"] / 2.0 else Color(0.95, 0.3, 0.25)
	draw_rect(Rect2(bar.position, Vector2(bar.size.x * fraction, bar.size.y)), Color(fill, a))
	_draw_centered(ThemeDB.fallback_font, unit_name, Vector2(pos.x, bar.end.y + text_size * 0.9), text_size, Color(1, 1, 1, a))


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


func _make_button(text: String, on_pressed: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(150, 36)
	b.pressed.connect(on_pressed)
	return b

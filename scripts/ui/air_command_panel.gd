class_name AirCommandPanel
extends CentralHubPanel
## The air force (see AirUnit): every aircraft, in three places to drag them
## between - Intercept, Standby and Refitting (an "air_duty" order, via
## hud.air_duty_requested; see UnitDuties.set_air_duty()).
##
## Aircraft live in the Hangar and never go to Mission Briefing. On
## Intercept they stand by to go after enemy aircraft in our territory (see
## InterceptMission); on Standby they wait for orders. Either way they can
## fly a Sortie (Carpet Bomb for a Bomber - its button says Bomb): its button, then a tile on the
## map (hud.mission_requested). After every flight an aircraft refits, then
## goes back to Intercept or Standby, whichever it was on. Dragging one to
## Refitting sends it to refit now (repairing it fully). New aircraft start
## on Intercept, Bombers on Standby - Bombers can't intercept.
##
## While dragging, the places it can go light up green and the rest get a
## red cross; the card says what dropping it would do, or why it can't.

## Width of an aircraft's tile.
const TILE_WIDTH := 185.0
const ZONES := [AirUnit.INTERCEPT, AirUnit.STANDBY, UnitDuties.REFIT]
const ZONE_NAMES := {AirUnit.INTERCEPT: "Intercept", AirUnit.STANDBY: "Standby", UnitDuties.REFIT: "Refitting"}
const ZONE_TIPS := {
	AirUnit.INTERCEPT: "Stand by in the Hangar to go after enemy aircraft that come onto our structures or onto or next to our hub - one more of ours than there are of theirs; the rest stay in reserve. Bombers can't intercept.",
	AirUnit.STANDBY: "Wait in the Hangar for a Sortie (or a Bomb run).",
	UnitDuties.REFIT: "Refitting in the Hangar after a flight, which repairs them fully. Drag an aircraft here to refit it now. When done they go back to Intercept or Standby, whichever they were on.",
}

## Zone -> its box, for lighting up while dragging.
var _zones: Dictionary = {}


func _init(p_hud: Hud) -> void:
	super(p_hud)
	title = "Air Command"
	button_text = "Air Command"
	tooltip = "Your aircraft: drag them between Intercept, Standby and Refitting, and send them on sorties."
	shortcut = KEY_C
	on_right = true  # Right side, full height.
	panel_width = 2 * TILE_WIDTH + CARD_GAP + 34  # Room for 2 tiles a row.
	## A fighter-bomber's top-down outline (as drawn on the map).
	icon_svg = """<svg xmlns="http://www.w3.org/2000/svg" width="32" height="32">
<path d="M16.8 3.8L17.4 7.2L20.6 8.8L20.6 9.5L17.6 9.8L17.9 14.2L28.1 25L28.1 26.7L18.3 26.7L18 30.1L14 30.1L13.7 26.7L3.9 26.7L3.9 25L14.1 14.2L14.4 9.8L11.4 9.5L11.4 8.8L14.6 7.2L15.2 3.8z" fill="#9fb4d6" stroke="#e6eef9" stroke-width="1.3" stroke-linejoin="round"/>
</svg>"""


## Aircraft ready to fly: the ones not refitting.
func get_count() -> int:
	return _aircraft().filter(func(u: Unit) -> bool: return u.refit_turns_left <= 0).size() if player else 0


func get_count_text(count: int) -> String:
	return "%d aircraft ready (not refitting)" % count


## No Regroup or RTB buttons here (the Central Hub has those).
func fill_header(_header: HBoxContainer) -> void:
	pass


func fill() -> void:
	_zones.clear()
	var hangar := player.get_room(HangarRoom.ID)
	if hangar == null or not player.is_room_open(hangar):
		add_note("Build a Hangar to train aircraft (Research: %s)." % player.get_room_lock_text(hangar) if hangar else "Build a Hangar to train aircraft.")
		return
	var note := UiStyle.note("Drag aircraft between the boxes. Sortie (Bomb for a Bomber), then click a tile.")
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.custom_minimum_size.x = panel_width - 16
	add(note)
	var by_zone := {}
	for zone in ZONES:
		by_zone[zone] = []
	for u in _aircraft():
		by_zone[UnitDuties.REFIT if u.refit_turns_left > 0 else _duty_of(u)].append(u)
	for zone: String in ZONES:
		add(_make_zone(zone, by_zone[zone]))


## Our aircraft, in id order.
func _aircraft() -> Array[Unit]:
	var result: Array[Unit] = []
	for u in player.units:
		if u.flies:
			result.append(u)
	return result


func _duty_of(u: Unit) -> String:
	return u.air_duty if u.air_duty in [AirUnit.INTERCEPT, AirUnit.STANDBY] else AirUnit.STANDBY


## One of the three places: a full-width box with its heading and a small
## tile per aircraft, wrapping onto more rows. Takes drops.
func _make_zone(zone: String, units: Array) -> PanelContainer:
	var box := PanelContainer.new()
	box.custom_minimum_size = Vector2(panel_width - 16, 56)
	box.add_theme_stylebox_override("panel", UiStyle.box_style(ROOM_COLOR, ROOM_BORDER, 1, 6))
	box.tooltip_text = ZONE_TIPS[zone]
	box.set_drag_forwarding(Callable(), _air_can_drop.bind(zone), _air_drop.bind(zone))
	_zones[zone] = box
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE  # Drops land on the box.
	column.add_theme_constant_override("separation", CARD_GAP)
	box.add_child(column)
	column.add_child(UiStyle.heading(ZONE_NAMES[zone] + ("  (%d)" % units.size() if not units.is_empty() else "")))
	var tiles := HFlowContainer.new()
	tiles.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tiles.add_theme_constant_override("h_separation", CARD_GAP)
	tiles.add_theme_constant_override("v_separation", CARD_GAP)
	column.add_child(tiles)
	for u: Unit in units:
		tiles.add_child(_make_aircraft_card(u, zone))
	if units.is_empty():
		column.add_child(UiStyle.note("Empty"))
	return box


## An aircraft's small tile: its type and its Sortie (Bomb) button when it's free to
## fly - or how long it has left refitting, Cancel for a flight it hasn't set
## out on, or Show while it's out. Drags to another place.
func _make_aircraft_card(u: Unit, zone: String) -> PanelContainer:
	var card := _card(u.body_color)
	card.custom_minimum_size.x = TILE_WIDTH
	card.tooltip_text = "%s\n%s\nDrag to Intercept, Standby or Refitting." % [u.unit_name, _air_status(u)]
	card.mouse_default_cursor_shape = Control.CURSOR_DRAG
	card.set_drag_forwarding(_air_drag.bind(u, card), _air_can_drop.bind(zone), _air_drop.bind(zone))
	var column: VBoxContainer = card.get_child(0)
	var lines := HBoxContainer.new()  # One row: its type, then its button.
	lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lines.add_theme_constant_override("separation", 6)
	column.add_child(lines)
	var name_label := Label.new()
	name_label.text = u.unit_name
	name_label.clip_text = true
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lines.add_child(name_label)
	var kind := "carpet_bomb" if u.can_take("carpet_bomb") else "sortie"
	if _sortie_refusal(u) == "":
		var sortie := UiStyle.make_button("Bomb" if kind == "carpet_bomb" else "Sortie", func() -> void: hud.mission_requested.emit(u, kind, 1))
		sortie.tooltip_text = MissionRegistry.target_hint(player, kind).capitalize() + ": click this, then the tile on the map." \
			+ (" It comes off Intercept for the flight, and goes back on after refitting." if zone == AirUnit.INTERCEPT else "")
		lines.add_child(sortie)
	elif u.refit_turns_left > 0:
		var left := _small_text("%d turn%s" % [u.refit_turns_left, "" if u.refit_turns_left == 1 else "s"])
		left.autowrap_mode = TextServer.AUTOWRAP_OFF
		left.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		lines.add_child(left)
	elif u.state == Unit.State.DEPLOYING:
		var cancel := UiStyle.make_button("Cancel", func() -> void: hud.cancel_mission_requested.emit(u))
		cancel.tooltip_text = "Call off the flight; it stays on %s." % ZONE_NAMES[_duty_of(u)]
		lines.add_child(cancel)
	elif not u.is_in_hub():
		var show := UiStyle.make_button("Show", func() -> void: hud.focus_requested.emit(u))
		show.tooltip_text = "Out flying: centre the camera on it"
		lines.add_child(show)
	return card


## Why `u` can't be sent on a sortie now, or "".
func _sortie_refusal(u: Unit) -> String:
	if u.refit_turns_left > 0:
		return "refitting"
	if u.hex != player.hex:
		return "out"
	if u.state == Unit.State.IN_HUB:
		return ""
	if u.mission is InterceptMission and u.can_cancel_mission():
		return ""  # On intercept standby: comes off it for the flight.
	return "busy"


## What `u` is doing, for its card.
func _air_status(u: Unit) -> String:
	if u.refit_turns_left > 0:
		return "Refitting - %d turn(s) left, then %s" % [u.refit_turns_left, ZONE_NAMES[_duty_of(u)]]
	if u.mission is InterceptMission and u.hex == player.hex:
		return "On intercept standby" if u.state == Unit.State.ON_MISSION else "Goes on intercept standby at the end of the turn"
	if u.mission and u.state == Unit.State.DEPLOYING:
		return u.mission.get_deploying_text()
	if u.mission and u.hex != player.hex:
		return u.mission.get_progress_text()
	if u.state == Unit.State.RETURNING:
		return "Flying home"
	return "Ready to fly" if u.air_duty != AirUnit.INTERCEPT or not u.can_take("intercept") else "Ready"


## Starts dragging `u`'s card: a small copy of it, with a line saying what
## dropping it would do; lights up the places it could go.
func _air_drag(_at: Vector2, u: Unit, card: Control) -> Variant:
	var preview := _card(u.body_color)
	var lines: VBoxContainer = preview.get_child(0)
	var label := Label.new()
	label.text = u.display_name
	lines.add_child(label)
	_drag_hint = Label.new()
	_drag_hint.add_theme_font_size_override("font_size", 13)
	_drag_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_drag_hint.custom_minimum_size.x = 240
	_drag_hint.text = "Drop on Intercept, Standby or Refitting"
	_drag_hint.modulate = Color(1, 1, 1, 0.7)
	lines.add_child(_drag_hint)
	preview.modulate = Color(1, 1, 1, 0.92)
	card.set_drag_preview(preview)
	for zone: String in _zones:
		var box: PanelContainer = _zones[zone]
		if _zone_of(u) == zone:
			continue
		if player.duties.get_air_duty_refusal(u, zone) == "":
			var style: StyleBoxFlat = (box.get_theme_stylebox("panel") as StyleBoxFlat).duplicate()
			style.border_color = CAN_DROP_COLOR
			style.set_border_width_all(3)
			style.bg_color = style.bg_color.lerp(CAN_DROP_COLOR, 0.12)
			box.add_theme_stylebox_override("panel", style)
		else:
			var cross := TextureRect.new()
			cross.texture = UiStyle.svg_texture(CROSS_SVG)
			cross.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
			cross.mouse_filter = Control.MOUSE_FILTER_IGNORE
			box.add_child(cross)
	return {"air_unit": u.id}


func _zone_of(u: Unit) -> String:
	return UnitDuties.REFIT if u.refit_turns_left > 0 else _duty_of(u)


func _dragged_aircraft(data: Variant) -> Unit:
	if data is Dictionary and data.has("air_unit") and player:
		return player.get_unit(int(data["air_unit"]))
	return null


func _air_can_drop(_at: Vector2, data: Variant, zone: String) -> bool:
	var u := _dragged_aircraft(data)
	if u == null:
		return false
	if _zone_of(u) == zone:
		_set_drag_hint("Already here", false)
		return false
	var reason := player.duties.get_air_duty_refusal(u, zone)
	if reason != "":
		_set_drag_hint("Can't: %s" % reason, false)
		return false
	match zone:
		UnitDuties.REFIT:
			_set_drag_hint("Refit now (%d turns, repairs it fully)" % player.get_refit_turns(u), true)
		_:
			var later := " (after its refit)" if u.refit_turns_left > 0 else (" (when it's back)" if u.hex != player.hex else "")
			_set_drag_hint("Put on %s%s" % [ZONE_NAMES[zone], later], true)
	return true


func _air_drop(_at: Vector2, data: Variant, zone: String) -> void:
	var u := _dragged_aircraft(data)
	if u != null:
		hud.air_duty_requested.emit(u, zone)

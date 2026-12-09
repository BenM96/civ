class_name FieldPanel
extends CentralHubPanel
## Every unit out on the map - not at home in the hub, nor inside one of our
## FOBs or depots (so not units in an Airlock, on QRF standby, or Medics at
## work inside a base) - as tiles like the Central Hub's, in four columns:
## Civilian, Battle Groups, Ground and Air.
##
## Every tile has Show (centre the camera on it) and Recall (call it home -
## see Player.recall_unit()), or Cancel for an order it hasn't set out on.
## A battle group is one tile with a single Show and Recall: its units with
## the star are listed in it, and any away from the main force (going their
## own way - broken, joining it, heading home) get a bigger row of their own
## in it, with its own Show. Recall brings the whole group home, wherever
## its units are.

const FIELD_COLUMNS := ["Civilian", "Battle Groups", "Ground", "Air"]


func _init(p_hud: Hud) -> void:
	super(p_hud)
	title = "In the Field"
	button_text = "Field"
	tooltip = "Your units out on the map."
	shortcut = KEY_F
	panel_width = FIELD_COLUMNS.size() * ROOM_WIDTH + (FIELD_COLUMNS.size() - 1) * GAP + 16
	## A map pin over a route line: units out in the field.
	icon_svg = """<svg xmlns="http://www.w3.org/2000/svg" width="32" height="32">
<path d="M3 28c5-6 9 0 14-5s8-3 12-6" stroke="#9fb4d6" stroke-width="2.5" fill="none" stroke-dasharray="3 3"/>
<path d="M16 2c-5 0-8 3.5-8 8 0 6 8 13 8 13s8-7 8-13c0-4.5-3-8-8-8z" fill="#ffb44a"/>
<circle cx="16" cy="10" r="3.2" fill="#2a1a14"/>
</svg>"""


func get_count() -> int:
	return _units_out().size() if player else 0


func get_count_text(count: int) -> String:
	return "%d unit%s out" % [count, "" if count == 1 else "s"]


## No Regroup or RTB buttons here (the Central Hub has those).
func fill_header(_header: HBoxContainer) -> void:
	pass


func fill() -> void:
	var out := _units_out()
	if out.is_empty():
		add_note("Nobody is out. Give orders from the Mission Briefing panel.")
		return
	add_note("Units out on the map (not at home in the hub or inside a base). Show centres the map on one; Recall calls it home.")
	var columns := [[], [], [], []]  # Civilian, battle groups (stars), ground, air.
	for u in out:
		if u is BattleGroupUnit or u.battle_group_id != 0:
			var star: Unit = u if u is BattleGroupUnit else player.get_unit(u.battle_group_id)
			if star and not star in columns[1]:
				columns[1].append(star)
		elif u.flies:
			columns[3].append(u)
		elif u.unit_type == Unit.UnitType.CIVILIAN:
			columns[0].append(u)
		else:
			columns[2].append(u)
	columns[1].sort_custom(func(a: BattleGroupUnit, b: BattleGroupUnit) -> bool: return a.group_number < b.group_number)
	var grid := GridContainer.new()
	grid.columns = FIELD_COLUMNS.size()
	grid.add_theme_constant_override("h_separation", GAP)
	grid.add_theme_constant_override("v_separation", GAP)
	for i in FIELD_COLUMNS.size():
		grid.add_child(_make_column(FIELD_COLUMNS[i], columns[i], i == 1))
	add(grid)


## One of the columns: a box with its heading and a tile for each unit (or,
## for battle groups, each group's star).
func _make_column(heading: String, units: Array, groups: bool) -> PanelContainer:
	var box := PanelContainer.new()
	box.custom_minimum_size = Vector2(ROOM_WIDTH, 110)
	box.add_theme_stylebox_override("panel", UiStyle.box_style(ROOM_COLOR, ROOM_BORDER, 1, 6))
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", CARD_GAP)
	box.add_child(column)
	column.add_child(UiStyle.heading(heading + ("  (%d)" % units.size() if not units.is_empty() else "")))
	for u: Unit in units:
		column.add_child(_make_group_tile(u as BattleGroupUnit) if groups else _make_field_tile(u))
	if units.is_empty():
		column.add_child(UiStyle.note("None out"))
	return box


## A unit's tile: name, HP and what it's doing, then Show and Recall (or
## Cancel).
func _make_field_tile(u: Unit) -> PanelContainer:
	var card := _card(u.body_color)
	card.tooltip_text = "%s (%s)\n%s" % [u.display_name, Unit.get_type_name(u.unit_type), u.get_status_text()]
	var lines: VBoxContainer = card.get_child(0)
	lines.add_child(_name_row(u.display_name, "HP %d/%d" % [u.get_shown_health(), u.max_health], u.is_injured()))
	lines.add_child(_small_text(_doing(u)))
	lines.add_child(_buttons(u, u))
	return card


## A battle group's tile: the group, what it's doing, one Show and one
## Recall for the whole group; its units with the star listed in it, and
## any elsewhere out on the map in a bigger row each, with a Show of their own.
func _make_group_tile(star: BattleGroupUnit) -> PanelContainer:
	var card := _card(star.body_color)
	var members := player.battle_groups.get_members(star)
	var lines: VBoxContainer = card.get_child(0)
	lines.add_child(_name_row(star.display_name, "%d unit%s" % [members.size(), "" if members.size() == 1 else "s"], false))
	var out := star.is_in_world() and not star.is_garrisoned()
	lines.add_child(_small_text(_doing(star) if out else "Its star is at home - the units below are out on their own"))
	var with_star: Array[Unit] = []
	var apart: Array[Unit] = []
	var home := 0
	for m in members:
		if not m.is_in_world() or m.is_garrisoned():
			home += 1
		elif out and m.hex == star.hex:
			with_star.append(m)
		else:
			apart.append(m)
	var show_target: Unit = star if out else (apart[0] if not apart.is_empty() else star)
	lines.add_child(_buttons(show_target, star))
	for m in with_star:
		lines.add_child(_make_member_row(m))
	for m in apart:
		lines.add_child(_make_apart_row(m))
	if home > 0:
		lines.add_child(_small_text("+%d at home" % home))
	var tip := PackedStringArray([star.display_name + ": " + star.get_status_text()])
	for m in members:
		tip.append("  %s (HP %d/%d) - %s" % [m.display_name, m.get_shown_health(), m.max_health, m.get_status_text()])
	card.tooltip_text = "\n".join(tip)
	return card


## A unit of a group that's away from its main force: a bigger row, with
## what it's doing and a Show button of its own.
func _make_apart_row(m: Unit) -> PanelContainer:
	var inner := _card(m.body_color)
	inner.tooltip_text = "%s - away from its group: %s" % [m.display_name, m.get_status_text()]
	var lines: VBoxContainer = inner.get_child(0)
	var top := _name_row(m.display_name, "%d/%d" % [m.get_shown_health(), m.max_health], m.is_injured())
	var show := UiStyle.make_button("Show", func() -> void: hud.focus_requested.emit(m))
	show.tooltip_text = "Centre the camera on %s" % m.display_name
	show.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	lines.add_child(top)
	lines.add_child(_small_text(_doing(m)))
	lines.add_child(show)
	return inner


## A tile's top line: `name_text` and, on the right, `right` (red if `hurt`).
func _name_row(name_text: String, right: String, hurt: bool) -> HBoxContainer:
	var top := HBoxContainer.new()
	var name_label := Label.new()
	name_label.text = name_text
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_label.clip_text = true
	top.add_child(name_label)
	var r := Label.new()
	r.text = right
	r.add_theme_font_size_override("font_size", 12)
	if hurt:
		r.add_theme_color_override("font_color", Color(1.0, 0.45, 0.35))
	else:
		r.modulate = Color(1, 1, 1, 0.6)
	top.add_child(r)
	return top


## Show (centres the camera on `show_unit`) and Recall for `unit` - or Cancel
## for an order it hasn't set out on. A battle group's star recalls the
## whole group.
func _buttons(show_unit: Unit, unit: Unit) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	var shown := show_unit
	var show := UiStyle.make_button("Show", func() -> void: hud.focus_requested.emit(shown))
	show.tooltip_text = "Centre the camera on %s" % ("the group" if unit is BattleGroupUnit else unit.display_name)
	row.add_child(show)
	if unit is GuardUnit:
		return row  # Guards take no orders: they come home by themselves.
	var u := unit
	if unit.can_cancel_mission() and not unit is BattleGroupUnit:
		var cancel := UiStyle.make_button("Cancel", func() -> void: hud.cancel_mission_requested.emit(u))
		cancel.tooltip_text = "Call off the mission; it waits at home for new orders. Anything already built stays."
		row.add_child(cancel)
		return row
	var recall := UiStyle.make_button("Recall", func() -> void: hud.recall_requested.emit(u))
	if unit is BattleGroupUnit:
		recall.tooltip_text = "Call the whole group home, wherever its units are: they drop the mission (and any repeats) and regroup at home."
	elif unit.flies:
		recall.disabled = true
		recall.tooltip_text = "Aircraft come home by themselves at the end of the turn."
	elif unit.state == Unit.State.RETURNING:
		if unit.stood_down and not unit.will_go_out_again():
			recall.disabled = true
			recall.tooltip_text = "Already heading home, where it waits for new orders."
		else:
			recall.tooltip_text = "Stop it going out again: it carries on home and waits there for new orders."
	else:
		recall.tooltip_text = "Call it home: it drops its mission (and any repeats) and heads back, bringing back anything it carries."
	row.add_child(recall)
	return row


## What `u` is doing out there, without its HP (on the tile already).
func _doing(u: Unit) -> String:
	if u.state == Unit.State.RETURNING:
		return "Heading home"
	if u.mission:
		return u.mission.get_progress_text() if u.state == Unit.State.ON_MISSION else u.mission.get_deploying_text()
	return u.get_status_text()


## A row for one of our units out on the map: its name and what it's doing,
## with Cancel (if it can still be called off), or Show and Recall (or
## Recall to stop its repeats on the way home). Shared with UnitPopup.
static func make_unit_row(p_hud: Hud, unit: Unit, text_width := 240.0) -> HBoxContainer:
	var row := HBoxContainer.new()
	var status := Label.new()
	status.text = "%s\n  %s" % [unit.display_name, unit.get_status_text()]
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status.custom_minimum_size.x = text_width
	status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(status)
	var u := unit
	if unit is GuardUnit:
		var show_guard := UiStyle.make_button("Show", func() -> void: p_hud.focus_requested.emit(u))
		show_guard.tooltip_text = "Centre the camera on this Guard. Guards take no orders: they come home by themselves."
		show_guard.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(show_guard)
	elif unit.battle_group_id != 0:
		# Its group's star is recalled (or called off) instead.
		var show_member := UiStyle.make_button("Show", func() -> void: p_hud.focus_requested.emit(u))
		show_member.tooltip_text = "Centre the camera on this unit. It's in a battle group: recall the group's star to bring the whole group home."
		show_member.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(show_member)
	elif unit.can_cancel_mission():
		var cancel := UiStyle.make_button("Cancel", func() -> void: p_hud.cancel_mission_requested.emit(u))
		if unit.state == Unit.State.DEPLOYING:
			cancel.tooltip_text = "Withdraw the order (refunds any cost)"
		else:
			cancel.tooltip_text = "Call off the mission; the unit stays at the hub, ready for new orders. Anything already built stays."
		cancel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(cancel)
	else:
		var show := UiStyle.make_button("Show", func() -> void: p_hud.focus_requested.emit(u))
		show.tooltip_text = "Centre the camera on this unit"
		show.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(show)
		if unit.state == Unit.State.ON_MISSION and not unit.flies:
			var recall := UiStyle.make_button("Recall", func() -> void: p_hud.recall_requested.emit(u))
			recall.tooltip_text = "Call this unit home: it drops its mission (and any repeats) and heads back to the hub, bringing back anything it carries. There it waits in Mission Briefing for new orders."
			recall.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			row.add_child(recall)
		elif unit.state == Unit.State.RETURNING:
			# Already heading home: Recall makes sure it stays there.
			var stop := UiStyle.make_button("Recall", func() -> void: p_hud.recall_requested.emit(u))
			if unit.stood_down and not unit.will_go_out_again():
				stop.disabled = true
				stop.tooltip_text = "Already recalled: it waits in Mission Briefing for new orders when it gets home."
			else:
				stop.tooltip_text = "Stop it going out again: it carries on home, drops any repeats or duty it would take up again, and waits in Mission Briefing for new orders."
			stop.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			row.add_child(stop)
	return row


## Units out on the map: not at home in the hub, nor inside one of our bases.
func _units_out() -> Array[Unit]:
	return player.units.filter(func(u: Unit) -> bool: return u.is_in_world() and not u.is_garrisoned())

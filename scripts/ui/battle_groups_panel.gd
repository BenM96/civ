class_name BattleGroupsPanel
extends HudPanel
## The colony's battle groups (see BattleGroups): on the left, the ground
## military units at home (in the hub or an FOB) that aren't in a group; on the right, a box per
## group (1 to BattleGroupUnit.MAX_GROUPS) with its units, what its star
## is doing, and Show and Recall for the whole group (a unit out on the map
## away from its star gets a Show of its own). Drag a unit card onto a group to put it in (a
## "join_battle_group" order, via hud.battle_group_join_requested), or back
## onto the list to take it out (hud.battle_group_leave_requested). While
## dragging, the places it can go light up green and the rest get a red
## cross; the card says what dropping it would do, or why it can't.
##
## Units can be moved at any time (see BattleGroups.join(), leave()): one
## out on a mission finishes it first, and one that leaves a group that's
## out carries on with its mission alone. A unit that joins a group based
## elsewhere walks there and is based there.

const COLUMNS := 3
const BOX_WIDTH := 215.0
const GAP := 8
const CARD_COLOR := Color(0.2, 0.15, 0.14, 0.95)
const BOX_COLOR := Color(0.14, 0.1, 0.1, 0.95)
const BOX_BORDER := Color(1, 1, 1, 0.12)
const LOCKED_COLOR := Color(0.09, 0.07, 0.07, 0.95)
const CAN_DROP_COLOR := Color(0.35, 0.95, 0.45)
const CANT_DROP_COLOR := Color(1.0, 0.4, 0.35)
const STAR_SVG := """<svg xmlns="http://www.w3.org/2000/svg" width="18" height="18">
<path d="M9 1l2.4 5.2 5.6.6-4.2 3.8 1.2 5.6L9 13.4 4 16.2l1.2-5.6L1 6.8l5.6-.6z" fill="#ffd140" stroke="#2a1a14" stroke-width="1"/>
</svg>"""

## Group number -> its box (0 = the list of ungrouped units), for lighting
## up drop targets while dragging.
var _boxes: Dictionary = {}
## The second line of the card being dragged: what dropping it would do.
var _drag_hint: Label = null


func _init(p_hud: Hud) -> void:
	super(p_hud)
	title = "Battle Groups"
	button_text = "Battle Groups"
	tooltip = "Put ground units in groups that get their orders together."
	shortcut = KEY_G
	panel_width = (COLUMNS + 1) * BOX_WIDTH + COLUMNS * GAP + 16
	## Three stars: a group.
	icon_svg = """<svg xmlns="http://www.w3.org/2000/svg" width="32" height="32">
<path d="M16 2l2.6 5.6 6.1.7-4.5 4.1 1.3 6L16 15.4l-5.5 3 1.3-6-4.5-4.1 6.1-.7z" fill="#ffd140"/>
<path d="M7 16l1.6 3.4 3.7.4-2.8 2.5.8 3.7L7 24.2l-3.3 1.8.8-3.7-2.8-2.5 3.7-.4z" fill="#9fb4d6"/>
<path d="M25 16l1.6 3.4 3.7.4-2.8 2.5.8 3.7-3.3-1.8-3.3 1.8.8-3.7-2.8-2.5 3.7-.4z" fill="#9fb4d6"/>
</svg>"""


func get_count() -> int:
	return player.battle_groups.get_all().size() if player else 0


func get_count_text(count: int) -> String:
	return "%d group%s" % [count, "" if count == 1 else "s"]


func fill() -> void:
	var intro := UiStyle.note("Drag ground units into a group; its star then gets the group's orders in Mission Briefing. Units can change group at any time: one out on a mission finishes it first, then goes to its group's base.")
	intro.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	intro.custom_minimum_size.x = panel_width - 24
	add(intro)
	_boxes.clear()
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", GAP)
	row.alignment = BoxContainer.ALIGNMENT_BEGIN
	var pool := _make_pool()
	pool.size_flags_vertical = Control.SIZE_FILL
	row.add_child(pool)
	var grid := GridContainer.new()
	grid.columns = COLUMNS
	grid.add_theme_constant_override("h_separation", GAP)
	grid.add_theme_constant_override("v_separation", GAP)
	for number in range(1, BattleGroupUnit.MAX_GROUPS + 1):
		grid.add_child(_make_group_box(number))
	row.add_child(grid)
	add(row)


## Ground military units in the hub that aren't in a group. Takes drops
## (taking a unit out of its group).
func _make_pool() -> PanelContainer:
	var box := _box(BOX_COLOR)
	box.tooltip_text = "Ground military units that aren't in a battle group, at home or out. Drag one onto a group to put it in - it drops what it was doing and moves to the group's base, then, if the group is out, goes out to escort its star until the mission's over; drag a unit here from a group to take it out."
	box.set_drag_forwarding(Callable(), _can_drop.bind(0), _drop.bind(0))
	_boxes[0] = box
	var column: VBoxContainer = box.get_child(0)
	var units: Array[Unit] = []
	for u in player.units:
		if BattleGroups.can_be_grouped(u) and u.battle_group_id == 0:
			units.append(u)
	column.add_child(UiStyle.heading("Units" + ("  (%d)" % units.size() if not units.is_empty() else "")))
	for u in _injured_first(units):
		column.add_child(_make_unit_card(u))
	if units.is_empty():
		column.add_child(_small_text("No ground military units without a group."))
	return box


## Group `number`'s box: its star's status and its units' cards. Takes
## drops (putting a unit in the group).
func _make_group_box(number: int) -> PanelContainer:
	var group := player.battle_groups.get_group(number)
	var box := _box(BOX_COLOR)
	box.set_drag_forwarding(Callable(), _can_drop.bind(number), _drop.bind(number))
	_boxes[number] = box
	var column: VBoxContainer = box.get_child(0)
	var top := HBoxContainer.new()
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var star := TextureRect.new()
	star.texture = UiStyle.svg_texture(STAR_SVG)
	star.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	star.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(star)
	var members := player.battle_groups.get_members(group)
	top.add_child(UiStyle.heading("%s %d%s" % [BattleGroupUnit.NAME, number,
		"  (%d)" % members.size() if not members.is_empty() else ""]))
	column.add_child(top)
	if group == null:
		column.add_child(_small_text("Empty - drag units here to make this group."))
		box.tooltip_text = "An empty battle group. Drag ground units here to make it."
		return box
	column.add_child(_small_text(group.get_status_text()))
	column.add_child(_small_text("Based at %s" % player.fobs.place_name(group.home_hex())))
	column.add_child(_make_group_buttons(group))
	var skips := HBoxContainer.new()
	skips.add_theme_constant_override("separation", 4)
	skips.add_child(_make_skip_healing_button(group))
	skips.add_child(_make_skip_regroup_button(group))
	column.add_child(skips)
	box.tooltip_text = "%s\n%s" % [group.display_name, group.get_status_text()]
	if player.battle_groups.is_on_qrf_standby(group):
		box.tooltip_text += "\nOn QRF standby: units can join it (going on its QRF once home and healed) or leave it (coming off QRF)."
	elif player.battle_groups.is_away(group):
		box.tooltip_text += "\nIt's out: units that join wait at its base and go out with its next order; units that leave carry on with its mission on their own."
	for u in _injured_first(members):
		column.add_child(_make_unit_card(u))
	return box


## `units` with the hurt ones first (each lot in its own order).
static func _injured_first(units: Array[Unit]) -> Array[Unit]:
	var result: Array[Unit] = units.filter(func(u: Unit) -> bool: return u.is_injured())
	result.append_array(units.filter(func(u: Unit) -> bool: return not u.is_injured()))
	return result


func _box(color: Color) -> PanelContainer:
	var box := PanelContainer.new()
	box.custom_minimum_size = Vector2(BOX_WIDTH, 110)
	box.add_theme_stylebox_override("panel", UiStyle.box_style(color, BOX_BORDER, 1, 6))
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE  # Drops land on the box.
	column.add_theme_constant_override("separation", 4)
	box.add_child(column)
	return box


## A draggable card for a unit: name, HP and what it's doing.
func _make_unit_card(unit: Unit) -> PanelContainer:
	var card := _card(unit.body_color)
	card.tooltip_text = "%s (%s)\n%s\nDrag onto a battle group to put it in, or onto the list on the left to take it out." % [
		unit.display_name, Unit.get_type_name(unit.unit_type), unit.get_status_text()]
	card.mouse_default_cursor_shape = Control.CURSOR_DRAG
	var number := player.battle_groups.get_group_of(unit).group_number if unit.battle_group_id != 0 else 0
	card.set_drag_forwarding(_drag_unit.bind(unit, card), _can_drop.bind(number), _drop.bind(number))
	var lines: VBoxContainer = card.get_child(0)
	var top := HBoxContainer.new()
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lines.add_child(top)
	var name_label := Label.new()
	name_label.text = unit.display_name
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(name_label)
	var hp := Label.new()
	hp.text = "HP %d/%d" % [unit.get_shown_health(), unit.max_health]
	hp.add_theme_font_size_override("font_size", 12)
	if unit.is_injured():
		hp.add_theme_color_override("font_color", Color(1.0, 0.45, 0.35))
	else:
		hp.modulate = Color(1, 1, 1, 0.6)
	top.add_child(hp)
	var group := player.battle_groups.get_group_of(unit)
	if unit.base != null and (group == null or unit.home_hex() != group.home_hex()):
		lines.add_child(_small_text("Based at %s" % player.fobs.place_name(unit.base)))
	lines.add_child(_small_text(unit.get_status_text()))
	if group and _is_apart(unit, group):
		# Out on the map away from its group's star: a Show of its own.
		var u := unit
		var show := UiStyle.make_button("Show", func() -> void: hud.focus_requested.emit(u))
		show.tooltip_text = "Centre the camera on %s (away from %s)" % [unit.display_name, group.display_name]
		lines.add_child(show)
	return card


## Whether `unit` is out on the map apart from `group`'s star (the star at
## home, or elsewhere).
func _is_apart(unit: Unit, group: BattleGroupUnit) -> bool:
	if not unit.is_in_world() or unit.is_garrisoned():
		return false
	return not group.is_in_world() or group.is_garrisoned() or group.hex != unit.hex


## A group's Show (centres the camera on its star - its units with it share
## it), Recall (calls the whole group home, wherever its units are),
## Rebase (pick a new base on the map: the group is based there straight
## away - see BattleGroups.rebase_group()).
func _make_group_buttons(group: BattleGroupUnit) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	var show := UiStyle.make_button("Show", func() -> void: hud.focus_requested.emit(group))
	show.tooltip_text = "Centre the camera on %s's star (and its units with it)" % group.display_name
	row.add_child(show)
	var recall := UiStyle.make_button("Recall", func() -> void: hud.recall_requested.emit(group))
	var anyone_out := group.is_in_world() and not group.is_garrisoned()
	for m in player.battle_groups.get_members(group):
		if m.state == Unit.State.ON_MISSION and not m.is_garrisoned():
			anyone_out = true
	var on_qrf := group.mission is QrfMission or player.battle_groups.get_members(group).any(
		func(m: Unit) -> bool: return m.mission is QrfMission)
	recall.disabled = not anyone_out and not on_qrf
	if on_qrf:
		recall.tooltip_text = "Take %s off QRF: units standing by stand down, and any out after enemies come home." % group.display_name
	else:
		recall.tooltip_text = "Call the whole group home, wherever its units are." if anyone_out else "Nobody in %s is out." % group.display_name
	row.add_child(recall)
	var rebase := UiStyle.make_button("Rebase", func() -> void:
		hud.close_section()  # Out of the way, so the new base can be clicked on the map.
		hud.mission_requested.emit(group, TargetingController.GROUP_REBASE, 1))
	var elsewhere := group.base != null or not player.fobs.get_fob_bases().is_empty()
	rebase.disabled = not elsewhere
	rebase.tooltip_text = ("Pick your hub or an FOB on the map: %s and all its units are based there straight away, even while some are healing or on their way somewhere - any rebase already under way is dropped. Units at home walk over now; the rest once they're done." % group.display_name) \
		if elsewhere else "Build an FOB to have somewhere else to base it."
	row.add_child(rebase)
	return row


## Skip healing for the whole group: every unit of it waiting in a Med Bay
## or Garage (or an FOB's) leaves still hurt, as each card's Skip healing
## in the Central Hub does (see Player.skip_healing()).
func _make_skip_healing_button(group: BattleGroupUnit) -> Button:
	var healing := player.battle_groups.get_members(group).filter(func(u: Unit) -> bool:
		return player.get_skip_healing_refusal(u) == "")
	var b := UiStyle.make_button("Skip healing", func() -> void:
		for u: Unit in healing:
			hud.skip_healing_requested.emit(u))
	b.disabled = healing.is_empty()
	b.tooltip_text = ("%d unit(s) of %s leave the Med Bay or Garage now, still hurt, and get on with what they'd do once healed. Next time they come home hurt they're healed as usual." % [healing.size(), group.display_name]) \
		if not healing.is_empty() else "Nobody in %s is waiting to be healed." % group.display_name
	return b


## Skip regroup: the group stops waiting for everyone to be home and healed;
## its star goes to Mission Briefing, and its next order goes to the units
## that are ready (see BattleGroups.skip_regroup()).
func _make_skip_regroup_button(group: BattleGroupUnit) -> Button:
	var refusal := player.battle_groups.get_skip_regroup_refusal(group)
	var b := UiStyle.make_button("Skip regroup", func() -> void: hud.skip_regroup_requested.emit(group))
	b.disabled = refusal != ""
	if refusal == "":
		var progress := player.get_regroup_progress(group)
		b.tooltip_text = "Don't wait for the rest (%d/%d home and healed): %s goes to Mission Briefing now. Its next order goes to the units that are home, healed and free - it can only be given what they can do - and the others join it once they're free." % [
			progress[0], progress[1], group.display_name]
	else:
		b.tooltip_text = "Can't skip the regroup: %s." % refusal
	return b


func _card(stripe: Color) -> PanelContainer:
	var card := PanelContainer.new()
	var style := UiStyle.box_style(CARD_COLOR, stripe, 0, 4)
	style.border_width_left = 4
	style.set_content_margin_all(4)
	style.content_margin_left = 8
	card.add_theme_stylebox_override("panel", style)
	var lines := VBoxContainer.new()
	lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lines.add_theme_constant_override("separation", 0)
	card.add_child(lines)
	return card


func _small_text(text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", 12)
	label.modulate = Color(1, 1, 1, 0.7)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size.x = BOX_WIDTH - 24
	return label


# --- Drag and drop -----------------------------------------------------------

func _drag_unit(_at: Vector2, unit: Unit, card: Control) -> Variant:
	var preview := _card(unit.body_color)
	var lines: VBoxContainer = preview.get_child(0)
	var label := Label.new()
	label.text = unit.display_name
	lines.add_child(label)
	_drag_hint = Label.new()
	_drag_hint.add_theme_font_size_override("font_size", 13)
	_drag_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_drag_hint.custom_minimum_size.x = 260
	_drag_hint.text = "Drop on a battle group"
	_drag_hint.modulate = Color(1, 1, 1, 0.7)
	lines.add_child(_drag_hint)
	preview.modulate = Color(1, 1, 1, 0.92)
	card.set_drag_preview(preview)
	_show_drop_targets(unit)
	return {"group_unit": unit.id}


## Why dropping `unit` on box `number` (0 = the list) wouldn't work, or "".
func _drop_refusal(unit: Unit, number: int) -> String:
	if number == 0:
		return player.battle_groups.get_leave_refusal(unit)
	return player.battle_groups.get_join_refusal(unit, number)


## Lights up every box `unit` could be dropped on (green) and crosses out
## the rest. (The HUD rebuilds the panel when the drag ends, clearing it.)
func _show_drop_targets(unit: Unit) -> void:
	var current := player.battle_groups.get_group_of(unit)
	var current_number := current.group_number if current else 0
	for number: int in _boxes:
		if number == current_number:
			continue
		var box: PanelContainer = _boxes[number]
		if _drop_refusal(unit, number) == "":
			var style: StyleBoxFlat = (box.get_theme_stylebox("panel") as StyleBoxFlat).duplicate()
			style.border_color = CAN_DROP_COLOR
			style.set_border_width_all(3)
			style.bg_color = style.bg_color.lerp(CAN_DROP_COLOR, 0.12)
			box.add_theme_stylebox_override("panel", style)
		else:
			var cross := TextureRect.new()
			cross.texture = UiStyle.svg_texture(CentralHubPanel.CROSS_SVG)
			cross.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
			cross.mouse_filter = Control.MOUSE_FILTER_IGNORE
			box.add_child(cross)


func _dragged_unit(data: Variant) -> Unit:
	if data is Dictionary and data.has("group_unit") and player:
		return player.get_unit(int(data["group_unit"]))
	return null


func _can_drop(_at: Vector2, data: Variant, number: int) -> bool:
	var unit := _dragged_unit(data)
	if unit == null:
		return false
	var current := player.battle_groups.get_group_of(unit)
	if (current.group_number if current else 0) == number:
		_set_drag_hint("Already here", false)
		return false
	var reason := _drop_refusal(unit, number)
	if reason != "":
		_set_drag_hint("Can't: %s" % reason, false)
		return false
	if number == 0:
		_set_drag_hint("Take out of %s (back to Mission Briefing)" % current.display_name, true)
	else:
		var note := " (calls off its order)" if unit.mission else ""
		_set_drag_hint("Put in %s %d%s" % [BattleGroupUnit.NAME, number, note], true)
	return true


func _drop(_at: Vector2, data: Variant, number: int) -> void:
	var unit := _dragged_unit(data)
	if unit == null:
		return
	if number == 0:
		hud.battle_group_leave_requested.emit(unit)
	else:
		hud.battle_group_join_requested.emit(unit, number)


func _set_drag_hint(text: String, ok: bool) -> void:
	if not is_instance_valid(_drag_hint):
		return
	_drag_hint.text = text
	_drag_hint.modulate = Color.WHITE
	_drag_hint.add_theme_color_override("font_color", CAN_DROP_COLOR if ok else CANT_DROP_COLOR)

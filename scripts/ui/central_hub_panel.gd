class_name CentralHubPanel
extends HudPanel
## The hub's rooms (see Room), each showing the units in it as cards with
## what they're doing there. Drag a card onto another room to move the unit
## there (a "move_room" order, via hud.room_move_requested). While dragging,
## rooms the unit can go to light up green and the rest get a red cross; the
## card under the mouse says what dropping it would do, or why it can't.
##
## Rooms the hub hasn't built yet are shown locked (padlock) and take nobody.
## In rooms that heal (Med Bay, Garage) the units waiting to heal are listed
## first, in healing order; drag one onto another of them to change the order
## (a "heal_order" order, via hud.heal_order_requested). Units in training
## show as greyed-out cards in the room that holds them, and can't be moved.
## In rooms that heal, a green box at the top holds the units being healed
## now, one place per unit the room can heal at a time.
## The big red RTB button at the top recalls every unit (Orders.recall_all()).

const COLUMNS := 4
const ROOM_WIDTH := 215.0
## Space between unit cards in a room.
const CARD_GAP := 4
## A unit card's height (measured from a real one; see _make_healing_box()).
static var _card_height := 48.0
const GAP := 8

const CARD_COLOR := Color(0.2, 0.15, 0.14, 0.95)
const ROOM_COLOR := Color(0.14, 0.1, 0.1, 0.95)
const ROOM_BORDER := Color(1, 1, 1, 0.12)
## Mission Briefing stands out: it's where units get their orders.
const BRIEFING_BORDER := Color(0.4, 0.85, 1.0, 0.7)
const LOCKED_COLOR := Color(0.09, 0.07, 0.07, 0.95)
## While dragging: rooms the unit may go to, and the hint text colours.
const CAN_DROP_COLOR := Color(0.35, 0.95, 0.45)
const CANT_DROP_COLOR := Color(1.0, 0.4, 0.35)

const PADLOCK_SVG := """<svg xmlns="http://www.w3.org/2000/svg" width="14" height="16">
<path d="M3.5 7V5a3.5 3.5 0 0 1 7 0v2" fill="none" stroke="#c9c2bd" stroke-width="2"/>
<rect x="1" y="7" width="12" height="9" rx="1.5" fill="#c9c2bd"/>
<rect x="6" y="10" width="2" height="3.5" rx="1" fill="#2a1a14"/>
</svg>"""
const CROSS_SVG := """<svg xmlns="http://www.w3.org/2000/svg" width="48" height="48">
<path d="M10 10L38 38M38 10L10 38" stroke="#ff5a4a" stroke-width="7" stroke-linecap="round" stroke-opacity="0.85"/>
</svg>"""

## Room id -> its box, for lighting up drop targets while dragging.
var _room_boxes: Dictionary = {}
## The second line of the card being dragged: what dropping it here would do.
var _drag_hint: Label = null


func _init(p_hud: Hud) -> void:
	super(p_hud)
	title = "Central Hub"
	button_text = "Central Hub"
	tooltip = "The rooms of your hub: drag units between them."
	shortcut = KEY_H
	panel_width = COLUMNS * ROOM_WIDTH + (COLUMNS - 1) * GAP + 16
	## The hub as drawn on the map (Player._draw()): its landing pad with three
	## linked geodesic domes on a base, the big one with the antenna and door.
	icon_svg = """<svg xmlns="http://www.w3.org/2000/svg" width="32" height="32">
<path d="M28.9 8.5L28.9 23.5L16 30.9L3.1 23.5L3.1 8.5L16 1.1z" fill="#52575f" stroke="#66d9ff" stroke-width="1.8" stroke-linejoin="round"/>
<path d="M13.8 14.5V11.6" stroke="#ccd1d9" stroke-width="1.2"/><circle cx="13.8" cy="11.6" r="1.3" fill="#ff4d40"/>
<path d="M6.2 22.2A7.6 7.6 0 0 1 21.4 22.2z" fill="#b8e0fa" stroke="#3f6a8c" stroke-width="1"/>
<path d="M21.4 22.2L20.4 18.4M20.4 22.2L20.4 18.4M20.4 22.2L19.2 18.4M17.6 22.2L19.2 18.4M17.6 22.2L15.8 18.4M13.8 22.2L15.8 18.4M13.8 22.2L11.8 18.4M10 22.2L11.8 18.4M10 22.2L8.4 18.4M7.2 22.2L8.4 18.4M7.2 22.2L7.2 18.4M6.2 22.2L7.2 18.4M20.4 18.4L19.2 18.4L15.8 18.4L11.8 18.4L8.4 18.4L7.2 18.4M20.4 18.4L17.6 15.6M19.2 18.4L17.6 15.6M19.2 18.4L16.5 15.6M15.8 18.4L16.5 15.6M15.8 18.4L13.8 15.6M11.8 18.4L13.8 15.6M11.8 18.4L11.1 15.6M8.4 18.4L11.1 15.6M8.4 18.4L10 15.6M7.2 18.4L10 15.6M17.6 15.6L16.5 15.6L13.8 15.6L11.1 15.6L10 15.6M17.6 15.6L13.8 14.6M16.5 15.6L13.8 14.6M13.8 15.6L13.8 14.6M11.1 15.6L13.8 14.6M10 15.6L13.8 14.6" fill="none" stroke="#5a7f99" stroke-width="0.6"/>
<path d="M18 22.2A4.9 4.9 0 0 1 27.8 22.2z" fill="#b8e0fa" stroke="#3f6a8c" stroke-width="1"/>
<path d="M27.8 22.2L27.2 19.7M27.2 22.2L27.2 19.7M27.2 22.2L26.3 19.7M25.4 22.2L26.3 19.7M25.4 22.2L24.2 19.7M22.9 22.2L24.2 19.7M22.9 22.2L21.6 19.7M20.4 22.2L21.6 19.7M20.4 22.2L19.5 19.7M18.6 22.2L19.5 19.7M18.6 22.2L18.6 19.7M18 22.2L18.6 19.7M27.2 19.7L26.3 19.7L24.2 19.7L21.6 19.7L19.5 19.7L18.6 19.7M27.2 19.7L25.4 17.9M26.3 19.7L25.4 17.9M26.3 19.7L24.6 17.9M24.2 19.7L24.6 17.9M24.2 19.7L22.9 17.9M21.6 19.7L22.9 17.9M21.6 19.7L21.2 17.9M19.5 19.7L21.2 17.9M19.5 19.7L20.4 17.9M18.6 19.7L20.4 17.9M25.4 17.9L24.6 17.9L22.9 17.9L21.2 17.9L20.4 17.9M25.4 17.9L22.9 17.3M24.6 17.9L22.9 17.3M22.9 17.9L22.9 17.3M21.2 17.9L22.9 17.3M20.4 17.9L22.9 17.3" fill="none" stroke="#5a7f99" stroke-width="0.45"/>
<path d="M3.4 22.2A3.1 3.1 0 0 1 9.6 22.2z" fill="#b8e0fa" stroke="#3f6a8c" stroke-width="1"/>
<path d="M9.6 22.2L9.2 20.7M9.2 22.2L9.2 20.7M9.2 22.2L8.7 20.7M8 22.2L8.7 20.7M8 22.2L7.3 20.7M6.5 22.2L7.3 20.7M6.5 22.2L5.7 20.7M5 22.2L5.7 20.7M5 22.2L4.3 20.7M3.8 22.2L4.3 20.7M3.8 22.2L3.8 20.7M3.4 22.2L3.8 20.7M9.2 20.7L8.7 20.7L7.3 20.7L5.7 20.7L4.3 20.7L3.8 20.7M9.2 20.7L8 19.5M8.7 20.7L8 19.5M8.7 20.7L7.6 19.5M7.3 20.7L7.6 19.5M7.3 20.7L6.5 19.5M5.7 20.7L6.5 19.5M5.7 20.7L5.4 19.5M4.3 20.7L5.4 19.5M4.3 20.7L5 19.5M3.8 20.7L5 19.5M8 19.5L7.6 19.5L6.5 19.5L5.4 19.5L5 19.5M8 19.5L6.5 19.1M7.6 19.5L6.5 19.1M6.5 19.5L6.5 19.1M5.4 19.5L6.5 19.1M5 19.5L6.5 19.1" fill="none" stroke="#5a7f99" stroke-width="0.45"/>
<rect x="4" y="22.2" width="24" height="1.8" fill="#9ea2a8" stroke="#40506a" stroke-width="0.8"/>
<rect x="12.5" y="19.3" width="2.5" height="2.9" fill="#33404f"/>
</svg>"""


func get_count() -> int:
	return player.get_garrison().size() if player else 0


func get_count_text(count: int) -> String:
	return "%d unit%s at home" % [count, "" if count == 1 else "s"]


func fill() -> void:
	add(_make_health_row())
	add(make_guard_row(player.hex))
	add_siege_rows(player.hex)
	add_note("Drag units between rooms. Hover over a room to see what it's for.")
	_room_boxes.clear()
	var grid := GridContainer.new()
	grid.columns = COLUMNS
	grid.add_theme_constant_override("h_separation", GAP)
	grid.add_theme_constant_override("v_separation", GAP)
	for room in _rooms_in_order():
		var box := _make_room(room) if player.is_room_open(room) else _make_locked_room(room)
		_room_boxes[room.id] = box
		grid.add_child(box)
	add(grid)


## The hub's rooms in the order the panel shows them: the open ones in
## their usual order (see Registry.rooms()), then the Guard Room (the least
## important - nobody can be moved in or out), then the locked ones. A room
## takes its usual place once it's built.
func _rooms_in_order() -> Array[Room]:
	var open: Array[Room] = []
	var last: Array[Room] = []
	var locked: Array[Room] = []
	for room in player.rooms:
		if not player.is_room_open(room):
			locked.append(room)
		elif room is GuardRoom:
			last.append(room)
		else:
			open.append(room)
	open.append_array(last)
	open.append_array(locked)
	return open


## While our hub (or FOB or depot) at `h` is besieged: a warning, and once
## a sally is ordered, a note saying so (the Sally out button itself is in
## the Guards row - see make_guard_row()).
func add_siege_rows(h: Vector2i) -> void:
	if not player.fobs.is_besieged(h):
		return
	var count := player.fobs.get_besiegers(h).size()
	var note := UiStyle.note("Under siege by %d enemy Infantry! Nobody inside can leave, not even QRF. At 0 health they storm it - units can still come in to help." % count)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.add_theme_color_override("font_color", Color(1.0, 0.45, 0.4))
	add(note)
	if player.fobs.is_sallying(h):
		add(UiStyle.note("Everyone inside sallies out at the start of next turn"))


## How many Guards are based at `h` (the hub, or one of our FOBs or depots),
## and the Sally out button (see Sallies) - greyed out unless it's under
## siege; once ordered, Call off sally. The Guards look after themselves
## (see Fobs.update_guards()): a sally is the only say the player has over
## them.
func make_guard_row(h: Vector2i) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	var label := Label.new()
	label.text = "Guards %d/%d" % [player.fobs.get_guards(h).size(), Fobs.MAX_GUARDS]
	label.tooltip_text = "Guards defend where they're based and take no orders: on QRF at the hub or an FOB, in a Supply Depot's Guard Room. A hurt Guard goes to the Guard Room to heal (1 HP a turn, one at a time) and back on duty after. While nobody is healing there and there are fewer than %d, a new one arrives at 1 HP - not while it's under siege. They're lost if their FOB or depot is." % Fobs.MAX_GUARDS
	label.mouse_filter = Control.MOUSE_FILTER_PASS
	row.add_child(label)
	var ordered := player.fobs.is_sallying(h)
	var refusal := "" if ordered else player.fobs.get_sally_refusal(h)
	var button := UiStyle.make_button("Call off sally" if ordered else "Sally out",
		func() -> void: hud.sally_requested.emit(h, not ordered))
	button.disabled = refusal != ""
	button.tooltip_text = ("Can't: %s.\n\n" % refusal if refusal != "" else "") + \
		"Only while it's under siege. At the start of next turn everyone inside - Guards included - comes out and fights everyone on the tiles around it, as a normal battle (anyone can break). Survivors go back inside; besiegers that break drop the siege."
	row.add_child(button)
	return row


## The hub's health (enemy Infantry demolishing it take 1 off; at 0 the
## colony is lost) and the Repair button.
func _make_health_row() -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	var label := Label.new()
	label.text = "Hub health %d/%d" % [player.hub_health, Player.HUB_MAX_HEALTH]
	var share := float(player.hub_health) / Player.HUB_MAX_HEALTH
	var fill_color := Color(0.35, 0.85, 0.35)
	if share <= 0.3:
		fill_color = Color(1.0, 0.35, 0.3)
		label.add_theme_color_override("font_color", fill_color)
	elif share <= 0.6:
		fill_color = Color(1.0, 0.75, 0.25)
		label.add_theme_color_override("font_color", fill_color)
	row.add_child(label)
	var bar := ProgressBar.new()
	bar.add_theme_stylebox_override("background", UiStyle.box_style(Color(0.08, 0.08, 0.08), Color(0.4, 0.4, 0.4), 1, 3))
	bar.add_theme_stylebox_override("fill", UiStyle.box_style(fill_color, fill_color, 0, 3))
	bar.max_value = Player.HUB_MAX_HEALTH
	bar.value = player.hub_health
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(120, 14)
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(bar)
	var button := UiStyle.make_button("Repair (%s)" % Cost.format(Player.HUB_REPAIR_COST),
		func() -> void: hud.repair_hub_requested.emit())
	var refusal := player.get_hub_repair_refusal()
	button.disabled = refusal != ""
	button.tooltip_text = "Restore 1 health for %s, once a turn.\nEnemy Infantry next to the hub demolish 1 health every %d turns; at 0 your colony is lost." % [
		Cost.format(Player.HUB_REPAIR_COST), DemolitionBuildable.new().build_turns]
	if refusal != "":
		button.tooltip_text += "\nCan't right now: %s." % refusal
	row.add_child(button)
	return row


## Regroup and RTB sit in the title row, so they're there however far the
## rooms scroll.
func fill_header(header: HBoxContainer) -> void:
	header.add_child(_make_regroup_button())
	header.add_child(_make_rtb_button())


## Regroup (Player.start_regroup()): the ground army comes home and stands
## by until it's all home and healed, then all go to Mission Briefing.
## While one is under way it shows how many are home.
func _make_regroup_button() -> Button:
	var button := UiStyle.make_button("Regroup", func() -> void: hud.regroup_requested.emit())
	button.custom_minimum_size = Vector2(100, 36)
	button.add_theme_font_size_override("font_size", 18)
	button.tooltip_text = "Regroup the army: every ground military unit comes home (dropping its mission - QRF units carry on with theirs) and stands by in the QRF room - defending like the QRF, healing when hurt - until all of them are home and at full health. Then they all come to Mission Briefing together. Aircraft aren't part of it.
Giving any unit Regroup in Mission Briefing does the same."
	if player.regroup_active:
		var progress := player.get_regroup_progress()
		button.text = "Regrouping %d/%d" % progress
		button.disabled = true
		button.tooltip_text = "Regroup under way: %d of %d military units are home and healed." % progress
	else:
		var refusal := player.start_regroup_refusal()
		if refusal != "":
			button.disabled = true
			button.tooltip_text += "
Can't right now: %s." % refusal
	return button


## The big red RTB (return to base) button: every unit drops its mission
## and comes home (Player.recall_all()).
func _make_rtb_button() -> Button:
	var button := UiStyle.make_button("RTB", func() -> void: hud.recall_all_requested.emit())
	button.custom_minimum_size = Vector2(100, 36)
	button.add_theme_font_size_override("font_size", 20)
	button.add_theme_color_override("font_color", Color.WHITE)
	button.add_theme_color_override("font_hover_color", Color.WHITE)
	for state in ["normal", "hover", "pressed"]:
		var style := (button.get_theme_stylebox(state) as StyleBoxFlat).duplicate() as StyleBoxFlat
		style.bg_color = {"normal": Color(0.72, 0.1, 0.08), "hover": Color(0.88, 0.16, 0.12), "pressed": Color(0.5, 0.06, 0.05)}[state]
		style.border_color = Color(1.0, 0.55, 0.45)
		button.add_theme_stylebox_override(state, style)
	button.tooltip_text = "Return to base: every unit drops what it's doing and comes home.
Units waiting to set out (and the QRF) are stood down at once and get back what they were given; units out on the map turn for home with anything they carry.
Repeating orders and the Builders' shared job stop too. Units off duty stay where they are."
	return button


## A room's box: its name and its unit cards. Takes drops of unit cards.
func _make_room(room: Room) -> PanelContainer:
	var box := PanelContainer.new()
	box.custom_minimum_size = Vector2(ROOM_WIDTH, 110)
	box.add_theme_stylebox_override("panel", _room_style(room))
	box.tooltip_text = room.description
	box.set_drag_forwarding(Callable(), _can_drop.bind(room, null), _drop.bind(room, null))
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE  # Drops land on the box.
	column.add_theme_constant_override("separation", 4)
	box.add_child(column)

	# Units waiting to heal first, in healing order; then everyone else.
	var units := room.get_healing_queue(player)
	for unit in player.get_units_in_room(room.id):
		if not unit in units:
			units.append(unit)
	var training: Array[int] = []
	for i in player.training_queue.size():
		if room.holds_training(player.training_queue[i].blueprint):
			training.append(i)
	var heading := UiStyle.heading(room.display_name + ("  (%d)" % units.size() if not units.is_empty() else ""))
	column.add_child(heading)
	var healing_now: Array[Unit] = []
	if room.heals_any():
		var slots := room.get_heal_slots(player)
		column.add_child(_small_text("Heals %d at a time, +%d HP a turn" % [slots, room.get_heal_rate(player)]))
		var queue := room.get_healing_queue(player)
		for i in mini(slots, queue.size()):
			healing_now.append(queue[i])
		column.add_child(_make_healing_box(slots, healing_now, room))
	# A battle group's star and units here share one compact block (in the
	# place of the first of them); units waiting to heal keep their own cards
	# so the healing queue can still be reordered.
	var queue := room.get_healing_queue(player)
	var groups_shown := {}
	for unit in units:
		if unit in healing_now:
			continue
		var group := _group_of(unit)
		if group == null or unit in queue:
			column.add_child(_make_unit_card(unit, room))
		elif not groups_shown.has(group.id):
			groups_shown[group.id] = true
			column.add_child(_make_group_block(group, room, units))
	for i in training:
		column.add_child(_make_training_card(i, room))
	if units.is_empty() and training.is_empty():
		column.add_child(UiStyle.note("Empty"))
	return box


## The green box at the top of a healing room: one place per unit it can
## heal at a time (Room.get_heal_slots()), holding the units being healed
## now - empty places show as empty space. Everyone below it is waiting.
func _make_healing_box(slots: int, healing: Array[Unit], room: Room) -> PanelContainer:
	var box := PanelContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE  # Drops land on the room.
	var style := UiStyle.box_style(Color(0.2, 0.75, 0.3, 0.12), Color(0.35, 1.0, 0.45, 0.9), 2, 6)
	style.set_content_margin_all(4)
	box.add_theme_stylebox_override("panel", style)
	var inner := VBoxContainer.new()
	inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	inner.add_theme_constant_override("separation", CARD_GAP)
	box.add_child(inner)
	for unit in healing:
		inner.add_child(_make_unit_card(unit, room))
	# Room for `slots` cards, full or not (sized to a real card once one is laid out).
	inner.custom_minimum_size.y = slots * _card_height + (slots - 1) * CARD_GAP
	if not healing.is_empty():
		var first: Control = inner.get_child(0)
		first.resized.connect(func() -> void:
			var h := first.get_combined_minimum_size().y  # Not size: that can be stretched.
			if h > 0:
				_card_height = h
				inner.custom_minimum_size.y = slots * _card_height + (slots - 1) * CARD_GAP
				hud.refit_section())
	return box


## A room the hub hasn't built yet: dimmed, with a padlock and what to build.
func _make_locked_room(room: Room) -> PanelContainer:
	var box := PanelContainer.new()
	box.custom_minimum_size = Vector2(ROOM_WIDTH, 110)
	box.add_theme_stylebox_override("panel", UiStyle.box_style(LOCKED_COLOR, ROOM_BORDER, 1, 6))
	var lock_text := player.get_room_lock_text(room)
	box.tooltip_text = "Locked: %s (Buildings panel, B).\n\n%s" % [lock_text, room.description]
	box.set_drag_forwarding(Callable(), _can_drop.bind(room, null), _drop.bind(room, null))
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override("separation", 4)
	box.add_child(column)
	var top := HBoxContainer.new()
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var lock := TextureRect.new()
	lock.texture = UiStyle.svg_texture(PADLOCK_SVG)
	lock.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	lock.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(lock)
	var heading := UiStyle.heading(room.display_name)
	heading.modulate = Color(1, 1, 1, 0.5)
	top.add_child(heading)
	column.add_child(top)
	var note := _small_text("Locked - %s." % lock_text)
	note.custom_minimum_size.x = ROOM_WIDTH - 20
	column.add_child(note)
	return box


func _room_style(room: Room) -> StyleBoxFlat:
	var border := BRIEFING_BORDER if room.id == MissionBriefingRoom.ID else ROOM_BORDER
	return UiStyle.box_style(ROOM_COLOR, border, 1, 6)


## A draggable card for a unit: name, HP and what it's doing.
func _make_unit_card(unit: Unit, room: Room) -> PanelContainer:
	var card := _card(unit.body_color)
	var guard := unit is GuardUnit  # Looks after itself: can't be moved.
	var tip := "%s (%s)\n%s" % [unit.display_name, Unit.get_type_name(unit.unit_type), unit.get_status_text()]
	if guard:
		tip += "\nGuards take no orders: they go on QRF, and to the Guard Room to heal, by themselves."
	else:
		tip += "\nDrag to another room to move it."
		if unit in room.get_healing_queue(player):
			tip += "\nDrag onto another injured unit here to move it to that place in the healing queue."
		card.mouse_default_cursor_shape = Control.CURSOR_DRAG
	card.tooltip_text = tip
	card.set_drag_forwarding(Callable() if guard else _drag_unit.bind(unit, card), _can_drop.bind(room, unit), _drop.bind(room, unit))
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
	lines.add_child(_small_text(_activity_text(unit)))
	if not guard and unit in room.get_healing_queue(player):
		lines.add_child(_skip_healing_button(unit))
	return card


## Skip healing for hurt `unit` in a Med Bay or Garage: it leaves unhealed and
## gets on with what it would do once healed (see Player.skip_healing()).
func _skip_healing_button(unit: Unit) -> Button:
	var repair := unit.unit_type == Unit.UnitType.ARMOUR
	var b := UiStyle.make_button("Skip repair" if repair else "Skip healing",
		func() -> void: hud.skip_healing_requested.emit(unit))
	b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	var refusal := player.get_skip_healing_refusal(unit)
	b.disabled = refusal != ""
	b.tooltip_text = ("Can't: %s.\n\n" % refusal if refusal != "" else "") + \
		"%s leaves now, still hurt (HP %d/%d), and does whatever it would once %s: waits for orders, rejoins its duty or group, or heads back to its base. Next time it comes home hurt it's %s as usual." % [
			unit.display_name, unit.get_shown_health(), unit.max_health, "repaired" if repair else "healed", "repaired" if repair else "healed"]
	return b


## The battle group `unit` leads (its star) or belongs to, or null.
func _group_of(unit: Unit) -> BattleGroupUnit:
	if unit is BattleGroupUnit:
		return unit as BattleGroupUnit
	if unit.battle_group_id != 0:
		return player.battle_groups.get_group_of(unit)
	return null


## A battle group's block in `room` (whose units are `in_room`): a heading
## for the group, then a small one-line row for each of its units here
## (name and HP). It drags as a whole - as the star, when the star is here;
## without the star it can't be dragged (its units go where the group does).
func _make_group_block(group: BattleGroupUnit, room: Room, in_room: Array[Unit]) -> PanelContainer:
	var card := _card(group.body_color)
	var star_here := group in in_room
	var members := player.battle_groups.get_members(group)
	var here: Array[Unit] = []
	var queue := room.get_healing_queue(player)
	for u in members:
		if u in in_room and not u in queue:
			here.append(u)
	var lines: VBoxContainer = card.get_child(0)
	var top := HBoxContainer.new()
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lines.add_child(top)
	var name_label := Label.new()
	name_label.text = group.display_name
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(name_label)
	var count := Label.new()
	count.text = "%d unit%s" % [members.size(), "" if members.size() == 1 else "s"]
	count.add_theme_font_size_override("font_size", 12)
	count.modulate = Color(1, 1, 1, 0.6)
	top.add_child(count)
	if star_here:
		lines.add_child(_small_text(_activity_text(group)))
	for u in here:
		lines.add_child(_make_member_row(u))
	var away := members.size() - here.size()
	if away > 0:
		lines.add_child(_small_text("+%d elsewhere" % away if not here.is_empty() or star_here else "Its units are elsewhere"))
	var tip := PackedStringArray([group.display_name + (": " + group.get_status_text() if star_here else "")])
	for u in members:
		tip.append("  %s (HP %d/%d) - %s" % [u.display_name, u.get_shown_health(), u.max_health, u.get_status_text()])
	if star_here:
		tip.append("Drag to another room to move the group.")
		card.mouse_default_cursor_shape = Control.CURSOR_DRAG
		card.set_drag_forwarding(_drag_unit.bind(group, card), _can_drop.bind(room, null), _drop.bind(room, null))
	else:
		tip.append("Its star is in the %s - drag the star to move the group." % player.get_room(group.room_id).display_name
			if group.state == Unit.State.IN_HUB else "Its star is out on the map.")
		card.set_drag_forwarding(Callable(), _can_drop.bind(room, null), _drop.bind(room, null))
	card.tooltip_text = "\n".join(tip)
	return card


## One small line in a battle group's block: a dot in the unit's colour, its
## name and its HP (red when hurt).
func _make_member_row(unit: Unit) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 5)
	var dot := ColorRect.new()
	dot.color = unit.body_color
	dot.custom_minimum_size = Vector2(6, 6)
	dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(dot)
	var name_label := Label.new()
	name_label.text = unit.display_name
	name_label.add_theme_font_size_override("font_size", 12)
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(name_label)
	var hp := Label.new()
	hp.text = "%d/%d" % [unit.get_shown_health(), unit.max_health]
	hp.add_theme_font_size_override("font_size", 11)
	if unit.is_injured():
		hp.add_theme_color_override("font_color", Color(1.0, 0.45, 0.35))
	else:
		hp.modulate = Color(1, 1, 1, 0.6)
	row.add_child(hp)
	return row


## A greyed-out card for a unit in training (can't be dragged).
func _make_training_card(index: int, room: Room) -> PanelContainer:
	var order := player.training_queue[index]
	var card := _card(Color(0.5, 0.5, 0.5))
	card.modulate = Color(1, 1, 1, 0.55)
	card.tooltip_text = "Being trained. It joins Mission Briefing when it's ready."
	card.set_drag_forwarding(Callable(), _can_drop.bind(room, null), _drop.bind(room, null))
	var lines: VBoxContainer = card.get_child(0)
	var name_label := Label.new()
	name_label.text = "%s (in training)" % order.blueprint.unit_name
	lines.add_child(name_label)
	var status := "Training - %d turn(s) left" % order.turns_left if index == 0 \
		else "Queued - training starts after the one ahead"
	lines.add_child(_small_text(status))
	return card


## An empty card with a stripe of `stripe` colour down its left side; add
## lines to its VBoxContainer (child 0).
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
	return label


## What a unit is doing in its room. Units with a mission (Airlock, QRF)
## describe their mission instead.
func _activity_text(unit: Unit) -> String:
	if unit.mission:
		return unit.mission.get_deploying_text() if unit.state == Unit.State.DEPLOYING \
			else unit.mission.get_progress_text()
	return player.get_room(unit.room_id).get_activity_text(unit)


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
	_drag_hint.text = "Drop on a room"
	_drag_hint.modulate = Color(1, 1, 1, 0.7)
	lines.add_child(_drag_hint)
	preview.modulate = Color(1, 1, 1, 0.92)
	card.set_drag_preview(preview)
	_show_drop_targets(unit)
	return {"hub_unit": unit.id}


## Lights up every room `unit` could be dropped in (green) and crosses out
## the rest. (The HUD rebuilds the panel when the drag ends, clearing it.)
func _show_drop_targets(unit: Unit) -> void:
	for room_id in _room_boxes:
		var box: PanelContainer = _room_boxes[room_id]
		if room_id == unit.room_id:
			continue
		if player.get_room_move_refusal(unit, room_id) == "":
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


func _dragged_unit(data: Variant) -> Unit:
	if data is Dictionary and data.has("hub_unit") and player:
		return player.get_unit(int(data["hub_unit"]))
	return null


## `onto` is the unit whose card it's over, if any (for reordering healing).
func _can_drop(_at: Vector2, data: Variant, room: Room, onto: Unit) -> bool:
	var unit := _dragged_unit(data)
	if unit == null:
		return false
	var queue_index := _healing_swap_index(unit, room, onto)
	if queue_index >= 0:
		_set_drag_hint("Move to %s in the healing queue (%s's place)" % [
			Words.ordinal(queue_index + 1), onto.display_name], true)
		return true
	if unit.room_id == room.id:
		_set_drag_hint("Already in the %s" % room.display_name, false)
		return false
	var reason := player.get_room_move_refusal(unit, room.id)
	if reason != "":
		_set_drag_hint("Can't go to the %s: %s" % [room.display_name, reason], false)
		return false
	var note := " (calls off its mission)" if unit.mission else ""
	if room is QrfRoom:
		_set_drag_hint("Put on QRF duty%s" % note, true)
		return true
	_set_drag_hint("Move to the %s%s" % [room.display_name, note], true)
	return true


func _drop(_at: Vector2, data: Variant, room: Room, onto: Unit) -> void:
	var unit := _dragged_unit(data)
	if unit == null:
		return
	var queue_index := _healing_swap_index(unit, room, onto)
	if queue_index >= 0:
		hud.heal_order_requested.emit(unit, queue_index)
	else:
		hud.room_move_requested.emit(unit, room.id, 0)


## Where `unit` goes in the healing queue if dropped on `onto`'s card - both
## waiting to heal in this room - or -1 if that isn't a reorder.
func _healing_swap_index(unit: Unit, room: Room, onto: Unit) -> int:
	if onto == null or onto == unit or unit.room_id != room.id:
		return -1
	var queue := room.get_healing_queue(player)
	if not unit in queue:
		return -1
	return queue.find(onto)


func _set_drag_hint(text: String, ok: bool) -> void:
	if not is_instance_valid(_drag_hint):
		return
	_drag_hint.text = text
	_drag_hint.modulate = Color.WHITE
	_drag_hint.add_theme_color_override("font_color", CAN_DROP_COLOR if ok else CANT_DROP_COLOR)



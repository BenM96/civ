class_name Hud
extends CanvasLayer
## On-screen UI. Built in code to keep scenes simple.
##
## Layout:
##   - Top bar: turn, resources, hint/help, auto-end toggle, End Turn.
##   - Bottom bar: an icon button per section (Central Hub, Mission
##     Briefing, Battle Groups, Field, Training, Buildings, Research), then
##     the event log's button. Clicking one opens that section in a panel
##     just above the bar; clicking it again closes it. Hovering one shows
##     its name in the info box.
##   - Event log (top right) and hovered-tile info (bottom right).
##
## This file is the frame: the bars, the section panel, popups, the log and
## the tile info. What each section shows lives in its own HudPanel script
## (central_hub_panel.gd, mission_briefing_panel.gd, battle_groups_panel.gd,
## field_panel.gd, training_panel.gd, buildings_panel.gd, research_panel.gd,
## and fob_panel.gd - opened by clicking one of your FOBs, not from the bar),
## and the shared look in UiStyle. Battle replays are BattleView.
##
## The HUD never changes the game itself: buttons emit the signals below,
## which the game turns into orders.

signal end_turn_requested
## kind is a mission id understood by the game, e.g. "move" or "harvest".
signal mission_requested(unit: Unit, kind: String, repeats: int)
## The mission (and repeats) picked for `unit` in Mission Briefing changed:
## if its target is being picked on the map, that now picks for the new one
## (see TargetingController.change_order()).
signal mission_choice_changed(unit: Unit, kind: String, repeats: int)
signal cancel_mission_requested(unit: Unit)
## Asks the game to centre the camera on a unit.
signal focus_requested(unit: Unit)
## Asks to move a unit in the hub to another of its rooms (see Room).
signal room_move_requested(unit: Unit, room_id: String, turns: int)
## RTB: every unit is to drop its mission and come home.
signal recall_all_requested
## Recall: one unit out on the map is to drop its mission and come home.
signal recall_requested(unit: Unit)
## The Central Hub panel's Regroup button (see Player.start_regroup()).
signal regroup_requested
## Asks to put a unit in the hub into battle group `number` (see BattleGroups).
signal battle_group_join_requested(unit: Unit, number: int)
## Asks to take a unit in the hub out of its battle group.
signal battle_group_leave_requested(unit: Unit)
## Air Command: put aircraft `unit` on `duty` (see Orders.air_duty()).
signal air_duty_requested(unit: Unit, duty: String)
## A blockers-list entry (see set_blockers()) with a map location was clicked.
signal location_requested(h: Vector2i)
## An event banner (see Notices) has just come on screen.
signal notice_shown(notice: Dictionary)
## Asks to move a unit to `index` in its room's healing queue (see Room).
signal heal_order_requested(unit: Unit, index: int)
## Sally out from our besieged hub, FOB or depot at `h` (`on`), or call it
## off (see Sallies).
signal sally_requested(h: Vector2i, on: bool)
## Idle Builders keep our FOB or depot at `h` repaired (`on`), or stop (see
## Fobs.set_repair_request()).
signal repair_request_requested(h: Vector2i, on: bool)
## Send a hurt unit from its FOB or depot to the hub to heal, or a battle
## group's hurt units there (see Player.send_to_heal_at_hub()).
signal heal_at_hub_requested(unit: Unit)
## Take a hurt unit out of its Med Bay or Garage unhealed (see
## Player.skip_healing()).
signal skip_healing_requested(unit: Unit)
## A battle group stops waiting for its regroup (see BattleGroups.skip_regroup()).
signal skip_regroup_requested(group: Unit)
## Repair 1 of the hub's health (see Player.repair_hub()).
signal repair_hub_requested
## Emitted when the section panel closes.
signal hub_panel_closed
## A section stopped being shown (closed, or another one opened instead).
## A panel was opened (see open_section()).
signal section_opened(section: Section)
signal section_closed(section: Section)
signal train_requested(blueprint: UnitBlueprint)
signal cancel_training_requested(index: int)
## Asks to build a hub building (see Building), by id.
signal build_building_requested(building_id: String)
## Asks to call off a building under construction (Player.building_queue).
signal cancel_building_requested(index: int)
## Asks to research a tech (see Tech), by id.
signal research_requested(tech_id: String)
## Asks to call off research paid for this turn.
signal cancel_research_requested(tech_id: String)
signal auto_end_toggled(enabled: bool)
## TESTING ONLY - remove before release. The menu's "+50 of every
## resource" button was pressed.
signal debug_resources_requested
## TESTING ONLY - remove before release. The menu's "Unlock every tech"
## button was pressed.
signal debug_all_techs_requested
## The menu's Save game / Load game buttons (see GameMenu).
signal save_requested
signal load_requested
## The menu's tutorial tips button turned tips on or off (see Tutorials).
signal tips_toggled(on: bool)
## The player closed the winner popup with Keep Playing.
signal popup_closed

## The bottom-bar sections, in the order their buttons appear.
enum Section { NONE, HUB, BRIEFING, FIELD, TRAINING, BUILDINGS, RESEARCH, FOB, GROUPS, AIR }

const MAX_LOG_LINES := 8
## Shows or hides the event log.
const EVENTS_KEY := KEY_E
const BOTTOM_BAR_HEIGHT := 78.0
## Room kept clear above an open section panel (for the top bar).
const TOP_CLEARANCE := 64.0
## Width of the section panel's scroll bar, added when the panel scrolls.
const SCROLL_BAR_ROOM := 14.0
const PANEL_WIDTH := 380.0
## Biomass below zero, and bad news in banners.
const SHORT_COLOR := Color(1.0, 0.4, 0.35)

var _log_label: Label
var _log_lines: PackedStringArray = []
## The event log window (top right), shown or hidden by EVENTS_KEY.
var _log_panel: PanelContainer
## What's stopping auto-skip (see set_blockers()), under the event log.
var _blockers_panel: PanelContainer
var _blockers_list: VBoxContainer
## The entries on show, so the list is only rebuilt when they change.
var _blockers_shown: Array = []
var _tile_panel: PanelContainer
var _tile_label: Label

## Section -> HudPanel
var _panels: Dictionary = {}
var _section_panel: PanelContainer
var _section_title: Label
var _section_list: VBoxContainer
## Scrolls the section's contents once they'd run off the top of the screen;
## the title row (with any of the panel's header buttons) stays put.
var _section_scroll: ScrollContainer
## The panel's own header buttons (HudPanel.fill_header()), left of the X.
var _section_header_extras: HBoxContainer
## The section whose scroll position _section_scroll holds.
var _scrolled_section := Section.NONE
var _section := Section.NONE

var _player: Player
## The bars along the top and bottom (see HudTopBar, HudBottomBar).
var top_bar: HudTopBar
var bottom_bar: HudBottomBar
## The popups and event banners (see HudPopups).
var popups: HudPopups
## The box beside our units when they're clicked on the map (see UnitPopup).
var unit_popup: UnitPopup
## The Escape menu (see GameMenu).
var game_menu: GameMenu


func _ready() -> void:
	popups = HudPopups.new(self)
	add_child(popups)
	_make_panels()
	_build()


## One HudPanel per section. To add a section, add it to Section and here.
func _make_panels() -> void:
	_panels[Section.BRIEFING] = MissionBriefingPanel.new(self)
	_panels[Section.HUB] = CentralHubPanel.new(self)
	_panels[Section.GROUPS] = BattleGroupsPanel.new(self)
	_panels[Section.FIELD] = FieldPanel.new(self)
	_panels[Section.TRAINING] = TrainingPanel.new(self)
	_panels[Section.BUILDINGS] = BuildingsPanel.new(self)
	_panels[Section.RESEARCH] = ResearchPanel.new(self)
	_panels[Section.FOB] = FobPanel.new(self)
	_panels[Section.AIR] = AirCommandPanel.new(self)  # Last: far right of the bar.


func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo or popups.game_over or is_popup_open():
		return
	for section in _panels:
		if not _panels[section].on_bottom_bar:
			continue
		if key.keycode == _panels[section].shortcut:
			toggle_section(section)
			get_viewport().set_input_as_handled()
			return
	if key.keycode == EVENTS_KEY:
		_log_panel.visible = not _log_panel.visible
		get_viewport().set_input_as_handled()


# --- Public API ------------------------------------------------------------

## Connects the HUD to the player whose units, training and buildings it shows.
func set_player(player: Player) -> void:
	if _player == player:
		return
	if _player:
		for s in [_player.units_changed, _player.inventory_changed, _player.training_changed, _player.buildings_changed, _player.research_changed]:
			if s.is_connected(refresh):
				s.disconnect(refresh)
	_player = player
	_player.units_changed.connect(refresh)
	_player.inventory_changed.connect(refresh)
	_player.training_changed.connect(refresh)
	_player.buildings_changed.connect(refresh)
	_player.research_changed.connect(refresh)
	refresh()


## Which panel is open (Section.NONE for none).
func get_open_section() -> Section:
	return _section


## Opens the Central Hub section for `player` (used when the hub is clicked
## on the map).
func show_hub(player: Player) -> void:
	set_player(player)
	open_section(Section.HUB)


## Opens the FOB panel for our FOB at `h` (used when it's clicked on the map).
func show_fob(player: Player, h: Vector2i) -> void:
	set_player(player)
	var panel := _panels[Section.FOB] as FobPanel
	if _section == Section.FOB and panel.fob != h:
		section_closed.emit(Section.FOB)  # Leaving the one shown.
	panel.fob = h
	panel.title = "%s at (%d, %d)" % ["Supply Depot" if player.fobs.is_depot(h) else "FOB", h.x, h.y]
	if _section == Section.FOB:
		refresh()
	else:
		open_section(Section.FOB)


## The FOB or depot the FOB panel shows (or last showed).
func get_fob_shown() -> Vector2i:
	return (_panels[Section.FOB] as FobPanel).fob


func hide_hub() -> void:
	close_section()


## Opens the box beside `units` (ours, out on the map - see UnitPopup).
func show_unit_popup(player: Player, units: Array[Unit]) -> void:
	set_player(player)
	unit_popup.open(units)


func hide_unit_popup() -> void:
	unit_popup.close()


func open_section(section: Section) -> void:
	if section == Section.NONE:
		close_section()
		return
	if _section != Section.NONE and _section != section:
		section_closed.emit(_section)
	var was := _section
	_section = section
	_section_panel.visible = true
	refresh()
	if was != section:
		section_opened.emit(section)


func close_section() -> void:
	if _section == Section.NONE:
		return
	var closed := _section
	_section = Section.NONE
	_scrolled_section = Section.NONE  # Reopened panels start at the top.
	section_closed.emit(closed)
	_section_panel.visible = false
	_update_section_buttons()
	hub_panel_closed.emit()


func toggle_section(section: Section) -> void:
	if _section == section:
		close_section()
	else:
		open_section(section)


func set_turn(turn: int) -> void:
	top_bar.set_turn(turn)
	refresh()


## The top bar's resources, command points and End Turn button: see
## HudTopBar.
func set_inventory(inventory: Dictionary, income: Dictionary = {}, gold_cap := -1) -> void:
	top_bar.set_inventory(inventory, income, gold_cap)


func set_command_points(held: int, total: int, initiative: int) -> void:
	top_bar.set_command_points(held, total, initiative)


func set_next_turn_hint(show_next: bool, why: String, skipping := false) -> void:
	top_bar.set_next_turn_hint(show_next, why, skipping)


## A network game, with our turn ended: see HudTopBar.set_waiting().
func set_waiting(names: PackedStringArray) -> void:
	top_bar.set_waiting(names)


func show_game_over(title: String, message: String, color: Color, won := false) -> void:
	popups.show_game_over(title, message, color, won)


func show_winner(title: String, message: String, color: Color) -> void:
	popups.show_winner(title, message, color)


func show_notice(notice: Dictionary) -> void:
	popups.show_notice(notice)


func show_colony_destroyed(other: String) -> void:
	popups.show_colony_destroyed(other)


func show_starvation(report: Dictionary) -> void:
	popups.show_starvation(report)


## True while a popup (winner, game over, a tutorial tip...) or the menu is
## covering the screen.
func is_popup_open() -> bool:
	return popups.is_popup_open() or (game_menu != null and game_menu.is_open())


## Replays a battle (see Combat) on a screen of its own and waits for it to
## finish. Returns true if the player chose to skip every remaining battle.
## Assaults play as battles too (BattleView); bombing and demolition of
## hubs, FOBs and depots have their own replay (StrikeView).
## Replays in one place play as a run (see Game._show_battles()): `area` is
## every tile of the run and `tiles` what stands on those this report's
## snapshot doesn't cover, so each replay of the run draws the same area the
## same way, and the next takes over the screen the moment one ends - it
## looks like one replay. `zoom`: it opens by growing out of where its tiles
## are on the map (the first of a run).
func play_battle(report: Dictionary, map: HexMap, area: Array = [], tiles: Dictionary = {}, zoom := false) -> bool:
	close_section()
	var kind: String = report.get("kind", "battle")
	var view: Control
	if kind == "demolish" or kind == "bomb" or kind == "capture":
		view = StrikeView.new()
	else:
		view = BattleView.new()
	view.set("shown_area", area)
	view.set("extra_tiles", tiles)
	view.call("setup", report, map)
	view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if zoom:
		view.modulate.a = 0.0  # Until it's laid out, to grow out of the map.
	add_child(view)
	popups.raise_popup()  # Game over / winner stays on top.
	if zoom:
		await _zoom_in(view, map, area if not area.is_empty() else report["hexes"])
	view.call("play")
	var skip_rest: bool = await Signal(view, "finished")
	remove_child(view)  # Gone at once, so the next of a run takes over cleanly.
	view.queue_free()
	return skip_rest


## How long a replay takes to grow out of the map.
const ZOOM_IN_TIME := 0.55


## Grows `view` from where tiles `hexes` are on the map to filling the
## screen, fading in as it goes.
func _zoom_in(view: Control, map: HexMap, hexes: Array) -> void:
	await get_tree().process_frame  # Laid out at full size first.
	var to: Rect2 = view.call("get_area_rect", hexes)
	var xf := get_viewport().get_canvas_transform()
	var from := Rect2(xf * map.hex_to_world(hexes[0]), Vector2.ZERO)
	for h: Vector2i in hexes:
		for corner in Hex.corners(map.hex_to_world(h), map.hex_size * map.global_scale.x):
			from = from.expand(xf * corner)
	if to.size.x <= 1.0 or from.size.x <= 1.0:
		view.modulate.a = 1.0
		return
	var s := from.size.x / to.size.x
	view.pivot_offset = to.get_center()
	view.scale = Vector2(s, s)
	view.position = from.get_center() - to.get_center()
	var tween := view.create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.tween_property(view, "scale", Vector2.ONE, ZOOM_IN_TIME)
	tween.tween_property(view, "position", Vector2.ZERO, ZOOM_IN_TIME)
	tween.tween_property(view, "modulate:a", 1.0, ZOOM_IN_TIME * 0.6)
	await tween.finished
	view.pivot_offset = Vector2.ZERO


## What to show in the info box (bottom right) while the mouse is over the
## HUD instead of the map: a bottom-bar button's name, shortcut and count, or
## "" (over any other part of the HUD, or none of it). Sets `over_hud` in
## the result: whether the mouse is over the HUD at all (so not the map).
func get_hover_info() -> Dictionary:
	var hovered := get_viewport().gui_get_hovered_control()
	if hovered == null:
		return {"over_hud": false, "text": ""}
	return {"over_hud": true, "text": bottom_bar.get_button_info(hovered, _panels)}


func set_tile_info(text: String) -> void:
	_tile_label.text = text
	_tile_panel.visible = text != ""


func set_hint(text: String) -> void:
	top_bar.set_hint(text)


## A drag in the Central Hub (or an FOB) lights up rooms; redraw the panel
## when it ends to clear them (whether or not the unit was dropped anywhere).
func _notification(what: int) -> void:
	if what == NOTIFICATION_DRAG_END and _section in [Section.HUB, Section.FOB, Section.GROUPS, Section.AIR]:
		refresh.call_deferred()


func log_event(message: String) -> void:
	_log_lines.append(message)
	while _log_lines.size() > MAX_LOG_LINES:
		_log_lines.remove_at(0)
	_log_label.text = "\n".join(_log_lines)


## Re-reads the player: bottom-bar counts always, the open panel's contents
## if one is open.
func refresh() -> void:
	_update_section_buttons()
	if unit_popup:
		unit_popup.refresh()
	if _player == null or _section == Section.NONE:
		return
	var panel: HudPanel = _panels[_section]
	_section_title.text = panel.title
	# Keep the scroll position when the same panel is rebuilt (it is after
	# every change), but start a newly opened one at the top.
	var keep_scroll := _section_scroll.scroll_vertical if _section == _scrolled_section else 0
	_scrolled_section = _section
	for child in _section_list.get_children():
		_section_list.remove_child(child)
		child.queue_free()
	for child in _section_header_extras.get_children():
		_section_header_extras.remove_child(child)
		child.queue_free()
	_section_panel.custom_minimum_size.x = panel.panel_width
	panel.player = _player
	panel.list = _section_list
	panel.fill()
	panel.fill_header(_section_header_extras)
	_fit_section_panel.call_deferred()
	_restore_scroll.call_deferred(keep_scroll)


func _restore_scroll(value: int) -> void:
	await get_tree().process_frame  # After the new contents are laid out.
	_section_scroll.scroll_vertical = value


## Re-sizes the open section panel after its contents changed size (e.g. a
## box sized itself once its cards were laid out).
func refit_section() -> void:
	_fit_section_panel.call_deferred()


## Sizes the section panel to its contents (so it shrinks again too), kept
## pinned just above the bottom bar on the left (on the right for a
## HudPanel.on_right panel). If that would run up under the top bar, the
## contents scroll instead (the title row stays visible).
func _fit_section_panel() -> void:
	var content := _section_list.get_combined_minimum_size().y
	_section_scroll.custom_minimum_size.y = content
	var panel: HudPanel = _panels.get(_section)
	var on_right := panel != null and panel.on_right
	# On the right it runs the full height (over the event log and "Waiting
	# on you"), clear of the round End Turn button.
	var bottom := BOTTOM_BAR_HEIGHT + (18.0 if on_right else 8.0)
	var top := TOP_CLEARANCE
	var room := get_viewport().get_visible_rect().size.y - bottom - top
	var overflow := _section_panel.get_combined_minimum_size().y - room
	var scrolling := overflow > 0
	if on_right:
		# Always the full height: its wrapping rows only know their height
		# once laid out, so it doesn't size itself to them.
		_section_scroll.custom_minimum_size.y = maxf(content - overflow, 80)
	elif scrolling:
		_section_scroll.custom_minimum_size.y = maxf(content - overflow, 80)
	var width := panel.panel_width if panel else PANEL_WIDTH
	_section_panel.custom_minimum_size.x = width + (SCROLL_BAR_ROOM if scrolling else 0.0)
	var s := _section_panel.get_combined_minimum_size()
	var side := 1.0 if on_right else 0.0
	_section_panel.anchor_left = side
	_section_panel.anchor_right = side
	_section_panel.offset_left = -12 - s.x if on_right else 12.0
	_section_panel.offset_right = -12.0 if on_right else 12 + s.x
	_section_panel.offset_bottom = -bottom
	_section_panel.offset_top = _section_panel.offset_bottom - s.y


func _update_section_buttons() -> void:
	bottom_bar.update_buttons(_panels, _player, _section)


## Fills the "Waiting on you" list down the right: what's stopping idle
## turns being skipped. Each entry is {"text": String, and either "section":
## Section (opens that panel when clicked) or "at": Vector2i (centres the
## map there - see location_requested), and optionally "dimmed": true (greyed
## out - something already seen that doesn't stop auto-skip)}. `idle_note` is
## shown when nothing in the list stops auto-skip. Only rebuilds when
## something changed.
func set_blockers(entries: Array, idle_note: String) -> void:
	var shown := entries.duplicate()
	shown.append(idle_note)
	if shown == _blockers_shown:
		return
	_blockers_shown = shown
	for child in _blockers_list.get_children():
		_blockers_list.remove_child(child)
		child.queue_free()
	if entries.all(func(entry: Dictionary) -> bool: return entry.get("dimmed", false)):
		var note := Label.new()
		note.text = idle_note
		note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		note.custom_minimum_size.x = 290
		note.modulate = Color(1, 1, 1, 0.6)
		_blockers_list.add_child(note)
	for entry: Dictionary in entries:
		var on_click: Callable
		if entry.has("at"):
			var h: Vector2i = entry["at"]
			on_click = func() -> void: location_requested.emit(h)
		elif entry.has("open"):
			on_click = entry["open"]
		else:
			var section: Section = entry["section"]
			on_click = func() -> void: open_section(section)
		var b := UiStyle.make_button(entry["text"], on_click)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		b.custom_minimum_size.x = 290
		b.tooltip_text = "Show me" if entry.has("at") else ("Open its panel" if entry.has("open") else "Open %s" % _panels[entry["section"]].title)
		if entry.get("dimmed", false):
			b.modulate = Color(1, 1, 1, 0.45)
			b.tooltip_text += " (you've seen this - it won't stop idle turns being skipped until something new turns up)"
		_blockers_list.add_child(b)


# --- Construction ----------------------------------------------------------

func _build() -> void:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	top_bar = HudTopBar.new(self)
	root.add_child(top_bar)
	# The round End Turn button: in the bottom right corner, over the right
	# end of the bottom bar (drawn after it - see below), its caption beside it.
	_pin(top_bar.end_turn_button, Vector2(1, 1), Vector2(-10, -5),
		Control.GROW_DIRECTION_BEGIN, Control.GROW_DIRECTION_BEGIN)
	root.add_child(top_bar.end_turn_button)

	# Section panel: sits just above the bottom bar on the left, grows upward.
	_section_panel = PanelContainer.new()
	_pin(_section_panel, Vector2(0, 1), Vector2(12, -BOTTOM_BAR_HEIGHT - 8),
		Control.GROW_DIRECTION_END, Control.GROW_DIRECTION_BEGIN)
	_section_panel.custom_minimum_size = Vector2(PANEL_WIDTH, 0)
	_section_panel.add_theme_stylebox_override("panel",
		UiStyle.box_style(Color(0.1, 0.07, 0.07, 0.94), Color(0.4, 0.85, 1.0, 0.6), 2, 8))
	_section_panel.visible = false
	root.add_child(_section_panel)
	var box := VBoxContainer.new()
	_section_panel.add_child(box)
	var header := HBoxContainer.new()
	box.add_child(header)
	_section_title = Label.new()
	_section_title.add_theme_font_size_override("font_size", 20)
	_section_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(_section_title)
	_section_header_extras = HBoxContainer.new()
	_section_header_extras.add_theme_constant_override("separation", 8)
	header.add_child(_section_header_extras)
	header.add_child(UiStyle.make_button("X", close_section))
	_section_scroll = ScrollContainer.new()
	_section_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(_section_scroll)
	_section_list = VBoxContainer.new()
	_section_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_section_scroll.add_child(_section_list)

	# Event log (top right)
	# Right column (top right): the event log, then what's stopping turns
	# being skipped.
	var right := VBoxContainer.new()
	# A panel on the right moves down or up as the event log grows or shrinks.
	_pin(right, Vector2(1, 0), Vector2(-12, 52), Control.GROW_DIRECTION_BEGIN, Control.GROW_DIRECTION_END)
	right.mouse_filter = Control.MOUSE_FILTER_IGNORE
	right.add_theme_constant_override("separation", 8)
	root.add_child(right)
	var log_panel := PanelContainer.new()
	_log_panel = log_panel
	log_panel.visible = false  # Starts minimised (EVENTS_KEY shows it).
	log_panel.custom_minimum_size = Vector2(300, 0)
	log_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	log_panel.add_theme_stylebox_override("panel", UiStyle.box_style(Color(0.1, 0.07, 0.07, 0.8), Color(1, 1, 1, 0.1), 1, 6))
	right.add_child(log_panel)
	var log_box := VBoxContainer.new()
	log_panel.add_child(log_box)
	var log_title := Label.new()
	log_title.text = "Events"
	log_box.add_child(log_title)
	_log_label = Label.new()
	_log_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_log_label.modulate = Color(1, 1, 1, 0.8)
	log_box.add_child(_log_label)

	_blockers_panel = PanelContainer.new()
	_blockers_panel.custom_minimum_size = Vector2(300, 0)
	_blockers_panel.add_theme_stylebox_override("panel", UiStyle.box_style(Color(0.1, 0.07, 0.07, 0.8), Color(1.0, 0.75, 0.3, 0.35), 1, 6))
	right.add_child(_blockers_panel)
	var blockers_box := VBoxContainer.new()
	_blockers_panel.add_child(blockers_box)
	var blockers_title := Label.new()
	blockers_title.text = "Waiting on you"
	blockers_title.tooltip_text = "What's stopping idle turns being skipped. Click one to deal with it."
	blockers_title.mouse_filter = Control.MOUSE_FILTER_PASS
	blockers_box.add_child(blockers_title)
	_blockers_list = VBoxContainer.new()
	blockers_box.add_child(_blockers_list)

	# Hovered tile info (bottom right, above the bar)
	_tile_panel = PanelContainer.new()
	_pin(_tile_panel, Vector2(1, 1), Vector2(-12, -BOTTOM_BAR_HEIGHT - 18),  # Clear of the round button.
		Control.GROW_DIRECTION_BEGIN, Control.GROW_DIRECTION_BEGIN)
	_tile_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tile_panel.add_theme_stylebox_override("panel", UiStyle.box_style(Color(0.1, 0.07, 0.07, 0.85), Color(1, 1, 1, 0.1), 1, 6))
	root.add_child(_tile_panel)
	_tile_label = Label.new()
	_tile_panel.add_child(_tile_label)
	_tile_panel.visible = false

	bottom_bar = HudBottomBar.new(self, _panels)
	root.add_child(bottom_bar)
	root.move_child(bottom_bar, 1)  # Straight after the top bar.

	# The open section (e.g. the wide Central Hub) draws over the log and tile info.
	root.move_child(_section_panel, -1)

	unit_popup = UnitPopup.new(self)
	root.add_child(unit_popup)

	game_menu = GameMenu.new(self)
	add_child(game_menu)


## Anchors a control to a point on the screen; it grows from there as its
## content needs more room.
func _pin(c: Control, anchor: Vector2, offset: Vector2,
		grow_h: Control.GrowDirection, grow_v: Control.GrowDirection) -> void:
	c.anchor_left = anchor.x
	c.anchor_right = anchor.x
	c.anchor_top = anchor.y
	c.anchor_bottom = anchor.y
	c.offset_left = offset.x
	c.offset_right = offset.x
	c.offset_top = offset.y
	c.offset_bottom = offset.y
	c.grow_horizontal = grow_h
	c.grow_vertical = grow_v

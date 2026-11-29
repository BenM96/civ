class_name FobPanel
extends CentralHubPanel
## One of our FOBs, opened by clicking it on the map (no bottom-bar button):
## its health, whether it's linked to the hub, and the units based there
## (see Unit.base) - inside, out on a mission, or away healing at the hub -
## as cards like the Central Hub's.
##
## With Field Medicine researched, it heals like a hub room: a green box at
## the top holds the unit being healed now, and the injured units inside
## waiting to heal are listed next in healing order. Drag one onto another
## of them to change the order (a "heal_order" order, via
## hud.heal_order_requested).

## The FOB shown. Set by Hud.show_fob().
var fob := Vector2i.ZERO


func _init(p_hud: Hud) -> void:
	super(p_hud)
	title = "FOB"
	button_text = ""
	tooltip = ""
	shortcut = KEY_NONE
	on_bottom_bar = false
	panel_width = ROOM_WIDTH + 140


func fill() -> void:
	var tile := player.map.get_tile(fob)
	if tile == null or tile.structure != Structure.Type.FOB or tile.structure_owner != player.id:
		add_note("This FOB is gone.")
		return
	add(_make_fob_health_row())
	if player.fobs.get_health(fob) < FobBuildable.MAX_HEALTH:
		add_note("Damaged: give a Builder Repair FOB (%s each) to restore 1 health." % Cost.format(FobRepairBuildable.COST))
	if player.is_supply_connected(fob):
		add_note("Linked to the hub by belts: ground units can be based here (give them Rebase).")
	else:
		var warning := UiStyle.note("NOT linked to the hub - it can't be used as a base, and units based here are based at the hub again. Reconnect its belts to use it again.")
		warning.add_theme_color_override("font_color", CANT_DROP_COLOR)
		add(warning)

	var box := PanelContainer.new()
	box.add_theme_stylebox_override("panel", UiStyle.box_style(ROOM_COLOR, ROOM_BORDER, 1, 6))
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 4)
	box.add_child(column)
	add(box)

	var based: Array[Unit] = []
	var away: Array[Unit] = []  # Gone to the hub to heal; back here afterwards.
	for u in player.fobs.get_units(fob):
		var at_hub := u.is_in_hub() or (u.state == Unit.State.RETURNING and u.return_hex() == player.hex)
		if at_hub:
			away.append(u)
		else:
			based.append(u)
	var total := based.size() + away.size()
	column.add_child(UiStyle.heading("Based here" + ("  (%d)" % total if total > 0 else "")))

	var rate := player.fobs.get_heal_rate()
	var queue := player.fobs.get_healing_queue(fob)
	var healing_now: Array[Unit] = []
	if rate > 0:
		column.add_child(_small_text("Field Medicine: heals 1 infantry at a time, +%d HP a turn" % rate))
		if not queue.is_empty():
			healing_now.append(queue[0])
		column.add_child(_make_fob_healing_box(healing_now))
	else:
		column.add_child(_small_text("Research Field Medicine to heal infantry here."))
	# Waiting to heal first, in healing order; then everyone else.
	var shown: Array[Unit] = queue.duplicate()
	for u in based:
		if not u in shown:
			shown.append(u)
	for u in shown:
		if not u in healing_now:
			column.add_child(_make_fob_card(u, _fob_status(u)))
	for u in away:
		var where := "healing at the hub" if u.is_in_hub() else "heading to the hub to heal"
		var card := _make_fob_card(u, "Away: %s - back here afterwards" % where)
		card.modulate = Color(1, 1, 1, 0.6)
		column.add_child(card)
	if shown.is_empty() and away.is_empty():
		column.add_child(UiStyle.note("No units based here. Give a ground unit Rebase (Mission Briefing) and pick this FOB."))


## The FOB's health (enemy Infantry demolishing it or Bombers take 1 off; at
## 0 it's destroyed), as a bar like the hub's.
func _make_fob_health_row() -> HBoxContainer:
	var health := player.fobs.get_health(fob)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	row.tooltip_text = "Enemy Infantry next to the FOB demolish 1 health every %d turns, and each Bomber run takes 1; at 0 it's destroyed." % DemolitionBuildable.new().build_turns
	var label := Label.new()
	label.text = "FOB health %d/%d" % [health, FobBuildable.MAX_HEALTH]
	var share := float(health) / FobBuildable.MAX_HEALTH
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
	bar.max_value = FobBuildable.MAX_HEALTH
	bar.value = health
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(120, 14)
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(bar)
	return row


## The green box: the unit being healed now (or an empty place).
func _make_fob_healing_box(healing: Array[Unit]) -> PanelContainer:
	var box := PanelContainer.new()
	var style := UiStyle.box_style(Color(0.2, 0.75, 0.3, 0.12), Color(0.35, 1.0, 0.45, 0.9), 2, 6)
	style.set_content_margin_all(4)
	box.add_theme_stylebox_override("panel", style)
	var inner := VBoxContainer.new()
	inner.add_theme_constant_override("separation", CARD_GAP)
	inner.custom_minimum_size.y = _card_height
	box.add_child(inner)
	for u in healing:
		inner.add_child(_make_fob_card(u, _fob_status(u)))
	return box


## What a unit based here is doing, e.g. "Inside - Healing - HP 4/10 (+1 a
## turn)", "Inside, waiting for orders" or "Out: heading for the enemy at
## (3, 4)".
func _fob_status(u: Unit) -> String:
	if u.is_inside_fob():
		var healing := player.fobs.get_healing_text(u)
		if healing != "":
			return "Inside - " + healing
		if u.state == Unit.State.IN_HUB:
			return "Inside, waiting for orders" if u.needs_orders() else "Inside, waiting for its group's orders"
		if u.state == Unit.State.DEPLOYING:
			return "Inside, setting out at the end of the turn"
		return "Inside, standing by"
	if u.mission:
		return "Out: " + u.mission.get_progress_text().trim_prefix("QRF: ")
	if u.state == Unit.State.RETURNING:
		return "Heading back here"
	return "Rebasing here"


## A unit's card: name, HP and `status`. Cards in the healing queue can be
## dragged onto each other to reorder it.
func _make_fob_card(u: Unit, status: String) -> PanelContainer:
	var card := _card(u.body_color)
	var in_queue := u in player.fobs.get_healing_queue(fob)
	card.tooltip_text = "%s (%s)\n%s" % [u.display_name, Unit.get_type_name(u.unit_type), u.get_status_text()]
	if in_queue:
		card.tooltip_text += "\nDrag onto another injured unit here to move it to that place in the healing queue."
		card.mouse_default_cursor_shape = Control.CURSOR_DRAG
		card.set_drag_forwarding(_drag_unit.bind(u, card), _can_drop_fob.bind(u), _drop_fob.bind(u))
	var lines: VBoxContainer = card.get_child(0)
	var top := HBoxContainer.new()
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lines.add_child(top)
	var name_label := Label.new()
	name_label.text = u.display_name
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(name_label)
	var hp := Label.new()
	hp.text = "HP %d/%d" % [u.health, u.max_health]
	hp.add_theme_font_size_override("font_size", 12)
	if u.is_injured():
		hp.add_theme_color_override("font_color", Color(1.0, 0.45, 0.35))
	else:
		hp.modulate = Color(1, 1, 1, 0.6)
	top.add_child(hp)
	lines.add_child(_small_text(status))
	return card


func _can_drop_fob(_at: Vector2, data: Variant, onto: Unit) -> bool:
	var u := _dragged_unit(data)
	var index := _fob_swap_index(u, onto)
	if index < 0:
		_set_drag_hint("Drop on another injured unit here to reorder healing", false)
		return false
	_set_drag_hint("Move to %s in the healing queue (%s's place)" % [Words.ordinal(index + 1), onto.display_name], true)
	return true


func _drop_fob(_at: Vector2, data: Variant, onto: Unit) -> void:
	var u := _dragged_unit(data)
	var index := _fob_swap_index(u, onto)
	if index >= 0:
		hud.heal_order_requested.emit(u, index)


## Where `u` goes in this FOB's healing queue if dropped on `onto`'s card,
## or -1 if that isn't a reorder.
func _fob_swap_index(u: Unit, onto: Unit) -> int:
	if u == null or onto == null or u == onto:
		return -1
	var queue := player.fobs.get_healing_queue(fob)
	if not u in queue:
		return -1
	return queue.find(onto)


## No Regroup or RTB here.
func fill_header(_header: HBoxContainer) -> void:
	pass

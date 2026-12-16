class_name FobPanel
extends CentralHubPanel
## One of our FOBs or Supply Depots, opened by clicking it on the map (no
## bottom-bar button): its health, its Guards (with the Sally out button,
## greyed out unless it's besieged), and its rooms (see Fobs.get_rooms())
## holding the units inside, as cards like the Central Hub's - an FOB's
## QRF, Mission Briefing, Guard Room, Billet and Workshop; a depot's Guard
## Room and Billet. Both have an Airlock, where units given a
## mission wait to set out at the end of the turn (drag one out to call it
## off). Guards (Guard Room, QRF) can't be moved and have no buttons; the
## Medics and Mechanics at work show in the Billet and Workshop, with a
## Recall button. Units here on Garrison from elsewhere have a Recall button
## (home), and every hurt unit a Heal at hub button - a battle
## group's block too, for its hurt units here (to the hub and back - see
## HealAtHubMission, Player.send_to_heal_at_hub()). Drag a unit between
## rooms to take it off QRF or send it to be healed (a "move_room" order, via hud.room_move_requested). Units based here but
## out on a mission or away healing at the hub are listed underneath, and
## units on their way here on Garrison.
##
## The Billet (and Workshop) heal like a hub room while a Medic (Mechanic)
## is there: a green box at the top holds the units being healed now (one
## per Medic), and the Guard Room's holds the Guard healing there, and the injured units waiting are listed next in
## healing order. Drag one onto another of them to change the order (a
## "heal_order" order, via hud.heal_order_requested).
##
## A battle group's star and units in a room share one compact block, as in
## the hub (see _make_fob_group_block()).

## The FOB shown. Set by Hud.show_fob().
var fob := Vector2i.ZERO


func _init(p_hud: Hud) -> void:
	super(p_hud)
	title = "FOB"
	button_text = ""
	tooltip = ""
	shortcut = KEY_NONE
	on_bottom_bar = false
	panel_width = ROOM_WIDTH * 2 + GAP


func fill() -> void:
	var tile := player.map.get_tile(fob)
	if tile == null or not Fobs.is_base_type(tile.structure) or tile.structure_owner != player.id:
		_add_wrapped_note("It's gone.")
		return
	var depot := player.fobs.is_depot(fob)
	add(_make_fob_health_row())
	if player.fobs.get_health(fob) < FobBuildable.MAX_HEALTH:
		_add_wrapped_note("Damaged: give a Builder Repair (%s each) to restore 1 health." % Cost.format(FobRepairBuildable.COST))
	add(_make_repair_request_button())
	add(make_guard_row(fob))
	add_siege_rows(fob)
	if depot:
		_add_wrapped_note("Nobody is based at a Supply Depot but its Guards. Send ground units here on Garrison (Mission Briefing): they wait in the Billet for %d turns, defending it if it's stormed, then go home. Recall one to send it home sooner." % GuardMission.TURNS)
	else:
		_add_wrapped_note("Ground units can be based here (give them Rebase), or come for %d turns on Garrison. Drag units between rooms." % GuardMission.TURNS)

	_room_boxes.clear()
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", GAP)
	grid.add_theme_constant_override("v_separation", GAP)
	for room_id: String in player.fobs.get_rooms(fob):
		var box := _make_fob_room(room_id)
		_room_boxes[room_id] = box
		grid.add_child(box)
	add(grid)

	# Based here but not inside: out on a mission, or gone to the hub to heal.
	var away: Array[Unit] = []
	for u in player.fobs.get_units(fob):
		if not u.is_inside_fob():
			away.append(u)
	if not away.is_empty():
		add(UiStyle.heading("Based here, away (%d)" % away.size()))
		for u in away:
			var at_hub := u.is_in_hub() or u.mission is HealAtHubMission
			var status := ("Away: %s - back here afterwards" % ("healing at the hub" if u.is_in_hub() else "heading to the hub to heal")) \
				if at_hub else _fob_status(u)
			var card := _make_fob_card(u, status)
			card.modulate = Color(1, 1, 1, 0.6)
			add(card)
	# On their way here on Garrison.
	var coming: Array[Unit] = []
	for u in player.fobs.get_present(fob):
		if u.base != fob and not u.is_inside_fob():
			coming.append(u)
	if not coming.is_empty():
		add(UiStyle.heading("Coming to garrison it (%d)" % coming.size()))
		for u in coming:
			var card := _make_fob_card(u, _fob_status(u))
			card.modulate = Color(1, 1, 1, 0.6)
			add(card)
	if depot and player.fobs.get_present(fob).all(func(u: Unit) -> bool: return u is GuardUnit):
		_add_wrapped_note("Nobody on Garrison here. Give ground units Garrison (Mission Briefing) and pick this depot.")
	elif not depot and player.fobs.get_units(fob).is_empty():
		_add_wrapped_note("No units based here. Give a ground unit Rebase (Mission Briefing) and pick this FOB.")


## One of the FOB's rooms (see Fobs.ROOMS), as a box the unit cards can be
## dropped on. The Billet and Workshop show the Medics and Mechanics working
## there; while there's one, a green box at the top holds the units being
## healed (repaired) now. The Guard Room's green box holds the Guard healing
## there.
func _make_fob_room(room_id: String) -> PanelContainer:
	var workshop := room_id == Fobs.WORKSHOP
	var treats := room_id == MedBayRoom.ID or workshop
	var box := PanelContainer.new()
	box.custom_minimum_size = Vector2(ROOM_WIDTH, 110)
	var border := BRIEFING_BORDER if room_id == MissionBriefingRoom.ID else ROOM_BORDER
	box.add_theme_stylebox_override("panel", UiStyle.box_style(ROOM_COLOR, border, 1, 6))
	box.tooltip_text = Fobs.get_room_description(room_id)
	box.set_drag_forwarding(Callable(), _can_drop_room.bind(room_id, null), _drop_room.bind(room_id, null))
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE  # Drops land on the box.
	column.add_theme_constant_override("separation", 4)
	box.add_child(column)
	var units := player.fobs.get_units_in_room(fob, room_id)
	column.add_child(UiStyle.heading(Fobs.get_room_name(room_id) + ("  (%d)" % units.size() if not units.is_empty() else "")))
	var healing_now: Array[Unit] = []
	var queue: Array[Unit] = []
	if room_id == Fobs.GUARD_ROOM:
		column.add_child(_small_text("Heals 1 Guard at a time, %s" % Fobs.GUARD_HEAL_TEXT))
		queue = player.fobs.get_guard_queue(fob)
		if not queue.is_empty():
			healing_now.append(queue[0])
		column.add_child(_make_fob_healing_box(healing_now, room_id))
	elif treats and not player.fobs.is_depot(fob):
		var slots := player.fobs.get_repair_slots(fob) if workshop else player.fobs.get_heal_slots(fob)
		if slots > 0:
			column.add_child(_small_text("%d %s%s: %s %d %s at a time, +%d HP a turn" % [
				slots, "Mechanic" if workshop else "Medic", "" if slots == 1 else "s",
				("repair" if workshop else "heal") + ("s" if slots == 1 else ""), slots,
				"armour" if workshop else "infantry", player.fobs.get_heal_rate()]))
			queue = player.fobs.get_healing_queue(fob, workshop)
			for i in mini(slots, queue.size()):
				if queue[i] in units:
					healing_now.append(queue[i])
			column.add_child(_make_fob_healing_box(healing_now, room_id))
		else:
			column.add_child(_small_text("No %s here - nobody is %s. %s" % [
				"Mechanic" if workshop else "Medic", "repaired" if workshop else "healed",
				_medic_needed_text(workshop).left(1).to_upper() + _medic_needed_text(workshop).substr(1)]))
	if not queue.is_empty():
		# Waiting to heal first, in healing order.
		var ordered: Array[Unit] = []
		for u in queue:
			if u in units:
				ordered.append(u)
		for u in units:
			if not u in ordered:
				ordered.append(u)
		units = ordered
	# A battle group's star and units here share one compact block (in the
	# place of the first of them); units waiting to heal keep their own cards
	# so the healing queue can still be reordered.
	var groups_shown := {}
	for u in units:
		if u in healing_now:
			continue
		var group := _group_of(u)
		if group == null or u in queue:
			column.add_child(_make_fob_card(u, _fob_status(u), room_id))
		elif not groups_shown.has(group.id):
			groups_shown[group.id] = true
			column.add_child(_make_fob_group_block(group, room_id, units))
	if units.is_empty():
		column.add_child(UiStyle.note("Empty"))
	return box


## What it takes to open the FOB's Med Bay, e.g. "send a Builder here on
## Medic duty.".
func _medic_needed_text(mechanic := false) -> String:
	var duty := "Mechanic" if mechanic else "Medic"
	if not player.has_tech(MedicMission.TECH):
		return "research Field Medicine, then send a Builder here on %s duty." % duty
	return "send a Builder here on %s duty (Mission Briefing)." % duty


## The FOB's health (enemy Infantry demolishing it or Bombers take 1 off; at
## 0 it's destroyed), as a bar like the hub's.
func _make_fob_health_row() -> HBoxContainer:
	var health := player.fobs.get_health(fob)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	row.tooltip_text = "Enemy Infantry next to it demolish 1 health every %d turns, and each Bomber run takes 1; at 0 it's destroyed." % DemolitionBuildable.new().build_turns
	var label := Label.new()
	label.text = "%s health %d/%d" % ["Depot" if player.fobs.is_depot(fob) else "FOB", health, FobBuildable.MAX_HEALTH]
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


## Request repair: while it's on (lit), idle Builders repair this base
## whenever it's damaged (see Fobs.send_repairers()).
func _make_repair_request_button() -> Button:
	var on := player.fobs.is_repair_requested(fob)
	var here := fob
	var b := UiStyle.make_button("Repair requested" if on else "Request repair",
		func() -> void: hud.repair_request_requested.emit(here, not on))
	b.toggle_mode = true
	b.set_pressed_no_signal(on)
	b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	b.tooltip_text = "While this is on, idle Builders (waiting in Mission Briefing) come and repair this base whenever it's damaged - one at a time, %s for each 1 health, until it's back to full. Click again to stop." % Cost.format(FobRepairBuildable.COST)
	if not on and player.fobs.get_repair_request_refusal(fob) != "":
		b.disabled = true
		b.tooltip_text = "Nothing to repair: this base is at full health."
	return b


## The Med Bay's green box: the unit being healed now (or an empty place).
func _make_fob_healing_box(healing: Array[Unit], room_id: String) -> PanelContainer:
	var box := PanelContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE  # Drops land on the room.
	var style := UiStyle.box_style(Color(0.2, 0.75, 0.3, 0.12), Color(0.35, 1.0, 0.45, 0.9), 2, 6)
	style.set_content_margin_all(4)
	box.add_theme_stylebox_override("panel", style)
	var inner := VBoxContainer.new()
	inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	inner.add_theme_constant_override("separation", CARD_GAP)
	inner.custom_minimum_size.y = _card_height
	box.add_child(inner)
	for u in healing:
		inner.add_child(_make_fob_card(u, _fob_status(u), room_id))
	return box


## What a unit based here is doing, e.g. "Healing - HP 4/10 (+1 a turn)",
## "Waiting for orders" or "Out: heading for the enemy at (3, 4)".
func _fob_status(u: Unit) -> String:
	if u.mission is MedicMission and (u.mission as MedicMission).target == fob:
		return "At work: %s 1 %s unit here at a time" % ["repairs" if u.mission is MechanicMission else "heals",
			"armour" if u.mission is MechanicMission else "infantry"]
	if u is GuardUnit and u.is_inside_fob():
		var guard_healing := player.fobs.get_guard_healing_text(u)
		if guard_healing != "":
			return guard_healing
		if u.mission is QrfMission:
			return "QRF: standing by"
		return "On Guard"
	if u.is_inside_fob():
		var healing := player.fobs.get_healing_text(u)
		if healing != "":
			return healing
		if u.mission is GuardMission:
			return u.mission.get_progress_text().trim_suffix(": defends it if it's stormed")
		if u.state == Unit.State.IN_HUB:
			return "Waiting for orders" if u.needs_orders() else ("Waiting to be healed" if u.room_id == MedBayRoom.ID \
				else "Waiting to be repaired" if u.room_id == Fobs.WORKSHOP else "Waiting for its group's orders")
		if u.state == Unit.State.DEPLOYING:
			return "Setting out at the end of the turn"
		return "Standing by"
	if u.mission:
		return "Out: " + u.mission.get_progress_text().trim_prefix("QRF: ")
	if u.state == Unit.State.RETURNING:
		return "Heading to the hub to heal - back here afterwards" if u.heading_to_heal else "Heading back here"
	return "Rebasing here"


## A unit's card: name, HP and `status`. Cards of units inside (in room
## `room_id`, "" for units away) can be dragged to another room, and in
## the healing queue onto each other to reorder it.
func _make_fob_card(u: Unit, status: String, room_id := "") -> PanelContainer:
	var card := _card(u.body_color)
	card.tooltip_text = "%s (%s)\n%s" % [u.display_name, Unit.get_type_name(u.unit_type), u.get_status_text()]
	if u is GuardUnit:
		card.tooltip_text += "\nGuards take no orders: they go on duty, and to the Guard Room to heal, by themselves."
	elif u.mission is MedicMission:
		card.tooltip_text += "\nAt work here - Recall it to end its duty."
	if room_id != "" and not u is GuardUnit and not u.mission is MedicMission:
		card.tooltip_text += "\nDrag to another room to move it."
		if u in player.fobs.get_healing_queue(fob):
			card.tooltip_text += "\nDrag onto another injured unit here to move it to that place in the healing queue."
		card.mouse_default_cursor_shape = Control.CURSOR_DRAG
		card.set_drag_forwarding(_drag_unit.bind(u, card), _can_drop_room.bind(room_id, u), _drop_room.bind(room_id, u))
	var lines: VBoxContainer = card.get_child(0)
	var top := HBoxContainer.new()
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lines.add_child(top)
	var name_label := Label.new()
	name_label.text = u.display_name
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(name_label)
	var hp := Label.new()
	hp.text = "HP %d/%d" % [u.get_shown_health(), u.max_health]
	hp.add_theme_font_size_override("font_size", 12)
	if u.is_injured():
		hp.add_theme_color_override("font_color", Color(1.0, 0.45, 0.35))
	else:
		hp.modulate = Color(1, 1, 1, 0.6)
	top.add_child(hp)
	lines.add_child(_small_text(status))
	if room_id != "":
		_add_card_buttons(lines, u, room_id)
	return card


## The buttons on the card of a unit inside: Recall for one here on
## Garrison from elsewhere, Skip healing (or repair) for one in the Med Bay (or Workshop), Heal at hub for a hurt one (not
## one already setting out).
func _add_card_buttons(lines: VBoxContainer, u: Unit, room_id: String) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	if u is GuardUnit:
		row.free()
		return  # Guards take no orders.
	if u.mission is MedicMission:
		var recall := UiStyle.make_button("Recall", func() -> void: hud.recall_requested.emit(u))
		recall.tooltip_text = "End %s's %s duty: it comes home to the hub." % [u.display_name, (u.mission as MedicMission).role()]
		row.add_child(recall)
		lines.add_child(row)
		return
	if _is_visiting(u):
		row.add_child(_garrison_recall_button(u))
	if u.is_injured() and (room_id == MedBayRoom.ID or room_id == Fobs.WORKSHOP) and player.get_skip_healing_refusal(u) == "":
		row.add_child(_skip_healing_button(u))
	if u.is_injured() and room_id != AirlockRoom.ID:
		row.add_child(_heal_at_hub_button(u))
	if row.get_child_count() > 0:
		lines.add_child(row)
	else:
		row.free()



## Whether `u` is here on Garrison from another base (or the hub) - not
## based here: Recall sends it home.
func _is_visiting(u: Unit) -> bool:
	return u.mission is GuardMission and u.base != fob and u.is_inside_fob() and u.battle_group_id == 0


## Recall for a unit (or group's star) here on Garrison from elsewhere: it
## comes off Garrison and goes home.
func _garrison_recall_button(u: Unit) -> Button:
	var home := player.fobs.place_name(u.home_hex())
	var recall := UiStyle.make_button("Recall", func() -> void: hud.recall_requested.emit(u))
	recall.tooltip_text = "End %s's Garrison now: %s goes home to %s." % [
		u.display_name, "the whole group" if u is BattleGroupUnit else "it", home]
	if player.fobs.is_locked_in(u):
		recall.disabled = true
		recall.tooltip_text = "Can't: the depot is under siege - nobody can leave (Sally out to fight)."
	return recall

## A battle group's block in FOB room `room_id` (whose units are `in_room`):
## like the hub's (CentralHubPanel._make_group_block()) - a heading for the
## group, then a small row for each of its units here. It drags as a whole,
## as the star, when the star is here.
func _make_fob_group_block(group: BattleGroupUnit, room_id: String, in_room: Array[Unit]) -> PanelContainer:
	var card := _card(group.body_color)
	var star_here := group in in_room
	var members := player.battle_groups.get_members(group)
	var queue := player.fobs.get_healing_queue(fob)
	var here: Array[Unit] = []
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
		lines.add_child(_small_text(_fob_status(group)))
		if _is_visiting(group):
			lines.add_child(_garrison_recall_button(group))
	for u in here:
		lines.add_child(_make_member_row(u))
	if here.any(func(u: Unit) -> bool: return u.is_injured()):
		lines.add_child(_heal_at_hub_button(group))
	var away := members.size() - here.size()
	if away > 0:
		lines.add_child(_small_text("+%d elsewhere" % away if not here.is_empty() or star_here else "Its units are elsewhere"))
	var tip := PackedStringArray([group.display_name + (": " + group.get_status_text() if star_here else "")])
	for u in members:
		tip.append("  %s (HP %d/%d) - %s" % [u.display_name, u.get_shown_health(), u.max_health, u.get_status_text()])
	if star_here:
		tip.append("Drag to another room to move the group.")
		card.mouse_default_cursor_shape = Control.CURSOR_DRAG
		card.set_drag_forwarding(_drag_unit.bind(group, card), _can_drop_room.bind(room_id, null), _drop_room.bind(room_id, null))
	else:
		tip.append("Its star is elsewhere - drag the star to move the group.")
		card.set_drag_forwarding(Callable(), _can_drop_room.bind(room_id, null), _drop_room.bind(room_id, null))
	card.tooltip_text = "\n".join(tip)
	return card


## A Heal at hub button for hurt `u` - or, for a battle group's star, for
## the group's hurt units inside an FOB or depot: they go to the hub to be
## healed (armour repaired), then come back.
func _heal_at_hub_button(u: Unit) -> Button:
	var refusal := player.get_heal_at_hub_refusal(u)
	var b := UiStyle.make_button("Heal at hub", func() -> void: hud.heal_at_hub_requested.emit(u))
	b.disabled = refusal != ""
	var what := ("%s's hurt units here go" % u.display_name) if u is BattleGroupUnit else ("%s goes" % u.display_name)
	b.tooltip_text = ("Can't: %s.\n\n" % refusal if refusal != "" else "") + \
		"%s to the hub to be healed (armour repaired), then come%s back here. They set out at the end of the turn." % [
			what, "" if u is BattleGroupUnit else "s"]
	return b


# --- Drag and drop -------------------------------------------------------------

## Lights up every FOB room `unit` could be dropped in (green) and crosses
## out the rest.
func _show_drop_targets(unit: Unit) -> void:
	for room_id in _room_boxes:
		var box: PanelContainer = _room_boxes[room_id]
		if room_id == player.fobs.get_room_of(unit):
			continue
		if player.fobs.get_room_move_refusal(unit, room_id) == "":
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


## `onto` is the unit whose card it's over, if any (for reordering healing).
func _can_drop_room(_at: Vector2, data: Variant, room_id: String, onto: Unit) -> bool:
	var u := _dragged_unit(data)
	if u == null:
		return false
	var index := _fob_swap_index(u, onto)
	if index >= 0:
		_set_drag_hint("Move to %s in the healing queue (%s's place)" % [Words.ordinal(index + 1), onto.display_name], true)
		return true
	var name := Fobs.get_room_name(room_id)
	if player.fobs.get_room_of(u) == room_id:
		_set_drag_hint("Already in the %s" % name, false)
		return false
	var reason := player.fobs.get_room_move_refusal(u, room_id)
	if reason != "":
		_set_drag_hint("Can't go to the %s: %s" % [name, reason], false)
		return false
	var note := " (calls off its QRF duty)" if u.mission else ""
	match room_id:
		QrfRoom.ID:
			_set_drag_hint("Put on QRF duty here", true)
		_:
			_set_drag_hint("Move to the %s%s" % [name, note], true)
	return true


func _drop_room(_at: Vector2, data: Variant, room_id: String, onto: Unit) -> void:
	var u := _dragged_unit(data)
	if u == null:
		return
	var index := _fob_swap_index(u, onto)
	if index >= 0:
		hud.heal_order_requested.emit(u, index)
	else:
		hud.room_move_requested.emit(u, room_id, 0)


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


## A note wrapped to the width of the rooms (a long one would otherwise
## stretch the whole panel).
func _wrapped_note(text: String) -> Label:
	var label := UiStyle.note(text)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size.x = panel_width
	return label


func _add_wrapped_note(text: String) -> void:
	add(_wrapped_note(text))

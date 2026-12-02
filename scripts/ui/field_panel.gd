class_name FieldPanel
extends HudPanel
## Every unit out on the map (not at the hub - so not units waiting in the
## Airlock or the QRF standing by), grouped by what it's doing, with Cancel
## (if it can still be called off) or Show, and Recall for units out on a
## mission (see Player.recall_unit()).


func _init(p_hud: Hud) -> void:
	super(p_hud)
	title = "In the Field"
	button_text = "Field"
	tooltip = "Your units out on the map."
	shortcut = KEY_F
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


func fill() -> void:
	var field := _units_out()
	if field.is_empty():
		add_note("Nobody is out. Give orders from the Mission Briefing panel.")
		return
	var groups := [
		[Unit.State.ON_MISSION, "On a mission"],
		[Unit.State.RETURNING, "Returning to the hub"],
	]
	var first := true
	for group in groups:
		var members: Array[Unit] = []
		for unit in field:
			if unit.state == group[0]:
				members.append(unit)
		if members.is_empty():
			continue
		if not first:
			add_separator()
		first = false
		add_heading("%s (%d)" % [group[1], members.size()])
		for unit in members:
			add(make_unit_row(hud, unit))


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
	if unit.battle_group_id != 0:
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


## Units away from the hub: on the map, not waiting in one of its rooms.
func _units_out() -> Array[Unit]:
	return player.get_field_units().filter(func(u: Unit) -> bool: return not u.is_in_hub())

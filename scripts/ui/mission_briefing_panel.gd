class_name MissionBriefingPanel
extends HudPanel
## The units in the hub's Mission Briefing room (see MissionBriefingRoom) -
## the only ones that can be given orders. Each gets a mission dropdown, a
## repeat dropdown (how many times to do it) and a Select Target button (Give
## Order for orders with no tile to pick). Besides missions, the dropdown
## offers two hub orders, which move the unit to another room: Wait (off
## duty in its Break Room, Barracks, Hangar or Garage, for the number of
## turns in the repeat dropdown) and, for an injured unit, Heal (to the Med
## Bay or Garage). Units in other rooms are in the Central Hub panel.
## A battle group's star (BattleGroupUnit) gets its group's orders here, and
## its Wait sends the star off duty in the Barracks (or Garage).

## Unit id -> the mission kind picked in its dropdown this session. Takes
## priority over the unit's last mission (once sent, they're the same).
var _chosen_mission: Dictionary = {}
## The repeat choices: how many times, and its label.
const REPEAT_CHOICES := [[1, "1"], [5, "5"], [10, "10"], [20, "20"], [Orders.REPEAT_FOREVER, "INF"]]
## Dropdown entries that are hub orders (a room move), not missions.
const WAIT := "wait"
const HEAL := "heal"


func _init(p_hud: Hud) -> void:
	super(p_hud)
	title = "Mission Briefing"
	button_text = "Mission Briefing"
	tooltip = "Give orders to the units waiting for them."
	shortcut = KEY_M
	icon_svg = """<svg xmlns="http://www.w3.org/2000/svg" width="32" height="32">
<rect x="5" y="5" width="22" height="25" rx="2.5" fill="#9fb4d6"/>
<rect x="11" y="2" width="10" height="6" rx="1.5" fill="#eef4ff"/>
<path d="M9 13.5l2 2 3.5-3.5M9 20.5l2 2 3.5-3.5" fill="none" stroke="#2a2220" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"/>
<rect x="9" y="25" width="4.5" height="3" rx="0.8" fill="none" stroke="#2a2220" stroke-width="1.4"/>
<rect x="17" y="13" width="7" height="2.4" rx="1" fill="#2a2220"/><rect x="17" y="20" width="7" height="2.4" rx="1" fill="#2a2220"/><rect x="17" y="25.3" width="7" height="2.4" rx="1" fill="#2a2220"/>
</svg>"""


func get_count() -> int:
	return player.get_units_needing_orders().size() if player else 0


func get_count_text(count: int) -> String:
	return "%d ready for orders" % count


func fill() -> void:
	var ready := player.get_units_needing_orders()
	add_heading("Ready for orders (%d)" % ready.size())
	if ready.is_empty():
		add_note("Nobody is waiting for orders.")
	for unit in ready:
		add(_make_ready_row(unit))
	var grouped := 0
	var elsewhere := 0
	for u in player.get_garrison():
		if u.needs_orders() or u is BattleGroupUnit:
			continue
		if u.battle_group_id != 0:
			grouped += 1
		else:
			elsewhere += 1
	if elsewhere > 0:
		add_separator()
		add_note("%d more unit(s) in other rooms of the hub.\nOpen Central Hub (H) and drag them here to give them orders." % elsewhere)
	if grouped > 0:
		add_separator()
		add_note("%d unit(s) waiting for their battle group. A group's star comes here for orders once all of its units are home and healed (Battle Groups, G)." % grouped)


## Name, mission dropdown, repeat dropdown (civilians, or turns for Wait,
## QRF and Intercept) and Select Target (or Give Order).
func _make_ready_row(unit: Unit) -> HBoxContainer:
	var row := HBoxContainer.new()
	var name_label := Label.new()
	name_label.text = unit.display_name
	name_label.custom_minimum_size.x = 84
	row.add_child(name_label)
	if not unit.is_in_hub():
		# Waiting inside the FOB it's based at: its orders set out from there.
		var at := unit.hex
		var fob := UiStyle.make_button("FOB", func() -> void: hud.location_requested.emit(at))
		fob.tooltip_text = "Waiting at the FOB at (%d, %d), where it's based - its orders set out from there. Click to show it on the map." % [at.x, at.y]
		row.add_child(fob)
	var u := unit
	var picker := _make_mission_picker(unit)
	row.add_child(picker)
	var repeat := _make_repeat_picker()
	row.add_child(repeat)
	var target := UiStyle.make_button("Select Target", func() -> void:
		if picker.selected < 0:
			return
		var kind: String = picker.get_item_metadata(picker.selected)
		var times: int = repeat.get_item_metadata(repeat.selected) if repeat.visible else 1
		if kind == WAIT:
			var wait_room := player.get_quarters_for(u).id
			hud.room_move_requested.emit(u, wait_room, maxi(times, 0))  # INF: until moved.
		elif kind == HEAL:
			hud.room_move_requested.emit(u, _healing_room(u).id, 0)
		else:
			hud.mission_requested.emit(u, kind, times))
	target.disabled = picker.selected < 0
	# Escorts, QRF, Wait and Heal need no tile: the button gives the order
	# straight away.
	var label_for := func(i: int) -> void:
		var kind := str(picker.get_item_metadata(i)) if i >= 0 else ""
		var no_tile := i >= 0 and (kind == WAIT or kind == HEAL or not MissionRegistry.needs_target(player, kind))
		repeat.visible = _shows_repeats(u, kind)
		target.text = "Give Order" if no_tile else "Select Target"
		target.tooltip_text = "Sends the order now (no tile to pick)." if no_tile \
			else "Then click a tile on the map to send this unit there."
	label_for.call(picker.selected)
	picker.item_selected.connect(label_for)
	# Picking this unit's target on the map already? Then it picks for the
	# new order (see TargetingController.change_order()).
	var changed := func(_i: int) -> void:
		if picker.selected >= 0:
			hud.mission_choice_changed.emit(u, str(picker.get_item_metadata(picker.selected)),
				repeat.get_item_metadata(repeat.selected) if repeat.visible else 1)
	picker.item_selected.connect(changed)
	repeat.item_selected.connect(changed)
	row.add_child(target)
	return row


## The room that heals units like `unit` (built or not), or null if none does
## (e.g. aircraft, which are repaired by refitting).
func _healing_room(unit: Unit) -> Room:
	for room in player.rooms:
		if room.heals_unit(unit):
			return room
	return null


## Whether the repeat dropdown is shown for `kind`: always for civilians;
## military units never repeat orders, so for them it only shows for orders
## that last a number of turns (Wait, Intercept). Never for QRF, which has
## no time limit.
func _shows_repeats(unit: Unit, kind: String) -> bool:
	if kind == "qrf" or kind == "research":
		return false  # Standing duties with no time limit.
	if unit.unit_type == Unit.UnitType.CIVILIAN:
		return true
	return kind in [WAIT, "intercept"]


## How many times to do the order: 1, 5, 10, 20 or forever (INF). Always
## starts on 1.
func _make_repeat_picker() -> OptionButton:
	var picker := OptionButton.new()
	picker.focus_mode = Control.FOCUS_NONE  # Keep Enter for End Turn.
	UiStyle.style_button(picker)
	for choice: Array in REPEAT_CHOICES:
		var i := picker.item_count
		picker.add_item(choice[1])
		picker.set_item_metadata(i, choice[0])
	picker.selected = 0
	picker.tooltip_text = "How many times to do this order (for Wait, QRF and Intercept, how many turns; Heal and Regroup ignore it). Military units never repeat orders, so for them it only shows for Wait, QRF and Intercept."
	picker.tooltip_text += " Each time the unit gets back to Mission Briefing it's given the order again (if it's hurt, once it's healed). INF keeps going until you press Cancel in Field while it's waiting to set out, or press RTB in Central Hub."
	return picker


## A dropdown of `unit`'s missions. Opens on the mission the unit did last
## (Unit.last_mission_kind), and remembers a new pick per unit so it
## survives the panel being rebuilt.
func _make_mission_picker(unit: Unit) -> OptionButton:
	var picker := OptionButton.new()
	picker.focus_mode = Control.FOCUS_NONE  # Keep Enter for End Turn.
	# Same width on every row (not sized to the longest entry), so rows line up.
	picker.fit_to_longest_item = false
	picker.clip_text = true
	picker.custom_minimum_size.x = 150
	picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UiStyle.style_button(picker)
	# What you've picked for it just now, else the mission it did last time.
	var remembered: String = _chosen_mission.get(unit.id, unit.last_mission_kind)
	for choice in _mission_choices(unit):
		var i := picker.item_count
		picker.add_item(choice[1])
		picker.set_item_metadata(i, choice[0])
		# A 5th entry, if there is one, says why it's unavailable.
		var why: String = choice[4] if choice.size() > 4 else "Can't afford: %s" % choice[2].to_lower()
		picker.set_item_tooltip(i, choice[2] if choice[3] else why)
		picker.set_item_disabled(i, not choice[3])
	# Select the remembered mission if it's still possible, else the first one that is.
	picker.selected = -1
	for i in picker.item_count:
		if not picker.is_item_disabled(i) and (picker.selected < 0 or picker.get_item_metadata(i) == remembered):
			picker.selected = i
	var id := unit.id
	picker.item_selected.connect(func(i: int) -> void:
		_chosen_mission[id] = picker.get_item_metadata(i))
	return picker


## Every order `unit` may be given, as [kind, label, tooltip, enabled] (plus
## why not, if disabled for a reason other than cost), in the order the
## dropdown lists them: its missions (MissionRegistry - driven by the unit's
## allowed_missions, so a new unit type needs no HUD changes), then the hub
## orders Heal and Wait (only for units in the hub, not at an FOB).
func _mission_choices(unit: Unit) -> Array:
	var choices := MissionRegistry.menu_choices(player, unit)
	if not unit.is_in_hub():
		return choices
	# Hub orders: move to another room.
	var healer := _healing_room(unit)
	if healer and unit.is_injured():
		var refusal := player.get_room_move_refusal(unit, healer.id)
		choices.append([HEAL, "Heal (%s)" % healer.display_name,
			"Go to the %s to be healed (%d/%d HP). Comes back to Mission Briefing once fully healed." % [
				healer.display_name, unit.health, unit.max_health],
			refusal == "", "Can't yet: %s." % refusal])
	var quarters := player.get_quarters_for(unit)
	if quarters and unit is BattleGroupUnit:
		choices.append([WAIT, "Wait (off duty)",
			"The group waits, its star off duty in the %s, for the number of turns picked in the next dropdown, then comes back to Mission Briefing (INF: stay until you drag its star out). Groups off duty don't need orders, so idle turns can be skipped." % quarters.display_name,
			true])
	elif quarters:
		choices.append([WAIT, "Wait (off duty)",
			"Go off duty in the %s for the number of turns picked in the next dropdown, then come back to Mission Briefing (INF: stay until you drag it out). Units off duty don't need orders, so idle turns can be skipped." % quarters.display_name,
			true])
	return choices

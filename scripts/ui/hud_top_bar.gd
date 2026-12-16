class_name HudTopBar
extends PanelContainer
## The bar across the top of the screen (Hud.top_bar): the turn, every
## resource (stockpile and change per turn), command points and initiative,
## a hint while picking a target, and Skip idle turns. The End Turn button
## is made here but sits apart, round, in the bottom right corner (see
## RoundTurnButton, Hud._build()). Its buttons emit the Hud's signals.

var hud: Hud
var _turn_label: Label
## ResourceDeposit.Type -> Label
var _inventory_labels: Dictionary = {}
## "1/3": command points held / needed to win - progress towards victory.
var _command_points_label: Label
var _initiative_label: Label
var _hint_label: Label
## The round End Turn button (made here, but placed by the Hud in the
## bottom right corner - see Hud._build()).
var end_turn_button: RoundTurnButton


func _init(p_hud: Hud) -> void:
	hud = p_hud
	anchor_right = 1.0
	var top_style := UiStyle.bar_style()
	top_style.border_width_bottom = 2
	add_theme_stylebox_override("panel", top_style)
	var top_row := HBoxContainer.new()
	add_child(top_row)
	_turn_label = Label.new()
	_turn_label.add_theme_font_size_override("font_size", 20)
	top_row.add_child(_turn_label)
	# One icon and coloured number per resource, in a fixed order (the name
	# is in the hover text).
	for type in [ResourceDeposit.Type.BIOMASS, ResourceDeposit.Type.TITANIUM, ResourceDeposit.Type.SEDIMENT,
			ResourceDeposit.Type.GOLD, ResourceDeposit.Type.ELECTRUM]:
		var label := Label.new()
		label.add_theme_font_size_override("font_size", 15)
		label.add_theme_color_override("font_color", ResourceDeposit.get_type_color(type))
		label.mouse_filter = Control.MOUSE_FILTER_PASS  # So the tooltip shows.
		_add_icon_item(top_row, TopBarIcon.new(TopBarIcon.Kind.RESOURCE, type), label)
		_inventory_labels[type] = label
	_command_points_label = Label.new()
	_command_points_label.add_theme_font_size_override("font_size", 15)
	_command_points_label.add_theme_color_override("font_color", Color(1.0, 0.82, 0.3))
	_command_points_label.mouse_filter = Control.MOUSE_FILTER_PASS
	_add_icon_item(top_row, TopBarIcon.new(TopBarIcon.Kind.COMMAND_POINT), _command_points_label,
		"Command points you hold on the map's control points (gold-ringed tiles with a flag), linked to your hub by belts.\nHold a majority of them at the end of a turn to win.")
	_initiative_label = Label.new()
	_initiative_label.add_theme_font_size_override("font_size", 15)
	_initiative_label.add_theme_color_override("font_color", Color(0.55, 0.85, 1.0))
	_initiative_label.mouse_filter = Control.MOUSE_FILTER_PASS
	_add_icon_item(top_row, TopBarIcon.new(TopBarIcon.Kind.INITIATIVE), _initiative_label,
		"Initiative: +1 for each linked command point, plus the Initiative techs. Not stored.\nIn a battle the colony with the most initiative fires first (ties at random).")
	# Hint (shown while choosing a target), in the space before Skip idle turns.
	_hint_label = Label.new()
	_hint_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_hint_label.add_theme_color_override("font_color", Color(1.0, 0.9, 0.4))
	_hint_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint_label.modulate.a = 0.0  # Holds the space when there's no hint.
	top_row.add_child(_hint_label)
	var auto_end := CheckBox.new()
	auto_end.text = "Skip idle turns"
	auto_end.button_pressed = true
	auto_end.focus_mode = Control.FOCUS_NONE
	auto_end.tooltip_text = "Move straight on to the next turn when every unit is already busy at the start of a turn.\nTurns where you give orders are never ended for you.\nClick the pause button (or press Space) while turns are being skipped to stop on the current one; ending it carries on skipping."
	auto_end.toggled.connect(func(on: bool) -> void: hud.auto_end_toggled.emit(on))
	top_row.add_child(auto_end)
	end_turn_button = RoundTurnButton.new()
	end_turn_button.pressed.connect(func() -> void: hud.end_turn_requested.emit())
	set_next_turn_hint(false, "")


func set_turn(turn: int) -> void:
	_turn_label.text = "Turn %d" % turn


## Adds an icon and its number label to the top bar, a little apart from
## what's before. `tooltip` (if given) is shown on both.
func _add_icon_item(row: HBoxContainer, icon: TopBarIcon, label: Label, tooltip := "") -> void:
	var gap := Control.new()
	gap.custom_minimum_size.x = 8
	row.add_child(gap)
	var item := HBoxContainer.new()
	item.add_theme_constant_override("separation", 3)
	item.add_child(icon)
	item.add_child(label)
	row.add_child(item)
	if tooltip != "":
		icon.tooltip_text = tooltip
		label.tooltip_text = tooltip


## Gold at its cap (more is lost - see Player.get_gold_cap()).
const FULL_COLOR := Color(1.0, 0.55, 0.3)


## Shows every resource type, including ones the hub has none of yet, plus
## the net change per turn, e.g. "5 (+1)" by the Titanium icon. Resources
## that aren't stored show only their production, e.g. "+2/turn" by the
## Biomass icon (red below zero, when no units can be trained and they starve). The names are in
## the hover text. `gold_cap`: the most Gold the stockpile holds
## (Player.get_gold_cap()), shown after it, e.g. "3/4" (orange when full);
## -1 for no cap.
func set_inventory(inventory: Dictionary, income: Dictionary = {}, gold_cap := -1) -> void:
	for type in _inventory_labels:
		var label: Label = _inventory_labels[type]
		var type_name := ResourceDeposit.get_type_name(type)
		if not ResourceDeposit.get_info(type).stored:
			var rate: float = income.get(type, 0.0)
			label.text = "%s/turn" % ResourceDeposit.format_change(rate)
			label.add_theme_color_override("font_color",
				Hud.SHORT_COLOR if rate < 0 else ResourceDeposit.get_type_color(type))
			label.tooltip_text = "Biomass made each turn (Greenhouses, Biomass extractors) less what your units eat (units in training count from the moment they're ordered). It isn't stored.\nBelow zero you can't train more units, and one unit a turn loses 1 HP from hunger (the most injured first, the Miner and Builders last) until it's back to 0 or above." if rate >= 0 \
				else "Your units eat more biomass than the colony makes: you can't train more units, and one unit loses 1 HP at the end of every turn (dying at 0) until this is back to 0 or above.\nBuild a Greenhouse (Buildings, B) or connect a Biomass extractor."
			label.tooltip_text = "%s: %s a turn\n%s" % [type_name, ResourceDeposit.format_change(rate), label.tooltip_text]
			_set_icon_tooltip(label)
			continue
		var capped: bool = type == ResourceDeposit.Type.GOLD and gold_cap >= 0
		label.text = str(inventory.get(type, 0))
		if capped:
			label.text += "/%d" % gold_cap
		if not is_zero_approx(income.get(type, 0.0)):
			label.text += " (%s)" % ResourceDeposit.format_change(income[type])
		label.tooltip_text = "%s: %d in the stockpile" % [type_name, inventory.get(type, 0)]
		if not is_zero_approx(income.get(type, 0.0)):
			label.tooltip_text += ", %s a turn" % ResourceDeposit.format_change(income[type])
		var full: bool = capped and inventory.get(type, 0) >= gold_cap
		label.add_theme_color_override("font_color", FULL_COLOR if full else ResourceDeposit.get_type_color(type))
		if capped:
			label.tooltip_text += "\nGold is only used to train units, so the stockpile holds at most %d - the most a new unit costs (1, plus 1 for every military unit you've trained). Gold past that is lost." % gold_cap
			if full:
				label.tooltip_text += "\nFull: train a unit to make room."
		_set_icon_tooltip(label)


## Progress towards victory: linked command points held of the map's
## control points - and our initiative (see Player.get_initiative()).
func set_command_points(held: int, total: int, initiative: int) -> void:
	var needed := CommandPointBuildable.needed_to_win(total)
	_command_points_label.text = "%d/%d" % [held, needed]
	_command_points_label.tooltip_text = ("Command points you hold on the map's control points (gold-ringed tiles with a flag), linked to your hub by belts.\n" +
		"Hold %d of the %d (a majority) at the end of a turn to win.") % [needed, total]
	_set_icon_tooltip(_command_points_label)
	_initiative_label.text = str(initiative)


## Gives a resource's icon the same hover text as its number.
func _set_icon_tooltip(label: Label) -> void:
	var icon := label.get_parent().get_child(0) as Control
	icon.tooltip_text = label.tooltip_text


## Sets the round button for this moment: Pause while idle turns are being
## skipped (`skipping`), else Next while something wants the player's
## attention (see Attention - `why` is its tooltip), else End Turn.
func set_next_turn_hint(show_next: bool, why: String, skipping := false) -> void:
	if skipping:
		end_turn_button.set_mode(RoundTurnButton.Mode.SKIPPING)
		end_turn_button.tooltip_text = "Skipping idle turns. Click (or Space) to stop on this one and give orders."
	elif show_next:
		end_turn_button.set_mode(RoundTurnButton.Mode.NEXT)
		end_turn_button.tooltip_text = why + "\nClick (or Space) to see it. Closing that panel counts it as dealt with.\nEnter ends the turn straight away."
	else:
		end_turn_button.set_mode(RoundTurnButton.Mode.END)
		end_turn_button.tooltip_text = "End the turn (Space): every colony's orders play out at once."


## Greys out End Turn while a panel, the menu or a popup is open (see
## Game._turn_controls_blocked()). Once the game is over it stays greyed out.
func set_blocked(blocked: bool) -> void:
	if hud.popups.game_over or end_turn_button.disabled == blocked:
		return
	end_turn_button.disabled = blocked
	end_turn_button.queue_redraw()


## In a network game, once we've ended the turn: who's still giving orders
## (`names`). Clicking the button takes our turn back.
func set_waiting(names: PackedStringArray) -> void:
	end_turn_button.set_mode(RoundTurnButton.Mode.WAITING, names.size())
	end_turn_button.tooltip_text = ("Still giving orders: %s." % ", ".join(names) if not names.is_empty()
		else "Everyone is done - the turn is about to play out.") \
		+ "\nClick to take your turn back and give more orders."


## Shows a hint (e.g. while picking a target); "" hides it.
func set_hint(text: String) -> void:
	_hint_label.text = text
	_hint_label.modulate.a = 1.0 if text != "" else 0.0

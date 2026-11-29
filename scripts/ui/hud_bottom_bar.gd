class_name HudBottomBar
extends PanelContainer
## The bar along the bottom of the screen (Hud.bottom_bar): an icon button
## per section (see HudPanel) with a count badge, then the event log's
## button. Hovering one shows its name in the info box (see
## get_hover_info()).

var hud: Hud
## Hud.Section -> Button
var section_buttons: Dictionary = {}
## Toggles the event log (Hud.EVENTS_KEY too); lit while it's shown.
var events_button: Button


## `panels`: Hud.Section -> HudPanel, in the order their buttons appear.
## `log_panel`: the event log, which events_button shows and hides.
func _init(p_hud: Hud, panels: Dictionary, log_panel: Control) -> void:
	hud = p_hud
	anchor_left = 0.0
	anchor_right = 1.0
	anchor_top = 1.0
	anchor_bottom = 1.0
	offset_top = -Hud.BOTTOM_BAR_HEIGHT
	grow_vertical = Control.GROW_DIRECTION_BEGIN
	var bar_style := UiStyle.bar_style()
	bar_style.border_width_top = 2
	add_theme_stylebox_override("panel", bar_style)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 8)
	add_child(row)
	for section in panels:
		if not panels[section].on_bottom_bar:
			continue
		section_buttons[section] = _make_section_button(row, section, panels[section])
	# Lit while the log is shown.
	events_button = _make_bar_button(row)
	events_button.icon = UiStyle.svg_texture("""<svg xmlns="http://www.w3.org/2000/svg" width="32" height="32">
<rect x="5" y="4" width="22" height="24" rx="3" fill="#9fb4d6"/>
<rect x="9" y="9" width="14" height="2.5" rx="1" fill="#2a2220"/><rect x="9" y="15" width="14" height="2.5" rx="1" fill="#2a2220"/>
<rect x="9" y="21" width="9" height="2.5" rx="1" fill="#2a2220"/>
</svg>""")
	# The log starts hidden (minimised); the button or E shows it.
	events_button.toggled.connect(func(shown: bool) -> void: log_panel.visible = shown)


func _make_section_button(parent: Control, section: Hud.Section, panel: HudPanel) -> Button:
	var b := _make_bar_button(parent)
	b.icon = UiStyle.svg_texture(panel.icon_svg)
	b.pressed.connect(func() -> void: hud.toggle_section(section))
	# The count (panel.get_count()) in a badge on the top-right corner.
	var badge := Label.new()
	badge.name = "Count"
	badge.visible = false
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge.add_theme_font_size_override("font_size", 14)
	badge.add_theme_color_override("font_color", Color(0.1, 0.08, 0.08))
	badge.add_theme_stylebox_override("normal", UiStyle.box_style(Color(0.4, 0.85, 1.0), Color(0, 0, 0, 0), 0, 9))
	badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	badge.custom_minimum_size = Vector2(20, 0)
	badge.anchor_left = 1.0
	badge.anchor_right = 1.0
	badge.offset_left = -26
	badge.offset_right = -4
	badge.offset_top = 3
	badge.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	b.add_child(badge)
	return b


## A toggle button in the bottom bar's style, added to `parent`: just an
## icon (its name shows in the info box while hovered - see get_hover_info()).
func _make_bar_button(parent: Control) -> Button:
	var b := Button.new()
	b.toggle_mode = true
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(Hud.BOTTOM_BAR_HEIGHT + 6, Hud.BOTTOM_BAR_HEIGHT - 14)
	b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var accent := Color(0.4, 0.85, 1.0)
	b.add_theme_stylebox_override("normal", UiStyle.box_style(Color(0.2, 0.15, 0.14, 0.95), Color(1, 1, 1, 0.08)))
	b.add_theme_stylebox_override("hover", UiStyle.box_style(Color(0.28, 0.21, 0.19, 0.95), Color(1, 1, 1, 0.25)))
	b.add_theme_stylebox_override("pressed", UiStyle.box_style(Color(0.16, 0.26, 0.32, 0.95), accent))
	b.add_theme_stylebox_override("hover_pressed", UiStyle.box_style(Color(0.19, 0.3, 0.37, 0.95), accent))
	b.add_theme_color_override("font_pressed_color", accent.lightened(0.4))
	b.add_theme_color_override("font_hover_pressed_color", accent.lightened(0.4))
	parent.add_child(b)
	return b


## Each button's count badge, and which section's button is lit (`open`).
func update_buttons(panels: Dictionary, player: Player, open: Hud.Section) -> void:
	for section in section_buttons:
		var panel: HudPanel = panels[section]
		panel.player = player
		var b: Button = section_buttons[section]
		var count := panel.get_count()
		var badge: Label = b.get_node("Count")
		badge.text = str(count)
		badge.visible = count > 0
		b.set_pressed_no_signal(section == open)


## What to show in the info box for the control the mouse is over, if it's
## one of our buttons: its name, shortcut, what it's for and its count.
## Returns "" for anything else.
func get_button_info(hovered: Control, panels: Dictionary) -> String:
	if hovered == events_button:
		return "Events (%s)\nShow or hide the event log. Events still come in while it's hidden." % OS.get_keycode_string(Hud.EVENTS_KEY)
	for section in section_buttons:
		if hovered == section_buttons[section]:
			var panel: HudPanel = panels[section]
			var text := "%s (%s)" % [panel.title, OS.get_keycode_string(panel.shortcut)]
			if panel.tooltip != "":
				text += "\n" + panel.tooltip
			var count := panel.get_count()
			if count > 0:
				text += "\n" + panel.get_count_text(count)
			return text
	return ""

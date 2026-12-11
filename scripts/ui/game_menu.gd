class_name GameMenu
extends ColorRect
## The menu that Escape opens in a game (Hud.game_menu), when nothing else is
## open: Resume, Save, Load, tutorial tips on/off, the testing buttons (+50
## resources, Unlock every tech), Main menu and Quit. It covers the screen and blocks the map while
## open (Hud.is_popup_open() counts it); Escape or Resume closes it.
##
## Like the rest of the HUD it doesn't change the game itself: its buttons
## emit Hud's signals, which Game acts on.

const MAIN_MENU_SCENE := "res://scenes/main_menu.tscn"

var hud: Hud
## Whether tutorial tips are on - set by the game (see Tutorials), shown on
## the tips button.
var tips_on := true:
	set(value):
		tips_on = value
		if _tips_button:
			_tips_button.text = _tips_text()

## A network game (see NetGame): saving and loading are off. Set by the game.
var network_game := false

var _tips_button: Button
var _save_button: Button
var _load_button: Button


func _init(p_hud: Hud) -> void:
	hud = p_hud
	set_anchors_preset(Control.PRESET_FULL_RECT)
	color = Color(0, 0, 0, 0.6)
	mouse_filter = Control.MOUSE_FILTER_STOP  # Block clicks to the map.
	visible = false
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var panel := PanelContainer.new()
	var style := UiStyle.box_style(Color(0.13, 0.09, 0.08, 0.97), Color(0.45, 0.25, 0.18), 2, 8)
	style.set_content_margin_all(24)
	panel.add_theme_stylebox_override("panel", style)
	center.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	panel.add_child(box)
	var title := UiStyle.heading("Menu")
	title.add_theme_font_size_override("font_size", 28)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)
	_add(box, "Resume", close)
	_save_button = _add(box, "Save game", func() -> void:
		hud.save_requested.emit()
		close())
	_load_button = _add(box, "Load game", func() -> void:
		close()
		hud.load_requested.emit())
	_tips_button = _add(box, _tips_text(), func() -> void:
		tips_on = not tips_on
		hud.tips_toggled.emit(tips_on))
	_tips_button.tooltip_text = "Popups that explain things the first time they come up."
	box.add_child(volume_row("Music", GameAudio.get_music_volume(), GameAudio.set_music_volume))
	box.add_child(volume_row("Sound effects", GameAudio.get_sfx_volume(), GameAudio.set_sfx_volume))
	# TESTING ONLY - remove before release (with Orders.debug_resources()).
	var debug := _add(box, "+%d of every resource (test)" % Orders.DEBUG_RESOURCE_AMOUNT,
		func() -> void: hud.debug_resources_requested.emit())
	debug.tooltip_text = "Testing only: give your colony %d of every resource." % Orders.DEBUG_RESOURCE_AMOUNT
	var techs := _add(box, "Unlock every tech (test)", func() -> void: hud.debug_all_techs_requested.emit())
	techs.tooltip_text = "Testing only: your colony researches every tech at once, for free."
	_add(box, "Main menu", func() -> void: get_tree().change_scene_to_file(MAIN_MENU_SCENE))
	_add(box, "Quit", func() -> void: get_tree().quit())


func is_open() -> bool:
	return visible


func open() -> void:
	hud.close_section()
	_load_button.disabled = not SaveGame.has_file() or network_game
	_load_button.tooltip_text = "" if SaveGame.has_file() else "No saved game yet."
	_save_button.disabled = network_game
	if network_game:
		_save_button.tooltip_text = "Network games can't be saved yet."
		_load_button.tooltip_text = "Leave the network game (Main menu) to load a saved game."
	visible = true
	hud.move_child(self, -1)


func close() -> void:
	visible = false


func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if visible and key and key.pressed and not key.echo and key.keycode == KEY_ESCAPE:
		close()
		get_viewport().set_input_as_handled()


func _add(box: VBoxContainer, text: String, on_pressed: Callable) -> Button:
	var b := UiStyle.make_button(text, on_pressed)
	b.custom_minimum_size = Vector2(280, 40)
	box.add_child(b)
	return b


## A label and a volume slider (see GameAudio.make_slider()), for this menu
## and the main menu.
static func volume_row(text: String, value: float, setter: Callable) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	var label := Label.new()
	label.text = text
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(label)
	row.add_child(GameAudio.make_slider(value, setter))
	return row


func _tips_text() -> String:
	return "Tutorial tips: %s" % ("On" if tips_on else "Off")

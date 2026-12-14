class_name MainMenu
extends Control
## The first screen: the title, Single player, Multiplayer (see
## MultiplayerMenu) and Load game. Single player opens its own menu: the
## ready-made games (GameSetup.PRESETS, which start at once) and Custom game,
## the game setup screen - the map size, and a list of the colonies with each
## one's colour and team - and Start game hands that setup to Game (see
## GameSetup, Game.pending_setup) and switches to the game scene.
##
## Built in code, in the HUD's look (see UiStyle).

const GAME_SCENE := "res://scenes/main.tscn"
## Small enough that a Huge map's full list (10 colonies) fits a 768-pixel-high screen.
const FONT_SIZE := 16
const TITLE_SIZE := 48
## Size of the colour swatch on each colour button.
const SWATCH_SIZE := 18
const WARNING_COLOR := Color(1.0, 0.5, 0.4)
## The colony list scrolls past this height (about 7 rows).
const MAX_LIST_HEIGHT := 300.0
## Width kept beside the list for its scroll bar.
const SCROLLBAR_ROOM := 14.0

## The game being set up on the setup screen.
var setup := GameSetup.default_setup()

## The network game screens (host, join, the lobby).
var multiplayer_menu: MultiplayerMenu
## The one panel in the middle of the screen; each screen refills it.
var _panel: VBoxContainer
## The colony list on the setup screen, and how far down it was scrolled
## (kept when the screen is rebuilt after a change).
var _scroll: ScrollContainer
var _list_scroll := 0


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	theme = Theme.new()
	theme.default_font_size = FONT_SIZE
	var background := ColorRect.new()
	background.color = Color(0.08, 0.04, 0.04)
	background.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(background)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var box := PanelContainer.new()
	var style := UiStyle.box_style(Color(0.13, 0.09, 0.08, 0.96), Color(0.45, 0.25, 0.18), 2, 8)
	style.set_content_margin_all(24)
	box.add_theme_stylebox_override("panel", style)
	center.add_child(box)
	_panel = VBoxContainer.new()
	_panel.add_theme_constant_override("separation", 8)
	box.add_child(_panel)
	multiplayer_menu = MultiplayerMenu.new(self)
	add_child(multiplayer_menu)
	show_title_screen()


func _unhandled_input(event: InputEvent) -> void:
	if multiplayer_menu.is_busy():
		return  # In a lobby: Leave is the way out.
	if event is InputEventKey and event.pressed and not event.echo \
			and (event as InputEventKey).keycode == KEY_ESCAPE:
		show_title_screen()


func show_title_screen() -> void:
	_clear()
	var title := UiStyle.heading("Extracting Mars")
	title.add_theme_font_size_override("font_size", TITLE_SIZE)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_panel.add_child(title)
	var subtitle := UiStyle.note("A colony strategy game on Mars")
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_panel.add_child(subtitle)
	_panel.add_child(_spacer(12))
	var single := UiStyle.make_button("Single player", show_single_player_screen)
	single.custom_minimum_size = Vector2(260, 44)
	_panel.add_child(single)
	var network := UiStyle.make_button("Multiplayer", multiplayer_menu.show_start)
	network.custom_minimum_size = Vector2(260, 44)
	_panel.add_child(network)
	var load_button := UiStyle.make_button("Load game", load_game)
	load_button.custom_minimum_size = Vector2(260, 44)
	load_button.disabled = not SaveGame.has_file()
	if load_button.disabled:
		load_button.tooltip_text = "No saved game yet."
	_panel.add_child(load_button)
	_panel.add_child(_spacer(12))
	_panel.add_child(GameMenu.volume_row("Music", GameAudio.get_music_volume(), GameAudio.set_music_volume))
	_panel.add_child(GameMenu.volume_row("Sound effects", GameAudio.get_sfx_volume(), GameAudio.set_sfx_volume))


## The Single player menu: Custom game (the setup screen), then the
## ready-made games (GameSetup.PRESETS), which start straight away.
func show_single_player_screen() -> void:
	_clear()
	var heading := UiStyle.heading("Single player")
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_panel.add_child(heading)
	_panel.add_child(_spacer(8))
	var custom := UiStyle.make_button("Custom game", show_setup_screen)
	custom.custom_minimum_size = Vector2(260, 44)
	custom.tooltip_text = "Pick the map size and every colony's colour and team."
	_panel.add_child(custom)
	_panel.add_child(_spacer(8))
	var note := UiStyle.note("Quick start: you against allied AI teams")
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_panel.add_child(note)
	for preset_name: String in GameSetup.PRESETS:
		var team_sizes: Array = GameSetup.PRESETS[preset_name]
		var b := UiStyle.make_button(preset_name, _start_preset.bind(team_sizes))
		b.custom_minimum_size = Vector2(260, 36)
		b.tooltip_text = _preset_tooltip(team_sizes)
		_panel.add_child(b)
	_panel.add_child(_spacer(8))
	_panel.add_child(UiStyle.make_button("Back", show_title_screen))


## Starts a ready-made game, keeping the tutorial tips choice.
func _start_preset(team_sizes: Array) -> void:
	var tips := setup.tutorial_tips
	setup = GameSetup.preset(team_sizes)
	setup.tutorial_tips = tips
	start_game()


## e.g. "You alone against 4 teams of 2 AIs, on a Huge map."
static func _preset_tooltip(team_sizes: Array) -> String:
	var total := 0
	for n: int in team_sizes:
		total += n
	var size := MapSize.label(GameSetup.map_size_for(total))
	var enemies := team_sizes.size() - 1
	var per_team: int = team_sizes[1]
	var against := ""
	if enemies == 1:
		against = "1 AI" if per_team == 1 else "%d allied AIs" % per_team
	else:
		against = "%d teams of %d AIs" % [enemies, per_team]
	return "You alone against %s, on a %s map." % [against, size]


## The game setup screen, rebuilt from `setup` after every change.
func show_setup_screen() -> void:
	_list_scroll = _scroll.scroll_vertical if is_instance_valid(_scroll) else 0
	_clear()
	_panel.add_child(UiStyle.heading("Custom game"))

	# Map size.
	_panel.add_child(UiStyle.note("Map size"))
	var sizes := HBoxContainer.new()
	for i in MapSize.count():
		var b := UiStyle.make_button(MapSize.label(i), _pick_map_size.bind(i))
		if i == setup.map_size:
			_highlight(b)
		b.custom_minimum_size.x = 100
		b.tooltip_text = "%d x %d tiles: best with %d colonies, holds up to %d." % [
				MapSize.width(i), MapSize.height(i), MapSize.recommended_players(i), MapSize.max_players(i)]
		sizes.add_child(b)
	_panel.add_child(sizes)
	_panel.add_child(UiStyle.note("Best with %d colonies, holds up to %d." % [
			MapSize.recommended_players(setup.map_size), MapSize.max_players(setup.map_size)]))
	_panel.add_child(_spacer(4))

	# The colonies.
	_panel.add_child(UiStyle.note("Colonies (same team number = allies)"))
	var rows := GridContainer.new()
	rows.columns = 4
	rows.add_theme_constant_override("h_separation", 10)
	rows.add_theme_constant_override("v_separation", 4)
	var most := MapSize.max_players(setup.map_size)
	for i in setup.players.size():
		_add_player_row(rows, i, i >= most)
	# A long list scrolls, so the screen fits a 768-pixel-high window.
	var scroll := ScrollContainer.new()
	_scroll = scroll
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.add_child(rows)
	_panel.add_child(scroll)
	var list_size := rows.get_combined_minimum_size()
	scroll.custom_minimum_size = Vector2(list_size.x + SCROLLBAR_ROOM, minf(list_size.y, MAX_LIST_HEIGHT))
	if list_size.y > MAX_LIST_HEIGHT:
		scroll.set_deferred("scroll_vertical", _list_scroll)
	var add := UiStyle.make_button("Add AI player", _add_ai)
	add.disabled = not setup.can_add_ai()
	if add.disabled:
		add.tooltip_text = "A %s map holds at most %d colonies." % [MapSize.label(setup.map_size), most]
	_panel.add_child(add)
	_panel.add_child(_spacer(4))

	# Tutorial tips.
	var tips := CheckBox.new()
	tips.text = "Tutorial tips"
	tips.button_pressed = setup.tutorial_tips
	tips.focus_mode = Control.FOCUS_NONE
	tips.tooltip_text = "Popups that explain things the first time they come up. (You can turn them off in game from the menu - Esc.)"
	tips.toggled.connect(func(on: bool) -> void: setup.tutorial_tips = on)
	_panel.add_child(tips)
	_panel.add_child(_spacer(4))

	# Back / Start.
	var problem := setup.problem()
	if problem != "":
		var warning := Label.new()
		warning.text = problem
		warning.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART  # As wide as the panel, no wider.
		warning.add_theme_color_override("font_color", WARNING_COLOR)
		_panel.add_child(warning)
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 10)
	buttons.add_child(UiStyle.make_button("Back", show_single_player_screen))
	var gap := Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	buttons.add_child(gap)
	var start := UiStyle.make_button("Start game", start_game)
	start.disabled = problem != ""
	start.custom_minimum_size.x = 160
	buttons.add_child(start)
	_panel.add_child(buttons)


## Starts the game set up on the setup screen.
func start_game() -> void:
	if setup.problem() != "":
		return
	Game.pending_setup = setup
	get_tree().change_scene_to_file(GAME_SCENE)


## Continues the saved game (see SaveGame), if there is a readable one.
func load_game() -> void:
	var data := SaveGame.read_file()
	if data.is_empty():
		return
	Game.pending_load = data
	get_tree().change_scene_to_file(GAME_SCENE)


## One colony's row: its name, colour, team and (for an AI) Remove.
## `too_many` marks a row the map has no room for.
func _add_player_row(rows: GridContainer, index: int, too_many: bool) -> void:
	var entry := setup.players[index]
	var name_label := Label.new()
	name_label.text = "AI %d" % index if entry.is_ai else "You"
	name_label.custom_minimum_size.x = 70
	if too_many:
		name_label.add_theme_color_override("font_color", WARNING_COLOR)
		name_label.tooltip_text = "No room for this colony on a %s map." % MapSize.label(setup.map_size)
		name_label.mouse_filter = Control.MOUSE_FILTER_STOP
	rows.add_child(name_label)

	var colour := UiStyle.make_button(Faction.colour_name(entry.colour).trim_suffix(" colony"), func() -> void:
		entry.colour = setup.next_free_colour(entry.colour)
		show_setup_screen())
	colour.icon = _swatch(Faction.palette_color(entry.colour))
	colour.alignment = HORIZONTAL_ALIGNMENT_LEFT
	colour.custom_minimum_size.x = 120
	colour.tooltip_text = "Click for the next colour nobody has taken."
	rows.add_child(colour)

	var team := UiStyle.make_button("Team %d" % entry.team, func() -> void:
		entry.team = entry.team % setup.team_count() + 1
		show_setup_screen())
	team.custom_minimum_size.x = 100
	team.tooltip_text = "Click for the next team. Colonies on the same team are allies and win together."
	rows.add_child(team)

	if entry.is_ai:
		rows.add_child(UiStyle.make_button("Remove", func() -> void:
			setup.remove(index)
			show_setup_screen()))
	else:
		rows.add_child(Control.new())


func _pick_map_size(index: int) -> void:
	setup.map_size = index
	show_setup_screen()


func _add_ai() -> void:
	setup.add_ai()
	show_setup_screen()


func _clear() -> void:
	for child in _panel.get_children():
		_panel.remove_child(child)
		child.queue_free()


## Marks `b` as the picked one of a row of choices: lighter, with a bright
## border.
static func _highlight(b: Button) -> void:
	var style := UiStyle.box_style(Color(0.5, 0.33, 0.25), Color(1.0, 0.75, 0.45), 2, 4)
	style.set_content_margin_all(5)
	style.content_margin_left = 10
	style.content_margin_right = 10
	for state in ["normal", "hover", "pressed"]:
		b.add_theme_stylebox_override(state, style)


static func _spacer(height: int) -> Control:
	var c := Control.new()
	c.custom_minimum_size.y = height
	return c


## A small square of `color` with a dark border, for a button's icon.
static func _swatch(color: Color) -> Texture2D:
	var image := Image.create(SWATCH_SIZE, SWATCH_SIZE, false, Image.FORMAT_RGBA8)
	image.fill(Color(0.05, 0.03, 0.03))
	image.fill_rect(Rect2i(2, 2, SWATCH_SIZE - 4, SWATCH_SIZE - 4), color)
	return ImageTexture.create_from_image(image)

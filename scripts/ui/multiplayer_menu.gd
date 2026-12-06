class_name MultiplayerMenu
extends Node
## The main menu's network game screens (MainMenu.multiplayer_menu): host or
## join, connecting, and the lobby, where everyone picks their colour and
## team and the host sets up the rest and starts the game. Drawn into the
## main menu's panel; follows Net (see NetSession), redrawing whenever the
## lobby changes.

const ADDRESS_WIDTH := 220
const FRIEND_NAME_WIDTH := 220
const FRIEND_LIST_HEIGHT := 180

var menu: MainMenu
## The network session (the autoload "Net").
var net: NetSession:
	get:
		return NetSession.main
## Why the last session ended, shown on the host/join screen.
var _message := ""
## Whether the lobby shows the Steam friends to invite.
var _friends_open := false
## The last address typed in to join.
static var _last_address := "127.0.0.1"


func _init(p_menu: MainMenu) -> void:
	menu = p_menu


func _ready() -> void:
	net.changed.connect(_on_net_changed)
	net.session_ended.connect(func(reason: String) -> void: _message = reason)


## Whether one of these screens should be up (a session is under way).
func is_busy() -> bool:
	return net.is_active()


func _on_net_changed() -> void:
	match net.state:
		NetSession.State.CONNECTING:
			show_connecting()
		NetSession.State.LOBBY:
			show_lobby()
		NetSession.State.OFFLINE:
			if _message != "":
				show_start()


## Host or join.
func show_start() -> void:
	menu._clear()
	_friends_open = false
	var panel := menu._panel
	panel.add_child(UiStyle.heading("Multiplayer"))
	if _message != "":
		panel.add_child(_warning(_message))
		_message = ""

	panel.add_child(UiStyle.note("Your name"))
	var name_edit := LineEdit.new()
	name_edit.text = net.player_name
	name_edit.max_length = NetSession.NAME_LENGTH
	name_edit.text_changed.connect(func(text: String) -> void: net.player_name = NetSession._clean_name(text))
	panel.add_child(name_edit)
	panel.add_child(MainMenu._spacer(6))

	if net.steam.available:
		var steam_host := UiStyle.make_button("Host on Steam", net.host_steam)
		steam_host.custom_minimum_size = Vector2(260, 40)
		panel.add_child(steam_host)
		panel.add_child(UiStyle.note("Friends join from your name in their Steam friends list, or from an invite."))
		panel.add_child(MainMenu._spacer(6))

	var host := UiStyle.make_button("Host by IP address", func() -> void:
		var problem := net.host_direct()
		if problem != "":
			_message = problem
			show_start())
	host.custom_minimum_size = Vector2(260, 40)
	panel.add_child(host)
	panel.add_child(UiStyle.note("Others join with this computer's address (port %d)." % NetSession.DEFAULT_PORT))
	panel.add_child(MainMenu._spacer(6))

	panel.add_child(UiStyle.note("Join a game at this address"))
	var join_row := HBoxContainer.new()
	var address := LineEdit.new()
	address.text = _last_address
	address.custom_minimum_size.x = ADDRESS_WIDTH
	join_row.add_child(address)
	var join := func() -> void:
		_last_address = address.text.strip_edges()
		var problem := net.join_direct(_last_address)
		if problem != "":
			_message = problem
			show_start()
	address.text_submitted.connect(func(_t: String) -> void: join.call())
	join_row.add_child(UiStyle.make_button("Join", join))
	panel.add_child(join_row)
	panel.add_child(MainMenu._spacer(6))
	panel.add_child(UiStyle.make_button("Back", menu.show_title_screen))


func show_connecting() -> void:
	menu._clear()
	menu._panel.add_child(UiStyle.heading("Multiplayer"))
	menu._panel.add_child(UiStyle.note("Connecting..."))
	menu._panel.add_child(UiStyle.make_button("Cancel", func() -> void:
		net.leave()
		show_start()))


## The lobby, redrawn after every change.
func show_lobby() -> void:
	var setup := net.setup
	var me := net.my_peer()
	var host := net.is_host()
	menu._clear()
	var panel := menu._panel
	panel.add_child(UiStyle.heading("Network game"))
	if host and net.steam.lobby_id == 0:  # Hosting by IP address.
		var addresses := _local_addresses()
		panel.add_child(UiStyle.note("You're hosting. Others join with %s (port %d)." % [
			" or ".join(addresses) if not addresses.is_empty() else "this computer's address", NetSession.DEFAULT_PORT]))

	# Map size.
	panel.add_child(UiStyle.note("Map size" + ("" if host else " (the host picks)")))
	var sizes := HBoxContainer.new()
	for i in MapSize.count():
		var b := UiStyle.make_button(MapSize.label(i), net.lobby_action.bind("map_size", i))
		if i == setup.map_size:
			MainMenu._highlight(b)
		b.disabled = not host and i != setup.map_size
		b.custom_minimum_size.x = 100
		sizes.add_child(b)
	panel.add_child(sizes)
	panel.add_child(UiStyle.note("Best with %d colonies, holds up to %d." % [
			MapSize.recommended_players(setup.map_size), MapSize.max_players(setup.map_size)]))
	panel.add_child(MainMenu._spacer(4))

	# The colonies.
	panel.add_child(UiStyle.note("Colonies (same team number = allies). Pick your colour and team."))
	var rows := GridContainer.new()
	rows.columns = 4
	rows.add_theme_constant_override("h_separation", 10)
	rows.add_theme_constant_override("v_separation", 4)
	var ai_number := 0
	for i in setup.players.size():
		var entry := setup.players[i]
		var who := Label.new()
		if entry.is_ai:
			ai_number += 1
			who.text = "AI %d" % ai_number
		else:
			who.text = entry.player_name + (" (you)" if entry.peer_id == me else "") + (" - host" if entry.peer_id == 1 else "")
		who.custom_minimum_size.x = 160
		if i >= MapSize.max_players(setup.map_size):
			who.add_theme_color_override("font_color", MainMenu.WARNING_COLOR)
		rows.add_child(who)
		var colour := UiStyle.make_button(Faction.colour_name(entry.colour).trim_suffix(" colony"),
			net.lobby_action.bind("colour", i))
		colour.icon = MainMenu._swatch(Faction.palette_color(entry.colour))
		colour.alignment = HORIZONTAL_ALIGNMENT_LEFT
		colour.custom_minimum_size.x = 120
		colour.disabled = not net.can_edit(me, i, "colour")
		rows.add_child(colour)
		var team := UiStyle.make_button("Team %d" % entry.team, net.lobby_action.bind("team", i))
		team.custom_minimum_size.x = 100
		team.disabled = not net.can_edit(me, i, "team")
		team.tooltip_text = "Click for the next team. Colonies on the same team are allies and win together."
		rows.add_child(team)
		if net.can_edit(me, i, "remove"):
			rows.add_child(UiStyle.make_button("Remove", net.lobby_action.bind("remove", i)))
		else:
			rows.add_child(Control.new())
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.add_child(rows)
	panel.add_child(scroll)
	var list_size := rows.get_combined_minimum_size()
	scroll.custom_minimum_size = Vector2(list_size.x + MainMenu.SCROLLBAR_ROOM, minf(list_size.y, MainMenu.MAX_LIST_HEIGHT))
	if host:
		var add := UiStyle.make_button("Add AI player", net.lobby_action.bind("add_ai", 0))
		add.disabled = not setup.can_add_ai()
		panel.add_child(add)
	panel.add_child(MainMenu._spacer(4))

	var tips := CheckBox.new()
	tips.text = "Tutorial tips (just for you)"
	tips.button_pressed = net.tutorial_tips
	tips.focus_mode = Control.FOCUS_NONE
	tips.toggled.connect(func(on: bool) -> void: net.tutorial_tips = on)
	panel.add_child(tips)
	panel.add_child(MainMenu._spacer(4))

	var problem := setup.problem()
	if problem != "":
		panel.add_child(_warning(problem))
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 10)
	buttons.add_child(UiStyle.make_button("Leave", func() -> void:
		net.leave()
		show_start()))
	if net.steam.lobby_id != 0:
		var invite := UiStyle.make_button("Hide friends" if _friends_open else "Invite friends", func() -> void:
			_friends_open = not _friends_open
			show_lobby())
		buttons.add_child(invite)
	var gap := Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	buttons.add_child(gap)
	if host:
		var start := UiStyle.make_button("Start game", net.start_game)
		start.disabled = problem != ""
		start.custom_minimum_size.x = 160
		buttons.add_child(start)
	else:
		buttons.add_child(UiStyle.note("Waiting for the host to start..."))
	panel.add_child(buttons)
	if _friends_open and net.steam.lobby_id != 0:
		panel.add_child(MainMenu._spacer(4))
		_add_friend_list(panel)


## The online Steam friends, each with an Invite button.
func _add_friend_list(panel: Control) -> void:
	var friends := net.steam.online_friends()
	if friends.is_empty():
		panel.add_child(UiStyle.note("None of your Steam friends are online."))
		return
	panel.add_child(UiStyle.note("They get a Steam invite; they need the game running to accept it."))
	var rows := GridContainer.new()
	rows.columns = 2
	rows.add_theme_constant_override("h_separation", 10)
	rows.add_theme_constant_override("v_separation", 4)
	for friend in friends:
		var who := Label.new()
		who.text = friend.name + ("  (in game)" if friend.in_game else "")
		who.custom_minimum_size.x = FRIEND_NAME_WIDTH
		who.clip_text = true
		rows.add_child(who)
		var sent: bool = net.steam.invited.has(friend.id)
		var button := UiStyle.make_button("Invited" if sent else "Invite", func() -> void:
			if net.steam.invite(friend.id):
				show_lobby())
		button.disabled = sent
		button.custom_minimum_size.x = 90
		rows.add_child(button)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.add_child(rows)
	panel.add_child(scroll)
	var list_size := rows.get_combined_minimum_size()
	scroll.custom_minimum_size = Vector2(list_size.x + MainMenu.SCROLLBAR_ROOM, minf(list_size.y, FRIEND_LIST_HEIGHT))


static func _warning(text: String) -> Label:
	var warning := Label.new()
	warning.text = text
	warning.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	warning.custom_minimum_size.x = 360
	warning.add_theme_color_override("font_color", MainMenu.WARNING_COLOR)
	return warning


## This computer's IPv4 addresses on its networks (not loopback).
static func _local_addresses() -> PackedStringArray:
	var result: PackedStringArray = []
	for address in IP.get_local_addresses():
		if address.count(".") == 3 and not address.begins_with("127.") and not address.begins_with("169.254."):
			result.append(address)
	return result

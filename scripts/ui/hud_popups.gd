class_name HudPopups
extends Node
## The HUD's popups and event banners (Hud.popups): the starvation, colony
## destroyed, winner and game over popups that cover the screen, and the
## banners (see Notices) that play at the top of it one after another.
## Popups wait their turn too: one shows at a time. The controls are added
## to the Hud's layer itself; Hud passes its show_...() calls on to this.

var hud: Hud
## Our Infantry hit a rival hub (banner and knockout popup).
const HUB_STRIKE_COLOR := Color(1.0, 0.8, 0.25)
## A burst with a cracked dome, for hitting a rival hub.
const STRIKE_SVG := """<svg xmlns="http://www.w3.org/2000/svg" width="64" height="64">
<path d="M32 2l6 14 14-8-6 15 16 3-14 8 10 12-16-3-1 16-9-13-9 13-1-16-16 3 10-12L2 26l16-3-6-15 14 8z" fill="#ffb02e" stroke="#fff1b8" stroke-width="2" stroke-linejoin="round"/>
<path d="M20 40a12 12 0 0 1 24 0z" fill="#3a2a10" stroke="#fff1b8" stroke-width="2"/>
<path d="M32 28l-3 6 4 2-2 4" fill="none" stroke="#ffb02e" stroke-width="2"/>
</svg>"""
## An eye, for an enemy sighted (see Notices: "alert").
const SIGHTED_SVG := """<svg xmlns="http://www.w3.org/2000/svg" width="48" height="48">
<path d="M3 24C10 12 38 12 45 24C38 36 10 36 3 24z" fill="#3a2a10" stroke="#ffc24a" stroke-width="3"/>
<circle cx="24" cy="24" r="8" fill="#ffc24a"/><circle cx="24" cy="24" r="3.5" fill="#1a1208"/>
</svg>"""
## Banners for a heads-up rather than a warning (see Notices: "alert").
const ALERT_COLOR := Color(1.0, 0.76, 0.29)
## A warning triangle, for our hub being hit.
const WARNING_SVG := """<svg xmlns="http://www.w3.org/2000/svg" width="64" height="64">
<path d="M32 4L62 58H2z" fill="#b01810" stroke="#ffd0c8" stroke-width="3" stroke-linejoin="round"/>
<rect x="28" y="20" width="8" height="22" rx="2" fill="#fff"/>
<circle cx="32" cy="50" r="4" fill="#fff"/>
</svg>"""
## Tutorial tips (see show_tip()).
const TIP_COLOR := Color(0.55, 0.85, 1.0)
## A light bulb, for tutorial tips.
const TIP_SVG := """<svg xmlns="http://www.w3.org/2000/svg" width="36" height="36">
<path d="M18 3a11 11 0 0 0-6 20c1.5 1 2 2.5 2 4h8c0-1.5.5-3 2-4a11 11 0 0 0-6-20z" fill="#2a4a5a" stroke="#8cd9ff" stroke-width="2"/>
<path d="M14 30h8M15 33h6" stroke="#8cd9ff" stroke-width="2" stroke-linecap="round"/>
<path d="M15 17l3 4 3-4" fill="none" stroke="#fff1b8" stroke-width="1.6"/>
</svg>"""
var game_over := false
## The popup covering the screen, or null.
var popup: Control = null
## Popups waiting for the open one to close (e.g. a colony knocked out and a
## winner on the same turn), shown in turn: Callables that show them.
var _waiting_popups: Array[Callable] = []
## Event banners waiting to play (see show_notice()); the first is on screen.
var _notice_queue: Array[Dictionary] = []


func _init(p_hud: Hud) -> void:
	hud = p_hud


## Puts the open popup (game over, winner...) back on top, e.g. over a
## battle replay that has just opened.
func raise_popup() -> void:
	if popup:
		hud.move_child(popup, -1)


## Covers the screen with a final message and a Play Again button. `won`
## picks the fanfare over the sad notes.
func show_game_over(title: String, message: String, color: Color, won := false) -> void:
	GameAudio.play("victory" if won else "defeat")
	game_over = true
	hud.top_bar.end_turn_button.disabled = true
	_waiting_popups.clear()
	if popup:
		popup.queue_free()
		popup = null
	_show_popup(title, message, color, false)


## Announces the winner. Unlike game over, the player can close it with
## Keep Playing and carry on; `popup_closed` is emitted when they do.
func show_winner(title: String, message: String, color: Color) -> void:
	if popup:
		_waiting_popups.append(show_winner.bind(title, message, color))
		return
	GameAudio.play("victory")
	_show_popup(title, message, color, true)


## Shows an event banner (see Notices) at the top of the screen. Good news:
## a gold banner punches in with a flash, to feel like a win. A warning: the
## screen edges pulse red and a red banner shakes. Doesn't stop play; fades
## out by itself. Banners queue up and play one after another.
func show_notice(notice: Dictionary) -> void:
	if game_over:
		return
	_notice_queue.append(notice)
	if _notice_queue.size() == 1:
		_play_notice(notice)


## Plays the first queued banner, then the next once it has faded.
func _play_notice(notice: Dictionary) -> void:
	hud.notice_shown.emit(notice)
	var good: bool = notice["good"]
	# A heads-up (e.g. an enemy sighted): amber, no flash, shake or red edges.
	var alert: bool = notice.get("alert", false)
	var color := HUB_STRIKE_COLOR if good else (ALERT_COLOR if alert else Hud.SHORT_COLOR)
	GameAudio.play("notice_good" if good else ("alert" if alert else "warning"))
	var layer := Control.new()
	layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(layer)
	if popup:
		hud.move_child(popup, -1)

	# Flash (good news) or red pulses round the edges (warning).
	var flash := ColorRect.new()
	flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if good:
		flash.color = Color(1.0, 0.85, 0.4, 0.0)
	elif alert:
		flash.color = Color(0, 0, 0, 0)
	else:
		flash.color = Color(0, 0, 0, 0)
		var edges := StyleBoxFlat.new()
		edges.bg_color = Color(0, 0, 0, 0)
		edges.set_border_width_all(28)
		edges.border_color = Color(0.9, 0.05, 0.02, 0.85)
		edges.border_blend = true
		var frame := Panel.new()
		frame.set_anchors_preset(Control.PRESET_FULL_RECT)
		frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
		frame.add_theme_stylebox_override("panel", edges)
		frame.modulate.a = 0.0
		layer.add_child(frame)
		var pulse := create_tween()
		for i in 3:
			pulse.tween_property(frame, "modulate:a", 1.0, 0.22)
			pulse.tween_property(frame, "modulate:a", 0.15, 0.38)
		pulse.tween_property(frame, "modulate:a", 0.0, 0.6)
	layer.add_child(flash)

	# The banner.
	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_theme_stylebox_override("panel", UiStyle.box_style(
		Color(0.16, 0.11, 0.03, 0.96) if good or alert else Color(0.2, 0.03, 0.03, 0.96), color, 2 if alert else 3, 10))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	panel.add_child(row)
	var icon := TextureRect.new()
	icon.texture = UiStyle.svg_texture(STRIKE_SVG if good else (SIGHTED_SVG if alert else WARNING_SVG))
	icon.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	row.add_child(icon)
	var box := VBoxContainer.new()
	row.add_child(box)
	var title := Label.new()
	title.text = notice["title"]
	title.add_theme_font_size_override("font_size", 22 if alert else 30)
	title.add_theme_color_override("font_color", color)
	box.add_child(title)
	var body := Label.new()
	body.text = notice["body"]
	body.add_theme_font_size_override("font_size", 17)
	box.add_child(body)
	layer.add_child(panel)
	var width := get_viewport().get_visible_rect().size.x
	panel.reset_size()
	var rest := Vector2((width - panel.size.x) / 2.0, Hud.TOP_CLEARANCE + 24)
	panel.position = rest
	panel.pivot_offset = panel.size / 2.0
	panel.modulate.a = 0.0

	var tween := create_tween()
	if good:
		panel.scale = Vector2(1.6, 1.6)
		tween.tween_property(flash, "color:a", 0.35, 0.08)
		tween.parallel().tween_property(panel, "modulate:a", 1.0, 0.12)
		tween.parallel().tween_property(panel, "scale", Vector2.ONE, 0.45) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tween.parallel().tween_property(flash, "color:a", 0.0, 0.6).set_delay(0.08)
		tween.tween_property(panel, "scale", Vector2(1.06, 1.06), 0.15)
		tween.tween_property(panel, "scale", Vector2.ONE, 0.15)
		tween.tween_interval(2.6)
	elif alert:
		tween.tween_property(panel, "modulate:a", 1.0, 0.25)
		tween.tween_interval(2.4)
	else:
		tween.tween_property(panel, "modulate:a", 1.0, 0.15)
		for i in 8:  # Shake.
			var dx := (12.0 - i * 1.4) * (1 if i % 2 == 0 else -1)
			tween.tween_property(panel, "position", rest + Vector2(dx, 0), 0.05)
		tween.tween_property(panel, "position", rest, 0.05)
		tween.tween_interval(3.4)
	tween.tween_property(panel, "modulate:a", 0.0, 0.6)
	tween.tween_callback(layer.queue_free)
	tween.tween_callback(_next_notice)


func _next_notice() -> void:
	if not _notice_queue.is_empty():
		_notice_queue.pop_front()
	if not _notice_queue.is_empty() and not game_over:
		_play_notice(_notice_queue[0])


## A wilted sprout in a cracked pot, for the starvation popup.
const WILTED_SVG := """<svg xmlns="http://www.w3.org/2000/svg" width="64" height="64">
<path d="M18 40h28l-4 18H22z" fill="#8a4a32" stroke="#c9785a" stroke-width="2"/>
<path d="M30 42l3 6-3 4 2 5" fill="none" stroke="#2a1410" stroke-width="2"/>
<path d="M32 40c0-10 2-16 8-20" fill="none" stroke="#9a8a4a" stroke-width="3" stroke-linecap="round"/>
<path d="M40 20c6 2 8 8 7 14-5-2-8-7-7-14z" fill="#8a7a3a"/>
<path d="M33 30c-6-1-10 2-12 7 6 1 10-2 12-7z" fill="#7a6a32"/>
<circle cx="47" cy="38" r="1.6" fill="#8a7a3a"/>
</svg>"""


## Makes sure the player notices their units are starving (see
## PlayerEconomy.starve() for `report`): a red flash, then a popup that
## springs in explaining why and how to fix it. Blocks the map until closed
## with Understood (`popup_closed` is emitted then).
func show_starvation(report: Dictionary) -> void:
	if game_over:
		return
	if popup:
		_waiting_popups.append(show_starvation.bind(report))
		return
	hud.close_section()
	GameAudio.play("starvation")
	var shade := ColorRect.new()
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.color = Color(0.6, 0.05, 0.02, 0.0)
	shade.mouse_filter = Control.MOUSE_FILTER_STOP  # Block clicks to the map.
	hud.add_child(shade)
	popup = shade
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.add_child(center)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UiStyle.box_style(Color(0.12, 0.05, 0.05, 0.98), Hud.SHORT_COLOR, 3, 10))
	center.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	panel.add_child(box)

	var icon := TextureRect.new()
	icon.texture = UiStyle.svg_texture(WILTED_SVG)
	icon.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	box.add_child(icon)
	var died: bool = report["died"]
	var title := Label.new()
	title.text = "A Unit Has Starved" if died else "Your Units Are Starving"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 34)
	title.add_theme_color_override("font_color", Hud.SHORT_COLOR)
	box.add_child(title)
	var who := Label.new()
	who.text = "%s has starved to death." % report["unit"] if died \
		else "%s went hungry and lost %d HP (%d/%d left)." % [report["unit"], PlayerEconomy.STARVE_DAMAGE, report["hp"], report["max_hp"]]
	who.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	who.add_theme_font_size_override("font_size", 20)
	box.add_child(who)
	var body := Label.new()
	body.text = _starvation_text(report)
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.custom_minimum_size.x = 480
	box.add_child(body)
	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_child(buttons)
	var ok := UiStyle.make_button("Understood", func() -> void:
		var out := shade.create_tween()
		out.tween_property(shade, "modulate:a", 0.0, 0.2)
		out.tween_callback(shade.queue_free)
		close_popup())
	ok.custom_minimum_size.x = 160
	buttons.add_child(ok)

	# The animation: the screen flashes red and settles to a dark shade while
	# the popup springs in, then the icon shudders.
	panel.modulate.a = 0.0
	panel.scale = Vector2(0.6, 0.6)
	panel.resized.connect(func() -> void: panel.pivot_offset = panel.size / 2.0)
	var flash := shade.create_tween()
	flash.tween_property(shade, "color", Color(0.75, 0.05, 0.02, 0.55), 0.12)
	flash.tween_property(shade, "color", Color(0.08, 0.0, 0.0, 0.65), 0.45)
	var pop := shade.create_tween().set_parallel()
	pop.tween_property(panel, "modulate:a", 1.0, 0.25).set_delay(0.1)
	pop.tween_property(panel, "scale", Vector2.ONE, 0.45).set_delay(0.1) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	icon.resized.connect(func() -> void: icon.pivot_offset = icon.size / 2.0)
	var shake := shade.create_tween()
	shake.tween_interval(0.5)
	for angle in [0.18, -0.15, 0.1, -0.06, 0.0]:
		shake.tween_property(icon, "rotation", angle, 0.07)


## Why the units are starving and what to do about it.
func _starvation_text(report: Dictionary) -> String:
	var production: float = report["production"]
	var eaten: int = report["eaten"]
	var made := production + eaten
	var lines: PackedStringArray = []
	lines.append("Your colony makes %s biomass a turn, but your %d units eat %d: you're %s short." % [
		ResourceDeposit.format_amount(made), report["units"], eaten, ResourceDeposit.format_amount(-production)])
	lines.append("Every turn biomass production is below zero, one unit goes hungry and loses %d HP - the most injured first, the Miner and Builders last. A unit with no HP left dies." % PlayerEconomy.STARVE_DAMAGE)
	var after: float = report["after"]
	if after >= 0:
		lines.append("With one less unit to feed, production is back to %s a turn, so the starving stops - for now." % ResourceDeposit.format_change(after))
	else:
		lines.append("Production is still %s a turn: another unit will go hungry at the end of next turn." % ResourceDeposit.format_change(after))
	lines.append("To grow more food, build a Greenhouse (Buildings, B) or connect a Biomass extractor to your hub with conveyor belts.")
	return "\n\n".join(lines)


## Our Infantry knocked out `other`'s hub: a triumphant popup. Play waits
## until it's closed (`popup_closed`).
func show_colony_destroyed(other: String) -> void:
	if game_over:
		return
	if popup:
		_waiting_popups.append(show_colony_destroyed.bind(other))
		return
	hud.close_section()
	GameAudio.play("victory")
	var shade := ColorRect.new()
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.color = Color(0.35, 0.25, 0.0, 0.0)
	shade.mouse_filter = Control.MOUSE_FILTER_STOP
	hud.add_child(shade)
	popup = shade
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.add_child(center)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UiStyle.box_style(Color(0.14, 0.1, 0.03, 0.98), HUB_STRIKE_COLOR, 4, 12))
	center.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	panel.add_child(box)
	var icon := TextureRect.new()
	icon.texture = UiStyle.svg_texture(STRIKE_SVG)
	icon.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	box.add_child(icon)
	var title := Label.new()
	title.text = "COLONY DESTROYED!"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 40)
	title.add_theme_color_override("font_color", HUB_STRIKE_COLOR)
	box.add_child(title)
	var body := Label.new()
	body.text = "Our Infantry have stormed the %s's hub - it's our FOB now, and everything they had left is ours.\nTheir colony has fallen - one less rival standing between us and Mars." % other
	body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	body.add_theme_font_size_override("font_size", 18)
	box.add_child(body)
	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_child(buttons)
	buttons.add_child(UiStyle.make_button("Onward", func() -> void:
		shade.queue_free()
		close_popup()))
	panel.pivot_offset = Vector2.ZERO
	panel.modulate.a = 0.0
	panel.scale = Vector2(0.6, 0.6)
	await get_tree().process_frame
	panel.pivot_offset = panel.size / 2.0
	var tween := create_tween()
	tween.tween_property(shade, "color:a", 0.65, 0.25)
	tween.parallel().tween_property(panel, "modulate:a", 1.0, 0.2)
	tween.parallel().tween_property(panel, "scale", Vector2.ONE, 0.5) \
		.set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)


## Shows a tutorial tip (see Tutorials): its title, picture (if it has one)
## and text, with Got it and Turn off tips. `on_closed(turn_off: bool)` is
## called when it's closed, before `popup_closed`. Blocks the map until then.
func show_tip(tip: Tutorial, on_closed: Callable) -> void:
	if game_over:
		return
	if popup:
		_waiting_popups.append(show_tip.bind(tip, on_closed))
		return
	GameAudio.play("tip")
	var shade := ColorRect.new()
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.color = Color(0, 0, 0, 0.0)
	shade.mouse_filter = Control.MOUSE_FILTER_STOP  # Block clicks to the map.
	hud.add_child(shade)
	popup = shade
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.add_child(center)
	var panel := PanelContainer.new()
	var style := UiStyle.box_style(Color(0.08, 0.1, 0.12, 0.98), TIP_COLOR, 2, 10)
	style.set_content_margin_all(20)
	panel.add_theme_stylebox_override("panel", style)
	center.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	panel.add_child(box)
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 10)
	box.add_child(header)
	var icon := TextureRect.new()
	icon.texture = UiStyle.svg_texture(TIP_SVG)
	icon.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	header.add_child(icon)
	var title := Label.new()
	title.text = tip.title
	title.add_theme_font_size_override("font_size", 26)
	title.add_theme_color_override("font_color", TIP_COLOR)
	header.add_child(title)
	var picture := tip.make_illustration()
	if picture:
		var frame := CenterContainer.new()
		frame.add_child(picture)
		box.add_child(frame)
	var body := Label.new()
	body.text = tip.message
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.custom_minimum_size.x = 520
	body.add_theme_font_size_override("font_size", 17)
	box.add_child(body)
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 12)
	box.add_child(buttons)
	var close := func(turn_off: bool) -> void:
		if popup != shade:
			return  # Already closed.
		var out := shade.create_tween()
		out.tween_property(shade, "modulate:a", 0.0, 0.15)
		out.tween_callback(shade.queue_free)
		on_closed.call(turn_off)
		close_popup()
	var off := UiStyle.make_button("Turn off tips", close.bind(true))
	off.tooltip_text = "No more tutorial tips this game. (You can turn them back on from the menu - Esc.)"
	off.modulate = Color(1, 1, 1, 0.7)
	buttons.add_child(off)
	var gap := Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	buttons.add_child(gap)
	var ok := UiStyle.make_button("Got it", close.bind(false))
	ok.custom_minimum_size.x = 140
	buttons.add_child(ok)

	# Fade the shade in and slide the panel up into place.
	panel.modulate.a = 0.0
	var fade := shade.create_tween().set_parallel()
	fade.tween_property(shade, "color:a", 0.45, 0.2)
	fade.tween_property(panel, "modulate:a", 1.0, 0.25)
	center.position.y = 30
	fade.tween_property(center, "position:y", 0.0, 0.3).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


## An alert about one of our bases (see BaseAlerts): a warning icon, its
## title and text, and `buttons` - [label, Callable] each (an empty Callable
## just closes it); any of them closes it, then does its thing.
## `on_closed()` is called when it's closed, before `popup_closed`. `sound` is
## what plays as it opens: the urgent "warning" by default, or a milder one
## for something that isn't urgent (e.g. "alert", the heads-up). Blocks
## the map until then.
func show_alert(title: String, message: String, buttons: Array, on_closed: Callable, sound := "warning") -> void:
	if game_over:
		return
	if popup:
		_waiting_popups.append(show_alert.bind(title, message, buttons, on_closed, sound))
		return
	GameAudio.play(sound)
	var shade := ColorRect.new()
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.color = Color(0, 0, 0, 0.0)
	shade.mouse_filter = Control.MOUSE_FILTER_STOP  # Block clicks to the map.
	hud.add_child(shade)
	popup = shade
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.add_child(center)
	var panel := PanelContainer.new()
	var style := UiStyle.box_style(Color(0.12, 0.08, 0.06, 0.98), ALERT_COLOR, 2, 10)
	style.set_content_margin_all(20)
	panel.add_theme_stylebox_override("panel", style)
	center.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	panel.add_child(box)
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 10)
	box.add_child(header)
	var icon := TextureRect.new()
	icon.texture = UiStyle.svg_texture(WARNING_SVG)
	icon.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	header.add_child(icon)
	var title_label := Label.new()
	title_label.text = title
	title_label.add_theme_font_size_override("font_size", 26)
	title_label.add_theme_color_override("font_color", ALERT_COLOR)
	header.add_child(title_label)
	var body := Label.new()
	body.text = message
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.custom_minimum_size.x = 520
	body.add_theme_font_size_override("font_size", 17)
	box.add_child(body)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_END
	row.add_theme_constant_override("separation", 12)
	box.add_child(row)
	for entry: Array in buttons:
		var action: Callable = entry[1]
		row.add_child(UiStyle.make_button(entry[0], func() -> void:
			if popup != shade:
				return  # Already closed.
			shade.queue_free()
			on_closed.call()
			close_popup()
			if action.is_valid():
				action.call()))
	panel.modulate.a = 0.0
	var fade := shade.create_tween().set_parallel()
	fade.tween_property(shade, "color:a", 0.45, 0.2)
	fade.tween_property(panel, "modulate:a", 1.0, 0.25)


## A popup that can be closed was closed: show the next one waiting, or
## let play carry on (`popup_closed`) once there are none.
func close_popup() -> void:
	popup = null
	if not _waiting_popups.is_empty():
		_waiting_popups.pop_front().call()
	else:
		hud.popup_closed.emit()


## A message box in the middle of the screen that blocks clicks to the map.
## Always has Play Again; `can_continue` adds Keep Playing, which closes it.
func _show_popup(title: String, message: String, color: Color, can_continue: bool) -> void:
	hud.close_section()
	var shade := ColorRect.new()
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.color = Color(0, 0, 0, 0.6)
	shade.mouse_filter = Control.MOUSE_FILTER_STOP  # Block clicks to the map.
	hud.add_child(shade)
	popup = shade
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.add_child(center)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UiStyle.box_style(Color(0.1, 0.07, 0.07, 0.97), color, 3, 10))
	center.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 14)
	panel.add_child(box)
	var title_label := Label.new()
	title_label.text = title
	title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title_label.add_theme_font_size_override("font_size", 36)
	title_label.add_theme_color_override("font_color", color)
	box.add_child(title_label)
	var body := Label.new()
	body.text = message
	body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.custom_minimum_size.x = 420
	box.add_child(body)
	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 12)
	box.add_child(buttons)
	if can_continue:
		buttons.add_child(UiStyle.make_button("Keep Playing", func() -> void:
			shade.queue_free()
			close_popup()))
	if hud.game_menu.network_game:
		# A network game can't simply restart: back to the menu (which leaves it).
		buttons.add_child(UiStyle.make_button("Main Menu", func() -> void:
			get_tree().change_scene_to_file(GameMenu.MAIN_MENU_SCENE)))
	else:
		buttons.add_child(UiStyle.make_button("Play Again", func() -> void: get_tree().reload_current_scene()))


## True while a popup (winner or game over) is covering the screen.
func is_popup_open() -> bool:
	return popup != null

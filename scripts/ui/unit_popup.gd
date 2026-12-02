class_name UnitPopup
extends PanelContainer
## A small box beside our units on the map (Hud.unit_popup), opened by
## clicking a tile with some of them on it (see TargetingController): each
## one's name and what it's doing, with Recall (or Cancel, if it hasn't set
## off yet) - the same rows as the Field panel. A battle group is one row (its
## star's), without its units listed. It follows those units as
## the camera moves and the turns pass, drops any that get home or die, and
## closes once none are left, on a click elsewhere on the map, or on Esc.

## Screen pixels between the units' tile and the box.
const GAP := Vector2(28, -12)
const TEXT_WIDTH := 220.0

var hud: Hud
## The units shown, in the order they were on the tile.
var units: Array[Unit] = []
var _list: VBoxContainer


func _init(p_hud: Hud) -> void:
	hud = p_hud
	add_theme_stylebox_override("panel", UiStyle.box_style(Color(0.1, 0.07, 0.07, 0.94), Color(1.0, 0.75, 0.45, 0.7), 2, 6))
	visible = false
	var column := VBoxContainer.new()
	add_child(column)
	var header := HBoxContainer.new()
	column.add_child(header)
	var title := UiStyle.heading("Your units")
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)
	header.add_child(UiStyle.make_button("X", close))
	_list = VBoxContainer.new()
	column.add_child(_list)


## Shows `p_units` (ours, out on the map).
func open(p_units: Array[Unit]) -> void:
	units = p_units.duplicate()
	visible = true
	refresh()


func close() -> void:
	visible = false
	units.clear()


func is_open() -> bool:
	return visible


## Rebuilds the rows from the units as they are now, dropping any no longer
## out on the map (home, or dead); closes if none are left.
func refresh() -> void:
	if not visible:
		return
	units = units.filter(func(u: Unit) -> bool:
		return is_instance_valid(u) and u.player != null and u.is_in_world() and not u.is_inside_fob())
	if units.is_empty():
		close()
		return
	for child in _list.get_children():
		_list.remove_child(child)
		child.queue_free()
	# A battle group shows as its star alone, not unit by unit.
	var stars := {}
	for u in units:
		if u is BattleGroupUnit:
			stars[u.id] = true
	for u in units:
		if not stars.has(u.battle_group_id):
			_list.add_child(FieldPanel.make_unit_row(hud, u, TEXT_WIDTH))
	reset_size()


## The tile the box sits beside: the first unit's.
func get_anchor_hex() -> Vector2i:
	return units[0].hex


## Puts the box beside `screen_pos` (the anchor tile on screen), kept on
## screen.
func place(screen_pos: Vector2) -> void:
	var view := get_viewport_rect().size
	var s := get_combined_minimum_size()
	var pos := screen_pos + GAP
	if pos.x + s.x > view.x - 8:
		pos.x = screen_pos.x - GAP.x - s.x  # Flip to the left.
	pos.x = clampf(pos.x, 8, maxf(8, view.x - s.x - 8))
	pos.y = clampf(pos.y, 70, maxf(70, view.y - s.y - Hud.BOTTOM_BAR_HEIGHT - 8))
	position = pos

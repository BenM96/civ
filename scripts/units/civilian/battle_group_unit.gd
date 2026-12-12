class_name BattleGroupUnit
extends Unit
## Stands for one of a colony's battle groups (1 to MAX_GROUPS): ground
## military units the player has put together in the Battle Groups panel, to
## give them their orders all at once (see BattleGroups for the rules).
##
## It's a civilian unit that can't be trained and eats nothing. It appears
## when the first unit joins its group and goes once the last one leaves or
## dies. It gets the group's orders in Mission Briefing: it can take any
## mission one of its units can, and hands it on to them (the rest escort
## it). It goes out with them, but never fights - it's never in a battle and
## can't be shot (see Unit.fights) - and it breaks (going straight home) when
## all of its units on the mission have broken or died.
##
## Drawn as a star with the group's number on it.

const NAME := "Battle Group"
## How many battle groups a colony can have.
const MAX_GROUPS := 9
const STAR_COLOR := Color(1.0, 0.82, 0.25)

## Which group this is, 1 to MAX_GROUPS.
var group_number := 0
## Its group is regrouping (see BattleGroups): it waits in its quarters
## (Barracks or Garage) until every unit is home and healed, then goes to
## Mission Briefing. (Waiting there by choice - Wait in Mission Briefing, or
## dragged in - is just being off duty, like any unit.)
var regrouping := false
## The player skipped its regroup (see BattleGroups.skip_regroup()): its star
## waits in Mission Briefing though not everyone is home and healed, and its
## next order goes to the units that are (BattleGroups.get_ready_members()).
## Cleared by that order, or a new regroup.
var regroup_skipped := false


func _init() -> void:
	unit_name = NAME
	short_name = "?"
	cost = {}
	train_turns = 0
	upkeep = 0
	max_movement = 3
	unit_type = UnitType.CIVILIAN
	damage = {}
	body_color = STAR_COLOR
	allowed_missions = []
	fights = false


## Makes this the unit for group `number` (before it joins the colony).
func set_group_number(number: int) -> void:
	group_number = number
	short_name = str(number)
	display_name = "%s %d" % [NAME, number]


## Any mission one of its units can do - except Regroup, which is for the
## whole army rather than a group. After a skipped regroup, only the units
## home, healed and free count (see BattleGroups.get_ready_members()).
func can_take(kind: String) -> bool:
	if kind == "regroup" or player == null:
		return false
	for u in player.battle_groups.get_ready_members(self):
		if u.can_take(kind):
			return true
	return false


## The unit the group moves with out on the map (see
## Movement._keep_groups_together()): on a mission, its lead unit (see
## BattleGroupMission); on QRF, the star itself, which picks the intruder;
## heading home, the star itself too.
## Null when it isn't going anywhere as a group.
func get_group_lead() -> Unit:
	if state == State.RETURNING:
		return self  # Coming home: its units on the way home with it walk with it.
	if mission is BattleGroupMission:
		return (mission as BattleGroupMission).get_lead()
	if mission is QrfMission:
		return self
	return null


## The group broke (see BattleGroups): back at its base (the hub, or the
## group's FOB) at once, with no mission, to regroup there.
func send_home() -> void:
	mission = null
	_path.clear()
	hex = home_hex()
	_anim_steps.clear()
	if _move_tween and _move_tween.is_valid():
		_move_tween.kill()
	_set_state(State.IN_HUB)
	var quarters := player.get_quarters_for(self)
	set_room(quarters.id if quarters else MissionBriefingRoom.ID)
	refresh_visibility()


func get_hover_text() -> String:
	var doing := "Returning to hub"
	if state == State.ON_MISSION and mission:
		doing = mission.get_description()
	var members := player.battle_groups.get_members(self).size()
	return "%s (%s) - %d unit(s) - %s" % [display_name, player.get_display_name(), members, doing]


func to_dict() -> Dictionary:
	var data := super()
	data["group_number"] = group_number
	data["regrouping"] = regrouping
	data["regroup_skipped"] = regroup_skipped
	return data


func load_dict(data: Dictionary) -> void:
	super(data)
	set_group_number(int(data["group_number"]))
	regrouping = bool(data["regrouping"])
	regroup_skipped = bool(data["regroup_skipped"])


## A five-pointed star around `c`, its points `r` out (and its inner
## corners `r` * `inner` out), pointing up.
static func star_points(c: Vector2, r: float, inner := 0.5) -> PackedVector2Array:
	var points := PackedVector2Array()
	for i in 10:
		var a := -PI / 2.0 + TAU * i / 10.0
		var radius := r if i % 2 == 0 else r * inner
		points.append(c + Vector2(cos(a), sin(a)) * radius)
	return points


## Draws a battle group's star on `canvas`: edged in the owner's colour,
## with the group's number on it. Shared with the Battle Groups panel.
static func draw_star(canvas: CanvasItem, c: Vector2, r: float, faction_color: Color, number: int) -> void:
	canvas.draw_colored_polygon(star_points(c, r * 1.55, 0.5), faction_color)
	canvas.draw_colored_polygon(star_points(c, r * 1.33, 0.5), Color(0, 0, 0, 0.8))
	canvas.draw_colored_polygon(star_points(c, r * 1.2, 0.5), STAR_COLOR)
	var font := ThemeDB.fallback_font
	var label := str(number)
	var font_size := maxi(6, roundi(r * 0.95))
	var width := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var baseline := (font.get_ascent(font_size) - font.get_descent(font_size)) / 2.0
	canvas.draw_string(font, c + Vector2(-width / 2.0, baseline + r * 0.08), label,
		HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color(0.1, 0.1, 0.1))


func _draw() -> void:
	var faction_color := Faction.get_color(player.id) if player else Color.BLACK
	draw_star(self, _icon_offset, RADIUS * _icon_scale, faction_color, group_number)

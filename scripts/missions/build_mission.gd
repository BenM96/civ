class_name BuildMission
extends Mission
## Travel to a tile, spend the buildable's build turns working there, then
## return home. The cost leaves the hub when the order is given and the
## builder carries it (Unit.materials); if the mission fails or is
## cancelled it's put back when the builder gets home.
##
## Buildables with build_from_adjacent (bridges) are worked on from the
## nearest reachable neighbouring tile instead of the target itself.

var target: Vector2i
var buildable: Buildable
var _turns_worked := 0
## Where the builder stands while working (chosen when the mission begins).
var _site: Variant = null


func _init(p_target: Vector2i, p_buildable: Buildable) -> void:
	target = p_target
	buildable = p_buildable


## "build:<buildable id>" - for every buildable, including the line jobs
## (LineBuildMission), which this makes too.
static func kind_name() -> String:
	return "build"


static func create(player: Player, kind: String, p_target: Vector2i) -> Mission:
	var b := player.get_buildable(kind.trim_prefix("build:"))
	if b == null:
		return null
	if b.line_of != "":
		return LineBuildMission.new(p_target, b)
	return BuildMission.new(p_target, b)


## One entry per buildable (the Builder's whole build menu).
static func menu_choices(player: Player, _unit: Unit) -> Array:
	var choices := []
	for b in player.buildables:
		if b.id == ClearRubbleBuildable.ID:
			continue  # Only ever done on the way to a foundation.
		# Line jobs pay as they go, so they're always offered; the order
		# itself says if you can't afford to start.
		var shown := b.requires.filter(func(r: String) -> bool: return r != ClearRubbleBuildable.ID)
		if b.line_of == b.id:
			var extra := "" if shown.is_empty() else " (and %ss where missing)" % " / ".join(
				shown.map(func(r: String) -> String: return player.get_buildable(r).display_name))
			if b.id == "foundation":
				extra = " (clearing any rubble first)"
			choices.append(["build:" + b.id, "Build %ss (%s each)" % [b.display_name, b.get_cost_text()],
				"Pick a tile: builds a %s%s on every tile from the hub to there, paying as it goes. Stops and comes home if you run out." % [
					b.display_name, extra], true])
		elif b.line_of != "":
			var line_name := player.get_buildable(b.line_of).display_name
			var locked := player.get_buildable_refusal(b)
			var label := "Build %s (%s, + %ss to hub)" % [b.display_name, b.get_cost_now_text(player), line_name]
			choices.append(["build:" + b.id, label + ("  - %s" % locked if locked != "" else ""),
				"Pick %s: lays foundations and %ss from the hub to it where missing, then builds the %s. Pays as it goes.\nCosts %s." % [b.site_name,
					line_name, b.display_name, b.get_cost_text()], locked == "", "Can't yet: %s." % locked])
		else:
			var locked := player.get_buildable_refusal(b)
			var price := b.get_cost_at(player, player.hex)
			var label := "Build %s (%s)" % [b.display_name, b.get_cost_now_text(player)]
			var short := Cost.shortfall(price, player.inventory)
			if locked != "":
				label += "  - %s" % locked
			elif not short.is_empty():
				label += "  - waits for %s" % Cost.format(short)
			# Ordered before we can afford it, the Builder waits in the Airlock
			# and pays when it sets out (see Mission.can_wait_for_payment()).
			var waits := "" if short.is_empty() else "\nWe can't afford it yet: the Builder waits in the Airlock until we can, then pays and sets out (orders waiting like this are paid for in the order they were given)."
			choices.append(["build:" + b.id, label, "Pick %s.\nCosts %s.%s" % [b.site_name, b.get_cost_text(), waits],
				locked == "", "Can't yet: %s." % locked])
	return choices


static func needs_target(_player: Player, _kind: String) -> bool:
	return true


static func target_hint(player: Player, kind: String) -> String:
	var b := player.get_buildable(kind.trim_prefix("build:"))
	if b == null:
		return "where to build"
	if b.line_of == b.id:
		return "where to build %ss to (every tile from the hub gets one)" % b.display_name
	if b.line_of != "":
		return "a deposit for the %s (it gets connected to the hub)" % b.display_name
	return "where to build a %s" % b.display_name


func get_display_name() -> String:
	return "Build %s" % buildable.display_name


func get_kind() -> String:
	return "build:" + buildable.id


func to_dict() -> Dictionary:
	var data := super()
	data["turns_worked"] = _turns_worked
	data["site"] = SaveGame.hex_to_data(_site) if _site != null else null
	return data


func load_dict(data: Dictionary) -> void:
	super(data)
	_turns_worked = int(data["turns_worked"])
	_site = SaveGame.hex_from_data(data["site"]) if data["site"] != null else null


func get_description() -> String:
	return "Build %s at (%d, %d)" % [buildable.display_name, target.x, target.y]


func get_progress_text() -> String:
	if is_working():
		return "Building %s at (%d, %d) (%d turn(s) left)" % [
			buildable.display_name, target.x, target.y, buildable.build_turns - _turns_worked]
	return "Heading to build %s at (%d, %d) (%d turn(s) to arrive)" % [
		buildable.display_name, target.x, target.y, unit.estimate_turns(unit.get_remaining_path())]


func get_completion_text() -> String:
	var article := "an" if buildable.display_name.left(1) in "AEIOU" else "a"
	return "built %s %s at (%d, %d)" % [article, buildable.display_name, target.x, target.y]


func get_target_hex() -> Variant:
	return target


## Where the builder will stand. Before the unit sets off this is planned
## from the hub; afterwards it is fixed.
func get_travel_hex() -> Variant:
	if _site != null:
		return _site
	if unit:
		return find_work_site(unit.map, unit.hex, unit.player.id)
	return target


func get_work_turns() -> int:
	return buildable.build_turns


func get_cost() -> Dictionary:
	return buildable.get_cost_at(unit.player, target) if unit and unit.player else buildable.cost


## Can be ordered before we can afford it: the Builder waits in the Airlock
## and pays when it sets out (see Mission.awaiting_payment).
func can_wait_for_payment() -> bool:
	return true


## The tile to work from when starting at `from`, or null if none is
## reachable. For build_from_adjacent: the passable neighbour of the target
## with the cheapest route.
func find_work_site(map: HexMap, from: Vector2i, faction := Faction.NONE) -> Variant:
	if not buildable.works_from_adjacent(map, target):
		return target if from == target or not map.find_path(from, target, faction).is_empty() else null
	var best: Variant = null
	var best_cost := 0
	for n in Hex.neighbors(target):
		if not map.is_passable(n):
			continue
		var cost := 0
		if n != from:
			var path := map.find_path(from, n, faction)
			if path.is_empty():
				continue
			cost = map.get_path_cost(path)
		if best == null or cost < best_cost:
			best = n
			best_cost = cost
	return best


func get_invalid_reason(u: Unit) -> String:
	if u.map.get_player_at(target) != null:
		return "not on a hub"
	var reason := buildable.get_invalid_reason(u.map, target)
	if reason == "":
		reason = buildable.get_faction_reason(u.map, target, u.player.id)
	if reason != "":
		return reason
	if find_work_site(u.map, u.hex, u.player.id) == null:
		return "unreachable"
	return ""


func begin() -> void:
	_site = find_work_site(unit.map, unit.hex, unit.player.id)
	if _site == null:
		fail("no route to (%d, %d)" % [target.x, target.y])
		return
	super()


func work() -> void:
	# Someone else may have changed the tile while we travelled.
	var reason := buildable.get_invalid_reason(unit.map, target)
	if reason == "":
		reason = buildable.get_faction_reason(unit.map, target, unit.player.id)
	if reason != "":
		fail(reason)
		return
	_turns_worked += 1
	if _turns_worked >= buildable.build_turns:
		unit.use_materials(unit.materials.duplicate())  # All it brought from the hub.
		buildable.apply(unit.map, target, unit.player.id)
		complete()

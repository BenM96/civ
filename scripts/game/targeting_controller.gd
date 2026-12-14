class_name TargetingController
extends RefCounted
## The mouse on the map (Game.targeting): the tile under it and the info box
## about it, clicking the hub or an FOB to open it, and picking a target
## tile for a mission (with a preview of the route and cost) once the
## player has chosen one in Mission Briefing. Placing an FOB or a Supply
## Depot also outlines its range round the tile under the mouse (see
## get_range_rings()), and anything priced by distance its price bands (see
## _update_price_bands()).

var game: Game
var hover_hex := Vector2i.ZERO
var has_hover := false
## The info box text for the HUD button under the mouse, or "".
var _hud_hover_text := ""
## The unit we're choosing a destination for, or null.
var unit: Unit = null
## Mission id being targeted ("move", "harvest").
var kind := "move"
## How many times the unit being targeted should do it (see Orders.mission()).
var repeats := 1
## The kind for picking a battle group's new base (Orders.rebase_group()):
## not a mission, an order that bases the group there straight away.
const GROUP_REBASE := "group_rebase"


func _init(p_game: Game) -> void:
	game = p_game


## Whether a mission's target is being picked.
func is_targeting() -> bool:
	return unit != null


## Each frame: the tile under the mouse at `mouse_world` (none over the
## HUD, where a bottom-bar button shows its name in the info box instead).
func update_hover(mouse_world: Vector2) -> void:
	var hud_hover: Dictionary = game.hud.get_hover_info()
	var h: Vector2i = game.map.world_to_hex(mouse_world)
	var has: bool = game.map.has_tile(h) and not hud_hover["over_hud"]
	if h != hover_hex or has != has_hover:
		hover_hex = h
		has_hover = has
		game.overlay.set_hover(h, has)
		update_hover_info()
	if hud_hover["text"] != _hud_hover_text:
		_hud_hover_text = hud_hover["text"]
		if _hud_hover_text != "":
			game.hud.set_tile_info(_hud_hover_text)
		else:
			update_hover_info()


func on_left_click() -> void:
	if not has_hover:
		return
	if unit:
		var unit := unit
		var order := Orders.rebase_group(unit, hover_hex) if kind == GROUP_REBASE \
			else Orders.mission(unit, kind, hover_hex, repeats, true)
		var reason := game.submit(order)
		if reason == "":
			cancel()
		else:
			game.hud.set_hint("%s: %s. Pick another tile (right-click/Esc to cancel)."
				% [unit.display_name, reason])
		return
	var tile := game.map.get_tile(hover_hex)
	game.hud.hide_unit_popup()
	if hover_hex == game.local_player.hex:
		game.hud.show_hub(game.local_player)
	elif tile and Fobs.is_base_type(tile.structure) and tile.structure_owner == game.local_player.id:
		game.hud.show_fob(game.local_player, hover_hex)  # An FOB or Supply Depot.
	else:
		game.hud.hide_hub()
	# Our units out on the map there - on our hub or a base too (passing
	# through, or just back), alongside its panel - get their box.
	var ours := _our_units_at(hover_hex)
	if not ours.is_empty():
		game.hud.show_unit_popup(game.local_player, ours)


## Our units out on the map at `h` (not inside an FOB), for the unit popup.
## On our hub or one of our bases, only those standing on it, not in it:
## passing through on the way somewhere (on the way home to another base,
## say, or still walking to their mission). Those inside are in its panel.
func _our_units_at(h: Vector2i) -> Array[Unit]:
	var result: Array[Unit] = []
	var tile := game.map.get_tile(h)
	var base := h == game.local_player.hex \
			or (tile != null and Fobs.is_base_type(tile.structure) and tile.structure_owner == game.local_player.id)
	for u in game.map.get_units_at(h):
		if u.player != game.local_player:
			continue
		if base and not (u.state == Unit.State.RETURNING or u.has_destination()):
			continue  # In it, not just on it.
		result.append(u)
	return result


func begin(p_unit: Unit, p_kind: String, p_repeats := 1) -> void:
	if p_kind != GROUP_REBASE and not MissionRegistry.needs_target(game.local_player, p_kind):
		# Nothing to pick on the map: order it straight away.
		cancel()
		var reason := game.submit(Orders.mission(p_unit, p_kind, game.local_player.hex, p_repeats, true))
		game.hud.set_hint("" if reason == "" else "%s: %s" % [p_unit.display_name, reason])
		return
	game.hud.hide_unit_popup()
	unit = p_unit
	kind = p_kind
	repeats = p_repeats
	var what := "its new base (your hub or an FOB)" if kind == GROUP_REBASE \
		else MissionRegistry.target_hint(game.local_player, kind)
	game.hud.set_hint("Choose %s for %s (right-click/Esc to cancel)" % [what, unit.display_name])
	update_hover_info()


## The order picked for `p_unit` in Mission Briefing changed to `p_kind`
## (`p_repeats` times): if we're picking its target, we now pick it for the
## new order (so the click gives that one, not the old). An order with no
## tile to pick (or Wait or Heal) stops the picking - the briefing's button
## gives it.
func change_order(p_unit: Unit, p_kind: String, p_repeats := 1) -> void:
	if unit == null or unit != p_unit or kind == GROUP_REBASE:
		return
	if p_kind in [MissionBriefingPanel.WAIT, MissionBriefingPanel.HEAL] \
			or not MissionRegistry.needs_target(game.local_player, p_kind):
		cancel()
		return
	begin(p_unit, p_kind, p_repeats)
	game.overlay.clear_preview()
	update_hover_info()


func cancel() -> void:
	if unit == null:
		return
	unit = null
	game.overlay.clear_preview()
	game.overlay.set_ranges(Vector2i.ZERO, [])
	game.overlay.set_price_bands("", [], [])
	game.hud.set_hint("")
	update_hover_info()


func update_hover_info() -> void:
	if _hud_hover_text != "":
		game.hud.set_tile_info(_hud_hover_text)
		return
	if not has_hover:
		game.hud.set_tile_info("")
		if unit:
			game.overlay.clear_preview()
			game.overlay.set_ranges(Vector2i.ZERO, [])
			_update_price_bands()
		return

	var tile := game.map.get_tile(hover_hex)
	var info := "%s (%d, %d)" % [tile.get_display_name(), hover_hex.x, hover_hex.y]
	info += "  -  move cost %d" % tile.get_move_cost() if tile.is_passable() else "  -  impassable"
	if game.map.is_fogged(hover_hex):
		info += "\nIn the fog of war - you can't see units here, or whose anything is"
	if tile.has_deposit():
		info += "\n" + tile.deposit.get_info_text()
	if tile.control_point and tile.structure != Structure.Type.COMMAND_POINT:
		info += "\nControl point - build a Command Point here (and on every other control point), linked to your hub, to win"
	if tile.structure != Structure.Type.NONE:
		info += "\n" + _structure_info(tile)
	var player_here := game.map.get_player_at(hover_hex)
	if player_here and game.map.shows_owner(hover_hex, player_here.id):
		info += "\n" + player_here.get_info_text()
	elif player_here:
		var seen_owner := game.map.shown_owner(hover_hex, player_here.id)
		info += "\n%s's %s (last seen)" % [Faction.get_display_name(seen_owner), Player.HUB_NAME] if seen_owner != Faction.NONE \
			else "\n%s (whose, you can't see from here)" % Player.HUB_NAME
	var units_here := game.map.get_units_at(hover_hex).filter(func(u: Unit) -> bool:
		return game.map.shows_unit_at(u, hover_hex))
	if not units_here.is_empty():
		info += "\nUnits here:"
		# A battle group's star with its units here listed under it, as one.
		var stars := {}
		for u: Unit in units_here:
			if u is BattleGroupUnit:
				stars[u.id] = true
		for u: Unit in units_here:
			if u.battle_group_id != 0 and stars.has(u.battle_group_id):
				continue  # Listed under its star.
			info += "\n  " + u.get_hover_text()
			if u is BattleGroupUnit:
				for m: Unit in units_here:
					if m.battle_group_id == u.id:
						info += "\n      %s - HP %d/%d" % [m.display_name, m.health, m.max_health]
			elif u.battle_group_id != 0:
				var group := u.player.get_unit(u.battle_group_id)
				if group:
					info += " (in %s, away from it)" % group.display_name

	if unit and kind == GROUP_REBASE:
		var reason: String = game.local_player.battle_groups.get_rebase_refusal(unit as BattleGroupUnit, hover_hex)
		var label := "Base here" if reason == "" else reason.left(1).to_upper() + reason.substr(1)
		info += "
" + label
		game.overlay.set_preview([hover_hex], reason == "", label)
	elif unit:
		# Preview: the same checks the order will get, without sending it.
		var unit := unit
		var mission := MissionRegistry.create(game.local_player, kind, hover_hex)
		var reason := Orders.get_invalid_reason(game.local_player, unit, mission) if mission else "unknown mission"
		var valid := reason == ""
		var preview: Array[Vector2i] = []
		var label := ""
		if valid:
			var line := mission as LineBuildMission
			var post: Variant = Postings.get_post(mission)  # Guard or QRF: where it's going to do it.
			var dest: Variant = post if post != null else mission.get_travel_hex()
			var path: Array[Vector2i] = []  # None if it does it where it is.
			if line:
				path = line.plan_route(game.local_player, game.map, game.local_player.hex, hover_hex)
			elif dest != unit.hex:
				path = game.map.find_path(unit.hex, dest, game.local_player.id)  # From where it sets out: the hub or its FOB.
			preview.append(game.local_player.hex if line else unit.hex)
			preview.append_array(path)
			if line:
				# Line jobs: everything to build and what it all costs.
				var total := line.get_total_cost(game.local_player, game.map, game.local_player.hex)
				label = Cost.format(total)
				info += "\nRoute: %d tiles. To build:" % path.size()
				var depot: Variant = LinePlan.via_depot(game.local_player, hover_hex)
				if depot != null and depot in path:
					info = info.trim_suffix(" To build:") + " Via the Supply Depot at (%d, %d). To build:" % [depot.x, depot.y]
				for job in line.get_job_counts(game.local_player, game.map, game.local_player.hex):
					var b: Buildable = job[0]
					var n: int = job[1]
					info += "\n  %d %s%s - %s" % [n, b.display_name, "" if n == 1 else "s",
						Cost.format(job[2]) if not job[2].is_empty() else "free"]
				info += "\nTotal %s, paid job by job" % label
			else:
				var trip_turns := unit.estimate_turns(path)
				label = "%d turn%s" % [trip_turns, "" if trip_turns == 1 else "s"]
				var work := mission.get_work_turns()
				if work > 0:
					label += " + %d working" % work
				if post != null:
					label = "here" if path.is_empty() else "%d turn%s to get there" % [trip_turns, "" if trip_turns == 1 else "s"]
					info += "\n%s" % ("Takes it up here" if path.is_empty() else "Moves its base there: %d tiles, ~%s" % [path.size(), label])
				else:
					info += "\nRoute: %d tiles, ~%s (then returns home)" % [path.size(), label]
			# A one-off build: the price here (by distance), not the trip, is
			# what the map shows.
			var build := mission as BuildMission
			var cost := build.buildable.get_cost_at(game.local_player, hover_hex) if build and not line \
				else mission.get_cost()
			if build and not line and not cost.is_empty():
				label = Cost.format(cost)
			if not line and not cost.is_empty():
				info += "\nCost: %s" % Cost.format(cost)
			if kind == "build:" + FobBuildable.ID:
				preview = [hover_hex]  # Just where it goes, not the Builder's walk.
		else:
			preview.append(hover_hex)
			label = reason.left(1).to_upper() + reason.substr(1)
			info += "\n" + label
		game.overlay.set_preview(preview, valid, label)
		# QRF: what it would cover from there - only somewhere it can stand by.
		game.overlay.set_ranges(hover_hex, get_range_rings(kind) if valid or kind != QrfMission.kind_name() else [])
		_update_price_bands()

	game.hud.set_tile_info(info)


## The range outlines to show round the tile being picked for order kind
## `kind` (see HexOverlay.set_ranges()): the QRF range (placing an FOB, or
## picking where a unit stands by on QRF), or the area a Patrol defends.
## [] for others. (Price bands are outlined separately - see
## _update_price_bands().)
static func get_range_rings(order_kind: String) -> Array:
	if order_kind == "build:" + FobBuildable.ID or order_kind == QrfMission.kind_name():
		return [[QrfMission.RANGE, "QRF range (%d tiles)" % QrfMission.RANGE, Color(1.0, 0.75, 0.3)]]
	if order_kind == PatrolMission.kind_name():
		return [[PatrolMission.HUNT_RANGE, "Patrol area (%d tiles)" % PatrolMission.HUNT_RANGE, Color(1.0, 0.75, 0.3)]]
	return []


## Build orders for things priced by distance from the hub or a linked
## Supply Depot (or whose line of foundations and belts is): while picking
## where one goes, the price bands are outlined (see _update_price_bands()).
const PRICED_BY_DISTANCE := ["foundation", "conveyor", "extractor", "bridge", CommandPointBuildable.ID]


## The price bands to outline (see HexOverlay.set_price_bands()): [distance,
## label, colour] for each of FoundationBuildable.SEDIMENT_BY_DISTANCE.
static func get_price_bands() -> Array:
	var colors := [Color(0.45, 1.0, 0.5), Color(1.0, 0.9, 0.35), Color(1.0, 0.55, 0.3)]
	var bands: Array = FoundationBuildable.SEDIMENT_BY_DISTANCE
	var result := []
	for i in bands.size():
		var band: Array = bands[i]
		var label := "Foundations and belts: %d each" % band[1]
		if i == bands.size() - 1:
			label += " (%d beyond)" % FoundationBuildable.FAR_SEDIMENT
		result.append([band[0], label, colors[i % colors.size()]])
	return result


## Outlines the price bands round the hub and our linked Supply Depots -
## merged into one outline a band - while picking where something priced
## by distance goes; placing a Supply Depot, round the tile under the mouse
## too (what it would cost with the depot there). Cleared otherwise.
func _update_price_bands() -> void:
	var player := game.local_player
	var is_depot := kind == "build:" + SupplyDepotBuildable.ID
	if unit == null or player == null or not (is_depot or kind.trim_prefix("build:") in PRICED_BY_DISTANCE) \
			or not kind.begins_with("build:") or (is_depot and not has_hover):
		game.overlay.set_price_bands("", [], [])
		return
	var sources: Array[Vector2i] = [player.hex]
	sources.append_array(player.network.get_linked_depots())
	if is_depot and not hover_hex in sources:
		sources.append(hover_hex)
	game.overlay.set_price_bands(kind + str(sources), sources, get_price_bands())

func _structure_info(tile: HexTile) -> String:
	var text := Structure.get_display_name(tile.structure)
	if not game.map.shows_owner(tile.coord, tile.structure_owner):
		var seen_owner := game.map.shown_owner(tile.coord, tile.structure_owner)
		if seen_owner == Faction.NONE:
			return text + " (whose, you can't see from here)"
		var whose := "your" if seen_owner == game.local_player.id else "%s's" % Faction.get_display_name(seen_owner)
		return "%s %s (last seen - in the fog, so it may have changed)" % [whose.capitalize() if whose == "your" else whose, text]
	if tile.structure_owner != game.local_player.id:
		text = "%s's %s" % [Faction.get_display_name(tile.structure_owner), text]
	var owner_player: Player = game.map.players.get(tile.structure_owner)
	var connected := owner_player != null and owner_player.is_supply_connected(tile.coord)
	if tile.structure == Structure.Type.EXTRACTOR:
		if connected:
			return text + " - connected, %s %s per turn" % [
				ResourceDeposit.format_change(owner_player.get_extractor_output(tile.deposit.type)), tile.deposit.get_display_name()]
		return text + " - NOT connected (needs conveyor belts to the hub)"
	if tile.structure == Structure.Type.COMMAND_POINT:
		if connected:
			return text + " on a control point - linked to the hub, counts towards victory"
		return text + " on a control point - NOT linked to the hub, doesn't count towards victory"
	if tile.structure == Structure.Type.SUPPLY_DEPOT:
		var health := "\nHealth %d/%d" % [tile.structure_health, FobBuildable.MAX_HEALTH]
		if tile.structure_owner == game.local_player.id:
			health += "\n%d unit(s) inside - click to see them" % game.local_player.fobs.get_units_inside(tile.coord).size()
		if connected:
			return text + " - linked to the hub: foundations and belts near it cost as if next to the hub" + health
		return text + " - NOT linked to the hub, so it doesn't make building near it cheaper" + health
	if tile.structure == Structure.Type.FOB:
		if owner_player:
			text += "\nHealth %d/%d" % [owner_player.fobs.get_health(tile.coord), FobBuildable.MAX_HEALTH]
		if tile.structure_owner == game.local_player.id:
			var inside := game.local_player.fobs.get_units_inside(tile.coord).size()
			text += "\n%d unit(s) inside - click to see the FOB's units" % inside
		return text
	text += " - connected to the hub" if connected else " - not connected to the hub"
	return text

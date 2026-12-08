class_name SiegeMission
extends Mission
## Besiege an enemy hub, FOB or Supply Depot - the only way to take one (Capture
## and Demolish refuse them). Infantry only.
##
## The unit walks towards the target and stops at the first tile next to it
## (its ring - see get_ring()); from then on it works there: every
## BLAST_TURNS turns it sets off explosives, knocking 1 off the target's
## health (like Demolish used to - each one shown in a replay, see
## StructureStrikes), without going home in between. Once the target's
## While besieging, the besiegers spread out evenly round the target (see
## _spread()) - even onto tiles where its defenders stand, which starts a
## fight there. Once the target's
## health is 0 the besiegers storm it that turn (see Assaults): every one of
## our Infantry next to it goes in and fights everyone inside. If they win:
##   - an FOB or depot is ours (at 1 health), and the besiegers rebase into it;
##   - a hub falls: that colony is knocked out and its hub becomes our FOB
##     (at 1 health), and the besiegers rebase into it.
## If they lose, the siege goes on while any of them are left there (the
## target stays at 0 health until it's repaired).
##
## While enemies besiege a base, nobody inside can leave - not even QRF (see
## Fobs.is_besieged()) - though units can still come in, and the defenders
## can Sally out (see Sallies).

## Turns each besieger takes to knock 1 off the target's health.
const BLAST_TURNS := 3

var target: Vector2i
var _turns_worked := 0
## What we're besieging, for messages (e.g. "Pink colony's FOB").
var _what := ""
## The tile next to the target the unit besieges it from, once it's set out.
var _site: Variant = null


func _init(p_target: Vector2i) -> void:
	target = p_target


static func kind_name() -> String:
	return "siege"


static func create(_player: Player, _kind: String, p_target: Vector2i) -> Mission:
	return SiegeMission.new(p_target)


static func menu_choices(_player: Player, _unit: Unit) -> Array:
	return [["siege", "Siege",
		"Besiege an enemy hub, FOB or Supply Depot from the tiles round it, spreading out evenly: every %d turns each besieger knocks 1 off its health with explosives (their timers staggered). At 0 they storm it and fight everyone inside; win and it's yours (a hub's colony is knocked out and the hub becomes your FOB). Nobody inside can leave while you're there." % BLAST_TURNS, true]]


static func needs_target(_player: Player, _kind: String) -> bool:
	return true


static func target_hint(_player: Player, _kind: String) -> String:
	return "an enemy hub, FOB or Supply Depot to besiege"


## Whether units of `faction` could besiege `h`: an enemy hub that's still
## standing, or an enemy FOB or Supply Depot. "" if so, else why not.
static func get_target_refusal(map: HexMap, h: Vector2i, faction: int) -> String:
	var hub := map.get_player_at(h)
	if hub:
		if hub.id == faction:
			return "can't besiege our own hub"
		if map.are_allied(hub.id, faction):
			return "that's an ally's hub"
		if hub.collapsed:
			return "that colony is already gone"
		return ""
	var tile := map.get_tile(h)
	if tile == null or not Fobs.is_base_type(tile.structure):
		return "only hubs, FOBs and Supply Depots can be besieged"
	if tile.structure_owner == faction:
		return "it's already ours"
	if tile.structure_owner != Faction.NONE and map.are_allied(tile.structure_owner, faction):
		return "it belongs to an ally"
	return ""


## Whether `h` holds something only a siege can take: a hub, FOB or depot.
static func is_siege_target(map: HexMap, h: Vector2i) -> bool:
	if map.get_player_at(h) != null:
		return true
	var tile := map.get_tile(h)
	return tile != null and Fobs.is_base_type(tile.structure)


## The health left on `h` (a hub's, or an FOB's or depot's).
static func get_target_health(map: HexMap, h: Vector2i) -> int:
	var hub := map.get_player_at(h)
	if hub:
		return hub.hub_health
	return map.get_tile(h).structure_health


func get_display_name() -> String:
	return "Siege"


func get_kind() -> String:
	return "siege"


func get_description() -> String:
	return "Besiege %s at (%d, %d)" % [_what if _what != "" else "enemy base", target.x, target.y]


func get_progress_text() -> String:
	if is_ready_to_storm():
		return "Storming %s at (%d, %d) this turn" % [_what, target.x, target.y]
	if is_working():
		return "Besieging %s at (%d, %d) - %d health left, next blast in %d turn(s)" % [
			_what, target.x, target.y, get_target_health(unit.map, target), BLAST_TURNS - _turns_worked]
	return "Heading to besiege %s at (%d, %d) (%d turn(s) to arrive)" % [
		_what, target.x, target.y, unit.estimate_turns(unit.get_remaining_path())]


func get_completion_text() -> String:
	return "took %s at (%d, %d)" % [_what, target.x, target.y]


func get_target_hex() -> Variant:
	return target


func get_travel_hex() -> Variant:
	if _site != null:
		return _site
	if unit:
		return _find_site(unit.map, unit.hex, unit.player.id)
	return target


func get_work_turns() -> int:
	return BLAST_TURNS


## Starts work next to the target, its blast timer staggered: each of our
## besiegers that starts after another is a turn behind it (in rotation,
## every BLAST_TURNS), so their blasts go off a turn apart rather than all
## at once.
func on_arrived() -> void:
	var others := 0
	for u in unit.player.units:
		if u != unit and u.mission is SiegeMission and (u.mission as SiegeMission).target == target \
				and (u.mission as SiegeMission).phase == Phase.WORKING:
			others += 1
	_turns_worked = -(others % BLAST_TURNS)
	super()


## The blast timer keeps going while it spreads round the target.
func works_while_moving() -> bool:
	return true


func get_invalid_reason(u: Unit) -> String:
	var reason := _check_target(u.map, u.player.id)
	if reason != "":
		return reason
	return "" if _find_site(u.map, u.hex, u.player.id) != null else "unreachable"


func begin() -> void:
	_site = _find_site(unit.map, unit.hex, unit.player.id)
	if _site == null:
		fail("no route to (%d, %d)" % [target.x, target.y])
		return
	super()


## Every BLAST_TURNS turns at its post, 1 off the target's health (down to
## 0; then it waits to storm it - see Assaults).
func work() -> void:
	var reason := _check_target(unit.map, unit.player.id)
	if reason != "":
		fail(reason)
		return
	if get_target_health(unit.map, target) <= 0:
		return  # Ready to storm: waiting on the assault.
	_turns_worked += 1
	if _turns_worked < BLAST_TURNS:
		return
	_turns_worked = 0
	var before := StructureStrikes.snapshot(unit.map, target)
	blast(unit.map, target, unit.player)
	StructureStrikes.record(unit.map, "demolish", target, unit, before)


## `by` knocks 1 off the health of the hub, FOB or depot at `h` (never below
## 0 - it's then stormed, not flattened).
static func blast(map: HexMap, h: Vector2i, by: Player) -> void:
	var hub := map.get_player_at(h)
	if hub:
		hub.damage_hub(by)
		return
	var owner: Player = map.players.get(map.get_tile(h).structure_owner)
	if owner:
		owner.fobs.damage(h, by)
	else:  # Nobody's: just the health.
		var tile := map.get_tile(h)
		tile.structure_health = maxi(tile.structure_health - 1, 0)
		map.mark_dirty(h)


## Besieging with the target's health gone: storms it this turn (see
## Assaults).
func is_ready_to_storm() -> bool:
	return is_besieging() and get_target_health(unit.map, target) <= 0


## Whether it's besieging: working, on a tile next to the target (so the
## target is besieged - see Fobs.is_besieged()).
func is_besieging() -> bool:
	return phase == Phase.WORKING and result == Result.IN_PROGRESS and unit != null \
		and Hex.distance(unit.hex, target) == 1


## Each turn before anyone moves: on its way, it stops as soon as it's next
## to the target and starts work there; once working, it spreads out (see
## _spread()).
func prepare() -> void:
	if phase == Phase.TRAVELLING and Hex.distance(unit.hex, target) == 1 and unit.hex in get_ring(unit.map, target, unit.player.id):
		unit.set_destination(unit.hex)  # Stops here.
		on_arrived()
		return
	if phase == Phase.TRAVELLING:
		super()
		return
	_spread()


## The tiles round `h` that `faction`'s besiegers can stand on, in a fixed
## order: passable, not a hub, nor another colony's structure that blocks
## the way.
static func get_ring(map: HexMap, h: Vector2i, faction: int) -> Array[Vector2i]:
	var ring: Array[Vector2i] = []
	for n in Hex.neighbors(h):
		if not map.has_tile(n) or not map.is_passable(n) or map.get_player_at(n) != null:
			continue
		var tile := map.get_tile(n)
		if Structure.blocks_movement(tile.structure) and tile.structure_owner != faction:
			continue
		ring.append(n)
	ring.sort_custom(Hex.less)
	return ring


## Spreads our besiegers evenly round the target: if this one's tile has at
## least 2 more of them than the emptiest tile of the ring, it walks to the
## nearest such tile. Besiegers already on their way somewhere count where
## they're going, so they spread one at a time, each seeing the others'
## plans (see Player.start_units_turn()).
func _spread() -> void:
	var ring := get_ring(unit.map, target, unit.player.id)
	if ring.size() < 2 or unit.has_destination():
		return
	var counts := {}
	for h in ring:
		counts[h] = 0
	for u in unit.player.units:
		if not u.mission is SiegeMission or (u.mission as SiegeMission).target != target \
				or (u.mission as SiegeMission).phase != Phase.WORKING:
			continue
		var at: Vector2i = u.get_remaining_path().back() if u.has_destination() else u.hex
		if counts.has(at):
			counts[at] += 1
	if not counts.has(unit.hex):
		return
	var fewest: int = counts.values().min()
	if counts[unit.hex] < fewest + 2:
		return
	var best: Variant = null
	for h in ring:
		if counts[h] == fewest and (best == null or Hex.distance(unit.hex, h) < Hex.distance(unit.hex, best)):
			best = h
	if best != null:
		unit.set_destination(best)


func get_what() -> String:
	return _what


## The tile next to the target to besiege it from, starting from `from`: the
## passable neighbour with the cheapest route, or null if none can be
## reached.
func _find_site(map: HexMap, from: Vector2i, faction: int) -> Variant:
	var best: Variant = null
	var best_cost := 0
	for n in get_ring(map, target, faction):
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


## Why the target can't be besieged by `faction` now, or "". Also remembers
## what's there, for messages (saved, so the same on every computer).
func _check_target(map: HexMap, faction: int) -> String:
	var reason := get_target_refusal(map, target, faction)
	if reason != "":
		return reason
	var hub := map.get_player_at(target)
	if hub:
		_what = "%s's %s" % [Faction.get_colony_name(hub.id), Player.HUB_NAME]
	else:
		var tile := map.get_tile(target)
		var what := Structure.get_display_name(tile.structure)
		_what = "an abandoned %s" % what if tile.structure_owner == Faction.NONE \
			else "%s's %s" % [Faction.get_colony_name(tile.structure_owner), what]
	return ""


func to_dict() -> Dictionary:
	var data := super()
	data["turns_worked"] = _turns_worked
	data["what"] = _what
	data["site"] = SaveGame.hex_to_data(_site) if _site != null else null
	return data


func load_dict(data: Dictionary) -> void:
	super(data)
	_turns_worked = int(data["turns_worked"])
	_what = data["what"]
	_site = SaveGame.hex_from_data(data["site"]) if data["site"] != null else null

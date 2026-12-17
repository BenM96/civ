class_name SiegeMission
extends Mission
## Besiege an enemy hub, FOB or Supply Depot - the only way to take one (Capture
## and Demolish refuse them). Infantry and armour - but only Infantry make
## progress (see can_breach()): armour never blasts or storms, it just holds
## everyone inside in. Armour alone can keep a base besieged forever.
##
## The unit walks towards the target and stops at the first tile next to it
## (its ring - see get_ring()). The siege begins the turn after it gets
## there (see has_begun()): until then the target isn't besieged, it stays
## put and its blast timer doesn't run - so a fight on the way in is an
## ordinary battle. From then on it works there: every
## BLAST_TURNS turns it sets off explosives, without going home in between:
## first at the owner's belts and extractors round the target, one at a time, cutting it off
## its network (see get_cut_belts()); once those are gone, at the target,
## knocking 1 off its health (each blast shown in a replay, see
## StructureStrikes).
## Each besieger claims a post round the target as it arrives - the tile of
## the ring with the fewest of us on it, so they spread out evenly (see
## _pick_post()) - even onto tiles where its defenders stand, which starts a
## fight there - and stays there. A battle group's units escorting its star
## spread round the ring the same way (see EscortMission), and count towards
## the posts.
## A battle group's unit that joins it, or is healed, while the group is
## besieging goes out to join the siege (a reinforcement - see
## BattleGroups._join_siege()); if the group's siege is over before it gets
## there, it turns round and comes home. Once the target's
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
## Whether the siege has begun: the turn after it reached the target.
var _begun := false
## A battle group's unit on its way to join the group's siege (see the top):
## until it gets there it isn't one of the group's main units (see
## BattleGroups.get_main_units()), and it turns back if the siege ends.
var reinforcing := false


func _init(p_target: Vector2i) -> void:
	target = p_target


## Whether `u` makes progress on a siege - blasts and storms: Infantry. Any
## other besieger (armour) only holds everyone inside in.
static func can_breach(u: Unit) -> bool:
	return u.unit_type == Unit.UnitType.INFANTRY and u.fights and u.can_take(kind_name())


## Whether `u` is a battle group's unit still on its way to join the group's
## siege (see reinforcing).
static func is_reinforcing(u: Unit) -> bool:
	return u.mission is SiegeMission and (u.mission as SiegeMission).reinforcing


static func kind_name() -> String:
	return "siege"


static func create(_player: Player, _kind: String, p_target: Vector2i) -> Mission:
	return SiegeMission.new(p_target)


static func menu_choices(_player: Player, _unit: Unit) -> Array:
	return [["siege", "Siege",
		"Besiege an enemy hub, FOB or Supply Depot from the tiles round it, spreading out evenly: every %d turns each besieger knocks 1 off its health with explosives (their timers staggered). At 0 they storm it and fight everyone inside; win and it's yours (a hub's colony is knocked out and the hub becomes your FOB). Nobody inside can leave while you're there. Armour can besiege too, but never blasts or storms: it only keeps them in." % BLAST_TURNS, true]]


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
	if is_working() and not _begun:
		return "Outside %s at (%d, %d) - the siege begins next turn" % [_what, target.x, target.y]
	if is_ready_to_storm():
		return "Storming %s at (%d, %d) this turn" % [_what, target.x, target.y]
	if is_working() and not can_breach(unit):
		return "Besieging %s at (%d, %d) - %d health left; keeping everyone inside in (armour can't blast or storm)" % [
			_what, target.x, target.y, get_target_health(unit.map, target)]
	if is_working():
		return "Besieging %s at (%d, %d) - %d health left, next blast in %d turn(s)" % [
			_what, target.x, target.y, get_target_health(unit.map, target), BLAST_TURNS - _turns_worked]
	return "Heading to %s %s at (%d, %d) (%d turn(s) to arrive)" % [
		"join the siege of" if reinforcing else "besiege", _what, target.x, target.y,
		unit.estimate_turns(unit.get_remaining_path())]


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
## at once. (Armour has no timer - see can_breach().) A reinforcement is
## one of the group's besiegers from now on.
func on_arrived() -> void:
	if phase == Phase.WORKING:
		return  # Just reached its post: it's been here since its arrival.
	reinforcing = false
	var others := 0
	for u in unit.player.units:
		if u != unit and u.mission is SiegeMission and (u.mission as SiegeMission).target == target \
				and (u.mission as SiegeMission).phase == Phase.WORKING and can_breach(u):
			others += 1
	_turns_worked = -(others % BLAST_TURNS)
	_site = null  # Where it was heading; its post is picked once the siege begins (_go_to_post()).
	_begun = false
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
	if _turn_back():
		return
	_site = _find_site(unit.map, unit.hex, unit.player.id)
	if _site == null:
		fail("no route to (%d, %d)" % [target.x, target.y])
		return
	super()


## Every BLAST_TURNS turns at its post, a blast: while the target still has
## belts or extractors of its owner's next to it (get_cut_belts()), one of those is blown
## up (rubble, cutting the target off its network) - the nearest; once
## they're all gone, 1 off the target's health (down to 0; then it waits to
## storm it - see Assaults). Armour never blasts: it just stays.
func work() -> void:
	var reason := _check_target(unit.map, unit.player.id)
	if reason != "":
		fail(reason)
		return
	if not _begun or not can_breach(unit):
		return  # Just got here (the siege begins next turn), or armour.
	if get_target_health(unit.map, target) <= 0:
		return  # Ready to storm: waiting on the assault.
	if unit.map.sallied_from.has(target):
		return  # Fighting off a sally all turn: no time to lay charges.
	if unit.fought_this_turn:
		return  # In a battle this turn: the timer needs uncontested turns.
	_turns_worked += 1
	if _turns_worked < BLAST_TURNS:
		return
	_turns_worked = 0
	var belts := get_cut_belts(unit.map, target)
	if not belts.is_empty():
		var nearest: Vector2i = belts[0]
		for h in belts:
			if Hex.distance(unit.hex, h) < Hex.distance(unit.hex, nearest):
				nearest = h
		var belt_before := StructureStrikes.snapshot_line(unit.map, nearest, target)
		unit.map.show_as_before(nearest)  # The map shows it once its replay has played.
		DemolitionBuildable.flatten(unit.map, nearest, unit.player.id)
		StructureStrikes.record(unit.map, "demolish", nearest, _closest_besieger(nearest), belt_before)
		return
	var before := StructureStrikes.snapshot(unit.map, target)
	# The map shows the damage once its replay has played (see Game).
	unit.map.show_as_before(target)
	var hub := unit.map.get_player_at(target)
	if hub:
		hub.hold_hub_health()
	blast(unit.map, target, unit.player)
	StructureStrikes.record(unit.map, "demolish", target, unit, before)


## Of our besiegers of this target whose siege has begun, the one nearest
## `h` (lowest id on a tie; this one if none is nearer): it's the one shown
## blowing up the belt there.
func _closest_besieger(h: Vector2i) -> Unit:
	var best := unit
	for u in unit.player.units:
		if not u.mission is SiegeMission or (u.mission as SiegeMission).target != target \
				or not (u.mission as SiegeMission).is_besieging() or not can_breach(u):
			continue
		var d := Hex.distance(u.hex, h)
		var best_d := Hex.distance(best.hex, h)
		if d < best_d or (d == best_d and u.id < best.id):
			best = u
	return best


## The belts next to the hub, FOB or depot at `h` that its owner's network
## reaches it by - conveyor belts and extractors (which carry the network
## like belts) of its owner's, on the tiles round it. Besiegers blow these
## up first (see work()). Sorted, for the same order on every computer.
static func get_cut_belts(map: HexMap, h: Vector2i) -> Array[Vector2i]:
	var owner := Faction.NONE
	var hub := map.get_player_at(h)
	if hub:
		owner = hub.id
	elif map.get_tile(h) != null:
		owner = map.get_tile(h).structure_owner
	var result: Array[Vector2i] = []
	if owner == Faction.NONE:
		return result
	for n in Hex.neighbors(h):
		var tile := map.get_tile(n)
		if tile != null and tile.structure in [Structure.Type.CONVEYOR, Structure.Type.EXTRACTOR] \
				and tile.structure_owner == owner:
			result.append(n)
	result.sort_custom(Hex.less)
	return result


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
## Assaults). Never armour.
func is_ready_to_storm() -> bool:
	return is_besieging() and can_breach(unit) and get_target_health(unit.map, target) <= 0


## Whether it's besieging: working, its siege begun, on a tile next to the
## target (so the target is besieged - see Fobs.is_besieged()).
func is_besieging() -> bool:
	return phase == Phase.WORKING and _begun and result == Result.IN_PROGRESS and unit != null \
		and Hex.distance(unit.hex, target) == 1


## Whether the siege has begun: the turn after the unit reached the target
## (the turn it gets there, it just waits where it stopped).
func has_begun() -> bool:
	return phase == Phase.WORKING and _begun


## Each turn before anyone moves: on its way, it stops as soon as it's next
## to the target and waits there that turn; the turn after, the siege
## begins and it claims its post round the target (see _pick_post()), goes
## there and stays there - picking a new one only if it can't stand there
## any more. A reinforcement whose group's siege is over turns back.
func prepare() -> void:
	if _turn_back():
		return
	if phase == Phase.TRAVELLING and Hex.distance(unit.hex, target) == 1 and unit.hex in get_ring(unit.map, target, unit.player.id):
		unit.set_destination(unit.hex)  # Stops here.
		on_arrived()
		return
	if phase == Phase.TRAVELLING:
		super()
		return
	if not _begun:
		_begun = true
		unit.player.unit_event.emit("%s begins its siege of %s at (%d, %d)" % [unit.display_name, _what, target.x, target.y])
	_go_to_post()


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


## Working: heads for its post (_site) if it isn't there, picking a new post
## first if it has none or can't stand on it any more (see _pick_post()).
## At its post it stays put.
func _go_to_post() -> void:
	var ring := get_ring(unit.map, target, unit.player.id)
	if _site == null or not _site in ring or _posted_here(_site) == -1:
		_site = _pick_post(ring)
	if _site == null or unit.hex == _site:
		return
	if not unit.has_destination() or unit.get_remaining_path().back() != _site:
		unit.set_destination(_site)


## Our besiegers of the same target already posted at `h` (not counting this
## one), or -1 if `h` isn't on the ring.
func _posted_here(h: Vector2i) -> int:
	if not Hex.distance(h, target) == 1:
		return -1
	return count_posted(unit.player, target, h, unit)


## How many of `player`'s units are posted at `h` round `siege_target`: its
## besiegers (working there) and the battle group units spread round it
## with them (EscortMission.siege_post), not counting `except`.
static func count_posted(player: Player, siege_target: Vector2i, h: Vector2i, except: Unit) -> int:
	var count := 0
	for u in player.units:
		if u == except:
			continue
		if u.mission is SiegeMission:
			var other := u.mission as SiegeMission
			if other.target == siege_target and other.phase == Phase.WORKING and other._site == h:
				count += 1
		elif u.mission is EscortMission:
			var escort := u.mission as EscortMission
			if escort.siege_post != null and escort.siege_post == h and escort.siege_target == siege_target:
				count += 1
	return count


## The post round the target for this besieger: the tile of the ring the
## fewest of our other besiegers are posted at - so they spread out evenly,
## each claiming its own tile as it arrives - the nearest of those.
func _pick_post(ring: Array[Vector2i]) -> Variant:
	var best: Variant = null
	var best_count := 0
	for h in ring:
		var count := _posted_here(h)
		if best == null or count < best_count \
				or (count == best_count and Hex.distance(unit.hex, h) < Hex.distance(unit.hex, best)):
			best = h
			best_count = count
	return best


func get_what() -> String:
	return _what


## A reinforcement on its way whose battle group isn't besieging the target
## any more (it broke, won, or was recalled): it drops the siege and heads
## home. Returns true if so.
func _turn_back() -> bool:
	if not reinforcing:
		return false
	var group := unit.player.battle_groups.get_group_of(unit)
	if group != null and unit.player.battle_groups.get_siege_target(group) == target:
		return false
	unit.player.unit_event.emit("%s turned back: %s's siege of %s at (%d, %d) is over" % [unit.display_name,
		group.display_name if group else "its battle group", _what if _what != "" else "the enemy base", target.x, target.y])
	unit.recall()
	return true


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
	data["begun"] = _begun
	data["reinforcing"] = reinforcing
	return data


func load_dict(data: Dictionary) -> void:
	super(data)
	_turns_worked = int(data["turns_worked"])
	_what = data["what"]
	_site = SaveGame.hex_from_data(data["site"]) if data["site"] != null else null
	_begun = bool(data["begun"])
	reinforcing = bool(data["reinforcing"])

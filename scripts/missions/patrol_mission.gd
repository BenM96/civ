class_name PatrolMission
extends Mission
## Travel to a tile and patrol around it for PATROL_TURNS turns, then return
## home.
##
## On the tile it fights any enemy that walks onto it or tries to slip past
## it (see Movement and Combat). It also hunts: once there, every turn -
## after everyone else has moved, like QRF (MovePhase.REACTION, see
## react()) - it goes after the nearest enemy unit it can fight and can see
## (not in the fog) within HUNT_RANGE tiles of the patrol tile, and once there are none left it
## walks back to the tile. The turns count from its arrival, chasing or not;
## when they're up it finishes the chase it's on (if any) and comes home.

## Turns of patrolling, from arriving at the tile.
const PATROL_TURNS := 20
## How far from the patrol tile it goes after enemies.
const HUNT_RANGE := 3

var target: Vector2i
var _turns_patrolled := 0
## The enemy's tile being headed for this turn, or null (at, or heading
## back to, the patrol tile).
var _chasing: Variant = null


func _init(p_target: Vector2i) -> void:
	target = p_target


static func kind_name() -> String:
	return "patrol"


static func create(_player: Player, _kind: String, p_target: Vector2i) -> Mission:
	return PatrolMission.new(p_target)


static func menu_choices(_player: Player, _unit: Unit) -> Array:
	return [["patrol", "Patrol",
		"Walk to a tile and patrol around it for %d turns: it holds the tile, and goes after any enemy unit it can see within %d tiles of it, then comes back. Then it comes home." % [PATROL_TURNS, HUNT_RANGE], true]]


static func needs_target(_player: Player, _kind: String) -> bool:
	return true


static func target_hint(_player: Player, _kind: String) -> String:
	return "a tile to patrol"


func get_display_name() -> String:
	return "Patrol"


func get_kind() -> String:
	return "patrol"


func get_description() -> String:
	return "Patrol (%d, %d) for %d turns" % [target.x, target.y, PATROL_TURNS]


func get_progress_text() -> String:
	if is_working():
		var left := maxi(PATROL_TURNS - _turns_patrolled, 0)
		if _chasing != null:
			return "Patrolling (%d, %d): chasing an enemy at (%d, %d) (%s)" % [target.x, target.y,
				_chasing.x, _chasing.y, "%d turn(s) left" % left if left > 0 else "then home"]
		return "Patrolling (%d, %d) (%d turn(s) left)" % [target.x, target.y, left]
	return "Heading to patrol (%d, %d) (%d turn(s) to arrive)" % [
		target.x, target.y, unit.estimate_turns(unit.get_remaining_path())]


func get_completion_text() -> String:
	return "patrolled (%d, %d) for %d turns" % [target.x, target.y, PATROL_TURNS]


func get_target_hex() -> Variant:
	return target


func get_work_turns() -> int:
	return PATROL_TURNS


func get_invalid_reason(u: Unit) -> String:
	if target == u.hex:
		return "already there"
	if not u.map.is_passable(target):
		return "impassable"
	if u.map.get_player_at(target) != null:
		return "not on a hub"
	if u.map.is_closed_to(target, u.player.id):
		return "can't stand on another colony's FOB"
	if u.map.find_path(u.hex, target, u.player.id).is_empty():
		return "unreachable"
	return ""


## Moves with everyone else on the way there; once patrolling, after them,
## so it sees where the enemies ended up.
func get_move_phase() -> MovePhase:
	return MovePhase.REACTION if phase == Phase.WORKING else MovePhase.NORMAL


## Each turn once there: a turn of patrolling. When they're up and it isn't
## chasing anyone, it's done (and heads home).
func prepare() -> void:
	if phase != Phase.WORKING:
		super()
		return
	_turns_patrolled += 1
	if _turns_patrolled >= PATROL_TURNS and _chasing == null:
		complete()


## Called by Movement once everyone else has moved: heads for the nearest
## enemy within HUNT_RANGE of the patrol tile, or back to the tile.
func react() -> void:
	if unit.engaged:
		return  # Already fighting: stays put this turn.
	_chasing = _nearest_enemy()
	unit.set_destination(_chasing if _chasing != null else target)


## Patrolling is done turn by turn in prepare(); nothing to do in the work step.
func work() -> void:
	pass


## The tile of the nearest enemy unit (by walking cost) it can fight, out on
## the map within HUNT_RANGE of the patrol tile and in our colony's view
## (not in the fog - see Visibility), or null. Ties go to the lowest hex,
## so every computer picks the same.
func _nearest_enemy() -> Variant:
	var map := unit.map
	var best: Variant = null
	var best_cost := 1 << 30
	var seen := {}
	var looked := false
	for enemy in map.get_units_in_world():
		if unit.player.is_ally(enemy.player) or not enemy.fights or enemy.flies or enemy.is_inside_fob():
			continue
		if Hex.distance(enemy.hex, target) > HUNT_RANGE:
			continue
		if not looked:  # Only worked out once there's someone in range.
			seen = Visibility.compute(map, unit.player)
			looked = true
		if not seen.has(enemy.hex):
			continue  # In the fog: we don't know it's there.
		if Hex.distance(enemy.hex, target) > HUNT_RANGE or map.is_closed_to(enemy.hex, unit.player.id):
			continue
		var cost := 0
		if enemy.hex != unit.hex:
			var path := map.find_path(unit.hex, enemy.hex, unit.player.id)
			if path.is_empty():
				continue
			cost = map.get_path_cost(path)
		if cost < best_cost or (cost == best_cost and Hex.less(enemy.hex, best)):
			best = enemy.hex
			best_cost = cost
	return best


func to_dict() -> Dictionary:
	var data := super()
	data["turns_patrolled"] = _turns_patrolled
	data["chasing"] = SaveGame.hex_to_data(_chasing) if _chasing != null else null
	return data


func load_dict(data: Dictionary) -> void:
	super(data)
	_turns_patrolled = int(data["turns_patrolled"])
	_chasing = SaveGame.hex_from_data(data["chasing"]) if data["chasing"] != null else null

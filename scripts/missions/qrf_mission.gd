class_name QrfMission
extends Mission
## Quick reaction force: stands by in the hub's QRF room and sets off to
## fight any enemy ground unit (aircraft are never chased), within RANGE
## tiles of its base, standing on one of
## its colony's structures
## (extractors and conveyor belts - foundations and bridges belong to no one)
## or in its colony's territory: right next to its hub or any of its FOBs
## (see Fobs.get_territory_centers()).
##
## QRF units don't move with everyone else. Once every other unit has
## finished moving (see Movement), each QRF unit looks at where the enemies
## ended up, heads for the nearest one standing on one of our structures, and
## moves - hoping to start a battle. It picks again every turn. When no
## enemies are left on our structures it walks back to the hub and stands by
## in the QRF room again.
##
## QRF duty has no time limit: it lasts until the player drags the unit out
## of the QRF room (or cancels it while it's at the hub, or recalls it).
## (turns_left still counts down a set number of turns if one is given -
## Regroup and Intercept build on this class - ending the duty when they run
## out: straight away if it's standing by, otherwise once it's back.)
## Hurt: standing by at the hub, a hurt unit goes off to be healed (Med Bay
## or Garage) and comes back on duty once healed, with the turns it had left
## (Unit.rejoin_mission - see make_rejoin(); the count pauses meanwhile). One that breaks in battle
## does the same once it's home.
## Needs no target tile: it stands by at the unit's base (Unit.base - see
## RebaseMission). Based at an FOB, it stands by inside it (off the map -
## see Unit.is_inside_fob()) instead of in the QRF room, sets off from
## there, and comes back there (enemies next to the FOB count as intruders
## too). If the FOB is lost or cut off from the hub, the unit is based at
## the hub again and heads home (see Fobs.check_bases()).
## Hurt or broken, it goes home to heal and comes back to the same FOB -
## except that while a Builder is on Medic duty there, hurt infantry stay and heal
## inside the FOB (one per Medic, see Player.fobs.get_healing_queue()), still
## setting off after intruders meanwhile. Broken ones always go home.

## Only enemies at most this many tiles from the unit's base (hub or FOB)
## are chased.
const RANGE := 5
## Turns of duty when a unit is dragged into the QRF room: no limit.
const DRAG_TURNS := Unit.REPEAT_FOREVER

## Turns of duty left, or Unit.REPEAT_FOREVER for no limit.
var turns_left := Unit.REPEAT_FOREVER
## The base it was given for - the hub or an FOB, picked in Mission
## Briefing (see Postings) - or null. Once there it stands by at its base.
var post: Variant = null
## The enemy-held tile being headed for, or null (standing by, or going home).
var _chasing: Variant = null
## Finished because it went off to heal (comes back afterwards).
var _off_to_heal := false
## The FOB it's based at, or null for the hub: the unit's own base (see
## Unit.base, base_hex()).
var base: Variant:
	get:
		return unit.base if unit else null


func _init(p_turns := Unit.REPEAT_FOREVER) -> void:
	turns_left = p_turns


static func kind_name() -> String:
	return "qrf"


## The target is the base to do it at: the unit's own, or another it's
## posted to first (see Postings). Turns of duty are set by Orders from the
## order's repeat number.
static func create(_player: Player, _kind: String, target: Vector2i) -> Mission:
	var m := QrfMission.new(Unit.REPEAT_FOREVER)
	m.post = target
	return m


static func menu_choices(_player: Player, _unit: Unit) -> Array:
	return [["qrf", "QRF (quick reaction force)",
		"Pick your hub or one of your FOBs: the unit goes there (based there from then on - see Rebase) and stands by - in the QRF room, or inside the FOB - until you drag it out or recall it. After everyone else has moved each turn, head for the nearest enemy ground unit (never aircraft) on one of our extractors or belts, or next to our hub or an FOB, within %d tiles of its base; come back when they've gone." % RANGE + " Hurt, it goes to be healed and then back on duty.", true]]


## Pick where it stands by: the hub or an FOB.
static func needs_target(_player: Player, _kind: String) -> bool:
	return true


static func target_hint(_player: Player, _kind: String) -> String:
	return "a QRF base (your hub or an FOB)"


## Where it stands by: its FOB, or the hub.
func base_hex() -> Vector2i:
	return base if base != null else unit.player.hex


func get_display_name() -> String:
	return "QRF"


func get_kind() -> String:
	return "qrf"


func get_description() -> String:
	var at := " at the FOB at (%d, %d)" % [base.x, base.y] if base != null else ""
	return "QRF (quick reaction force)%s%s" % [at, _turns_text()]


## E.g. " for 12 more turns", or "" with no limit.
func _turns_text() -> String:
	if turns_left == Unit.REPEAT_FOREVER:
		return ""
	if turns_left <= 0:
		return " (duty over)"
	return " for %d more turn%s" % [turns_left, "" if turns_left == 1 else "s"]


func get_deploying_text() -> String:
	return "Joins the QRF at the end of the turn"


func get_completion_text() -> String:
	if _off_to_heal:
		return "left the QRF to be healed (back on duty afterwards)"
	return "finished QRF duty"


## Each turn: counts down the duty, and at the hub ends it if it's over, or
## goes off to heal if hurt (see the class description).
func prepare() -> void:
	if turns_left > 0:
		turns_left -= 1
	if unit.hex != base_hex() or unit.engaged:
		return  # Out chasing (or fighting, or on the way to its base): decides once there.
	if turns_left == 0:
		complete()
	elif unit is GuardUnit and unit.is_injured():
		complete()  # Off QRF, to its Guard Room to heal (see Fobs.settle_guard()).
	elif unit.is_injured() and ((base != null and (unit.player.fobs.heals(unit) or unit.is_broken())) \
			or unit.player.fobs.is_besieged(base_hex())):
		pass  # Heals inside the FOB (a Medic is there), broke and ran back to it, or can't leave: still on duty.
	elif unit.is_injured() and unit.player.get_healing_room_for(unit) != null:
		_off_to_heal = true
		_leave_to_heal()
		complete()


## Broke in battle: back on duty once home and healed. (Guards go back on
## duty by themselves - see Fobs.settle_guard().)
func on_broken() -> void:
	if turns_left != 0 and not unit is GuardUnit:
		_leave_to_heal()


## Remembers the duty, so the unit takes it up again once healed.
func _leave_to_heal() -> void:
	unit.rejoin_mission = make_rejoin()


## A fresh copy of this duty to take up again after healing (see
## Unit.rejoin_mission): the same turns left (at the unit's base).
func make_rejoin() -> Mission:
	var m := QrfMission.new(turns_left)
	m.unit = unit
	return m


## The unit is back to take this duty up again (see make_rejoin()). Returns
## false if the duty is over (see RegroupMission).
func on_rejoin(_player: Player) -> bool:
	return true


func get_progress_text() -> String:
	if _chasing != null:
		return "QRF: heading for the enemy at (%d, %d)" % [_chasing.x, _chasing.y]
	if unit.hex == base_hex():
		var healing := unit.player.fobs.get_healing_text(unit)
		return "QRF: standing by" + (" in the FOB" if base != null else "") + (" - " + healing if healing != "" else "")
	return "QRF: no enemies on our structures - returning to %s (%d turn(s) left)" % [
		"the FOB" if base != null else "the hub", unit.estimate_turns(unit.get_remaining_path())]


func get_target_hex() -> Variant:
	if _chasing != null:
		return _chasing
	return base_hex() if unit else null


func get_move_phase() -> MovePhase:
	return MovePhase.REACTION


func get_departure_room_id() -> String:
	return QrfRoom.ID


## On standby in the hub it can be taken off duty (based at an FOB, it
## can be recalled from the Field panel instead).
func can_cancel_at_hub() -> bool:
	return true


## Sets out on standby: nowhere to go until an enemy turns up.
func begin() -> void:
	pass



## Arriving somewhere starts no work: a QRF only fights.
func on_arrived() -> void:
	pass


## Called by Movement once every other unit has finished moving: heads for
## the nearest enemy on one of our structures, or back to its base (the hub
## or its FOB) if there are none.
## In a battle group on QRF duty, its units go wherever the group's star
## chose (it reacts first - see Movement), so the group moves as one.
func react() -> void:
	if unit.engaged:
		return  # Already fighting: stays put this turn.
	if unit.hex == base_hex() and unit.player.fobs.is_besieged(base_hex()):
		_chasing = null  # Besieged: nobody leaves, not even QRF (see Fobs.is_besieged()).
		return
	var group := unit.player.battle_groups.get_group_of(unit)
	if group and group.mission is QrfMission:
		_chasing = (group.mission as QrfMission).get_chasing()
	else:
		_chasing = _nearest_intruder()
	if _chasing != null:
		unit.set_destination(_chasing)
	else:
		unit.set_destination(base_hex())


## The enemy-held tile it's heading for this turn, or null.
func get_chasing() -> Variant:
	return _chasing


## The tile of the nearest enemy unit (by walking cost) standing on one of
## our structures or in our territory (next to our hub or any of our FOBs -
## see Fobs.get_territory_centers()), and within RANGE of its base, or null.
func _nearest_intruder() -> Variant:
	var map := unit.map
	var territory := unit.player.fobs.get_territory_centers()
	var best: Variant = null
	var best_cost := 1 << 30
	for enemy in map.get_units_in_world():
		if unit.player.is_ally(enemy.player) or not enemy.fights or enemy.flies:  # Ours, an ally's, a Battle Group unit, or an aircraft (never chased).
			continue
		if Hex.distance(enemy.hex, base_hex()) > RANGE:
			continue  # Too far from base.
		var tile := map.get_tile(enemy.hex)
		var on_ours := tile != null and tile.structure != Structure.Type.NONE and tile.structure_owner == unit.player.id
		if not on_ours and not Fobs.is_territory(enemy.hex, territory):
			continue
		var cost := 0
		if enemy.hex != unit.hex:
			var path := map.find_path(unit.hex, enemy.hex, unit.player.id)
			if path.is_empty():
				continue
			cost = map.get_path_cost(path)
		# Ties go to the lowest hex, so every computer picks the same.
		if cost < best_cost or (cost == best_cost and Hex.less(enemy.hex, best)):
			best = enemy.hex
			best_cost = cost
	return best


func to_dict() -> Dictionary:
	var data := super()
	data["chasing"] = SaveGame.hex_to_data(_chasing) if _chasing != null else null
	data["turns_left"] = turns_left
	return data


func load_dict(data: Dictionary) -> void:
	super(data)
	_chasing = SaveGame.hex_from_data(data["chasing"]) if data["chasing"] != null else null
	turns_left = int(data["turns_left"])

class_name Unit
extends Node2D
## Base class for every unit.
##
## Units are never controlled directly. They live in a Player and are
## handed a Mission. During turn resolution they execute the mission, then
## walk back to the hub on their own, where they wait for the next order.
##
## Subclasses (Miner, Tank, ...) set ALL their data in _init() - stats,
## training cost, training time, upkeep and the short label drawn on their
## icon - and can add new abilities for missions. Units of each type share
## a base: ArmourUnit (fires twice a round) and AirUnit (flies straight to
## its target and home again in one turn, then refits). To make a hub able to
## train a unit, add its class to Registry.units().
##
## Icons are shaped by unit type: civilians are round, infantry pentagons and
## armour squares (see draw_icon()). Aircraft are drawn as a top-down outline
## of the aircraft itself (see silhouette and draw_aircraft()), above the
## ground units on their tile, pointing the way they fly.

signal state_changed(unit: Unit)
signal mission_completed(unit: Unit, mission: Mission)
signal mission_failed(unit: Unit, mission: Mission, reason: String)
signal returned_to_hub(unit: Unit)

enum State {
	IN_HUB,     ## Garrisoned, available for orders.
	DEPLOYING,  ## Has a mission, leaves the hub when the turn ends.
	ON_MISSION, ## Out in the world executing its mission.
	RETURNING,  ## Mission over, walking back to the hub.
}

const RADIUS := 13.0
## A repeats_left value meaning "keep repeating forever".
const REPEAT_FOREVER := -1

@export var unit_name := "Unit"
## Short label drawn on the unit's icon, e.g. "MI", "I" or "AA" (1-3 letters).
@export var short_name := ""
## What kind of unit this is (see unit_type). Add new kinds at the end.
enum UnitType { INFANTRY, CIVILIAN, AIR, ARMOUR }

## Resources paid to train one of this unit: ResourceDeposit.Type -> int.
## Always the same, however many you've had.
## Specialist units (ones needing their own tech) add SPECIALIST_COST.
var cost: Dictionary = {}
## What specialist units (Assault, AT and Stinger Infantry, Tank Destroyer,
## Tank, AA Gun, Fighter, Bomber) pay on top of their type's price.
const SPECIALIST_COST := {ResourceDeposit.Type.ELECTRUM: 1}
## Turns a hub spends training this unit.
@export var train_turns := 1
## Biomass this unit eats every turn, wherever it is.
@export var upkeep := 1
## Movement points per turn (open ground costs 3, foundations and bridges 1).
@export var max_movement := 3
## Hit points (HP) a fresh unit has. Losing them all in battle kills it;
## a hit that leaves it at or below half makes it break and flee (see Combat).
## A civilian's includes its colony's Civil Defence bonus
## (Player.get_civilian_health_bonus()).
@export var max_health := 10:
	get:
		if unit_type == UnitType.CIVILIAN and fights and player != null:
			return max_health + player.get_civilian_health_bonus()
		return max_health
## What kind of unit this is. Decides how much damage each attacker does to
## it (see `damage`), and which hub room it waits in when off duty (Break
## Room, Barracks, Hangar or Garage - see QuartersRoom).
@export var unit_type := UnitType.INFANTRY
## HP this unit takes off an enemy with each shot, by the enemy's type:
## UnitType -> int. Types left out take no damage from it.
@export var damage: Dictionary = {}
## Shots fired one after another each time its turn comes round in a
## battle (armour fires twice - see Combat).
@export var shots_per_turn := 1
## What its shots look like in the battle replay (BattleView._draw_shot()):
## "bullet" (one round), "spray" (a machine-gun burst), "shell" (one heavy
## round) or "missile". Looks only. Flight times are BattleView's.
@export var shot := "bullet"
## Flies instead of walking: goes out and comes home in a single jump each
## (see AirUnit), ignoring terrain.
@export var flies := false
## Which aircraft outline to draw (see draw_aircraft()): "helicopter",
## "spitfire", "eurofighter" or "lancaster". "" for ground units.
@export var silhouette := ""
## Turns spent refitting in its quarters (e.g. the Hangar) after every trip
## out, before it can go to Mission Briefing again. Refitting also repairs
## it to full HP. 0 = never refits.
@export var refit_turns := 0
@export var body_color := Color.WHITE
## The kinds of mission this unit may be given: "move", "harvest", "build"
## (any structure), "repair" (an FOB), "demolish"... - each mission's
## kind_name() (see MissionRegistry). The HUD only offers these, and Orders
## refuses others.
@export var allowed_missions: Array[String] = ["move"]
## Seconds the move animation spends on each tile.
@export var move_anim_time := 0.18
## Takes part in battles: starts them, can be shot, shoots back. False only
## for the Battle Group unit (see BattleGroupUnit), which moves with its
## units but never fights.
var fights := true

## Permanent number identifying this unit in orders and saves; the same on
## every computer. Given out by the map when the unit joins (0 = not yet).
var id := 0
## Unique name given by the hub, e.g. "Builder 2".
var display_name := ""
var hex: Vector2i
var player: Player
## Where this unit is based (see RebaseMission): the hex of one of its
## colony's FOBs or Supply Depots, or null for the hub. It sets out from
## there, comes back there and waits there for orders (inside, off the map)
## - except that hurt it goes to the hub to heal first (see return_hex()).
## Only ground military units (and battle groups' stars) are ever based at
## an FOB or depot - and Guards that came with one or arrived there.
var base: Variant = null
## Just reached the hub on a Heal at hub mission (see HealAtHubMission):
## the hub is home for that moment, so it goes in to be healed rather than
## back to its FOB. Cleared once it's in.
var heading_to_heal := false
## Joined a battle group while out on a mission of its own (see
## BattleGroups.join()): it finishes it before taking part in the group -
## its regroup doesn't wait for it, and it gets no group orders. Cleared
## once it's home.
var joining_group := false
## The duty ("guard" or "qrf") to take up once home at its base: it was
## posted there (see Postings). "" for none. Cleared when its orders are
## called off or recalled.
var then_duty := ""
var map: HexMap
var state: State = State.IN_HUB
var mission: Mission
var movement_left := 0
var health := 0
## The hub room (see Room) this unit is in while it's at the hub, e.g.
## "mission_briefing". Kept while it's out, so a unit that comes back to the
## hub partway through a mission (or a QRF between call-outs) is back in the
## same room.
var room_id := ""
## Turns of refitting still to do (see refit_turns); counted down by its
## quarters room.
var refit_turns_left := 0
## An aircraft's duty in Air Command (AirUnit.INTERCEPT or AirUnit.STANDBY;
## "" for ground units): where it waits in the Hangar, and goes back to
## after a flight and its refit (see UnitDuties.set_air_duty()).
var air_duty := ""
## Sent out of the Med Bay (or Garage) hurt with Skip healing (see
## Player.skip_healing()): nothing sends it to be healed until it next takes
## a step (take_step() clears it), or is dragged back in.
var skips_healing := false
## The kind of the last mission this unit was given (e.g. "harvest",
## "build:foundation"), so the HUD can offer it again. "" if it's never had one.
var last_mission_kind := ""
## How many more times to do the last mission again once back in Mission
## Briefing (see Player.repeat_orders()): 0 for none, REPEAT_FOREVER for
## forever. repeat_target is the tile it was aimed at.
var repeats_left := 0
var repeat_target := Vector2i.ZERO
## Turns left off duty in its quarters before it goes back to Mission
## Briefing by itself (the Wait button's number - see Player.move_unit_to_room()).
## 0 means it stays until moved.
var wait_turns_left := 0
## A standby duty (QRF, Regroup or Intercept) this unit left to heal or
## refit, to take up again once it's back in Mission Briefing (see
## Player.repeat_orders()): a fresh copy of the mission, made by the mission
## itself (QrfMission.make_rejoin()), or null.
var rejoin_mission: Mission = null
## Recalled (Recall / RTB) or had its mission called off: it waits in
## Mission Briefing for the player's next order, and isn't put back on the
## Builders' group job by itself (see UnitDuties._join_builder_group()).
## Cleared when it is given a mission.
var stood_down := false
## Resources being carried home: ResourceDeposit.Type -> int.
## The hub unloads this when the unit returns.
var cargo: Dictionary = {}
## Resources taken out of the hub for this unit's job (Type -> int): paid
## when it's given the job (or picks its next job at the hub), used up as it
## builds. Anything left - the job was cancelled, failed or done by someone
## else - goes back into the hub when the unit gets home. Lost if it dies.
var materials: Dictionary = {}
## The id of the battle group this unit belongs to (its BattleGroupUnit), or
## 0 for none. A unit in a group gets its orders from the group (see
## BattleGroups): it never goes to Mission Briefing, and waits in the Battle
## Groups room instead.
var battle_group_id := 0
## Ran into enemy fighters this turn: can't move again until next turn.
var engaged := false
## Took at least one step this turn (so it can't also work this turn).
var moved_this_turn := false
## Fought in a battle this turn (see Combat): a siege's blast timer and a
## demolition don't move on - they need turns without a fight.
var fought_this_turn := false

## Icon placement within the tile (see set_icon_layout).
var _icon_offset := Vector2.ZERO
var _icon_scale := 1.0

var _path: Array[Vector2i] = []
## How many more steps it may take this turn (-1: no limit) - set by its
## battle group so it keeps pace with the slowest (see set_path()).
var _steps_allowed := -1
var _anim_steps: Array[Vector2] = []
var _move_tween: Tween
## Which way an aircraft's nose points, in radians (0 = up the screen).
var _heading := 0.0

## Seconds an aircraft hangs over its target before its flight home plays.
const HOVER_TIME := 0.6
## While true (the game is replaying this turn's battles), aircraft hang
## over their targets instead of flying home, until release_return().
static var hold_air_return := false
## Waiting over its target for hold_air_return to end.
var _return_waiting := false
## While true (the game is replaying this turn's battles), units show the
## health they had before the battle and the dead don't fade out yet, so the
## map doesn't give the results away before the replay (see
## reveal_battle_results()).
static var hold_battle_results := false
## The health shown while hold_battle_results is on: what it had before this
## turn's battles, or -1 (show `health`).
var _shown_health := -1
## Steps back towards home after breaking in battle, played once this turn's
## battle replays are over (see reveal_battle_results()) so the map doesn't
## show who ran before the replay does.
var _retreat_steps: Array[Vector2] = []
## Where it stood when it broke (before its held retreat step), or null:
## until the replays are over it's drawn there - laid out with the units
## it fought beside, and still on the map even if its step took it home
## (see layout_hex(), reveal_battle_results()).
var _held_hex: Variant = null
## Units killed this turn whose replay hasn't played yet: still drawn, so
## the icons sharing their tile don't spread out and give the deaths away
## (see UnitStackLayout.arrange(), die()).
static var dying: Array[Unit] = []
## A tile the map keeps showing as it was until this aircraft heads home
## (see reveal_when_leaving()), or null.
var _reveal_on_leave: Variant = null
## Seconds an aircraft's flight (out or home) takes to show, however far.
const FLIGHT_TIME := 0.7


func _ready() -> void:
	z_index = 12 if flies else 10  # Aircraft over everything on the ground.
	health = max_health


## What this unit does to each type before techs' bonuses (see `damage`) -
## Infantry's, for a civilian its colony's Civil Defence has armed
## (Player.civilians_armed()).
func get_base_damage() -> Dictionary:
	if unit_type == UnitType.CIVILIAN and player != null and player.civilians_armed():
		return Infantry.DAMAGE
	return damage


## HP taken off `target` by one shot from this unit: its damage against
## that type, plus its colony's techs for its unit type (Weapons techs, Civil
## Defence). Types it can't hurt at all (0 damage) stay at 0.
func get_damage_against(target: Unit) -> int:
	var base: int = get_base_damage().get(target.unit_type, 0)
	if base <= 0:
		return 0
	var bonus := 0
	if player:
		bonus = player.get_type_damage_bonus(unit_type, target.unit_type)
	return base + bonus


## Movement points a turn: max_movement, plus its colony's All-Terrain
## Drives techs for land units (aircraft fly sorties instead).
func get_max_movement() -> int:
	if flies or player == null:
		return max_movement
	return max_movement + player.get_movement_bonus()


## Loses `amount` HP (a hit in battle). Dying is up to Combat.
func take_damage(amount: int) -> void:
	if amount <= 0:
		return
	if _shown_health < 0:
		_shown_health = health  # Shown until reveal_battle_results().
	health -= amount
	queue_redraw()
	state_changed.emit(self)  # So the HUD shows the new HP.


## The unit types this unit would rather shoot at, best first: grouped by
## the damage it does to them, most damage first (types it does equal
## damage to share a group). Civilians always come last, whatever the
## damage. Types it can't hurt at all come before civilians but after every
## type it can. E.g. a Tank: [[INFANTRY], [ARMOUR], [AIR], [CIVILIAN]].
func get_target_preference() -> Array:
	var by_damage := {}  # damage -> [UnitType]
	for type in UnitType.values():
		if type == UnitType.CIVILIAN:
			continue
		var amount: int = get_base_damage().get(type, 0)
		if not by_damage.has(amount):
			by_damage[amount] = []
		by_damage[amount].append(type)
	var amounts := by_damage.keys()
	amounts.sort()
	amounts.reverse()
	var groups := []
	for amount in amounts:
		groups.append(by_damage[amount])
	groups.append([UnitType.CIVILIAN])
	return groups


## Of the enemies `candidates`, the ones this unit prefers to shoot at: those
## of the most preferred type present (see get_target_preference()).
func pick_preferred_targets(candidates: Array[Unit]) -> Array[Unit]:
	for group: Array in get_target_preference():
		var chosen: Array[Unit] = []
		for u in candidates:
			if u.unit_type in group:
				chosen.append(u)
		if not chosen.is_empty():
			return chosen
	return candidates


## Gets back up to `amount` HP (never above max_health), e.g. in the Med Bay.
func heal(amount: int) -> void:
	var healed := mini(health + amount, max_health)
	if healed == health:
		return
	health = healed
	queue_redraw()
	state_changed.emit(self)


func is_injured() -> bool:
	return health < max_health


## At or below half its max HP (but alive). A hit that leaves a unit like
## this breaks it (see Combat) - so a 10 HP Builder hit for 5 runs.
func is_broken() -> bool:
	return health > 0 and health <= max_health / 2.0


## Called by the hub when the unit joins it.
func setup(p_player: Player, p_map: HexMap) -> void:
	player = p_player
	map = p_map
	hex = player.hex
	health = max_health  # With its colony's bonuses (a loaded unit's is set after).
	global_position = map.hex_to_world(hex)
	refresh_visibility()


func get_short_label() -> String:
	return short_name if short_name != "" else unit_name.left(1)


## Whether this unit may take a mission of `kind`. "build:foundation" counts as
## "build", so a unit that can build can build any structure. Regroup is for
## military units that can do QRF duty. Rebase is for ground military units.
func can_take(kind: String) -> bool:
	if kind == "regroup":
		return unit_type != UnitType.CIVILIAN and can_take("qrf")
	if kind == RebaseMission.kind_name():
		return BattleGroups.can_be_grouped(self)  # Ground military units.
	if kind == HealAtHubMission.kind_name():
		return unit_type != UnitType.CIVILIAN and not flies and not self is BattleGroupUnit  # Guards too.
	return kind.get_slice(":", 0) in allowed_missions


func is_available() -> bool:
	return state == State.IN_HUB


## Out on the map (not garrisoned), so it can fight or be attacked.
func is_in_world() -> bool:
	return state == State.ON_MISSION or state == State.RETURNING


## Inside its hub, so it's in one of the hub's rooms: at home, about to set
## out, or back at the hub partway through a mission (e.g. a QRF on standby).
func is_in_hub() -> bool:
	return player != null and hex == player.hex and state != State.RETURNING


## Where this unit's home is: its FOB (see base), or its hub.
func home_hex() -> Vector2i:
	return base if base != null else player.hex


## Where this unit goes when it heads home: its base - but the hub if it's
## hurt and the hub can heal it (a Med Bay or Garage), unless its FOB heals
## it too (a Medic is there, see Fobs.heals()) and it isn't broken. It walks
## back to its FOB once healed (see UnitDuties.return_to_bases()). With
## nowhere to heal it, it just goes home to its base.
##
## A broken unit (see is_broken()) runs home to its own base, FOB or depot
## included, rather than to the hub - unless it was sent to the hub to heal.
func return_hex() -> Vector2i:
	if heading_to_heal:
		return player.hex
	if base == null or not is_injured() or player.get_healing_room_for(self) == null:
		return home_hex()
	if is_broken() or player.fobs.heals(self):
		return base
	return player.hex


## At home (not out on the map, nor walking back): in its hub, or inside the
## FOB it's based at.
func is_garrisoned() -> bool:
	return is_in_hub() or is_inside_fob()


## Inside the FOB or Supply Depot it's based at (see base): waiting for
## orders or about to set out, in its Guard Room, or on QRF standby there.
## Off the map like a unit in its hub - not drawn, and out of reach of
## battles next to it (though, like a hub's, it fights an enemy that comes
## onto it). Only units based there go inside - and Medics, Mechanics and
## units on Garrison there, on duty; anyone else stopping on it stays
## outside. If it's destroyed or captured, they're out on its tile again
## (and head home - see Fobs.check_bases()).
func is_inside_fob() -> bool:
	if mission is MedicMission and (mission as MedicMission).is_inside_base():
		return true  # A Medic or Mechanic on duty there works inside.
	if mission is GuardMission and (mission as GuardMission).is_inside_base():
		return true  # On Garrison there, wherever it's based.
	if map == null or base == null or hex != base:
		return false
	if state == State.RETURNING or (state == State.ON_MISSION and not (mission is QrfMission or mission is GuardMission)):
		return false  # Out on a mission, just passing through.
	var tile := map.get_tile(hex)
	return tile != null and Fobs.is_base_type(tile.structure) and tile.structure_owner == player.id


## At home in Mission Briefing - the player should give it something to do.
## (Only units in Mission Briefing can be given orders. Units in a battle
## group never are: the group's unit is, for all of them.)
func needs_orders() -> bool:
	return state == State.IN_HUB and room_id == MissionBriefingRoom.ID


## Records which hub room the unit is in. Moves the player asks for go
## through Player.move_unit_to_room(), which checks the rules first.
func set_room(new_room_id: String) -> void:
	if room_id == new_room_id:
		return
	room_id = new_room_id
	wait_turns_left = 0  # A new room ends any timed wait.
	state_changed.emit(self)


## Adds SPECIALIST_COST to this unit's price (on top of what it already
## costs of the same resource).
func add_specialist_cost() -> void:
	for type: ResourceDeposit.Type in SPECIALIST_COST:
		cost[type] = cost.get(type, 0) + SPECIALIST_COST[type]


## A `damage` table: HP taken off each type of enemy per shot.
## Order: civilian, infantry, armour, air.
static func damage_vs(civilian: int, infantry: int, armour: int, air: int) -> Dictionary:
	return {
		UnitType.CIVILIAN: civilian,
		UnitType.INFANTRY: infantry,
		UnitType.ARMOUR: armour,
		UnitType.AIR: air,
	}


## Display name of a unit type, e.g. "Civilian".
## E.g. "Infantry" (see UnitTypeInfo).
static func get_type_name(type: UnitType) -> String:
	return UnitTypeInfo.of(type).display_name


# --- Saving ----------------------------------------------------------------

## Everything about this unit's current situation, as plain data (see
## SaveGame). Its stats come from its script, so only "type" is saved.
func to_dict() -> Dictionary:
	var path := []
	for h in _path:
		path.append(SaveGame.hex_to_data(h))
	return {
		"id": id,
		"type": unit_name,
		"name": display_name,
		"hex": SaveGame.hex_to_data(hex),
		"base": SaveGame.hex_to_data(base) if base != null else null,
		"state": State.keys()[state],
		"room": room_id,
		"refit_turns_left": refit_turns_left,
		"air_duty": air_duty,
		"skips_healing": skips_healing,
		"last_mission_kind": last_mission_kind,
		"repeats_left": repeats_left,
		"repeat_target": SaveGame.hex_to_data(repeat_target),
		"wait_turns_left": wait_turns_left,
		"rejoin": rejoin_mission.to_dict() if rejoin_mission else null,
		"stood_down": stood_down,
		"heading_to_heal": heading_to_heal,
		"joining_group": joining_group,
		"then_duty": then_duty,
		"battle_group": battle_group_id,
		"health": health,
		"cargo": SaveGame.resources_to_data(cargo),
		"materials": SaveGame.resources_to_data(materials),
		"path": path,
		"mission": mission.to_dict() if mission else null,
	}


## Restores what to_dict() saved. The unit must already be in its hub.
func load_dict(data: Dictionary) -> void:
	hex = SaveGame.hex_from_data(data["hex"])
	base = SaveGame.hex_from_data(data["base"]) if data["base"] != null else null
	state = State[data["state"]]
	room_id = data["room"]
	refit_turns_left = int(data["refit_turns_left"])
	air_duty = data["air_duty"]
	skips_healing = bool(data["skips_healing"])
	last_mission_kind = data["last_mission_kind"]
	repeats_left = int(data["repeats_left"])
	repeat_target = SaveGame.hex_from_data(data["repeat_target"])
	wait_turns_left = int(data["wait_turns_left"])
	rejoin_mission = null
	if data["rejoin"] != null:
		var r_data: Dictionary = data["rejoin"]
		rejoin_mission = MissionRegistry.create(player, r_data["kind"], _saved_target(r_data))
		rejoin_mission.unit = self
		rejoin_mission.load_dict(r_data)
	stood_down = data["stood_down"]
	heading_to_heal = data["heading_to_heal"]
	joining_group = data["joining_group"]
	then_duty = data["then_duty"]
	battle_group_id = int(data["battle_group"])
	health = int(data["health"])
	cargo = SaveGame.resources_from_data(data["cargo"])
	materials = SaveGame.resources_from_data(data["materials"])
	_path.clear()
	for h in data["path"]:
		_path.append(SaveGame.hex_from_data(h))
	if data["mission"] != null:
		var m_data: Dictionary = data["mission"]
		mission = MissionRegistry.create(player, m_data["kind"], _saved_target(m_data))
		mission.unit = self
		mission.load_dict(m_data)
	global_position = map.hex_to_world(hex)
	refresh_visibility()


# --- Cargo -----------------------------------------------------------------

func add_cargo(type: ResourceDeposit.Type, amount: int) -> void:
	if amount > 0:
		cargo[type] = cargo.get(type, 0) + amount


func has_cargo() -> bool:
	return not cargo.is_empty()


## Empties the unit's cargo and returns what it was carrying.
func take_cargo() -> Dictionary:
	var taken := cargo
	cargo = {}
	return taken


func add_materials(cost: Dictionary) -> void:
	for type in cost:
		if cost[type] > 0:
			materials[type] = materials.get(type, 0) + cost[type]


func has_materials(cost: Dictionary) -> bool:
	for type in cost:
		if materials.get(type, 0) < cost[type]:
			return false
	return true


## Uses `cost` from the materials carried. Returns false (using nothing) if
## they don't cover it.
func use_materials(cost: Dictionary) -> bool:
	if not has_materials(cost):
		return false
	for type in cost:
		materials[type] -= cost[type]
		if materials[type] <= 0:
			materials.erase(type)
	return true


## Empties the materials carried and returns them.
func take_materials() -> Dictionary:
	var taken := materials
	materials = {}
	return taken


func get_cargo_text() -> String:
	var parts: PackedStringArray = []
	for type in cargo:
		parts.append("%d %s" % [cargo[type], ResourceDeposit.get_type_name(type)])
	return ", ".join(parts)


# --- Missions --------------------------------------------------------------

## Do the mission just given (aimed at `target`) `more` more times after
## this one (REPEAT_FOREVER for forever, 0 for just once).
func set_repeats(target: Vector2i, more: int) -> void:
	repeats_left = more
	repeat_target = target


## "2 more times", "forever", or "" if it isn't repeating.
func get_repeat_text() -> String:
	if repeats_left == REPEAT_FOREVER:
		return "repeating forever"
	if repeats_left > 0:
		return "%d more time%s" % [repeats_left, "" if repeats_left == 1 else "s"]
	return ""


func can_accept_mission(m: Mission) -> bool:
	return state == State.IN_HUB and m.is_valid_for(self)


## Use Player.assign_mission() rather than calling this directly.
func assign_mission(m: Mission) -> void:
	mission = m
	stood_down = false
	last_mission_kind = m.get_kind()
	m.unit = self
	_set_state(State.DEPLOYING)


## RTB: drops the mission of a unit out on the map and heads home with
## whatever it carries (walking units set off next turn; aircraft fly home
## at the start of it). It then waits for new orders (stood_down). Use
## Player.recall_all() / recall_unit().
func recall() -> void:
	if state != State.ON_MISSION:
		return
	mission = null
	stop_repeats()
	stood_down = true
	_path.clear()
	if hex == return_hex():
		_arrive_home()
		return
	_set_state(State.RETURNING)


## Whether this unit will set out again once home: it has repeats left, or
## it's coming back to heal or refit before rejoining (QRF, Intercept...).
## The kind of the duty it'll take up again (see rejoin_mission), or "".
func get_rejoin_kind() -> String:
	return rejoin_mission.get_kind() if rejoin_mission else ""


func will_go_out_again() -> bool:
	return repeats_left != 0 or rejoin_mission != null


## Calls off any repeats (and rejoining), leaving it to carry on home.
func stop_repeats() -> void:
	repeats_left = 0
	rejoin_mission = null
	then_duty = ""


## Withdraws the mission from a unit that hasn't left yet. Use
## Player.cancel_mission() (which also refunds the cost) rather than
## calling this directly.
func cancel_mission() -> bool:
	if not can_cancel_mission():
		return false
	mission = null
	repeats_left = 0  # Calling it off stops any repeats too.
	rejoin_mission = null
	then_duty = ""
	stood_down = true  # Waits for the player's next order.
	_path.clear()
	_set_state(State.IN_HUB)
	return true


## Whether this unit's mission can be called off right now: before it has
## left, or while it's back at its hub and the mission allows it (e.g. a
## worker waiting there for resources).
func can_cancel_mission() -> bool:
	if state == State.DEPLOYING:
		return true
	return state == State.ON_MISSION and hex == home_hex() and mission.can_cancel_at_hub()


# --- Turn steps (run by TurnManager, in this order) ------------------------

## "Set out" step, before anyone moves: refresh movement, leave the hub if
## deployed, and let the mission re-plan its route.
func start_turn() -> void:
	movement_left = get_max_movement()
	_steps_allowed = -1
	engaged = false
	moved_this_turn = false
	fought_this_turn = false
	if state == State.DEPLOYING and _held_in_by_siege():
		pass  # Waits inside until the enemies outside are gone.
	elif state == State.DEPLOYING and mission.awaiting_payment:
		pass  # Waits until we can pay for it (see Player.pay_waiting_orders()).
	elif state == State.DEPLOYING:
		_set_state(State.ON_MISSION)
		mission.begin()
	elif state == State.ON_MISSION:
		mission.prepare()
	_check_mission_end()
	if state == State.RETURNING and flies:
		fly_to(player.hex)  # Normally home already (see return_from_air()).
	elif arrive_if_home():
		pass
	elif state == State.RETURNING and (not has_destination() or _path.back() != return_hex()):
		set_destination(return_hex())  # Home may have changed (healed, base lost); if cut off, try again next turn.


## A unit walking home that's already standing there - home changed under
## it, e.g. its base moved to the hub as it passed through - is home (a
## path to where it stands would be empty, so it would never arrive).
## Returns whether it arrived. See also UnitDuties.return_to_bases().
func arrive_if_home() -> bool:
	if state != State.RETURNING or flies or hex != return_hex():
		return false
	_arrive_home()
	return true


## Ordered out from its hub, FOB or depot while it's besieged: it stays in
## (see Fobs.is_locked_in()). QRF units stay too (see QrfMission.react()).
func _held_in_by_siege() -> bool:
	return not flies and hex == home_hex() and not (mission is QrfMission or mission is GuardMission) \
		and player.fobs.is_besieged(home_hex())


## "Work" step, after movement and combat: a unit that spent the whole turn
## at its work site does a turn's work there.
func do_work() -> void:
	if state != State.ON_MISSION or (moved_this_turn and not mission.works_while_moving()) or not mission.is_working():
		return
	mission.work()
	_check_mission_end()  # Done: heads home next turn.


## Ends the mission (heading home) if it's just been completed or failed
## outside the work step - e.g. an assault (see Assaults).
func check_mission_end() -> void:
	_check_mission_end()


func _check_mission_end() -> void:
	if state != State.ON_MISSION:
		return
	if mission.is_failed():
		_end_mission(false)
	elif mission.is_complete():
		_end_mission(true)


func _end_mission(success: bool) -> void:
	var finished := mission
	# Listeners (e.g. the HUD) may query this unit, so emit while it still
	# has its mission and only then clear it and head home.
	if success:
		mission_completed.emit(self, finished)
	else:
		mission_failed.emit(self, finished, finished.fail_reason)
	mission = null
	_begin_return()


func _begin_return() -> void:
	_path.clear()
	if hex == return_hex():
		_arrive_home()
		return
	_set_state(State.RETURNING)
	if flies:
		fly_to(player.hex)
	else:
		set_destination(return_hex())


## Goes inside our hub or base at `h` (it's standing on or next to it),
## dropping whatever it was doing: after a sally that ended in a draw, the
## defenders out there go in with the garrison (see Combat.resolve_sally()).
## Into the hub it's home; into an FOB or depot it's on Garrison there till
## the siege is over, then it comes home.
## It's drawn where it stood until the replays are over.
func take_shelter(h: Vector2i) -> void:
	if not flies and _held_hex == null and is_in_world():
		_held_hex = hex
	if state == State.ON_MISSION and mission and battle_group_id != 0:
		mission = null
		player.battle_groups.on_member_dropped(self)
	mission = null
	stop_repeats()
	_path.clear()
	hex = h
	if h == player.hex:
		_arrive_home()
		return
	var garrison := GuardMission.new(h)
	garrison.until_siege_lifted = true  # Home once the siege is over.
	assign_mission(garrison)
	_set_state(State.ON_MISSION)
	garrison.begin()  # There already: straight inside.


## Leaves the place it's waiting in and walks home (see return_hex()) - e.g.
## its FOB was lost under it. Does nothing unless it's at home with no
## mission somewhere other than home, or while it's locked in by enemies
## about to storm its FOB or depot (see Fobs.is_locked_in()).
func leave_for_home() -> void:
	if state != State.IN_HUB or hex == return_hex() or player.fobs.is_locked_in(self):
		return
	_set_state(State.RETURNING)
	set_destination(return_hex())


## Jumps straight to `target` (a flying unit; see AirUnit), whatever lies
## between. Landing on its own hub brings it home. The flight is shown after
## any move already playing or waiting to play (see play_movement()).
func fly_to(target: Vector2i) -> void:
	_path.clear()
	var from := hex
	hex = target
	moved_this_turn = true
	if from != target:
		_anim_steps.append(map.hex_to_world(hex))
	if hex == player.hex and state == State.RETURNING:
		if _anim_steps.is_empty() and not is_animating():
			global_position = map.hex_to_world(hex)  # Nothing to show.
		_arrive_home()


## The air return phase, after combat (see TurnManager): an aircraft out on
## the map ends its mission (see Mission.air_return() - e.g. a Carpet Bomb
## drops its bombs first) and flies home. One on standby at the hub (an
## interceptor that wasn't called out) stays put.
func return_from_air() -> void:
	if not flies or not is_in_world() or hex == player.hex:
		return
	if state == State.ON_MISSION:
		mission.air_return()
		_check_mission_end()  # Flies home (see _begin_return()).
	if state == State.RETURNING:
		fly_to(player.hex)


## A saved mission's target (see Mission.to_dict()): (0, 0) for one with none.
static func _saved_target(data: Dictionary) -> Vector2i:
	return SaveGame.hex_from_data(data["target"]) if data["target"] != null else Vector2i.ZERO


func _arrive_home() -> void:
	_path.clear()
	if hex == player.hex:
		heading_to_heal = false
	joining_group = false
	_set_state(State.IN_HUB)
	returned_to_hub.emit(self)


# --- Movement --------------------------------------------------------------

## Plans a path to `target`. Returns false if it is unreachable.
func set_destination(target: Vector2i) -> bool:
	if target == hex:
		_path.clear()
		return true
	var path := map.find_path(hex, target, player.id if player else Faction.NONE)
	if path.is_empty():
		return false
	_path = path
	return true


## Like set_destination(), but by way of `via` (e.g. a Supply Depot - see
## LineBuildMission._plan_route()). Returns false, changing nothing, if
## either leg is unreachable.
func set_destination_via(via: Vector2i, target: Vector2i) -> bool:
	if via == hex or via == target:
		return set_destination(target)
	var faction := player.id if player else Faction.NONE
	var first := map.find_path(hex, via, faction)
	var second := map.find_path(via, target, faction)
	if first.is_empty() or second.is_empty():
		return false
	first.append_array(second)
	_path = first
	return true


## Follows `other`'s planned route exactly, if they're on the same tile:
## the same steps, so with the same movement they stay together (two routes
## of the same length to the same place may differ). Otherwise plans its
## own way to where `other` is going. Returns false if that's unreachable.
func follow_route_of(other: Unit) -> bool:
	var path := other.get_remaining_path()
	if other.hex == hex:
		_path = path
		return true
	return set_destination(path.back() if not path.is_empty() else other.hex)


## Takes `path` (next tile first) as its route, walking at most `max_steps`
## of it this turn (-1: as far as it can) - e.g. its battle group's, so it
## keeps pace with the slowest (see Movement._keep_groups_together()).
func set_path(path: Array[Vector2i], max_steps := -1) -> void:
	_path = path.duplicate()
	_steps_allowed = max_steps


## How many tiles of `path` it can walk this turn with the movement it has
## left (see get_next_step_tick()).
func count_reachable_steps(path: Array[Vector2i]) -> int:
	var mp := movement_left
	var steps := 0
	for h in path:
		var tile := map.get_tile(h)
		if tile == null:
			break
		var cost := tile.get_move_cost()
		if not _can_enter(cost, mp):
			break
		mp = maxi(mp - cost, 0)
		steps += 1
	return steps


func has_destination() -> bool:
	return not _path.is_empty()


func get_remaining_path() -> Array[Vector2i]:
	return _path.duplicate()


## The movement tick on which this unit's next step would land, or -1 if it
## isn't moving any further this turn. Movement points double as time: a
## foundation step (cost 1) lands one tick after the last, open ground (cost 3)
## three ticks after. A unit counts as on its old tile until it lands.
##
## A unit with any movement left may take its next step, however much the
## tile costs: it lands on the last tick at the latest. So a unit coming off
## the end of a road with 1 point left still steps onto the open ground
## beyond, instead of waiting there a turn for whoever is chasing it.
func get_next_step_tick() -> int:
	if engaged or _path.is_empty() or not is_in_world():
		return -1
	if _steps_allowed == 0:
		return -1  # Keeping pace with its battle group: no further this turn.
	var tile := map.get_tile(_path[0])
	# Blocked - e.g. a bridge gone, or another colony's FOB built across the
	# route since it was planned (we never walk through one): the mission
	# re-plans next turn.
	if tile == null or not tile.is_passable() or (player and map.is_closed_to(_path[0], player.id)):
		_path.clear()
		return -1
	var cost := tile.get_move_cost()
	if not _can_enter(cost, movement_left):
		return -1  # Not enough movement left; carry on next turn.
	var spent := get_max_movement() - movement_left
	return mini(spent + cost, get_max_movement())


## The tile this unit's next step goes to. Only valid while it has a path.
func get_next_step_hex() -> Vector2i:
	return _path[0]


## Takes the step get_next_step_tick() planned. Called by Movement.
func take_step() -> void:
	var next: Vector2i = _path.pop_front()
	if _steps_allowed > 0:
		_steps_allowed -= 1
	movement_left = maxi(movement_left - map.get_tile(next).get_move_cost(), 0)
	hex = next
	skips_healing = false  # Out and about: heals as usual when it's back.
	moved_this_turn = true
	_anim_steps.append(map.hex_to_world(hex))
	if _path.is_empty():
		_reached_destination()


## Caught in a battle: stop moving for the rest of this turn.
func engage() -> void:
	engaged = true
	movement_left = 0


func _reached_destination() -> void:
	if state == State.ON_MISSION and hex == mission.get_travel_hex():
		mission.on_arrived()
		# A finished mission (e.g. Move) starts the walk home straight away,
		# using whatever movement is left this turn.
		_check_mission_end()
	elif state == State.RETURNING and hex == return_hex():
		_arrive_home()


## Broke in battle (see Combat): drops its mission and retreats one tile
## towards its hub (where it heals - see return_hex()), then carries on home like any returning unit. Anything
## it carries comes home with it. It never steps onto a tile with an enemy
## unit: with its way home blocked it takes the free tile next door nearest
## home, or stays put if there is none.
func break_off() -> void:
	if not flies and _held_hex == null and is_in_world():
		_held_hex = hex  # Shown here until the replays are over.
	if state == State.ON_MISSION:
		var abandoned := mission
		abandoned.fail_reason = "broke in battle and fled"
		abandoned.on_broken()  # e.g. QRF: back on duty once healed.
		mission_failed.emit(self, abandoned, abandoned.fail_reason)
		mission = null
		if battle_group_id != 0:
			player.battle_groups.on_member_dropped(self)  # The whole group may break.
	if hex == return_hex():
		_arrive_home()
		return
	_set_state(State.RETURNING)
	if flies:
		return  # Flies home in the air return phase (see return_from_air()).
	if not set_destination(return_hex()) or _path.is_empty():
		return  # Cut off from home: tries again next turn.
	var step: Vector2i = _path[0]
	if _has_enemy_at(step):
		# Never runs into the enemy: the free tile next door nearest home
		# instead, or nowhere - it stays put this turn.
		var dodge := _break_step_avoiding_enemies()
		if dodge == hex:
			return
		hex = dodge
		if hex == return_hex():
			_path.clear()
			_arrive_home()
		else:
			set_destination(return_hex())
		_animate_retreat(map.hex_to_world(hex))
		return
	hex = _path.pop_front()
	if _path.is_empty():
		_arrive_home()
	_animate_retreat(map.hex_to_world(hex))


## Whether an enemy unit is out on the map at `h`.
func _has_enemy_at(h: Vector2i) -> bool:
	for u in map.get_units_at(h):
		if u.player and player and player.is_enemy(u.player) and u.health > 0:
			return true
	return false


## Where a broken unit whose way home runs into the enemy steps instead: the
## neighbouring tile it can walk onto, free of enemies, nearest home (by
## walking distance) - or its own tile if there's none.
func _break_step_avoiding_enemies() -> Vector2i:
	var home := return_hex()
	var faction := player.id if player else Faction.NONE
	var best := hex
	var best_steps := -1
	for n in Hex.neighbors(hex):
		if not map.has_tile(n) or _has_enemy_at(n) or map.find_path(hex, n, faction).size() != 1:
			continue
		var to_home := map.find_path(n, home, faction)
		var steps := to_home.size() if n != home else 0
		if n != home and to_home.is_empty():
			continue
		if best_steps < 0 or steps < best_steps:
			best = n
			best_steps = steps
	return best


## Holds the retreat step until the battle replays are over (see
## reveal_battle_results()).
func _animate_retreat(to: Vector2) -> void:
	_retreat_steps.append(to)


## Killed in combat. The hub has already removed it from the colony; this
## lets its last move finish playing, then fades it out.
func die() -> void:
	_reveal_target()  # Won't be heading home to show it.
	if is_in_world() or _held_hex != null:
		dying.append(self)  # Keeps its place on its tile until the replay.
	if is_animating():
		await _move_tween.finished
	# The game sets hold_battle_results later in the same frame, if it's
	# going to replay the battle: stay on the map until the replay is over.
	await get_tree().process_frame
	while hold_battle_results:
		await get_tree().process_frame
	dying.erase(self)
	var fade := create_tween()
	fade.tween_property(self, "modulate:a", 0.0, 0.4)
	fade.tween_callback(queue_free)


## How many turns this unit needs to walk `path` (not including the start).
func estimate_turns(path: Array[Vector2i]) -> int:
	if path.is_empty():
		return 0
	var turns := 1
	var mp := get_max_movement()
	for h in path:
		var step := map.get_tile(h).get_move_cost()
		if not _can_enter(step, mp):
			turns += 1
			mp = get_max_movement()
		mp = maxi(mp - step, 0)
	return turns


## Whether a unit with `mp` movement left may enter a tile costing `step`:
## any movement left at all will do (see get_next_step_tick()).
func _can_enter(_step: int, mp: int) -> bool:
	return mp > 0


# --- Presentation ----------------------------------------------------------

## One line for the hovered-tile panel, e.g. "Builder 2 (Pink colony) - HP
## 7/10 - Harvest Biomass at (3, 4)".
func get_hover_text() -> String:
	var doing := "Returning to hub"
	if state == State.ON_MISSION and mission:
		doing = mission.get_description()
	return "%s (%s) - HP %d/%d - %s" % [display_name, player.get_display_name(), health, max_health, doing]


func get_status_text() -> String:
	var text := _get_activity_text()
	var repeat := get_repeat_text()
	if repeat != "":
		text += "  [%s]" % repeat
	if health < max_health:
		text += "  [HP %d/%d]" % [health, max_health]
	return text


func _get_activity_text() -> String:
	match state:
		State.IN_HUB:
			var room := player.get_room(room_id) if player else null
			return room.get_activity_text(self) if room else "In hub"
		State.DEPLOYING:
			if mission:
				if mission.awaiting_payment and player:
					return player.get_payment_wait_text(self)
				return mission.get_deploying_text()
		State.ON_MISSION:
			if mission:
				var carrying := " - carrying %s" % Cost.format(materials) if not materials.is_empty() else ""
				return mission.get_progress_text() + carrying
		State.RETURNING:
			var carrying := " with %s" % get_cargo_text() if has_cargo() else ""
			if not materials.is_empty():
				carrying += " (bringing back unused %s)" % Cost.format(materials)
			return "Returning to hub%s (%d turn(s) left)" % [carrying, estimate_turns(_path)]
	return ""


func _set_state(new_state: State) -> void:
	if state == new_state:
		return
	state = new_state
	# Mid-move (or with a move still to show), the move's end sorts it out.
	if not is_animating() and _anim_steps.is_empty():
		refresh_visibility()
	state_changed.emit(self)


## True while the unit's move animation is still playing.
func is_animating() -> bool:
	return _move_tween != null and _move_tween.is_running()


## Seconds play_movement() will take to show the steps taken this turn.
func get_movement_anim_time() -> float:
	return _anim_steps.size() * _get_step_time()


## Seconds each step (for an aircraft, each whole flight) takes to show.
func _get_step_time() -> float:
	return FLIGHT_TIME if flies else move_anim_time


## Animates the steps taken this turn. Called once movement is resolved.
## `delay` holds the unit still first (a QRF waits for everyone else's move
## to finish playing, since it moves after them). If a move is still
## playing, these steps play once it ends instead (see _on_move_played()).
## Aircraft turn to face each way they fly.
func play_movement(delay := 0.0) -> void:
	if _anim_steps.is_empty() or is_animating():
		return
	_play_steps(delay)


func _play_steps(delay: float) -> void:
	if _move_tween and _move_tween.is_valid():
		_move_tween.kill()
	visible = _shown_at(global_position)
	_move_tween = create_tween()
	if delay > 0.0:
		_move_tween.tween_interval(delay)
	var from := global_position
	for p in _anim_steps:
		if flies and p != from:
			_move_tween.tween_callback(_set_heading.bind((p - from).angle() + PI / 2.0))
		_move_tween.tween_property(self, "global_position", p, _get_step_time())
		_move_tween.tween_callback(func() -> void: visible = _shown_at(p))  # Into or out of the fog.
		from = p
	_anim_steps.clear()
	_move_tween.tween_callback(_on_move_played)


## A move finished playing: play any steps added meanwhile (an aircraft's
## flight home, after hanging over its target a moment - or until the
## battle replays are over, see hold_air_return), or hide the unit if it's
## now at home.
func _on_move_played() -> void:
	if not _anim_steps.is_empty():
		if flies and hold_air_return:
			_return_waiting = true  # Stays shown over its target.
			return
		_reveal_target()
		_play_steps(HOVER_TIME if flies else 0.0)
	else:
		refresh_visibility()


## The battle replays are over: an aircraft held over its target flies home.
## The battle replays are over (or there were none to show): show its real
## health from now on.
func reveal_battle_results() -> void:
	if _held_hex != null:
		_held_hex = null
		if _retreat_steps.is_empty():
			refresh_visibility()  # e.g. stepped straight into its base.
	if _shown_health >= 0:
		_shown_health = -1
		queue_redraw()
		state_changed.emit(self)  # So the HUD shows the real HP.
	if not _retreat_steps.is_empty():
		_play_retreat()


## Plays the held retreat steps once its move this turn has finished.
func _play_retreat() -> void:
	while is_animating():
		await _move_tween.finished
	if not is_inside_tree():
		return
	_anim_steps.append_array(_retreat_steps)
	_retreat_steps.clear()
	play_movement()


## The health to show: during battle replays, what it had before the battle.
func get_shown_health() -> int:
	return _shown_health if hold_battle_results and _shown_health >= 0 else health


func release_return() -> void:
	if _return_waiting:
		_return_waiting = false
		_reveal_target()
		_play_steps(0.2)


## The map keeps showing `h` as it was (HexMap.show_as_before()) until this
## aircraft heads home - e.g. a Bomber's target, so the rubble appears once
## the player has seen it get there and come through the battle.
func reveal_when_leaving(h: Vector2i) -> void:
	_reveal_on_leave = h
	if not is_animating():
		_reveal_target()  # Nothing being shown: no need to wait.


func _reveal_target() -> void:
	if _reveal_on_leave != null:
		map.show_now(_reveal_on_leave)
		_reveal_on_leave = null


## Whether the player may see this unit at `world_pos` (see Visibility).
func _shown_at(world_pos: Vector2) -> bool:
	return map == null or map.shows_unit_at(self, map.world_to_hex(world_pos))


func _set_heading(angle: float) -> void:
	_heading = angle
	queue_redraw()


## Units are only drawn while out in the world (not on their own hub, e.g.
## a Builder waiting there for resources, nor inside their FOB) - and
## other colonies' only outside the fog of war (see Visibility).
func refresh_visibility() -> void:
	if _held_hex != null:
		visible = map == null or map.shows_unit_at(self, _held_hex)  # Still where it broke.
		return
	visible = (state == State.ON_MISSION or state == State.RETURNING) and not (player and hex == player.hex) \
		and not is_inside_fob() and (map == null or map.shows_unit_at(self, hex))
	if not visible and map:
		global_position = map.hex_to_world(hex)


## The tile it's laid out on (see UnitStackLayout): where it broke while its
## retreat is held back for the replays, else where it is.
func layout_hex() -> Vector2i:
	return _held_hex if _held_hex != null else hex


## Whether it's drawn on the map waiting for the replays to show what
## happened to it (it broke, or died) - laid out where it stood.
func is_held_on_map() -> bool:
	return _held_hex != null or self in dying


## Where on its tile this unit's icon sits, and how big it is, when it shares
## the tile with other units. Set by UnitStackLayout.
func set_icon_layout(offset: Vector2, icon_scale: float) -> void:
	if offset == _icon_offset and is_equal_approx(icon_scale, _icon_scale):
		return
	_icon_offset = offset
	_icon_scale = icon_scale
	queue_redraw()


func _draw() -> void:
	var c := _icon_offset
	var s := _icon_scale
	# Ring in the owner's colour so rival units are easy to tell apart.
	var faction_color := Faction.get_color(player.id) if player else Color.BLACK
	if flies:
		UnitIcons.draw_aircraft(self, silhouette, c, RADIUS * s, faction_color, body_color, _heading)
	else:
		UnitIcons.draw_icon(self, unit_type, c, RADIUS * s, faction_color, body_color, get_short_label())
	# Health bar under the icon once it has taken damage.
	var shown_health := get_shown_health()
	if shown_health < max_health:
		var bar := Rect2(c + Vector2(-RADIUS, RADIUS + 5.0) * s, Vector2(RADIUS * 2.0, 4.0) * s)
		draw_rect(bar, Color(0, 0, 0, 0.8))
		var fraction := clampf(float(shown_health) / max_health, 0.0, 1.0)
		var fill := Color(0.95, 0.3, 0.25) if is_broken() else Color(0.4, 0.9, 0.35)
		draw_rect(Rect2(bar.position, Vector2(bar.size.x * fraction, bar.size.y)), fill)

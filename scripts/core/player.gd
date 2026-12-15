class_name Player
extends Node2D
## One colony in the game, human or computer-controlled. A player and its
## central hub are the same thing: this node stands on the map where the hub
## is (`hex`) and draws it, and holds everything the colony owns - its
## stockpile, units, training queue, buildings and supply network.
##
## Every unit belongs to a player: it waits at the hub until given a mission,
## and returns there when it's done. Buildings (see Building) live inside the
## hub rather than on map tiles. Units in the hub are each in one of its
## rooms (see Room): only units in Mission Briefing can be given orders.

## Emitted whenever any unit changes state (joins, departs, returns...).
signal units_changed

## Human-readable message for the event log.
signal unit_event(message: String)

## Emitted when the stockpile changes.
signal inventory_changed

## Emitted when the training queue changes.
signal training_changed

## Emitted when the set of extractors linked to the hub changes.
signal network_changed

## Emitted when a building is added to (or removed from) the hub.
signal buildings_changed

## Emitted when research is started, cancelled or finished.
signal research_changed

## A tech has just been researched (by its id).
signal tech_researched(tech_id: String)

## A unit has just finished training and joined the colony.
signal unit_trained(unit: Unit)

## A newly linked extractor started delivering (lets the game report rivals).
signal extractor_connected(h: Vector2i, type: ResourceDeposit.Type)

## The hub lost health to `attacker`'s Infantry demolishing it (see
## damage_hub()). `health` is what's left (0: knocked out).
signal hub_damaged(attacker: Player, health: int)

## The hub was repaired (see repair_hub()).
signal hub_repaired(health: int)
## One of our units was killed (see remove_unit()).
signal unit_lost(unit: Unit)


## A unit being trained. Its cost has already been paid.
class TrainingOrder:
	var blueprint: UnitBlueprint
	var turns_left: int
	## What was paid for it (refunded in full if cancelled).
	var paid: Dictionary

	func _init(p_blueprint: UnitBlueprint, p_paid: Dictionary) -> void:
		blueprint = p_blueprint
		paid = p_paid
		turns_left = p_blueprint.train_turns


## This player's number, 0 and up: its index in Game.players, and what map
## tiles store as their structure_owner. Name and colour come from Faction.
## Set before place().
var id := Faction.NONE

## Played by the computer (an AiController gives its orders) rather than a
## human.
var is_ai := false

## Colonies on the same team are allies: they never fight each other (their
## units don't start battles or shoot each other), can't aim missions at
## each other's structures or hubs, and win together (control points held
## by any of them count for all - see TurnManager). Picked when the game is
## set up (see GameSetup).
var team := 0

## Which Faction.PALETTE colour (and so name) this colony has. Set before
## place(); Game passes every colony's to Faction.set_colours().
var colour := 0

## Where the hub stands on the map. Units set out from and return here.
var hex: Vector2i

var map: HexMap

## Eliminated (its hub was stormed - see hub_taken): no turns, its hub left standing as a ruin (or
## gone), only the Guards in its FOBs and depots left (see collapse()).
var collapsed := false
## Its hub was stormed by besiegers (see Assaults): it's knocked out, and the
## hub is now their FOB - no longer a hub on the map (see
## HexMap.get_player_at()).
var hub_taken := false

## The hub as a base with health (see Hub). The constants and fields below
## pass on to it.
var hub: Hub
const HUB_NAME := Hub.NAME
const HUB_MAX_HEALTH := Hub.MAX_HEALTH
const HUB_REPAIR_COST := Hub.REPAIR_COST
var hub_health: int:
	get:
		return hub.health
	set(value):
		hub.health = value
var hub_repaired_this_turn: bool:
	get:
		return hub.repaired_this_turn
	set(value):
		hub.repaired_this_turn = value
var last_attacker: Player:
	get:
		return hub.last_attacker
	set(value):
		hub.last_attacker = value

## Buildings inside the hub, in the order they were added.
var buildings: Array[Building] = []

## Buildings paid for this turn (their ids), finished at the end of the turn
## (see run_hub()).
var building_queue: Array[String] = []

## Buildings this colony has ordered (cancelled ones aside; the Greenhouse it
## starts with doesn't count). Each makes the next cost more (see
## get_building_cost()). Part of the saved game.
var buildings_built := 0

## FOBs, and Supply Depots, this colony has built (finished; ones it
## captured don't count, and losing one doesn't take it off). Each kind's
## price goes up with every one of that kind (see FobBuildable.cost_after()).
## Part of the saved game.
var fobs_built := 0
var depots_built := 0
## For comparing AIs (see tools/ai_tournament.gd): HP of other colonies'
## units this colony's units have shot away, and health points it has
## knocked off other colonies' hubs, FOBs and Supply Depots. Part of the
## saved game.
var damage_dealt := 0
var structure_damage := 0
## Which AI plays this colony, if the computer does (see AiVersions).
var ai_version := AiVersions.GAME_AI

## One of every building type, for looking up names, costs and limits.
var building_types: Array[Building] = Building.create_all()

## This game's tech trees, shared by every colony (set by Game).
var tech_trees: TechTrees:
	get:
		return research.tech_trees
	set(value):
		research.tech_trees = value

## Techs researched (ids), in the order they finished. Saved.
var researched: Array[String]:
	get:
		return research.researched
	set(value):
		research.researched = value

## Techs paid for this turn (ids), researched in the Hub step. Saved.
var research_queue: Array[String]:
	get:
		return research.research_queue
	set(value):
		research.research_queue = value

## The line job every Builder joins (see start_builder_group()): {"kind",
## "target": [x, y], "repeats"}, or {} for none. Idle Builders - and any
## that come home or finish training later - are given it until it's done.
## Saved.
var builder_group_order: Dictionary:
	get:
		return duties.builder_group_order
	set(value):
		duties.builder_group_order = value

## A colony only ever has one Miner (see Miner).
const MINER_LIMIT := 1

## The most Builders a colony may have before any Workforce tech.
const BASE_BUILDER_LIMIT := 1

## Extra refit turns for each point of health an aircraft comes home missing
## (see get_refit_turns()).
const REFIT_TURNS_PER_HP := 2

## The most times settle() runs its rules before giving up (each round can
## set off the next - a unit healed, so its group is ready...).
const SETTLE_ROUNDS := 5

## The hub's rooms (see Room). Every unit in the hub is in one of them.
var rooms: Array[Room] = Room.create_all()

var units: Array[Unit] = []

## Stockpiled resources: ResourceDeposit.Type -> int.
var inventory: Dictionary:
	get:
		return economy.inventory
	set(value):
		economy.inventory = value

## The parts that hold most of the colony's state and rules (see each
## class). Player passes calls on to them, so the rest of the game just
## talks to Player.
var research: PlayerResearch
var economy: PlayerEconomy
var network: SupplyNetwork
var training: PlayerTraining
var duties: UnitDuties
## Draws the hub (see HubView).
var _hub_view: HubView
## The hub health the map shows while a blast on it waits for its replay
## (see hold_hub_health()), or -1 to show the real health. Looks only.
var _shown_hub_health := -1
## The colony's battle groups (see BattleGroups). Their stars and units are
## in `units` like any other; this holds the rules.
var battle_groups: BattleGroups

## Our FOBs (see Fobs).
var fobs: Fobs

## Units this hub knows how to train.
var blueprints: Array[UnitBlueprint] = []

## Only the first order progresses; the rest wait their turn.
var training_queue: Array[TrainingOrder]:
	get:
		return training.training_queue
	set(value):
		training.training_queue = value

## Military units (not civilians) we've paid to train so far, cancelled
## orders aside. Each makes the next military unit cost 1 more Gold (see
## get_training_cost()). Part of the saved game.
var military_trained: int:
	get:
		return training.military_trained
	set(value):
		training.military_trained = value

## The Central Hub panel's Regroup button is on: military units coming
## home join the regroup (see start_regroup()). Part of the saved game.
var regroup_active: bool:
	get:
		return duties.regroup_active
	set(value):
		duties.regroup_active = value

## Structures this hub's Builders can construct.
var buildables: Array[Buildable] = []

## Supply network: hex -> next hex towards the hub, for every tile linked
## to the hub through conveyors/extractors (the hub maps to itself).
var _network: Dictionary:
	get:
		return network._network
	set(value):
		network._network = value

## Extractor hexes that were producing last time the network was checked.
var _producing: Dictionary:
	get:
		return network._producing
	set(value):
		network._producing = value

## Extractor hex -> hundredths of a unit mined towards its next delivery.
var _extractor_progress: Dictionary:
	get:
		return economy._extractor_progress
	set(value):
		economy._extractor_progress = value

## Hundredths of a unit of Electrum made by units on Research (see
## ResearchMission) towards the next whole one.
var _research_progress: int:
	get:
		return economy._research_progress
	set(value):
		economy._research_progress = value

## unit_name -> how many of that type this colony has ever had (starting and
## trained; never goes down when one dies). Gives units names that are never
## reused ("Infantry 3").
var _units_ever_had: Dictionary = {}


func _init() -> void:
	hub = Hub.new(self)
	research = PlayerResearch.new(self)
	economy = PlayerEconomy.new(self)
	network = SupplyNetwork.new(self)
	training = PlayerTraining.new(self)
	duties = UnitDuties.new(self)
	_hub_view = HubView.new(self)
	add_child(_hub_view)  # First, so the hub draws under the units.
	battle_groups = BattleGroups.new(self)
	fobs = Fobs.new(self)
	# Units this hub can train. Their costs, training times and upkeep are
	# set in each unit's own script (scripts/units/<type>/).
	for unit_script in Registry.units():
		blueprints.append(UnitBlueprint.new(unit_script))
	buildables = Buildable.create_all()


## Redraws the hub (its badge, health bar or colours changed).
func redraw_hub() -> void:
	if _hub_view:
		_hub_view.queue_redraw()


## "Your colony" for the player at this computer, otherwise e.g. "Pink colony".
func get_display_name() -> String:
	return Faction.get_display_name(id)


func get_color() -> Color:
	return Faction.get_color(id)


func get_buildable(buildable_id: String) -> Buildable:
	for b in buildables:
		if b.id == buildable_id:
			return b
	return null


# --- Buildings -------------------------------------------------------------

## Adds a building to the hub.
func add_building(building: Building) -> void:
	buildings.append(building)
	buildings_changed.emit()


## How many of the hub's finished buildings have this id, e.g. "greenhouse".
func count_buildings(building_id: String) -> int:
	var count := 0
	for b in buildings:
		if b.id == building_id:
			count += 1
	return count


## Finished plus under construction: what counts towards the limit.
func count_planned_buildings(building_id: String) -> int:
	return count_buildings(building_id) + building_queue.count(building_id)


## One of every building type by id (for names, costs, limits), or null.
func get_building_type(building_id: String) -> Building:
	for b in building_types:
		if b.id == building_id:
			return b
	return null


## See PlayerResearch.has_building_tech().
func has_building_tech(building_id: String) -> bool:
	return research.has_building_tech(building_id)


## What the next building costs (any type): 5 Titanium and 5 Sediment, and 5
## more of each for every building ordered before (see Building.cost_after()).
func get_building_cost() -> Dictionary:
	return Building.cost_after(buildings_built)


## What cancelling a building under construction gives back: what the
## latest one ordered cost.
func get_building_refund() -> Dictionary:
	return Building.cost_after(buildings_built - 1)


## Why the hub can't order a `building_id` right now, or "" if it can.
func get_building_refusal(building_id: String) -> String:
	var type := get_building_type(building_id)
	if type == null:
		return "no such building"
	var tech := TechList.unlocking_building(building_id)
	if not has_building_tech(building_id):
		return "needs the %s tech" % tech.display_name
	var limit := get_building_limit(building_id)
	if count_planned_buildings(building_id) >= limit:
		return "the hub already has the most it can (%d)" % limit
	if type.requires != "" and count_buildings(type.requires) == 0:
		return "needs a %s first" % Building.get_name_for(type.requires)
	if not can_afford(get_building_cost()):
		return "need %s" % Cost.format(get_building_cost())
	return ""


## Pays for a new building; it's finished at the end of the turn. Returns ""
## if it was ordered, otherwise why not.
func order_building(building_id: String) -> String:
	var reason := get_building_refusal(building_id)
	if reason != "":
		return reason
	var type := get_building_type(building_id)
	var cost := get_building_cost()
	change_resources(cost, -1)
	buildings_built += 1
	building_queue.append(building_id)
	unit_event.emit("Started building a %s (%s) - ready at the end of the turn" % [type.display_name, Cost.format(cost)])
	buildings_changed.emit()
	return ""


## Calls off a building still under construction. The refund is what the
## latest building ordered cost (get_building_refund()), so the next one
## costs that again.
func cancel_building(index: int) -> bool:
	if index < 0 or index >= building_queue.size():
		return false
	var type := get_building_type(building_queue[index])
	var refund := get_building_refund()
	building_queue.remove_at(index)
	buildings_built -= 1
	change_resources(refund, 1)
	unit_event.emit("Cancelled the %s (refunded %s)" % [type.display_name, Cost.format(refund)])
	buildings_changed.emit()
	return true


func _finish_buildings() -> void:
	if building_queue.is_empty():
		return
	for building_id in building_queue:
		var building := Building.create(building_id)
		buildings.append(building)
		unit_event.emit("The %s is finished" % building.display_name)
	building_queue.clear()
	buildings_changed.emit()


# --- Research (see Tech, TechList, TechTrees) --------------------------------

## See PlayerResearch.has_tech().
func has_tech(tech_id: String) -> bool:
	return research.has_tech(tech_id)


## See PlayerResearch.get_researched_techs().
func get_researched_techs() -> Array[Tech]:
	return research.get_researched_techs()


## See PlayerResearch.get_building_limit().
func get_building_limit(building_id: String) -> int:
	return research.get_building_limit(building_id)


## See PlayerResearch.get_builder_limit().
func get_builder_limit() -> int:
	return research.get_builder_limit()


## How many units called `unit_name` (e.g. "Builder") we have, alive and in
## training.
func count_units_named(unit_name: String) -> int:
	var count := units.filter(func(u: Unit) -> bool: return u.unit_name == unit_name).size()
	for order in training_queue:
		if order.blueprint.unit_name == unit_name:
			count += 1
	return count


## See PlayerResearch.get_unit_limit().
func get_unit_limit(unit_name: String) -> int:
	return research.get_unit_limit(unit_name)


## See PlayerResearch.civilians_armed().
func civilians_armed() -> bool:
	return research.civilians_armed()


## See PlayerResearch.get_civilian_health_bonus().
func get_civilian_health_bonus() -> int:
	return research.get_civilian_health_bonus()


## See PlayerResearch.get_type_damage_bonus().
func get_type_damage_bonus(attacker: Unit.UnitType, target: Unit.UnitType) -> int:
	return research.get_type_damage_bonus(attacker, target)


## See PlayerResearch.has_structure_vision().
func has_structure_vision() -> bool:
	return research.has_structure_vision()


## See PlayerResearch.get_vision_bonus().
func get_vision_bonus() -> int:
	return research.get_vision_bonus()


## See SupplyNetwork.get_network_tiles().
func get_network_tiles() -> Array[Vector2i]:
	return network.get_network_tiles()


## See PlayerResearch.get_movement_bonus().
func get_movement_bonus() -> int:
	return research.get_movement_bonus()


## See PlayerResearch.get_extractor_output().
func get_extractor_output(type: ResourceDeposit.Type) -> float:
	return research.get_extractor_output(type)


## See PlayerResearch.get_buildable_refusal().
func get_buildable_refusal(buildable: Buildable) -> String:
	return research.get_buildable_refusal(buildable)


## See PlayerResearch.get_research_refusal().
func get_research_refusal(tech_id: String) -> String:
	return research.get_research_refusal(tech_id)


## See PlayerResearch.get_research_cost().
func get_research_cost(tech_id: String) -> Dictionary:
	return research.get_research_cost(tech_id)


## See PlayerResearch.research_tech().
func research_tech(tech_id: String) -> String:
	return research.research_tech(tech_id)


## See PlayerResearch.cancel_research().
func cancel_research(tech_id: String) -> bool:
	return research.cancel_research(tech_id)


## See PlayerResearch.finish_research().
func finish_research() -> void:
	research.finish_research()


## See PlayerEconomy.get_building_output().
func get_building_output() -> Dictionary:
	return economy.get_building_output()


## The blueprint for training a unit type, e.g. "Builder", or null.
func get_blueprint(unit_name: String) -> UnitBlueprint:
	for bp in blueprints:
		if bp.unit_name == unit_name:
			return bp
	return null


## One of this colony's units by its id, or null.
func get_unit(unit_id: int) -> Unit:
	for u in units:
		if u.id == unit_id:
			return u
	return null


## Adds a unit to the colony. A new unit gets an id and a name here; a unit
## being restored from a save keeps the ones it already has.
func add_unit(unit: Unit) -> void:
	add_child(unit)
	if unit.id == 0:
		unit.id = map.take_unit_id(id)
	if unit.display_name == "":
		_units_ever_had[unit.unit_name] = _units_ever_had.get(unit.unit_name, 0) + 1
		unit.display_name = "%s %d" % [unit.unit_name, _units_ever_had[unit.unit_name]]
	if unit.room_id == "":
		unit.room_id = get_ready_room(unit)
	units.append(unit)
	unit.setup(self, map)
	unit.state_changed.connect(_on_unit_state_changed)
	unit.mission_completed.connect(_on_unit_mission_completed)
	unit.mission_failed.connect(_on_unit_mission_failed)
	unit.returned_to_hub.connect(_on_unit_returned)
	units_changed.emit()
	redraw_hub()


## Takes a unit killed in combat out of the colony. Whatever it was carrying,
## and anything already paid for its mission, is lost.
func remove_unit(unit: Unit) -> void:
	if not units.has(unit):
		return
	units.erase(unit)
	unit_lost.emit(unit)
	unit.state_changed.disconnect(_on_unit_state_changed)
	unit.mission_completed.disconnect(_on_unit_mission_completed)
	unit.mission_failed.disconnect(_on_unit_mission_failed)
	unit.returned_to_hub.disconnect(_on_unit_returned)
	unit.die()
	if unit.battle_group_id != 0:
		battle_groups.on_member_dropped(unit)  # Its group may break, or go.
	units_changed.emit()
	redraw_hub()


func get_garrison() -> Array[Unit]:
	var result: Array[Unit] = []
	for u in units:
		if u.state == Unit.State.IN_HUB:
			result.append(u)
	return result


## Units at home in Mission Briefing, waiting for orders.
func get_units_needing_orders() -> Array[Unit]:
	var result: Array[Unit] = []
	for u in units:
		if u.needs_orders():
			result.append(u)
	return result


# --- Rooms -----------------------------------------------------------------

## One of the hub's rooms by its id, e.g. MedBayRoom.ID, or null.
func get_room(room_id: String) -> Room:
	for room in rooms:
		if room.id == room_id:
			return room
	return null


## The units in the hub that are in a room (units out on the map aren't in
## any), in the order they joined the colony.
func get_units_in_room(room_id: String) -> Array[Unit]:
	var result: Array[Unit] = []
	for u in units:
		if u.room_id == room_id and u.is_in_hub():
			result.append(u)
	return result


## Where an off-duty `unit` waits: the Break Room, Barracks, Hangar or Garage
## for its type. Null if the hub has none for it (or it isn't built yet).
func get_quarters_for(unit: Unit) -> Room:
	if unit is BattleGroupUnit:
		# A group's star waits in the Barracks (the Garage if there's none).
		for room_id in [BarracksRoom.ID, GarageRoom.ID]:
			var room := get_room(room_id)
			if room and is_room_open(room):
				return room
		return null
	for room in rooms:
		if room is QuartersRoom and room.get_refusal(unit) == "" and is_room_open(room):
			return room
	return null


## Whether the hub has built what `room` needs (see Room.required_building).
func is_room_open(room: Room) -> bool:
	return room.required_building == "" or count_buildings(room.required_building) > 0


## Why `room` is locked (e.g. "build a Barracks to open it"), or "" if it's open.
func get_room_lock_text(room: Room) -> String:
	if is_room_open(room):
		return ""
	return "build a %s to open it" % Building.get_name_for(room.required_building)


## The open room that heals units like `unit`, or null if there's none - or
## if it skips healing (Unit.skips_healing), unless `even_if_skipping`.
func get_healing_room_for(unit: Unit, even_if_skipping := false) -> Room:
	if unit is GuardUnit:
		return null  # Guards heal only in their own base's Guard Room (see Fobs.update_guards()).
	if unit.skips_healing and not even_if_skipping:
		return null
	for room in rooms:
		if room.heals_unit(unit) and is_room_open(room):
			return room
	return null


## Moves `unit` to `index` (0 = first) in its room's healing queue - or, if
## it's inside an FOB, that FOB's. Returns "" if it moved, otherwise why not.
func move_in_healing_queue(unit: Unit, index: int) -> String:
	if unit.player == self and unit.is_inside_fob():
		return fobs.move_in_healing_queue(unit, index)
	if unit.player != self or not unit.is_in_hub():
		return "%s isn't in the hub" % unit.display_name
	return get_room(unit.room_id).move_in_healing_queue(self, unit, index)


## Turns `unit` refits for after a trip out: its own refit_turns, less one
## for each Flight Crew Quarters (never below 1), plus REFIT_TURNS_PER_HP
## for each point of health it has to get back.
func get_refit_turns(unit: Unit) -> int:
	return maxi(1, unit.refit_turns - count_buildings(FlightCrewQuarters.ID)) \
		+ REFIT_TURNS_PER_HP * maxi(0, unit.max_health - unit.health)


## Why the player can't move `unit` into the room `room_id` right now, or ""
## if they can (see move_unit_to_room()).
func get_room_move_refusal(unit: Unit, room_id: String) -> String:
	if unit is GuardUnit:
		return "Guards follow their own standing orders - they can't be moved"
	if unit.is_inside_fob():
		return fobs.get_room_move_refusal(unit, room_id)
	var room := get_room(room_id)
	if room == null:
		return "no such room"
	if unit.player != self:
		return "not one of our units"
	if not unit.is_in_hub():
		return "%s isn't in the hub" % unit.display_name
	if unit.room_id == room_id:
		return "%s is already in the %s" % [unit.display_name, room.display_name]
	if unit.flies and get_quarters_for(unit) and room_id != get_quarters_for(unit).id:
		return "aircraft stay in the Hangar - give them their orders in Air Command"
	if unit.battle_group_id != 0:
		# Its group gives its orders; it can only go to heal, or back to its
		# quarters.
		var quarters := get_quarters_for(unit)
		var healer := get_healing_room_for(unit)
		if not (quarters and room_id == quarters.id) and not (healer and room_id == healer.id):
			return "%s is in %s - its group gives its orders, so it only goes to its quarters or to be healed (take it out in the Battle Groups panel, G)" % [
				unit.display_name, battle_groups.get_group_of(unit).display_name]
	if unit is BattleGroupUnit:
		var quarters := get_quarters_for(unit)
		if room_id != MissionBriefingRoom.ID and not (quarters and room_id == quarters.id):
			return "a battle group's star only goes to Mission Briefing%s" % (" or the %s" % quarters.display_name if quarters else "")
		var group := unit as BattleGroupUnit
		if group.regrouping and room_id == MissionBriefingRoom.ID:
			return "%s is still regrouping (%s)" % [group.display_name, battle_groups.get_waiting_text(group)]
	if unit.mission and not unit.can_cancel_mission():
		return "%s can't be called off its mission right now" % unit.display_name
	var current := get_room(unit.room_id)
	if current:
		var stuck := current.get_leave_refusal(unit)
		if stuck != "":
			return stuck
	if not is_room_open(room):
		return "the %s isn't built yet - %s" % [room.display_name, get_room_lock_text(room)]
	return room.get_refusal(unit)


## The player moves a unit in the hub to another room. A unit with a mission
## it hasn't set out on (in the Airlock, or on QRF duty) has it called off,
## as with cancel_mission(). Moving it to the QRF room puts it on QRF duty
## (gives it the QRF mission). Returns "" if it moved, otherwise why not.
## `wait_turns` (for a unit sent off duty to its quarters): after that many
## turns it goes back to Mission Briefing by itself; 0 keeps it there until
## it's moved.
func move_unit_to_room(unit: Unit, room_id: String, wait_turns := 0) -> String:
	if unit.skips_healing and (room_id == MedBayRoom.ID or room_id == Fobs.WORKSHOP or (get_room(room_id) and get_room(room_id).heals_unit(unit))):
		unit.skips_healing = false  # Dragged back in: heals again.
	if unit.is_inside_fob():
		return fobs.move_unit_to_room(unit, room_id)
	var reason := get_room_move_refusal(unit, room_id)
	if reason != "":
		return reason
	if unit.mission:
		var called_off := unit.mission.get_description()
		cancel_mission(unit)
		unit_event.emit("%s's mission was called off (%s)" % [unit.display_name, called_off])
	if room_id == QrfRoom.ID:
		return "" if assign_mission(unit, QrfMission.new(QrfMission.DRAG_TURNS)) else "%s can't join the QRF right now" % unit.display_name
	unit.set_room(room_id)
	if wait_turns > 0 and get_room(room_id) is QuartersRoom:
		unit.wait_turns_left = wait_turns
		unit_event.emit("%s is off duty in the %s for %d turn(s)" % [unit.display_name, get_room(room_id).display_name, wait_turns])
		return ""
	unit_event.emit("%s moved to the %s" % [unit.display_name, get_room(room_id).display_name])
	return ""


## The room a unit coming home goes to: the room that heals it (the Med Bay
## or the Garage) if it's hurt and the hub has one, otherwise where it waits
## for orders (get_ready_room()).
func _room_for_returning(unit: Unit) -> String:
	if unit.base != null and unit.hex == unit.base:
		return fobs.room_for_arriving(unit)  # At its FOB.
	if unit.is_injured():
		var healer := get_healing_room_for(unit)
		if healer:
			return healer.id
	return get_ready_room(unit)


## Where `unit` waits for its next orders at home: Mission Briefing - or, for
## a unit in a battle group (whose group gives its orders), its quarters
## (the Barracks or Garage). A group's star goes to Mission Briefing (while
## its group regroups it waits in its quarters - see BattleGroups). Aircraft wait in the
## Hangar, where Air Command gives their orders. Guards: their Guard Room
## (they look after themselves - see Fobs.settle_guard()).
func get_ready_room(unit: Unit) -> String:
	if unit is GuardUnit:
		return Fobs.GUARD_ROOM
	if unit.flies and get_quarters_for(unit):
		return get_quarters_for(unit).id  # Aircraft wait in the Hangar (Air Command).
	if unit.battle_group_id != 0:
		var quarters := get_quarters_for(unit)
		if quarters:
			return quarters.id
	return MissionBriefingRoom.ID


func get_field_units() -> Array[Unit]:
	var result: Array[Unit] = []
	for u in units:
		if u.state != Unit.State.IN_HUB:
			result.append(u)
	return result


## Gives `mission` to a garrisoned unit. Its cost leaves the stockpile at
## once and goes with the unit (Unit.materials), so no other order can spend
## the same resources. The unit departs when the turn ends. A mission that
## can wait for payment (Mission.can_wait_for_payment() - a one-off build)
## is given even if we can't afford it yet: the unit waits in the Airlock,
## and pays and sets out once we can (see pay_waiting_orders()).
func assign_mission(unit: Unit, mission: Mission) -> bool:
	if unit.player != self or not unit.can_accept_mission(mission):
		return false
	var cost := mission.get_cost()
	var wait := false
	if not can_afford(cost):
		if not mission.can_wait_for_payment():
			return false
		wait = true
	unit.assign_mission(mission)
	unit.set_room(mission.get_departure_room_id())
	if wait:
		mission.awaiting_payment = true
		mission.payment_ticket = _next_payment_ticket()
	else:
		change_resources(cost, -1)
		unit.add_materials(cost)
	mission.on_assigned()  # Line builds take their first job's materials.
	if wait:
		unit_event.emit("%s ordered: %s - waiting for %s to set out" % [unit.display_name, mission.get_description(),
			Cost.format(Cost.shortfall(cost, inventory))])
	else:
		unit_event.emit("%s ordered: %s" % [unit.display_name, mission.get_description()])
	return true


## One more than the highest ticket of the orders waiting to be paid for.
func _next_payment_ticket() -> int:
	var ticket := 0
	for u in units:
		if u.mission and u.mission.awaiting_payment:
			ticket = maxi(ticket, u.mission.payment_ticket)
	return ticket + 1


## Orders waiting to be paid for (see assign_mission()), first given first:
## their units, waiting in the Airlock.
func get_waiting_for_payment() -> Array[Unit]:
	var result: Array[Unit] = []
	for u in units:
		if u.state == Unit.State.DEPLOYING and u.mission and u.mission.awaiting_payment:
			result.append(u)
	result.sort_custom(func(a: Unit, b: Unit) -> bool:
		return a.mission.payment_ticket < b.mission.payment_ticket)
	return result


## Start of the Set out step: pays for orders waiting to be paid for, first
## given first, while we can. The first we can't afford holds up the rest,
## so the earliest order is never overtaken. Paid ones set out this turn.
func pay_waiting_orders() -> void:
	for u in get_waiting_for_payment():
		var cost := u.mission.get_cost()
		if not can_afford(cost):
			return
		change_resources(cost, -1)
		u.add_materials(cost)
		u.mission.awaiting_payment = false
		unit_event.emit("%s has its %s and sets out: %s" % [u.display_name, Cost.format(cost), u.mission.get_description()])


## What a unit waiting to be paid for is doing, e.g. "Waiting for 3
## Titanium to set out (1st in line) - Build an FOB at (3, 4)".
func get_payment_wait_text(unit: Unit) -> String:
	var line := get_waiting_for_payment()
	var place := line.find(unit)
	var need := Cost.shortfall(unit.mission.get_cost(), inventory)
	var what := "the orders before it" if need.is_empty() else Cost.format(need)
	return "Waiting for %s to set out (%s in line) - %s" % [what, Words.ordinal(place + 1), unit.mission.get_description()]


## Withdraws an order from a unit that hasn't left yet (or is back at the hub
## waiting), putting the materials it was given back in the stockpile.
## Calling off a battle group's star calls off its units' orders too.
func cancel_mission(unit: Unit) -> bool:
	if unit.player != self:
		return false
	if not unit.cancel_mission():
		return false
	change_resources(unit.take_materials(), 1)
	unit.set_room(_room_for_returning(unit))
	if unit is BattleGroupUnit:
		battle_groups.cancel(unit as BattleGroupUnit)
		battle_groups.update_group(unit as BattleGroupUnit)
	return true


## Why hurt `unit` (inside its FOB or depot) can't be sent to the hub to
## heal now (see HealAtHubMission), or "". For a battle group's star: why
## none of its units inside can.
func get_heal_at_hub_refusal(unit: Unit) -> String:
	if unit.player != self:
		return "not one of our units"
	if unit is BattleGroupUnit:
		var reason := "none of its units here is hurt"
		for u in _heal_at_hub_members(unit as BattleGroupUnit):
			reason = get_heal_at_hub_refusal(u)
			if reason == "":
				return ""
		return reason
	if not unit.can_take(HealAtHubMission.kind_name()):
		return "%s can't go to be healed" % unit.display_name
	if unit.mission is HealAtHubMission:
		return "%s is already going" % unit.display_name
	if unit.mission and not unit.can_cancel_mission():
		return "%s can't be called off its mission right now" % unit.display_name
	return HealAtHubMission.new().get_invalid_reason(unit)


## Why `unit` can't Skip healing now (see skip_healing()), or "".
func get_skip_healing_refusal(unit: Unit) -> String:
	if unit.player != self:
		return "not one of our units"
	if not unit.is_injured():
		return "%s isn't hurt" % unit.display_name
	if unit.state != Unit.State.IN_HUB or unit.mission != null:
		return "%s isn't waiting to be healed" % unit.display_name
	if unit.is_inside_fob():
		return "" if unit.room_id == Fobs.treatment_room(unit) else "%s isn't in the %s" % [unit.display_name, Fobs.get_room_name(Fobs.treatment_room(unit))]
	var room := get_room(unit.room_id)
	if room == null or not unit in room.get_healing_queue(self):
		return "%s isn't being healed" % unit.display_name
	return ""


## Skip healing: takes hurt `unit` out of the Med Bay (or Garage, or an
## FOB's Med Bay) and on to whatever it does once healed - Mission
## Briefing, its battle group, a duty it left to heal, or back to its
## base. Nothing sends it to be healed again until it next goes out (see
## Unit.skips_healing). Returns "" or why not.
func skip_healing(unit: Unit) -> String:
	var refusal := get_skip_healing_refusal(unit)
	if refusal != "":
		return refusal
	unit.skips_healing = true
	unit.set_room(get_ready_room(unit))
	var room := get_room(unit.room_id)
	unit_event.emit("%s skipped healing (HP %d/%d)%s" % [unit.display_name, unit.health, unit.max_health,
		" and is in %s" % room.display_name if room and not unit.is_inside_fob() else ""])
	return ""

## Sends hurt `unit` from its FOB or depot to the hub to be healed (or
## repaired), on a Heal at hub mission; it walks back once healed. Calls off
## anything it hadn't set out on (QRF standby). Given a battle group's star,
## sends every hurt unit of the group that's inside an FOB or depot (the
## rest of the group stays). Returns "" or why not.
func send_to_heal_at_hub(unit: Unit) -> String:
	if unit is BattleGroupUnit:
		var sent := 0
		var reason := "none of its units here is hurt"
		for u in _heal_at_hub_members(unit as BattleGroupUnit):
			var r := send_to_heal_at_hub(u)
			if r == "":
				sent += 1
			else:
				reason = r
		return "" if sent > 0 else reason
	var refusal := get_heal_at_hub_refusal(unit)
	if refusal != "":
		return refusal
	if unit.mission:
		cancel_mission(unit)  # Off QRF standby.
	unit.set_room(MissionBriefingRoom.ID)
	return "" if assign_mission(unit, HealAtHubMission.new()) else "%s can't go to the hub right now" % unit.display_name


## The units of `group` that are hurt and inside an FOB or depot.
func _heal_at_hub_members(group: BattleGroupUnit) -> Array[Unit]:
	return battle_groups.get_members(group).filter(func(u: Unit) -> bool:
		return u.is_inside_fob() and u.is_injured())


## See PlayerEconomy.give_materials().
func give_materials(unit: Unit, cost: Dictionary) -> bool:
	return economy.give_materials(unit, cost)


## See PlayerEconomy.take_back_materials().
func take_back_materials(unit: Unit) -> Dictionary:
	return economy.take_back_materials(unit)


## See PlayerEconomy.add_resource().
func add_resource(type: ResourceDeposit.Type, amount: int) -> void:
	economy.add_resource(type, amount)


## See PlayerEconomy.get_resource().
func get_resource(type: ResourceDeposit.Type) -> int:
	return economy.get_resource(type)


## See PlayerEconomy.get_gold_cap().
func get_gold_cap() -> int:
	return economy.get_gold_cap()


## See PlayerEconomy.pay().
func pay(cost: Dictionary) -> bool:
	return economy.pay(cost)


## See PlayerEconomy.can_afford().
func can_afford(cost: Dictionary) -> bool:
	return economy.can_afford(cost)


## See PlayerEconomy.change_resources().
func change_resources(cost: Dictionary, direction: int) -> void:
	economy.change_resources(cost, direction)


# --- Training --------------------------------------------------------------

## See PlayerTraining.get_training_cost().
func get_training_cost(blueprint: UnitBlueprint) -> Dictionary:
	return training.get_training_cost(blueprint)


## See PlayerTraining.is_military().
static func is_military(blueprint: UnitBlueprint) -> bool:
	return PlayerTraining.is_military(blueprint)


## See PlayerResearch.has_unit_tech().
func has_unit_tech(blueprint: UnitBlueprint) -> bool:
	return research.has_unit_tech(blueprint)


## See PlayerTraining.has_training_building().
func has_training_building(blueprint: UnitBlueprint) -> bool:
	return training.has_training_building(blueprint)


## See PlayerTraining.get_missing_training_building().
func get_missing_training_building(blueprint: UnitBlueprint) -> String:
	return training.get_missing_training_building(blueprint)


## See PlayerTraining.get_training_refusal().
func get_training_refusal(blueprint: UnitBlueprint) -> String:
	return training.get_training_refusal(blueprint)


## See PlayerTraining.queue_training().
func queue_training(blueprint: UnitBlueprint) -> bool:
	return training.queue_training(blueprint)


## See PlayerTraining.cancel_training().
func cancel_training(index: int) -> bool:
	return training.cancel_training(index)


## See PlayerTraining.process_training().
func process_training() -> void:
	training.process_training()


# --- Supply network --------------------------------------------------------

## Puts the hub on the map. The player must already be in the tree.
func place(p_map: HexMap, p_hex: Vector2i) -> void:
	map = p_map
	hex = p_hex
	global_position = map.hex_to_world(hex)
	map.register_player(self)
	redraw_hub()
	if not map.tile_changed.is_connected(_on_tile_changed):
		map.tile_changed.connect(_on_tile_changed)
	update_network()


func _on_tile_changed(_h: Vector2i) -> void:
	update_network()
	# An FOB gone or cut off from the hub: units based there are based at
	# the hub again, and any inside it are out on its tile straight away.
	fobs.check_bases()


## See SupplyNetwork.update_network().
func update_network() -> void:
	network.update_network()


## See SupplyNetwork.get_network_parent().
func get_network_parent(h: Vector2i) -> Vector2i:
	return network.get_network_parent(h)


## See SupplyNetwork.is_supply_connected().
func is_supply_connected(h: Vector2i) -> bool:
	return network.is_supply_connected(h)


## See SupplyNetwork.get_build_distance().
func get_build_distance(h: Vector2i) -> int:
	return network.get_build_distance(h)


## See SupplyNetwork.count_linked_command_points().
func count_linked_command_points() -> int:
	return network.count_linked_command_points()


## Initiative this turn: +1 for every linked command point, plus the
## Initiative techs. Not stored - like biomass production, it's worked out
## from what we have right now. In a battle the colony with the most fires
## first (ties at random - see Combat).
func get_initiative() -> int:
	var initiative := count_linked_command_points()
	for tech in get_researched_techs():
		initiative += tech.initiative_bonus
	return initiative


## Keeps the map showing the hub's health as it is now, whatever happens to
## it, until show_hub_health() - so a blast shows once its replay has played.
func hold_hub_health() -> void:
	if _shown_hub_health < 0:
		_shown_hub_health = hub_health


## Shows the hub's real health again (see hold_hub_health()).
func show_hub_health() -> void:
	if _shown_hub_health >= 0:
		_shown_hub_health = -1
		redraw_hub()


## The hub health the map shows (see hold_hub_health()).
func get_shown_hub_health() -> int:
	return _shown_hub_health if _shown_hub_health >= 0 else hub_health


## See SupplyNetwork.holds_winning_command_points().
func holds_winning_command_points() -> bool:
	return network.holds_winning_command_points()


## Whether `other` is on our team (we count as our own ally).
func is_ally(other: Player) -> bool:
	return other != null and other.team == team


## Whether `other` is a colony we fight: not on our team.
func is_enemy(other: Player) -> bool:
	return other != null and other.team != team


## See SupplyNetwork.get_producing_extractors().
func get_producing_extractors() -> Array[Vector2i]:
	return network.get_producing_extractors()


## See PlayerEconomy.get_biomass_production().
func get_biomass_production() -> float:
	return economy.get_biomass_production()


## See PlayerEconomy.get_upkeep().
func get_upkeep() -> int:
	return economy.get_upkeep()


## See PlayerEconomy.get_net_income().
func get_net_income() -> Dictionary:
	return economy.get_net_income()


## See PlayerEconomy.get_income().
func get_income() -> Dictionary:
	return economy.get_income()


## See PlayerEconomy.get_research_electrum().
func get_research_electrum() -> float:
	return economy.get_research_electrum()


## See PlayerEconomy.process_research().
func process_research() -> void:
	economy.process_research()


## See PlayerEconomy.process_extractors().
func process_extractors() -> void:
	economy.process_extractors()


# --- Turn steps (run by TurnManager, in this order) ------------------------

## "Set out" step: deployed units leave, units out in the world get ready.
func start_units_turn() -> void:
	pay_waiting_orders()  # Orders that were waiting to be paid for set out if they can.
	# Units following others (Battle Group units, escorts) go after them, so
	# they see this turn's plans (see Mission.get_set_out_order()).
	var by_order := {}  # set-out order -> units
	for unit in units.duplicate():
		if unit.state == Unit.State.IN_HUB:
			continue
		var order: int = unit.mission.get_set_out_order() if unit.mission else 0
		if not by_order.has(order):
			by_order[order] = []
		by_order[order].append(unit)
	var orders := by_order.keys()
	orders.sort()
	for order: int in orders:
		for unit: Unit in by_order[order]:
			unit.start_turn()


## "Work" step: units at their work sites build, harvest or demolish.
func units_work() -> void:
	for unit in units.duplicate():
		unit.do_work()


## "Production" step: extractors deliver and the hub's buildings make
## resources (e.g. a Greenhouse grows biomass).
func produce() -> void:
	process_extractors()
	process_research()
	for building in buildings:
		building.produce(self)


## "Hub" step: buildings ordered this turn are finished, training progresses
## and the rooms work on their units (the Med Bay and Garage heal, the
## Hangar refits). (After movement, so a freshly trained unit just waits in
## the hub. After production, so a new Greenhouse first grows next turn.)
func run_hub() -> void:
	finish_research()
	_finish_buildings()
	process_training()
	for room in rooms:
		room.process_turn(self)
	fobs.heal_all()
	fobs.update_guards()
	check_regroup()
	battle_groups.update()
	repeat_orders()
	settle()  # Whatever the orders just handed out led to.


## Settling: after anything changes our units - an order (see
## Orders.submit()) or the Hub step - the rules that follow from it are run
## straight away, rather than waiting for the next Hub step, until nothing
## more changes:
##   - the army's regroup ends once everyone is home and healed
##     (check_regroup());
##   - battle groups sort themselves out (BattleGroups.update()): hurt
##     units off to heal, units joining their group's QRF or mission, its
##     regroup, and its star to Mission Briefing once everyone's ready;
##   - units at home somewhere other than their base set off for it
##     (UnitDuties.return_to_bases()).
## None of these gives a unit waiting in Mission Briefing an order (the only
## one they move is a unit whose base has just changed, walking there - e.g.
## one taken out of a battle group inside an FOB). The rules that do (repeat
## orders, duties taken up again, Builder jobs, Guards - see
## repeat_orders()) run only in the Hub step, so they never take a unit the
## player is about to give orders to.
func settle() -> void:
	for i in SETTLE_ROUNDS:
		var before := _settle_signature()
		check_regroup()
		battle_groups.update()
		duties.return_to_bases()
		if _settle_signature() == before:
			return


## What settle() can change, to tell when it's done.
func _settle_signature() -> int:
	var parts := [regroup_active]
	for u in units:
		parts.append([u.id, u.state, u.room_id, u.mission.get_kind() if u.mission else "", u.base,
			u.battle_group_id, (u as BattleGroupUnit).regrouping if u is BattleGroupUnit else false])
	return hash(parts)


## Whether hurt `unit` still has healing to do: it's hurt, and its FOB or
## the hub would heal it (not if it skipped healing, or there's nowhere to
## heal it). The one test of "healed enough to go" for regroups, battle
## groups and the rest.
func needs_healing(unit: Unit) -> bool:
	return unit.is_injured() and (fobs.heals(unit) or get_healing_room_for(unit) != null)


## See UnitDuties.start_builder_group().
func start_builder_group(kind: String, target: Vector2i, more: int) -> void:
	duties.start_builder_group(kind, target, more)


## See UnitDuties.recall_unit().
func recall_unit(u: Unit) -> String:
	return duties.recall_unit(u)


## See UnitDuties.recall_all().
func recall_all() -> int:
	return duties.recall_all()


# --- Regroup ----------------------------------------------------------------

## See UnitDuties.start_regroup().
func start_regroup() -> String:
	return duties.start_regroup()


## See UnitDuties.start_regroup_refusal().
func start_regroup_refusal() -> String:
	return duties.start_regroup_refusal()


## See UnitDuties.get_regroup_units().
func get_regroup_units(group: BattleGroupUnit = null) -> Array[Unit]:
	return duties.get_regroup_units(group)


## See UnitDuties.is_regrouping().
func is_regrouping(group: BattleGroupUnit = null) -> bool:
	return duties.is_regrouping(group)


## See UnitDuties.is_regrouped().
func is_regrouped(unit: Unit) -> bool:
	return duties.is_regrouped(unit)


## See UnitDuties.get_regroup_progress().
func get_regroup_progress(group: BattleGroupUnit = null) -> Array:
	return duties.get_regroup_progress(group)


## See UnitDuties.check_regroup().
func check_regroup() -> void:
	duties.check_regroup()


## See UnitDuties.finish_regroup().
func finish_regroup(group: BattleGroupUnit = null) -> int:
	return duties.finish_regroup(group)


## See UnitDuties.repeat_orders().
func repeat_orders() -> void:
	duties.repeat_orders()


## Out of the game (see TurnManager): its hub stormed. Losing every unit
## isn't the end: a Miner costs nothing to train, so it can always start
## again.
func is_wiped_out() -> bool:
	return hub_taken


# --- Hub health --------------------------------------------------------------

## See Hub.damage().
func damage_hub(attacker: Player, floor_health := 0) -> void:
	if attacker and attacker != self and hub_health > floor_health:
		attacker.structure_damage += 1
	hub.damage(attacker, floor_health)


## See Hub.get_repair_refusal().
func get_hub_repair_refusal() -> String:
	return hub.get_repair_refusal()


## See Hub.repair().
func repair_hub() -> String:
	return hub.repair()


## End of turn: structures may have changed, so refresh
## the supply network and redraw.
func finish_turn() -> void:
	hub.new_turn()
	update_network()
	redraw_hub()


# --- Saving ----------------------------------------------------------------

## Everything about this colony, as plain data (see SaveGame).
func to_dict() -> Dictionary:
	var training := []
	for order in training_queue:
		training.append([order.blueprint.unit_name, order.turns_left, SaveGame.resources_to_data(order.paid)])
	var unit_data := []
	for u in units:
		unit_data.append(u.to_dict())
	var progress := []
	for h in _extractor_progress:
		progress.append([h.x, h.y, _extractor_progress[h]])
	var healing := {}
	for room in rooms:
		if not room.healing_order.is_empty():
			healing[room.id] = room.healing_order.duplicate()
	var data := {
		"extractor_progress": progress,
		"research_progress": _research_progress,
		"id": id,
		"is_ai": is_ai,
		"team": team,
		"colour": colour,
		"buildings": buildings.map(func(b: Building) -> String: return b.id),
		"building_queue": building_queue.duplicate(),
		"researched": researched.duplicate(),
		"research_queue": research_queue.duplicate(),
		"builder_group_order": builder_group_order.duplicate(),
		"healing_order": healing,
		"hex": SaveGame.hex_to_data(hex),
		"collapsed": collapsed,
		"hub_taken": hub_taken,
		"military_trained": military_trained,
		"buildings_built": buildings_built,
		"fobs_built": fobs_built,
		"depots_built": depots_built,
		"damage_dealt": damage_dealt,
		"structure_damage": structure_damage,
		"ai_version": ai_version,
		"regroup_active": regroup_active,
		"inventory": SaveGame.resources_to_data(inventory),
		"units_named": _units_ever_had.duplicate(),
		"training": training,
		"units": unit_data,
	}
	data.merge(fobs.to_dict())
	data.merge(hub.to_dict())
	return data


## Restores what to_dict() saved. The hub must already be placed.
func load_dict(data: Dictionary) -> void:
	team = int(data["team"])
	inventory = SaveGame.resources_from_data(data["inventory"])
	_research_progress = int(data["research_progress"])
	_extractor_progress = {}
	for entry in data["extractor_progress"]:
		_extractor_progress[Vector2i(int(entry[0]), int(entry[1]))] = int(entry[2])
	for entry in data["training"]:
		var bp := get_blueprint(entry[0])
		var paid := SaveGame.resources_from_data(entry[2])
		var order := TrainingOrder.new(bp, paid)
		order.turns_left = int(entry[1])
		training_queue.append(order)
	for unit_data: Dictionary in data["units"]:
		# Battle Group units and Guards are never trained, so have no blueprint.
		var unit: Unit
		match unit_data["type"]:
			BattleGroupUnit.NAME:
				unit = BattleGroupUnit.new()
			GuardUnit.NAME:
				unit = GuardUnit.new()
			_:
				unit = get_blueprint(unit_data["type"]).create_unit()
		unit.id = int(unit_data["id"])
		unit.display_name = unit_data["name"]
		add_unit(unit)
		unit.load_dict(unit_data)
	# After adding units (which would otherwise count towards the names).
	_units_ever_had = {}
	for unit_name in data["units_named"]:
		_units_ever_had[unit_name] = int(data["units_named"][unit_name])
	buildings.clear()
	for building_id in data["buildings"]:
		var building := Building.create(str(building_id))
		if building:
			buildings.append(building)
	building_queue.clear()
	researched.clear()
	for tech_id in data["researched"]:
		researched.append(str(tech_id))
	research_queue.clear()
	for tech_id in data["research_queue"]:
		research_queue.append(str(tech_id))
	builder_group_order = data["builder_group_order"]
	for building_id in data["building_queue"]:
		building_queue.append(str(building_id))
	for room in rooms:
		room.healing_order.clear()
		for unit_id in data["healing_order"].get(room.id, []):
			room.healing_order.append(int(unit_id))
	military_trained = int(data["military_trained"])
	buildings_built = int(data["buildings_built"])
	fobs_built = int(data["fobs_built"])
	depots_built = int(data["depots_built"])
	damage_dealt = int(data["damage_dealt"])
	structure_damage = int(data["structure_damage"])
	ai_version = str(data["ai_version"])
	regroup_active = bool(data["regroup_active"])
	hub_taken = bool(data["hub_taken"])
	fobs.load_dict(data)
	hub.load_dict(data)
	buildings_changed.emit()
	if data["collapsed"]:
		collapse()


## Eliminated (its hub stormed): the hub stops working and every unit goes.
## The colony that knocked it out (last_attacker) takes over everything it
## had left - belts, extractors, FOBs, depots and the rest - as its own.
## With nobody to take them (no attacker known), the Guards inside its FOBs
## and depots stay on Guard there, so those still have to be besieged (see
## SiegeMission), and the rest is left to nobody (no longer anyone's
## territory). The TurnManager stops running its turns separately.
func collapse() -> void:
	collapsed = true
	var heir := last_attacker
	if heir == self or heir == null or heir.collapsed:
		heir = null
	if heir != null:
		for unit in units.duplicate():
			remove_unit(unit)
		for h: Vector2i in map.tiles:
			var tile: HexTile = map.tiles[h]
			if tile.structure != Structure.Type.NONE and tile.structure_owner == id:
				map.set_structure(h, tile.structure, heir.id)
		heir.buildings_changed.emit()
	var bases := fobs.get_bases()
	for unit in units.duplicate():
		if unit is GuardUnit and unit.base != null and unit.base in bases and unit.is_inside_fob():
			if unit.mission and not unit.mission is GuardMission:
				cancel_mission(unit)
			fobs.put_on_guard(unit)
			continue
		remove_unit(unit)
	for h: Vector2i in map.tiles:
		var tile: HexTile = map.tiles[h]
		if tile.structure != Structure.Type.NONE and tile.structure_owner == id and not Fobs.is_base_type(tile.structure):
			map.set_structure(h, tile.structure, Faction.NONE, id)
	visible = not hub_taken  # A stormed hub is somebody's FOB now.
	training_queue.clear()
	training_changed.emit()
	modulate = Color(0.55, 0.5, 0.5, 0.7)  # Faded out, as a ruin.


func get_info_text() -> String:
	if collapsed:
		return "%s (%s) - collapsed, abandoned" % [HUB_NAME, get_display_name()]
	var text := "%s (%s) - %d/%d units home" % [
		HUB_NAME, get_display_name(), get_garrison().size(), units.size()]
	text += "\nHub health: %d/%d" % [hub_health, HUB_MAX_HEALTH]
	if hub_health < HUB_MAX_HEALTH and id == Faction.local_faction:
		text += " - repair it in Central Hub (%s per health, once a turn)" % Cost.format(HUB_REPAIR_COST)
	if id != Faction.local_faction:
		# Scouting report on a rival's stockpile.
		text += "\nStockpile: %s" % (Cost.format(inventory) if not inventory.is_empty() else "empty")
		var income := get_income()
		if not income.is_empty():
			text += "\nExtractors deliver %s per turn" % Cost.format(income)
		text += "\nBiomass: %s per turn" % ResourceDeposit.format_change(get_net_income()[ResourceDeposit.Type.BIOMASS])
	return text


func _on_unit_state_changed(_unit: Unit) -> void:
	redraw_hub()
	units_changed.emit()


func _on_unit_mission_completed(unit: Unit, mission: Mission) -> void:
	unit_event.emit("%s %s" % [unit.display_name, mission.get_completion_text()])


## (Unused materials come back when the unit gets home - see _on_unit_returned.)
func _on_unit_mission_failed(unit: Unit, _mission: Mission, reason: String) -> void:
	var carrying := "" if unit.materials.is_empty() \
		else " (bringing back %s)" % Cost.format(unit.materials)
	unit_event.emit("%s failed: %s%s" % [unit.display_name, reason, carrying])


## Home: unloads what it harvested, puts back any materials its job didn't
## use, and goes to Mission Briefing (or the Med Bay / Garage if it's hurt).
## Back at its FOB instead (see Unit.base), it waits there for orders (in
## Mission Briefing, or its quarters if it's in a battle group).
func _on_unit_returned(unit: Unit) -> void:
	var quarters := get_quarters_for(unit)
	var at_fob := unit.hex != hex
	if at_fob:
		unit.set_room(fobs.room_for_arriving(unit))
	elif unit.refit_turns > 0 and quarters:
		# Refits in its quarters (repaired at the end), e.g. an aircraft in the Hangar.
		unit.refit_turns_left = get_refit_turns(unit)
		unit.set_room(quarters.id)
		unit_event.emit("%s is back and refitting in the %s (%d turns)" % [unit.display_name, quarters.display_name, unit.refit_turns_left])
	else:
		unit.set_room(_room_for_returning(unit))
		if unit.room_id != MissionBriefingRoom.ID:
			unit_event.emit("%s came home injured and went to the %s" % [unit.display_name, get_room(unit.room_id).display_name])
		elif unit.is_injured():
			unit_event.emit("%s came home injured, but the hub has nowhere to treat it" % unit.display_name)
	var parts: PackedStringArray = []
	if unit.has_cargo():
		parts.append("delivered %s" % unit.get_cargo_text())
		var cargo := unit.take_cargo()
		for type in cargo:
			add_resource(type, cargo[type])
	var returned := take_back_materials(unit)
	if not returned.is_empty():
		parts.append("put back %s unused" % Cost.format(returned))
	var where := fobs.place_name(unit.hex)
	if parts.is_empty():
		unit_event.emit("%s returned to %s" % [unit.display_name, where])
	else:
		unit_event.emit("%s returned to %s and %s" % [unit.display_name, where, " and ".join(parts)])
	if unit.then_duty != "" and not unit is BattleGroupUnit:
		Postings.take_up_duty(self, unit)  # Posted here for QRF.
	if unit is GuardUnit:
		fobs.settle_guard(unit)  # Back on duty, or to the Guard Room to heal.

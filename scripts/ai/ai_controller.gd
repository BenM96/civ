class_name AiController
extends RefCounted
## Plays a computer-controlled colony. It plays by the same rules as the
## players: it only gives orders (through Orders) to units waiting in its hub,
## pays the same costs, researches the same techs, and its units walk out and
## back on their own.
##
## Its economy goes through phases, each ending at a milestone. The phase is
## worked out afresh every turn from what the colony has right now, so losing
## an extractor or a unit (e.g. to an enemy) drops it back to an earlier phase.
##   0. Workforce - while it can train a Miner (if it has none) or another
##      Builder (under the Builder limit, and it can feed one), that comes
##      first: it gets resources first and the Miner fetches what it costs.
##      The Builders it has carry on with the extractor phase meanwhile.
##   1. Core      - a Titanium and a Sediment extractor online.
##   2. Gold      - a Gold extractor online.
##   3. Near      - an extractor on every deposit within NEAR_EXTRACTOR_RADIUS
##                  of the hub or a linked Supply Depot (where foundations
##                  and belts cost 1 - see Player.get_build_distance()).
##   4. Electrum  - an Electrum extractor online. An Electrum line is only
##                  started once the stockpile covers all of it (unless a
##                  Supply Depot goes up first); until then the Miner
##                  fetches Electrum by hand.
##   5. Expansion - an extractor on any deposit.
## Phases 1-5 are passed once their milestone is met, or if there's nowhere
## left to build for them. In each, every Builder works on one project at a
## time: the cheapest objective for the phase by what its line would cost
## (see AiSites) - a deposit, or a control point once the Command Points tech
## is in - or first a Supply Depot on the way if that makes it cheaper.
## Before that come, most urgent first: food when short of it, relinking our
## cut-off structures, linking ones we captured, and FOBs where extractors
## are out of QRF range (see AiEconomy). The project gets resources before
## anything else but the workforce, and the Miner fetches whatever it's
## still short of - until a Titanium and a Sediment extractor are online,
## when it only fetches Electrum, and Labwork, when it only does Research
## (Gold aside, while there's no Gold extractor - see AiHarvest).
## If a rival has an extractor or belt on a deposit cheaper to reach than
## the project, Infantry go to capture it (see plan_capture()).
## Biomass extractors are only built while biomass production is below
## BIOMASS_TARGET - and while it's below zero, a Biomass extractor is the
## project whatever the phase. Gold extractors are only built while the Gold
## stockpile isn't full (Player.get_gold_cap(), the most a new unit costs);
## when it is, phase 2 is passed.
##
## Alongside the economy it trains an army while there's biomass to feed it
## (see _next_army_unit()) and researches what it can afford: first the
## techs on the way to a Barracks and a Med Bay (the Miner fetching their
## Electrum once a Titanium and a Sediment extractor are online), then the cheapest on offer. In phases 1-4 these get what the project leaves over; in phase 5
## they come before the project. Hub buildings come before all of it: every
## one it's allowed is ordered as soon as it's unlocked and affordable, and
## until then it saves up and the Miner fetches the rest.
## An aim that can't afford something yet holds back what there is towards
## it (see _save_for()), so lower aims can't spend it.
## A damaged hub is repaired (once a turn) before anything else, even
## buildings.
##
## Military (see AiMilitary):
##   1. Raids - once our land units at home (idle or on QRF, not Guards)
##      outnumber the nearest rival's units on QRF, they all go: with twice
##      the defenders at one of its bases, they besiege that base (hub, FOB
##      or Supply Depot - see SiegeMission); otherwise its nearest other
##      structure - captured if it's near our belts, else demolished.
##      Our own besieged bases sally out only when those inside have more
##      HP between them than the besiegers, and otherwise sit tight (see
##      AiMilitary.plan_sallies()).
##   2. QRF - only at a base with enemies within THREAT_RANGE: one more unit
##      than there are enemies. It stands down when they've gone.
##   3. Escorts - Builders going to repair or link a line take one if free.
##   4. Air - only at targets in sight (the fog of war - see seen): half
##      the aircraft that can intercept stand by on Intercept;
##      Bombers carpet bomb the nearest rival's structures (or its hub); the
##      rest fly sorties at enemies on its structures, then those nearest
##      its hub.
## A ground unit whose way to its mission passes one of our other bases (an
## FOB linked to the hub, or the hub) rebases there first (see send()).

enum Phase { WORKFORCE, CORE, GOLD, NEAR, ELECTRUM, EXPANSION }

## The Miner only travels this far (hex distance) to harvest - except Electrum,
## whose deposits all lie more than 10 tiles out.
const MAX_HARVEST_DISTANCE := 12

const ELECTRUM_HARVEST_DISTANCE := 22

## Phase 3 builds on every deposit this close to the hub or a linked Supply
## Depot (where foundations cost 1 Sediment) before going for Electrum.
const NEAR_EXTRACTOR_RADIUS := 5

## Biomass extractors are only built while biomass production is below this.
const BIOMASS_TARGET := 3.0

## Army mix: this many Infantry per armour unit, and this many land units
## per aircraft.
const INFANTRY_PER_ARMOUR := 2

const LAND_PER_AIRCRAFT := 3

## A base is under threat while enemy ground units are this close to it
## (QRF range plus a few tiles, so the QRF is ready when they arrive).
const THREAT_RANGE := 8

## An FOB is only built where it would cover at least this many of our
## extractors, deposits, command points and depots (see AiSites).
const FOB_MIN_COVER := 3

var player: Player

var map: HexMap

## Where the AI sends its orders - the same place the human players' go, so
## it plays by exactly the same rules.
var orders: Orders


var _rng := RandomNumberGenerator.new()
## The parts that do the planning (see each class).
var budget: AiBudget
var economy: AiEconomy
var harvest: AiHarvest
var military: AiMilitary
var sites: AiSites
## What we can see this turn (Visibility.compute(): hex -> true). The AI
## otherwise sees the whole map, but its aircraft only go for targets in
## sight.
var seen: Dictionary = {}


func _init(p_player: Player, p_map: HexMap, p_orders: Orders) -> void:
	budget = AiBudget.new(self)
	economy = AiEconomy.new(self)
	harvest = AiHarvest.new(self)
	military = AiMilitary.new(self)
	sites = AiSites.new(self)
	player = p_player
	map = p_map
	orders = p_orders


## Sends an order for our colony. Returns true if it was carried out.
func _order(order: Dictionary) -> bool:
	return orders.submit(player.id, order) == ""


## Gives `u` a `kind` mission to `target` - unless its way there passes
## another of our bases (an FOB linked to the hub, or the hub for a unit
## based at an FOB): then it rebases to the last such base on the way first,
## and sets out from there next time. Returns true if either order went
## through.
func send(u: Unit, kind: String, target: Vector2i) -> bool:
	var base: Variant = _base_on_the_way(u, target)
	if base != null:
		return _order(Orders.mission(u, RebaseMission.kind_name(), base))
	return _order(Orders.mission(u, kind, target))


## The last of our bases (other than `u`'s own) on its way to `target`, or
## null.
func _base_on_the_way(u: Unit, target: Vector2i) -> Variant:
	if not u.can_take(RebaseMission.kind_name()):
		return null
	var bases := player.fobs.get_fob_bases()
	bases.append(player.hex)
	var home := u.home_hex()
	var found: Variant = null
	for h in map.find_path(home, target, player.id):
		if h != home and h != target and h in bases:
			found = h
	return found


## Plans turn `turn`'s orders. Its dice are seeded from the map seed, the
## turn and the colony, like the rest of the game (combat...),
## so the same game always plays out the same way.
func take_turn(turn: int) -> void:
	_rng.seed = hash([map.last_seed, turn, player.id])
	budget.left = player.inventory.duplicate()
	budget.wants = []
	budget.needed_first = {}
	military.escort_requests.clear()
	seen = Visibility.compute(map, player)
	# A damaged hub is repaired first (losing it loses the game).
	if player.get_hub_repair_refusal() == "" and _order(Orders.repair_hub()):
		budget.spend(Player.HUB_REPAIR_COST)
	# Then every hub building it's allowed, as soon as it's unlocked (saving
	# up and sending the Miner for any it can't afford yet).
	economy.aim_buildings()
	economy.choose_project()
	economy.phase = Phase.WORKFORCE if economy.wants_workforce() else economy.extractor_phase
	economy.aim_workers()
	if economy.extractor_phase == Phase.EXPANSION:
		military.aim_army()
		economy.aim_extractor()
		economy.aim_research(true)
	else:
		economy.aim_extractor()
		economy.aim_research(economy.extractor_phase >= Phase.NEAR)
		military.aim_army()
	harvest.plan_harvesting()
	military.plan_sallies()
	military.plan_healing()
	military.plan_medics()
	military.plan_ally_relief()
	military.plan_attack_wave()
	military.plan_qrf()
	military.plan_escorts()
	economy.plan_capture()
	military.plan_air()


# --- Budget ------------------------------------------------------------------


# --- Phase 0: Workforce ---------------------------------------------------------


# --- Phases 1-5: Extractors ------------------------------------------------------


# --- Army ------------------------------------------------------------------------


# --- Buildings -------------------------------------------------------------------


# --- Research --------------------------------------------------------------------


# --- Harvesting -----------------------------------------------------------------


# --- Military 1: QRF ------------------------------------------------------------


# --- Military 2: Attack waves ---------------------------------------------------


# --- Military 3: Air ------------------------------------------------------------


# --- Shared helpers -------------------------------------------------------------

## The enemy colonies (not on our team - Player.team) still in the game,
## nearest hub first.
func _rivals_by_distance() -> Array[Player]:
	var rivals: Array[Player] = []
	for faction in map.players:
		var other: Player = map.players[faction]
		if player.is_enemy(other) and not other.collapsed:
			rivals.append(other)
	rivals.sort_custom(func(a: Player, b: Player) -> bool:
		return Hex.distance(player.hex, a.hex) < Hex.distance(player.hex, b.hex))
	return rivals


func _nearest_rival() -> Player:
	var rivals := _rivals_by_distance()
	return rivals[0] if not rivals.is_empty() else null


## The rival our attacks go after (see AiMilitary):
##   1. A colony about to win - its team is 1 command point short of the
##      win (see TurnManager._winners()) - is stopped at all costs: the one
##      of that team with the most command points (see winning_threat()).
##   2. Otherwise, if the colony that's winning (see colony_size()) is an
##      enemy at least twice the size of the next biggest, that one.
##   3. Otherwise the nearest rival.
func _target_rival() -> Player:
	var threat := winning_threat()
	if threat:
		return threat
	var sizes: Array = []  # [size, Player], every colony still in the game.
	for faction in map.players:
		var p: Player = map.players[faction]
		if not p.collapsed:
			sizes.append([colony_size(p), p])
	sizes.sort_custom(func(a: Array, b: Array) -> bool:
		return a[0] > b[0] or (a[0] == b[0] and a[1].id < b[1].id))
	if sizes.size() >= 2:
		var leader: Player = sizes[0][1]
		if player.is_enemy(leader) and sizes[0][0] > 0 and sizes[0][0] >= 2 * sizes[1][0]:
			return leader
	return _nearest_rival()


## How big `p` is, for who's winning: its extractors, Supply Depots, FOBs
## and command points, plus its units.
func colony_size(p: Player) -> int:
	var count := p.units.size()
	for h in map.tiles:
		var tile: HexTile = map.tiles[h]
		if tile.structure_owner != p.id:
			continue
		match tile.structure:
			Structure.Type.EXTRACTOR, Structure.Type.SUPPLY_DEPOT, Structure.Type.FOB, Structure.Type.COMMAND_POINT:
				count += 1
	return count


## An enemy colony whose team is at most 1 linked command point short of
## the win (CommandPointBuildable.needed_to_win()) - the one of that team with
## the most command points (nearest first on a tie) - or null if nobody is.
func winning_threat() -> Player:
	if map.control_points.is_empty():
		return null
	var needed := CommandPointBuildable.needed_to_win(map.control_points.size())
	var by_team := {}  # team -> linked command points
	var own := {}  # Player -> linked command points
	for h in map.control_points:
		var tile := map.get_tile(h)
		if tile.structure != Structure.Type.COMMAND_POINT:
			continue
		var owner: Player = map.players.get(tile.structure_owner)
		if owner == null or owner.collapsed or not owner.is_supply_connected(h):
			continue
		by_team[owner.team] = by_team.get(owner.team, 0) + 1
		own[owner] = own.get(owner, 0) + 1
	var best: Player = null
	for rival in _rivals_by_distance():
		if by_team.get(rival.team, 0) < needed - 1:
			continue
		if best == null or own.get(rival, 0) > own.get(best, 0):
			best = rival
	return best


## Whether every one of these resource types has an unworked deposit within
## harvesting range (or an extractor already bringing it in). Saving up is
## pointless if even one of them can never be got.
func _can_gather_all(types: Dictionary) -> bool:
	var income := player.get_income()
	for type in types:
		if income.get(type, 0) > 0:
			continue
		if not ResourceDeposit.get_info(type).can_harvest:
			return false
		var found := false
		for h in map.tiles:
			var tile: HexTile = map.tiles[h]
			if tile.has_deposit() and tile.deposit.type == type \
					and tile.structure != Structure.Type.EXTRACTOR \
					and Hex.distance(player.hex, h) <= harvest.harvest_range(type):
				found = true
				break
		if not found:
			return false
	return true


## Tiles our units are already heading to build on, harvest or attack.
func _targets_in_progress() -> Dictionary:
	var taken := {}
	for u in player.units:
		if u.mission:
			var target: Variant = u.mission.get_target_hex()
			if target != null:
				taken[target] = true
	return taken

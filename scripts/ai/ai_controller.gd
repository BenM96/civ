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
##                  (local production first: foundations further out cost
##                  far more Sediment - see FoundationBuildable).
##   4. Electrum  - an Electrum extractor online. An Electrum line is only
##                  started once the stockpile covers all of it (its
##                  foundations are far out, so dear); until then the Miner
##                  fetches Electrum by hand.
##   5. Expansion - an extractor on any deposit within MAX_EXTRACTOR_DISTANCE.
##      Once the Command Points tech is researched, the Builders build a command
##      point on every control point they can reach first (nearest first,
##      including ones we captured that aren't linked to the hub yet), and
##      only then go back to extractors. The army's attack waves pick at random
##      between raiding and going for command points (see _plan_attack_wave()).
## Phases 1-5 are passed once their milestone is met, or if there's nowhere
## left to build for them. In each, every Builder works on one extractor at a
## time (the "project": the nearest site for that phase by walk, sticking with
## one already under way), laying its foundations and belts on the way. The
## project gets resources before anything else but the workforce, and the
## Miner fetches whatever it's still short of - what its next job needs
## first. Once the project's costs are covered, the Miner fetches Electrum
## from phase 3 on (for research), or tops up Titanium and Sediment before
## that.
## If a rival has an extractor or belt on a deposit nearer than the project
## (one the same phase would build on), Infantry go to capture it (with an
## escort if there's one spare); once it's ours, it's an open site like any
## other and the Builders connect it (see _plan_capture()).
## Biomass extractors are only built while biomass production is below
## BIOMASS_TARGET - and while it's below zero, a Biomass extractor is the
## project whatever the phase. Gold extractors are only built while the
## stockpile holds less than GOLD_RESERVE times the Gold the next military
## unit costs (it rises with every one trained); above it, phase 2 is passed.
##
## Alongside the economy it trains an army while there's biomass to feed it
## (see _next_army_unit()), builds every hub building it's allowed and
## researches what it can afford, useful techs first. In phases 1-4 these
## get what the project leaves over; in phase 5 they come before the project.
## An aim that can't afford something yet holds back what there is towards
## it (see _save_for()), so lower aims can't spend it.
## A damaged hub is repaired (once a turn) before anything else.
##
## Military:
##   1. QRF - a third of its army stands by on QRF (armour first).
##   2. Attack - all ready Infantry set off together, escorted by spare
##      armour. A raid demolishes the nearest rival's structures (each its own
##      target) or, now and then or with nothing else left, its hub. In phase 5
##      each wave is a raid or, at random, a command-point wave: capture
##      rivals' command points (a raid if there are none to take).
##   3. Air - half the aircraft that can intercept stand by on Intercept;
##      Bombers carpet bomb the nearest rival's structures (or its hub); the
##      rest fly sorties at enemies on its structures, then those nearest
##      its hub.

enum Phase { WORKFORCE, CORE, GOLD, NEAR, ELECTRUM, EXPANSION }

## The Miner only travels this far (hex distance) to harvest - except Electrum,
## whose deposits all lie more than 10 tiles out.
const MAX_HARVEST_DISTANCE := 12

const ELECTRUM_HARVEST_DISTANCE := 22

## Extractors are only planned on deposits this close to the hub (Electrum:
## ELECTRUM_HARVEST_DISTANCE).
const MAX_EXTRACTOR_DISTANCE := 12

## Phase 3 builds on every deposit this close to the hub (where foundations
## cost 1 Sediment) before going for Electrum.
const NEAR_EXTRACTOR_RADIUS := 5

## Biomass extractors are only built while biomass production is below this.
const BIOMASS_TARGET := 3.0

## Gold extractors are only built while the stockpile holds less than this
## many times the Gold the next military unit costs.
const GOLD_RESERVE := 2

## Army mix: this many Infantry per armour unit, and this many land units
## per aircraft.
const INFANTRY_PER_ARMOUR := 2

const LAND_PER_AIRCRAFT := 3

## One in this many of the army stands by on QRF.
const QRF_SHARE := 3

## The chance a raid goes straight for the rival's hub (demolishing it)
## rather than its structures.
const HUB_RAID_CHANCE := 0.35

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


func _init(p_player: Player, p_map: HexMap, p_orders: Orders) -> void:
	budget = AiBudget.new(self)
	economy = AiEconomy.new(self)
	harvest = AiHarvest.new(self)
	military = AiMilitary.new(self)
	player = p_player
	map = p_map
	orders = p_orders


## Sends an order for our colony. Returns true if it was carried out.
func _order(order: Dictionary) -> bool:
	return orders.submit(player.id, order) == ""


## Plans turn `turn`'s orders. Its dice are seeded from the map seed, the
## turn and the colony, like the rest of the game (combat, starvation...),
## so the same game always plays out the same way.
func take_turn(turn: int) -> void:
	_rng.seed = hash([map.last_seed, turn, player.id])
	budget.left = player.inventory.duplicate()
	budget.wants = []
	budget.needed_first = {}
	# A damaged hub is repaired first (losing it loses the game).
	if player.get_hub_repair_refusal() == "" and _order(Orders.repair_hub()):
		budget.spend(Player.HUB_REPAIR_COST)
	economy.choose_project()
	economy.phase = Phase.WORKFORCE if economy.wants_workforce() else economy.extractor_phase
	economy.aim_workers()
	if economy.extractor_phase == Phase.EXPANSION:
		military.aim_army()
		economy.aim_buildings()
		economy.aim_extractor()
		economy.aim_research(true)
	else:
		economy.aim_extractor()
		economy.aim_research(economy.extractor_phase >= Phase.NEAR)
		military.aim_army()
		economy.aim_buildings()
	harvest.plan_harvesting()
	military.plan_qrf()
	economy.plan_capture()
	military.plan_attack_wave()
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

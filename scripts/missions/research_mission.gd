class_name ResearchMission
extends Mission
## Research (the Labwork tech): the Miner stays in the hub, in the Break
## Room, working in the lab instead of harvesting. While it's on Research
## (from the turn after it's given) the colony makes ELECTRUM_PER_TURN more
## Electrum a turn (see Player.get_research_electrum()). It needs no target
## and has no time limit: it lasts until the player drags the Miner out of
## the Break Room (or gives the order again after taking it off). It never
## leaves the hub, so it can't be caught out on the map.

## Electrum a turn a unit on Research adds.
const ELECTRUM_PER_TURN := 0.1
## The tech that unlocks it.
const TECH := "labwork"


static func kind_name() -> String:
	return "research"


static func create(_player: Player, _kind: String, _target: Vector2i) -> Mission:
	return ResearchMission.new()


static func menu_choices(player: Player, _unit: Unit) -> Array:
	var ready := player.has_tech(TECH)
	return [["research", "Research",
		"Stay in the hub and work in the lab (in the Break Room) instead of harvesting: +%s Electrum a turn until you drag it out of the Break Room." % ResourceDeposit.format_amount(ELECTRUM_PER_TURN),
		ready, "" if ready else "Needs the Labwork tech."]]


static func needs_target(_player: Player, _kind: String) -> bool:
	return false


static func target_hint(_player: Player, _kind: String) -> String:
	return ""


## For the Research panel (see Tech.get_effect_text()).
static func unlock_text() -> String:
	return "Your Miner can do Research in the hub: +%s Electrum a turn while it's on it." % ResourceDeposit.format_amount(ELECTRUM_PER_TURN)


func get_invalid_reason(u: Unit) -> String:
	if not u.player.has_tech(TECH):
		return "needs the Labwork tech"
	return ""


func get_display_name() -> String:
	return "Research"


func get_kind() -> String:
	return "research"


func get_description() -> String:
	return "Research (+%s Electrum a turn)" % ResourceDeposit.format_amount(ELECTRUM_PER_TURN)


func get_deploying_text() -> String:
	return "Starts research at the end of the turn"


func get_progress_text() -> String:
	return "Researching in the lab: +%s Electrum a turn" % ResourceDeposit.format_amount(ELECTRUM_PER_TURN)


## Whether it's adding Electrum now: started (not still waiting to begin).
func is_researching() -> bool:
	return unit != null and unit.state == Unit.State.ON_MISSION and unit.is_in_hub()


func get_departure_room_id() -> String:
	return BreakRoom.ID


## Stays home: no route, nothing to arrive at.
func begin() -> void:
	phase = Phase.WORKING


func prepare() -> void:
	pass


## The Electrum comes in the Production step (Player); nothing to do here,
## and it never finishes by itself.
func work() -> void:
	pass


## In the hub, it can be taken off at any time.
func can_cancel_at_hub() -> bool:
	return true

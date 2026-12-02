class_name Building
extends RefCounted
## A building inside a player's central hub (see Player.buildings). Buildings
## don't stand on map tiles - they live in the hub and do their work there,
## e.g. a Greenhouse grows biomass every turn, a Barracks opens the hub's
## Barracks room (see Room.required_building) and a Repair Bay lets the
## Garage repair one more vehicle at a time.
##
## The player orders new ones from the Buildings panel (a "build_building"
## order, see Player.order_building()); they're paid for straight away and
## finished at the end of the turn.
##
## To add a building type: make a script extending Building that sets its id,
## name, description and whatever else it needs in _init(), and add it to
## Registry.buildings().

## The first building a colony builds costs this much Titanium and this much
## Sediment; each one after costs COST_STEP more of each (see cost_after()).
const BASE_COST := 5
const COST_STEP := 5

## Saved in save files - never change one once it's in use.
var id := ""
var display_name := "Building"
var description := ""
## Resources this building adds to the hub's stockpile every turn:
## ResourceDeposit.Type -> int.
var output: Dictionary = {}
## How many a hub may have (finished and under construction).
var max_count := 1
## A building the hub must have first (its id), or "" for none - e.g. a
## Regen Lab needs a Med Bay.
var requires := ""


## What a building costs once the colony has built `built` (see
## Player.buildings_built): the same for every type.
static func cost_after(built: int) -> Dictionary:
	var amount := BASE_COST + COST_STEP * maxi(built, 0)
	return {ResourceDeposit.Type.TITANIUM: amount, ResourceDeposit.Type.SEDIMENT: amount}


## One of every building type, in the order the Buildings panel lists them.
static func create_all() -> Array[Building]:
	var result: Array[Building] = []
	for script in Registry.buildings():
		result.append(script.new())
	return result


## A new building from its id (as saved), or null if there's no such type.
static func create(building_id: String) -> Building:
	for building in create_all():
		if building.id == building_id:
			return building
	push_warning("Unknown building type '%s'." % building_id)
	return null


## The display name for a building id, e.g. "Med Bay".
static func get_name_for(building_id: String) -> String:
	var building := create(building_id)
	return building.display_name if building else building_id


## "Production" step of each turn (see Player.produce()). By default, adds
## `output` to the stockpile. Override for buildings that do more.
func produce(player: Player) -> void:
	for type in output:
		player.add_resource(type, output[type])


## What it makes, e.g. "+3 Biomass per turn", or "" if nothing.
func get_output_text() -> String:
	if output.is_empty():
		return ""
	var parts: PackedStringArray = []
	for type in output:
		parts.append("%s %s" % [ResourceDeposit.format_change(output[type]), ResourceDeposit.get_type_name(type)])
	return "%s per turn" % ", ".join(parts)

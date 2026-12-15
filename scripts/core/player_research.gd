class_name PlayerResearch
extends RefCounted
## A colony's research (Player.research): which techs it has, what they
## unlock and raise (limits, bonuses), and researching more (see Tech,
## TechList, TechTrees).

var player: Player
## This game's tech trees, shared by every colony (set by Game).
var tech_trees: TechTrees
## Techs researched (ids), in the order they finished. Saved.
var researched: Array[String] = []
## Techs paid for this turn (ids), researched in the Hub step. Saved.
var research_queue: Array[String] = []


func _init(p_player: Player) -> void:
	player = p_player


## Whether we have the tech (if any) that lets the hub build `building_id`.
func has_building_tech(building_id: String) -> bool:
	var tech := TechList.unlocking_building(building_id)
	return tech == null or _has_unlock(tech)


## Whether `tech_id` has been researched (finished, not just paid for).
func has_tech(tech_id: String) -> bool:
	return tech_id in researched


## Whether what `tech` unlocks is available to us.
func _has_unlock(tech: Tech) -> bool:
	return has_tech(tech.id)


## The techs we've researched.
func get_researched_techs() -> Array[Tech]:
	var result: Array[Tech] = []
	for tech_id in researched:
		var tech := TechList.get_tech(tech_id)
		if tech:  # Skips techs since taken out of the game (disabled/techs/).
			result.append(tech)
	return result


## The most of `building_id` the hub may have: its base max_count, raised
## by techs (e.g. Hydroponics for Greenhouses).
func get_building_limit(building_id: String) -> int:
	var type := player.get_building_type(building_id)
	var limit := type.max_count if type else 0
	for tech in get_researched_techs():
		limit += tech.building_limit_bonus.get(building_id, 0)
	return limit


## The most Builders we may have (alive and in training):
## BASE_BUILDER_LIMIT, raised by the Workforce techs.
func get_builder_limit() -> int:
	var limit := Player.BASE_BUILDER_LIMIT
	for tech in get_researched_techs():
		limit += tech.builder_limit_bonus
	return limit


## The most of `unit_name` we may have, or -1 for no limit: the Miner
## (MINER_LIMIT) and Builder (get_builder_limit()) are capped.
func get_unit_limit(unit_name: String) -> int:
	if unit_name == Miner.NAME:
		return Player.MINER_LIMIT
	if unit_name == Builder.NAME:
		return get_builder_limit()
	return -1


## Extra damage every unit of type `attacker` does to units of type `target`
## (Weapons techs, Civil Defence).
func get_type_damage_bonus(attacker: Unit.UnitType, target: Unit.UnitType) -> int:
	var bonus := 0
	for tech in get_researched_techs():
		if tech.type_damage_attacker == attacker:
			bonus += tech.type_damage_bonus.get(target, 0)
	return bonus


## Extra movement points for every land unit (All-Terrain Drives).
## Extra tiles every vision-giving structure sees (CCTV - see Visibility).
## Whether the colony's FOBs, extractors and belts give vision (CCTV - see
## Tech.structure_vision, Visibility).
## Whether a tech has armed our civilians (Civil Defence - see Tech.arms_civilians).
func civilians_armed() -> bool:
	return get_researched_techs().any(func(t: Tech) -> bool: return t.arms_civilians)


## Extra HP every civilian of ours has (see Tech.civilian_health_bonus).
func get_civilian_health_bonus() -> int:
	var bonus := 0
	for tech in get_researched_techs():
		bonus += tech.civilian_health_bonus
	return bonus


func has_structure_vision() -> bool:
	return get_researched_techs().any(func(tech: Tech) -> bool: return tech.structure_vision)


func get_vision_bonus() -> int:
	var bonus := 0
	for tech in get_researched_techs():
		bonus += tech.vision_bonus
	return bonus


func get_movement_bonus() -> int:
	var bonus := 0
	for tech in get_researched_techs():
		bonus += tech.movement_bonus
	return bonus


## What one of our extractors on a deposit of `type` delivers per turn: the
## resource's own rate plus any tech bonus (Advanced Drilling).
func get_extractor_output(type: ResourceDeposit.Type) -> float:
	var output := ExtractorBuildable.output_for(type)
	for tech in get_researched_techs():
		output += tech.extractor_bonus.get(type, 0.0)
	return output


## Why Builders can't build `buildable` yet (a tech it needs), or "".
func get_buildable_refusal(buildable: Buildable) -> String:
	var tech := TechList.unlocking_buildable(buildable.id)
	if tech and not _has_unlock(tech):
		return "needs the %s tech" % tech.display_name
	return ""


## Why `tech_id` can't be researched right now, or "" if it can: it must be
## the next one on its tree (the one before researched, not just paid for),
## its prerequisite researched, and the Electrum to hand.
func get_research_refusal(tech_id: String) -> String:
	var tech := TechList.get_tech(tech_id)
	if tech == null or tech_trees == null:
		return "no such tech"
	if has_tech(tech_id):
		return "already researched"
	if tech_id in research_queue:
		return "being researched - done at the end of the turn"
	var previous := tech_trees.get_previous(tech_id)
	if previous != "" and not has_tech(previous):
		return "research %s first" % TechList.get_tech(previous).display_name
	if tech.requires != "" and not has_tech(tech.requires):
		return "needs the %s tech" % TechList.get_tech(tech.requires).display_name
	var cost := get_research_cost(tech_id)
	if not player.can_afford(cost):
		return "need %s" % Cost.format(cost)
	return ""


## What researching `tech_id` costs: its place on its tree, in Electrum.
func get_research_cost(tech_id: String) -> Dictionary:
	return {ResourceDeposit.Type.ELECTRUM: tech_trees.get_cost_of(tech_id)}


## Pays for a tech; it's researched at the end of the turn. Returns "" if
## it was started, otherwise why not.
func research_tech(tech_id: String) -> String:
	var reason := get_research_refusal(tech_id)
	if reason != "":
		return reason
	var cost := get_research_cost(tech_id)
	player.change_resources(cost, -1)
	research_queue.append(tech_id)
	player.unit_event.emit("Started researching %s (%s) - done at the end of the turn" % [
		TechList.get_tech(tech_id).display_name, Cost.format(cost)])
	player.research_changed.emit()
	return ""


## Calls off research paid for this turn, refunding it in full.
func cancel_research(tech_id: String) -> bool:
	if not tech_id in research_queue:
		return false
	research_queue.erase(tech_id)
	var cost := get_research_cost(tech_id)
	player.change_resources(cost, 1)
	player.unit_event.emit("Cancelled researching %s (refunded %s)" % [
		TechList.get_tech(tech_id).display_name, Cost.format(cost)])
	player.research_changed.emit()
	return true


## For testing (the menu's Unlock every tech): every tech on this game's trees
## researched at once, for free, in tree order.
func research_all() -> void:
	for tree: Array in tech_trees.trees:
		for tech_id: String in tree:
			if not tech_id in researched:
				researched.append(tech_id)
	research_queue.clear()
	player.research_changed.emit()


func finish_research() -> void:
	if research_queue.is_empty():
		return
	for tech_id in research_queue:
		researched.append(tech_id)
		player.unit_event.emit("Research complete: %s - %s" % [
			TechList.get_tech(tech_id).display_name, TechList.get_tech(tech_id).get_effect_text()])
	var done := research_queue.duplicate()
	research_queue.clear()
	player.research_changed.emit()
	for tech_id in done:
		# Civilians out there get the extra HP straight away, not just a
		# higher ceiling to heal up to.
		var extra := TechList.get_tech(tech_id).civilian_health_bonus
		if extra > 0:
			for u in player.units:
				if u.unit_type == Unit.UnitType.CIVILIAN and u.fights and u.health > 0:
					u.health += extra
		# Research is open to Miners now: their repeating runs stop, so they
		# come home free for new orders (each finishes the run it's on).
		if tech_id == ResearchMission.TECH:
			for u in player.units:
				if u is Miner and u.repeats_left != 0:
					u.stop_repeats()
		player.tech_researched.emit(tech_id)


## Whether we have the tech (if any) that unlocks `blueprint`.
func has_unit_tech(blueprint: UnitBlueprint) -> bool:
	var tech := TechList.unlocking_unit(blueprint.unit_name)
	return tech == null or _has_unlock(tech)

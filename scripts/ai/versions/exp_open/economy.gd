extends AiEconomy
## The expansion versions' economy: after the base AI picks its project
## (food, repairs and links still come first), the second base takes over
## while it's being set up - an FOB in the region, then a Supply Depot
## linked to it. The FOB and depot techs count as priority techs once we
## want to expand.


func choose_project() -> void:
	super()
	if project_reason in ["food", "repair", "link"]:
		return
	ai.update_expansion()
	if ai.expansion_target == null:
		return
	var step := _expansion_step(ai.expansion_target)
	if not step.is_empty():
		_set_project(step["hex"], step["kind"], "expand")


## The next thing to build for the region around `target`: {"hex", "kind"},
## or {} if the FOB and depot are up (or can't be built). Nothing until
## FOBs are researched.
func _expansion_step(target: Vector2i) -> Dictionary:
	var player := ai.player
	var map := ai.map
	var radius: int = ai.REGION_RADIUS
	# The FOB: one of ours in the region, built or on the way.
	var fob := player.get_buildable(FobBuildable.ID)
	if player.get_buildable_refusal(fob) != "":
		# Supply Depots (tier 1) usually come before FOBs (tier 2): wait for
		# the FOB, or our Builders go out to the region unguarded.
		return {}
	if player.get_buildable_refusal(fob) == "":
		var have := player.fobs.get_fob_bases().any(func(b: Vector2i) -> bool: return Hex.distance(b, target) < radius)
		if not have:
			for u in player.units:
				if u.mission is BuildMission and u.mission.get_kind() == "build:" + FobBuildable.ID \
						and Hex.distance(u.mission.target, target) < radius:
					return {"hex": u.mission.target, "kind": FobBuildable.ID}
			var site: Variant = null
			for h in Hex.within(target, 2):
				if map.get_tile(h) == null or fob.get_site_reason(map, h) != "" or map.is_enemy_territory(h, player.id):
					continue
				if site == null or Hex.distance(h, target) < Hex.distance(site, target) \
						or (Hex.distance(h, target) == Hex.distance(site, target) and Hex.less(h, site)):
					site = h
			if site != null and not map.find_path(player.hex, site, player.id).is_empty():
				return {"hex": site, "kind": FobBuildable.ID}
	# The depot: one of ours near the centre, linked.
	var depot := player.get_buildable(SupplyDepotBuildable.ID)
	if player.get_buildable_refusal(depot) == "":
		for h in Hex.within(target, 3):
			var tile := map.get_tile(h)
			if tile and tile.structure == Structure.Type.SUPPLY_DEPOT and tile.structure_owner == player.id:
				if player.is_supply_connected(h):
					return {}
				ai.depot_site = h  # Ours but cut off: relink it.
				break
		var site: Variant = ai.depot_site
		if site != null and map.get_tile(site).structure != Structure.Type.SUPPLY_DEPOT \
				and (depot.get_site_reason(map, site) != "" or map.is_enemy_territory(site, player.id)):
			site = null
		if site == null:
			var best_cost := -1
			for h in Hex.within(target, 2):
				if map.get_tile(h) == null or depot.get_site_reason(map, h) != "" or map.is_enemy_territory(h, player.id):
					continue
				var cost := ai.sites.line_cost(h, SupplyDepotBuildable.ID)
				if cost >= 0 and (best_cost < 0 or cost < best_cost):
					site = h
					best_cost = cost
		if site != null:
			ai.depot_site = site
			return {"hex": site, "kind": SupplyDepotBuildable.ID}
	return {}


func _on_priority_path(tech_id: String) -> bool:
	if super(tech_id):
		return true
	if not ai.wants_expansion():
		return false
	for buildable_id in [FobBuildable.ID, SupplyDepotBuildable.ID]:
		var target := TechList.unlocking_buildable(buildable_id)
		if target == null or ai.player.has_tech(target.id):
			continue
		var step := target.id
		while step != "":
			if step == tech_id:
				return true
			step = ai.player.tech_trees.get_previous(step)
	return false

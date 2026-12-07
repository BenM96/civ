extends AiSites
## The "g_depot" version's sites: a Supply Depot on the way to a far
## objective is worth GUARD_VALUE resources on top of the line it saves (its
## 3 free Guards and a base to hold), so depots go up whenever they come
## close to paying for themselves - and on lines from 1 tile further in.

const GUARD_VALUE := 8


func best_depot(h: Vector2i, buildable_id: String) -> Dictionary:
	var player := ai.player
	var depot := player.get_buildable(SupplyDepotBuildable.ID)
	if depot == null or player.get_buildable_refusal(depot) != "":
		return {}
	var route := route_to(h, buildable_id)
	if route.size() < 4:
		return {}
	var direct := _route_cost(route, buildable_id, null)
	var depot_cost := Cost.total(depot.get_cost_at(player, h)) - GUARD_VALUE
	var best := {}
	for i in range(2, route.size() - 1):
		var site := route[i]
		if depot.get_site_reason(ai.map, site) != "":
			continue
		var total := depot_cost + _route_cost(route, buildable_id, site)
		if total < direct and (best.is_empty() or total < best["cost"]):
			best = {"site": site, "cost": total}
	return best

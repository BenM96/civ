extends "res://scripts/ai/versions/tk_army/economy.gd"
## The "tk_army_e" economy: its next extractor is never on a deposit of a
## resource it has plenty of (see the controller) - the cheapest one it
## does want instead, if there is one.


func choose_project() -> void:
	super()
	if project == null or project_kind != "extractor" or project_reason == "food":
		return
	if ai.values_deposit(ai.map.get_tile(project).deposit.type):
		return
	project = null
	var wanted := _open_sites(func(type: ResourceDeposit.Type, _distance: int) -> bool:
		if not ai.values_deposit(type):
			return false
		if type == ResourceDeposit.Type.BIOMASS:
			return ai.player.get_biomass_production() < AiController.BIOMASS_TARGET
		if type == ResourceDeposit.Type.GOLD:
			return ai.player.get_resource(ResourceDeposit.Type.GOLD) < ai.player.get_gold_cap()
		return true)
	var best: Variant = _cheapest(wanted, "extractor")
	if best != null:
		_set_project(best, "extractor", "build")

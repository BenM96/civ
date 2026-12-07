extends "res://scripts/ai/versions/exp_open/economy.gd"
## The "tk" versions' economy: the expansion economy, plus the staging FOB
## for a takeover (see the controller) once anything more urgent (food,
## repairs, links) is done.


func choose_project() -> void:
	super()
	if project_reason in ["food", "repair", "link"]:
		return
	ai.update_takeover()
	var site: Variant = ai.staging_site
	if ai.takeover_area == null or site == null or ai.staging_fob() != null:
		return
	var fob := ai.player.get_buildable(FobBuildable.ID)
	if ai.player.get_buildable_refusal(fob) != "":
		return
	if fob.get_site_reason(ai.map, site) != "" or ai.map.is_enemy_territory(site, ai.player.id):
		# Taken since we picked it: someone else's FOB or ours on the way?
		var building := ai.player.units.any(func(u: Unit) -> bool:
			return u.mission is BuildMission and u.mission.target == site)
		if not building:
			ai.staging_site = ai._pick_staging(ai.takeover_area, ai.takeover_rival)
			return
	_set_project(site, FobBuildable.ID, "takeover")

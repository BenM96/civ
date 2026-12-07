extends AiMilitary
## The "wf_g_home" version's military: HOME_GUARD fighting units (plus one
## for every 6 extractors) stay out of raids.

const HOME_GUARD := 2


func _raid_party() -> Array[Unit]:
	var party := super()
	var keep := HOME_GUARD + ai.player.get_producing_extractors().size() / 6
	# Keep the armour and other non-Infantry first (Infantry do the raid's work).
	party.sort_custom(func(a: Unit, b: Unit) -> bool: return not a.can_take("demolish") and b.can_take("demolish"))
	return party.slice(keep)

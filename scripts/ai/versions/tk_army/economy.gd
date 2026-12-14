extends "res://scripts/ai/versions/tk/economy.gd"
## The "tk_army" economy: once there's a Barracks and a Med Bay, hub
## buildings wait until the army has trained (or saved) for its next unit
## (military.gd's aim_army() orders them after).


func aim_buildings() -> void:
	if army_first():
		return
	super()


## Buildings from what's left after the army (see aim_buildings()).
func aim_buildings_after_army() -> void:
	if army_first():
		super.aim_buildings()


func army_first() -> bool:
	return ai.player.count_buildings(BarracksBuilding.ID) > 0 and ai.player.count_buildings(MedBayBuilding.ID) > 0

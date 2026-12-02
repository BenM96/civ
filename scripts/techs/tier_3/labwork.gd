extends Tech
## FLEXIBLE: can be moved to another tier or used as filler without asking.
## Unlocks the Miner's Research mission: it stays in the hub working in the
## lab, adding 0.1 Electrum a turn (see ResearchMission). Took Workforce II's
## slot.


func _init() -> void:
	super("labwork", "Labwork")
	unlocks_mission = ResearchMission.kind_name()

extends Tech
## FLEXIBLE: can be moved to another tier or used as filler without asking.
## Unlocks the Medic mission for Builders: on duty at an FOB, each Medic
## heals one injured infantry unit inside it 1 HP a turn; at the hub, each
## lets one more unit heal at a time in the Med Bay (see MedicMission).


func _init() -> void:
	super("field_medicine", "Field Medicine", "forward_bases")
	unlocks_mission = MedicMission.kind_name()

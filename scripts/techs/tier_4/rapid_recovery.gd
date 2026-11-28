extends Tech
## FLEXIBLE: can be moved to another tier or used as filler without asking.
## Unlocks every Med Bay and Garage upgrade: the Regen Lab and Machine Shop
## (heal 1 HP a turn faster) and the Surgical Ward and Repair Bay (heal one
## more unit at a time). Each still needs its Med Bay or Garage built first.
## Replaced Regeneration, Surgery, Machine Tools and Vehicle Repair.


func _init() -> void:
	super("rapid_recovery", "Rapid Recovery")
	unlocks_buildings = [RegenLab.ID, SurgicalWard.ID, MachineShop.ID, RepairBay.ID]

class_name MedicTip
extends Tutorial
## The tech that unlocks the Medic and Mechanic missions (Field Medicine)
## has been researched.


func _init() -> void:
	super("medic", "Medics and Mechanics", Tutorials.TECH_RESEARCHED,
		"Your Builders can now go on Medic or Mechanic duty (Mission Briefing).\n\n" +
		"  - A Medic goes inside an FOB (not a Supply Depot) and heals one injured infantry unit " +
		"there at a time, 1 HP a turn. Without a Medic a base doesn't heal infantry.\n" +
		"  - A Mechanic does the same for armour, repairing it wherever it waits inside.\n\n" +
		"Each extra Medic or Mechanic at the same base looks after one more unit at once, and " +
		"each shows on the base as a red cross (Medic) or a wrench (Mechanic). At the hub, " +
		"one lets one more unit heal at a time in the Med Bay (Medic) or Garage (Mechanic).\n\n" +
		"They stay until you recall them (from the base's panel), so they can't build meanwhile.")
	unlocks = MedicMission.kind_name()

class_name MedicTip
extends Tutorial
## The tech that unlocks the Medic mission (Field Medicine) has been
## researched.


func _init() -> void:
	super("medic", "Medics", Tutorials.TECH_RESEARCHED,
		"Your Builders can now go on Medic duty (Mission Briefing). Send one to an FOB: while it's " +
		"there, the FOB's Med Bay heals an injured infantry unit inside it 1 HP a turn - and each " +
		"extra Medic at the same FOB heals one more at once. Without a Medic, an FOB doesn't heal.\n\n" +
		"A Medic at the hub lets one more unit heal at a time in the Med Bay.\n\n" +
		"Medics stay until you recall them, so they can't build meanwhile.")
	unlocks = MedicMission.kind_name()

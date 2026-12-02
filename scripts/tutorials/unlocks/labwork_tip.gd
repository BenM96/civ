class_name LabworkTip
extends Tutorial
## The tech that unlocks the Research mission has been researched.


func _init() -> void:
	super("labwork", "Labwork", Tutorials.TECH_RESEARCHED,
		"Your Miner can now do Research: it stays in the hub's lab, making 0.1 Electrum a turn " +
		"with no time limit, until you drag it out of the Break Room. It can't harvest meanwhile.\n\n" +
		"Handy once your extractors cover your other needs, or while an Electrum line is too far " +
		"away to build.")
	unlocks = ResearchMission.kind_name()

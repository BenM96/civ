class_name CommandPointTip
extends Tutorial
## The tech that unlocks Command Points has been researched.


func _init() -> void:
	super("command_points", "Command Points", Tutorials.TECH_RESEARCHED,
		"Command Points win the game. Every map has one control point per colony: a gold-ringed " +
		"tile with a white flag.\n\n" +
		"Give a Builder Build Command Point in Mission Briefing and pick a control point: it lays " +
		"the belts out and builds the command point on the end (10 Titanium, 10 Sediment, 10 Gold). " +
		"It only counts while it is linked to your hub by belts - its light shows green.\n\n" +
		"Hold a linked command point on every control point, yours and every rival's, at the end " +
		"of a turn to win. Each one also gives +1 initiative, so your units fire first in battle. " +
		"Enemy Infantry can capture or demolish them, so guard them well.")
	unlocks = CommandPointBuildable.ID

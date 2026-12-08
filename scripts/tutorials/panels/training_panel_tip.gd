class_name TrainingPanelTip
extends PanelTip
## The Training panel was opened for the first time.


func _init() -> void:
	super("panel_training", "Training", Hud.Section.TRAINING,
		"Training (T): pay for a unit and it joins the queue; the first in the queue trains, and " +
		"each takes a few turns. New units wait in Mission Briefing - aircraft in the Hangar.\n\n" +
		"Hover over a unit to see what it does and how hard it hits. Some need a building first " +
		"(the Barracks, Garage or Hangar).")

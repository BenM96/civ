class_name TrainBuilderTip
extends Tutorial
## Straight after the welcome: get the Gold and Titanium for a Builder.


func _init() -> void:
	super("train_builder", "Your First Builder", Tutorials.TIP_CLOSED,
		"Let's start by training a Builder. A Builder costs 1 Gold and 1 Titanium, and your " +
		"stockpile starts empty.\n\n" +
		"Open Mission Briefing (M) and give your Miner a Harvest order on a Gold deposit near " +
		"your hub, then another on a Titanium deposit - each trip brings 1 home. Then you will " +
		"be able to afford a Builder: open Training (T) and train one.")
	after = "welcome"

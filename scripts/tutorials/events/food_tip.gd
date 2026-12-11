class_name FoodTip
extends Tutorial
## Biomass production is down to 0 (no more units can be trained): explain
## food.


func _init() -> void:
	super("food", "Food", Tutorials.TURN_STARTED,
		"Biomass is food, and it isn't stored. Each turn your Greenhouse grows 3 and every unit " +
		"eats 1 (Guards eat nothing). The top bar shows what is left over.\n\n" +
		"You can't train a unit you couldn't feed. If production ever drops below zero (say an extractor " +
		"is lost), you can't train more, and one unit a turn goes hungry and loses 1 HP - dying at 0 - until it's back to 0 or above.\n\n" +
		"To grow more, connect a Biomass extractor to your hub (+2 each), or research Hydroponics " +
		"for a second Greenhouse.")


func matches(_data: Dictionary, player: Player) -> bool:
	return player.get_biomass_production() <= 0.0

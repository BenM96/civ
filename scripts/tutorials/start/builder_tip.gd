class_name BuilderTip
extends Tutorial
## The first Builder: what it builds, and the next goal.


func _init() -> void:
	super("builder", "Builders", Tutorials.UNIT_TRAINED,
		"Builders build structures. The first are foundations, conveyor belts and extractors " +
		"(and bridges, to cross chasms):\n\n" +
		"  - Foundations make every unit move three times as fast across them.\n" +
		"  - Conveyor belts connect the hub to other structures.\n" +
		"  - Extractors mine resources, as long as they are connected to the hub by belts.\n\n" +
		"Builders will automatically build missing foundations and belts when you order an " +
		"extractor, connecting it to the hub. Foundations cost Sediment and belts Titanium - more " +
		"the further from the hub - so keep your Miner harvesting. If you order a build you can't " +
		"afford yet, the Builder waits in the Airlock until you can pay.\n\n" +
		"Let's start by connecting a Titanium and a Sediment deposit to the hub.")


func matches(data: Dictionary, _player: Player) -> bool:
	return data.get("unit") is Builder

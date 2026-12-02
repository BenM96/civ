class_name BuilderTip
extends Tutorial
## The first Builder: what it builds, and the next goal.


func _init() -> void:
	super("builder", "Builders", Tutorials.UNIT_TRAINED,
		"A Builder is used to build structures. The first ones available are foundations, " +
		"conveyor belts and extractors (and bridges, to cross chasms):\n\n" +
		"  - Foundations make every unit move three times as fast across them.\n" +
		"  - Conveyor belts connect the hub to other structures.\n" +
		"  - Extractors mine resources, as long as they are connected to the hub by belts.\n\n" +
		"Give your Builder Build Extractor on a deposit and it lays the foundations and belts " +
		"out to it for you. Foundations cost Sediment and belts Titanium - more the further " +
		"they are from the hub - so keep your Miner harvesting.\n\n" +
		"Let's start by connecting a Titanium and a Sediment deposit to the hub.")


func matches(data: Dictionary, _player: Player) -> bool:
	return data.get("unit") is Builder

class_name InfantryTip
extends Tutorial
## The first infantry unit trained.


func _init() -> void:
	super("infantry", "Infantry", Tutorials.UNIT_TRAINED,
		"Infantry are your colony's foot soldiers, and the only units that can take ground from " +
		"your rivals. In Mission Briefing they can:\n\n" +
		"  - Move to a tile, or Guard one for 20 turns.\n" +
		"  - Escort another unit, fighting beside it.\n" +
		"  - Capture enemy extractors, belts, command points and Supply Depots.\n" +
		"  - Demolish structures - even an enemy hub or FOB, from the tile next to it.\n" +
		"  - Stand by on QRF to defend your structures and hub.\n\n" +
		"A unit hit down to half its health breaks and flees home. Injured infantry heal in the Med Bay.")
	unit_type = Unit.UnitType.INFANTRY

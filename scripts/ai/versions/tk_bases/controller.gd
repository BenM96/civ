extends "res://scripts/ai/versions/tk/controller.gd"
## AI version "tk_bases": "tk" that goes after areas with a rival Supply
## Depot or FOB in them - those count for 8 (twice the "tk" value), and
## extractors for 2. Taking one cuts the area off from its owner and is
## dear for them to replace.


func structure_weight(type: Structure.Type) -> float:
	match type:
		Structure.Type.SUPPLY_DEPOT, Structure.Type.FOB:
			return 8.0
		Structure.Type.EXTRACTOR, Structure.Type.COMMAND_POINT:
			return 2.0
		Structure.Type.CONVEYOR:
			return 0.2
	return 0.0

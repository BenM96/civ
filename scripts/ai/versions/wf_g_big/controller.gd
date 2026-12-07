extends "res://scripts/ai/versions/wf_garrison/controller.gd"
## AI version "wf_g_big": "wf_garrison" with a bigger standing army - 6,
## and 1 more for every 3 extractors.


func army_floor() -> int:
	return 6 + player.get_producing_extractors().size() / 3

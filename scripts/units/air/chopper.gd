class_name Chopper
extends AirUnit
## Attack helicopter: the default air unit, equally good against everything,
## and the only one that needs no Electrum.
## Flies sorties and intercepts, then refits (see AirUnit).


func _init() -> void:
	super()
	unit_name = "Chopper"
	short_name = "CH"
	silhouette = "helicopter"
	train_turns = 1
	#                    civilian, infantry, armour, air
	damage = damage_vs(6, 6, 6, 6)
	body_color = Color(0.55, 0.8, 0.95)
	shot = "missile"
	cost.erase(ResourceDeposit.Type.ELECTRUM)  # The one aircraft that needs no Electrum.

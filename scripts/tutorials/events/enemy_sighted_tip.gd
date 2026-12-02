class_name EnemySightedTip
extends Tutorial
## Enemy units came into view for the first time.


func _init() -> void:
	super("enemy_sighted", "Enemy Sighted", Tutorials.ENEMY_SIGHTED,
		"Enemy units have come into view. You only see what your units, hub, linked extractors, " +
		"belts and FOBs can see - the rest of the map is fogged, so rivals can appear without warning.\n\n" +
		"Your Guards are on QRF duty: they go after enemies standing on your structures or next " +
		"to your hub. Train more fighting units to defend your extractors and belts, and put some " +
		"on QRF too.")

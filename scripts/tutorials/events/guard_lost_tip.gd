class_name GuardLostTip
extends Tutorial
## One of our Guards was killed for the first time: what Guards are, and how
## to get more.


func _init() -> void:
	super("guard_lost", "A Guard Has Fallen", Tutorials.GUARD_LOST,
		"Guards defend the place they're based at - your hub, an FOB or a Supply Depot. At the hub or an " +
		"FOB they stand by on QRF duty and go after enemies on your structures nearby; at a Supply Depot " +
		"they wait in its Guard Room. They can't do anything else, and they never join battle groups.\n\n" +
		"Lost Guards aren't replaced by themselves. Recruit new ones with the Recruit Guard button in the " +
		"Central Hub (H) or in an FOB's or depot's panel (click it on the map): up to %d at each place, " % Fobs.MAX_GUARDS +
		"ready at once. A Guard costs Gold only - and, like training any military unit, each one makes the " +
		"next cost 1 more.")

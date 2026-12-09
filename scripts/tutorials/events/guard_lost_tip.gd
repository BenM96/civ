class_name GuardLostTip
extends Tutorial
## One of our Guards was killed for the first time: what Guards are, and how
## they're replaced.


func _init() -> void:
	super("guard_lost", "A Guard Has Fallen", Tutorials.GUARD_LOST,
		"Guards defend the place they're based at - your hub, an FOB or a Supply Depot - and look after " +
		"themselves: you can't give them orders. At the hub or an FOB they stand by on QRF duty and go after " +
		"enemies on your structures nearby; at a Supply Depot they wait in its Guard Room. A hurt Guard goes " +
		"to the Guard Room to heal (1 HP a turn, one at a time) and back on duty after - nothing else heals them.\n\n" +
		"Lost Guards are replaced by themselves: while nobody is healing in a Guard Room and there are fewer " +
		"than %d Guards there, a new one arrives at 1 HP - but not while that place is under siege. " % Fobs.MAX_GUARDS +
		"Guards are lost with their FOB or depot. The only say you have over them is Sally out, when a " +
		"place is besieged.")

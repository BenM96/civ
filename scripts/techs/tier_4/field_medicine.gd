extends Tech
## FLEXIBLE: can be moved to another tier or used as filler without asking.
## FOBs heal: each one heals one injured infantry QRF unit standing by inside
## it 1 HP a turn (see Player.fobs.get_healing_queue()).


func _init() -> void:
	super("field_medicine", "Field Medicine", "forward_bases")
	fob_heal_rate = 1

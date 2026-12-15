extends Tech
## LOCKED: do not move to another tier or change without asking first.
## Arms civilians: Miners and Builders get +5 HP (10, so they break at 5 or
## less) and fire like Infantry - against every unit type, armour and air
## included (see Unit.get_base_damage(), Unit.max_health).


func _init() -> void:
	super("civil_defence", "Civil Defence")
	arms_civilians = true
	civilian_health_bonus = 5

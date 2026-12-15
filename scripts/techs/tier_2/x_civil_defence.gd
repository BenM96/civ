extends Tech
## LOCKED: do not move to another tier or change without asking first.
## Civilians do +5 damage to civilians and +2 to infantry, so a Miner or
## Builder hits as hard as Infantry does (6 and 3). They still can't hurt
## armour or aircraft. Swapped into tier 2 with Supply Depots (now tier 1).


func _init() -> void:
	super("civil_defence", "Civil Defence")
	type_damage_attacker = Unit.UnitType.CIVILIAN
	type_damage_bonus = {Unit.UnitType.CIVILIAN: 5, Unit.UnitType.INFANTRY: 2}

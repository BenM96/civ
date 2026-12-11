extends Tech
## LOCKED: do not move to another tier or change without asking first.
## Lets Builders build command points on control points. Holding a majority of the control points, each linked to the hub by belts, wins the game.
## (Was Command Doctrine in tier 2; moved to tier 3 to make room for Supply Depots.)


func _init() -> void:
	super("command_points", "Command Points")
	unlocks_buildable = CommandPointBuildable.ID

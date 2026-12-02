class_name HowToWinTip
extends Tutorial
## A few turns in: how the game is won.

## The turn it shows on.
const TURN := 12


func _init() -> void:
	super("how_to_win", "How to Win", Tutorials.TURN_STARTED,
		"There are two ways to win:\n\n" +
		"  - Hold a Command Point on every control point (the gold-ringed tiles with white flags) " +
		"at the end of a turn, each linked to your hub by belts - yours and every rival's. Research " +
		"Command Points to build them.\n" +
		"  - Outlast every rival. A colony collapses when it has no units left (and none in " +
		"training), or when its hub is knocked out.\n\n" +
		"Allies on your team win together.")


func matches(data: Dictionary, _player: Player) -> bool:
	return int(data.get("turn", 0)) >= TURN

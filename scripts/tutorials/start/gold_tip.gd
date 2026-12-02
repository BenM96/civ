class_name GoldTip
extends Tutorial
## The first Gold extractor is connected: Gold is capped at the most a new
## unit costs.


func _init() -> void:
	super("gold", "Gold", Tutorials.EXTRACTOR_CONNECTED,
		"Your first Gold extractor is online.\n\n" +
		"Gold is only used to train units, so your stockpile can only hold as much as the most a " +
		"new unit costs: 1 Gold, plus 1 for every military unit you have trained. The top bar " +
		"shows it after your Gold, e.g. 3/4, and turns orange when it's full.\n\n" +
		"Gold delivered past the limit is lost, so spend it on units as it comes in. Every " +
		"military unit you train raises the limit by 1.")


func matches(data: Dictionary, _player: Player) -> bool:
	return data.get("type") == ResourceDeposit.Type.GOLD

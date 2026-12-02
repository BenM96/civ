class_name ResearchTip
extends Tutorial
## Titanium and Sediment extractors are both linked: on to research.


func _init() -> void:
	super("research", "Technology", Tutorials.EXTRACTOR_CONNECTED,
		"Well done - your colony now has a steady income of Titanium and Sediment.\n\n" +
		"It is now time to start thinking about technology. To research a tech you will need " +
		"Electrum, which is only found far from any hub. Send your Miner to harvest some, then " +
		"open Research (R) and pick a tech.\n\n" +
		"There are three tech trees. The first tech on each costs 1 Electrum, the next 2, and so on.")


func matches(_data: Dictionary, player: Player) -> bool:
	var types := {}
	for h in player.get_producing_extractors():
		types[player.map.get_tile(h).deposit.type] = true
	return types.has(ResourceDeposit.Type.TITANIUM) and types.has(ResourceDeposit.Type.SEDIMENT)

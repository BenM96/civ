class_name SiegeTip
extends Tutorial
## The first siege involving us began: ours on an enemy base, or theirs on
## ours (see SiegeMission).


func _init() -> void:
	super("siege", "Sieges", Tutorials.SIEGE_STARTED,
		"Hubs, FOBs and Supply Depots can't be demolished or captured - they're taken by Siege. " +
		"Infantry given Siege surround the target and each blast a hole in it every %d turns, 1 health at a " % SiegeMission.BLAST_TURNS +
		"time (taking turns), without going home in between. Armour can besiege too, but never blasts or storms - it only keeps everyone inside in. " +
		"A fight next to it pulls in every besieger. At 0 health every Infantry besieger next to it storms it: if they win, " +
		"an FOB or depot is theirs (at 1 health) - a hub becomes their FOB and its colony is out - and the " +
		"besiegers move in.\n\n" +
		"Nobody inside a besieged base can leave, not even QRF, though units can still come in. The defenders " +
		"can Sally out (in the base's panel): next turn everyone inside comes out and fights everyone around " +
		"it. Besiegers that break run home and drop the siege. Bombers can still hit a base, but never take " +
		"its last health.")

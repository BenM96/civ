extends "res://scripts/ai/versions/exp_open/controller.gd"
## AI version "exp_early": "exp_open" that starts on its second base
## sooner - with up to 4 open local deposits still left, rather than 1 -
## so the FOB and depot are up before the local deposits run out. It also
## starts a phase sooner (once the near deposits are taken, before Electrum).


func local_left() -> int:
	return 4


func expand_from_phase() -> int:
	return Phase.ELECTRUM

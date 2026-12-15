extends "res://scripts/ai/versions/tk_army/economy.gd"
## The "tk_elec" economy: phase 4 (after the near deposits) puts an
## extractor on every Electrum deposit, not just the first.


func electrum_site_wanted(type: ResourceDeposit.Type, _producing: Dictionary) -> bool:
	return type == ResourceDeposit.Type.ELECTRUM

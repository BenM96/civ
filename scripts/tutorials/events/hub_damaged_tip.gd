class_name HubDamagedTip
extends Tutorial
## Our hub took damage for the first time.


func _init() -> void:
	super("hub_damaged", "Your Hub Is Under Attack", Tutorials.HUB_DAMAGED,
		"Enemy besiegers (or Bombers) are knocking your hub's health down, 1 of its 10 at a time. " +
		"At 0 the besiegers storm it: if they beat everyone inside, it becomes their FOB and your colony is lost.\n\n" +
		"Sally out from the Central Hub panel (H) to break the siege, or drive them off with units from outside, " +
		"and repair the hub there: 10 Titanium and 10 Sediment per health, once a turn.")

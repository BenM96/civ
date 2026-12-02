class_name HubDamagedTip
extends Tutorial
## Our hub took damage for the first time.


func _init() -> void:
	super("hub_damaged", "Your Hub Is Under Attack", Tutorials.HUB_DAMAGED,
		"Enemy Infantry next to your hub can demolish it, 1 of its 10 health at a time. At 0 your " +
		"colony collapses and you lose.\n\n" +
		"Drive them off with units on QRF, and repair the hub in the Central Hub panel (H): 10 " +
		"Titanium and 10 Sediment per health, once a turn.")

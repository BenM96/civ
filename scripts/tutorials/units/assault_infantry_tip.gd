class_name AssaultInfantryTip
extends Tutorial
## The tech that unlocks the Assault Infantry has been researched.


func _init() -> void:
	super("assault_infantry", "Assault Infantry", Tutorials.TECH_RESEARCHED,
		"Assault Infantry are infantry built for attacking. They hit far harder than ordinary " +
		"Infantry: 6 damage to infantry, 5 to armour and 10 to civilians (Infantry do 4, 2 and 6).\n\n" +
		"They do everything Infantry do - capture, demolish, garrison, QRF - so lead your raids with " +
		"them. They train in the Barracks and cost 1 Electrum on top of an Infantry's price.")
	unlocks = "Assault Infantry"

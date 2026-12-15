class_name AssaultInfantryTip
extends Tutorial
## The tech that unlocks the Assault Infantry has been researched.


func _init() -> void:
	super("assault_infantry", "Assault Infantry", Tutorials.TECH_RESEARCHED,
		"Assault Infantry are infantry built for attacking. They hit far harder than ordinary " +
		"Infantry: 6 damage to infantry and civilians and 2 to armour (Infantry do 3 and 2).\n\n" +
		"They do everything Infantry do - capture, demolish, garrison, QRF - so lead your raids with " +
		"them. They train in the Barracks and cost 1 Electrum on top of an Infantry's price.")
	unlocks = "Assault Infantry"

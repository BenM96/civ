class_name AaGunTip
extends Tutorial
## The tech that unlocks the Anti-Aircraft Gun has been researched.


func _init() -> void:
	super("aa_gun", "Anti-Aircraft Guns", Tutorials.TECH_RESEARCHED,
		"The Anti-Aircraft Gun does 10 damage to aircraft - twice each turn in a battle - and 4 to " +
		"infantry and armour.\n\n" +
		"Keep one on QRF at home or escorting your army to shoot down enemy Choppers, Fighters " +
		"and Bombers. It trains in the Garage and costs 1 Electrum extra.")
	unlocks = "Anti-Aircraft Gun"

class_name FobPanelTip
extends PanelTip
## The FOB Panel panel was opened for the first time.


func _init() -> void:
	super("panel_fob", "FOB Panel", Hud.Section.FOB,
		"Clicking one of your FOBs or Supply Depots opens its panel: its rooms and the units " +
		"inside, which you can drag between rooms the same way as in the Central Hub.\n\n" +
		"Medics work in the Billet and Mechanics in the Workshop, each with a Recall button. Guards " +
		"take no orders: they heal in the Guard Room by themselves. When it's under siege, Sally out " +
		"sends everyone inside out to fight. Hurt units that can't heal there can be sent to the hub with Heal at hub.")

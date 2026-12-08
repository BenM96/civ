class_name PanelTip
extends Tutorial
## Base for the tips about the HUD panels: each is shown the first time its
## panel (`section`, a Hud.Section) is opened.

var section := -1


func _init(p_id: String, p_title: String, p_section: int, p_message: String) -> void:
	super(p_id, p_title, Tutorials.PANEL_OPENED, p_message)
	section = p_section


func matches(data: Dictionary, _player: Player) -> bool:
	return int(data.get("section", -1)) == section

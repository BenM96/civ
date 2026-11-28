class_name BreakRoom
extends QuartersRoom
## Where off-duty civilian units (Miner and Builders) wait, and are
## held while training.

const ID := "break_room"


func _init() -> void:
	super(ID, "Break Room", Unit.UnitType.CIVILIAN)

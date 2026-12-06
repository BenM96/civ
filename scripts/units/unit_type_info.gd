class_name UnitTypeInfo
extends RefCounted
## Everything about one Unit.UnitType (civilian, infantry, armour, air) in
## one place, like ResourceType for resources: its name, its icon's shape,
## which hub room it waits in and which heals it, whether FOBs heal it, and
## whether it starves last. Look one up with UnitTypeInfo.of(type).

var type: Unit.UnitType
var display_name := ""
## The icon: a regular polygon with this many corners (20: a circle), its
## corners this far out (times the unit's radius), turned so the first
## corner is at icon_turn, and lifted down by icon_drop (times the radius) to
## look balanced.
var icon_sides := 20
var icon_radius := 1.0
var icon_turn := -PI / 2.0
var icon_drop := 0.0
## The hub room (Room id) its units wait in off duty and train in.
var quarters_room_id := ""
## The hub room that heals its units, or "" (aircraft are repaired by
## refitting in the Hangar instead).
var healing_room_id := ""
## FOBs heal it (while a Builder is on Medic duty there - see Fobs.heals()).
var heals_at_fobs := false
## Starves only once nobody else is left (the Miner and Builders - see
## PlayerEconomy.starve()).
var starves_last := false

## Type -> UnitTypeInfo, made on first use.
static var _all: Dictionary = {}


## The info for `type`.
static func of(type: Unit.UnitType) -> UnitTypeInfo:
	if _all.is_empty():
		for info in _make_all():
			_all[info.type] = info
	return _all[type]


static func _make_all() -> Array[UnitTypeInfo]:
	var civilian := UnitTypeInfo.new(Unit.UnitType.CIVILIAN, BreakRoom.ID, MedBayRoom.ID)
	civilian.starves_last = true
	var infantry := UnitTypeInfo.new(Unit.UnitType.INFANTRY, BarracksRoom.ID, MedBayRoom.ID)
	infantry.icon_sides = 5
	infantry.icon_radius = 1.12
	infantry.heals_at_fobs = true
	var armour := UnitTypeInfo.new(Unit.UnitType.ARMOUR, GarageRoom.ID, GarageRoom.ID)
	armour.icon_sides = 4
	armour.icon_radius = 1.2
	armour.icon_turn = -PI / 4.0  # Flat top.
	var air := UnitTypeInfo.new(Unit.UnitType.AIR, HangarRoom.ID, "")
	air.icon_sides = 3
	air.icon_radius = 1.4
	air.icon_drop = 0.2  # Balance the point on top.
	return [civilian, infantry, armour, air]


func _init(p_type: Unit.UnitType, p_quarters: String, p_healing: String) -> void:
	type = p_type
	display_name = Unit.UnitType.keys()[p_type].capitalize()
	quarters_room_id = p_quarters
	healing_room_id = p_healing


## The corners of this type's icon around `c`, for a unit of radius `r`.
func icon_points(c: Vector2, r: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	var centre := c + Vector2(0, r * icon_drop)
	for i in icon_sides:
		var a := icon_turn + TAU * i / icon_sides
		points.append(centre + Vector2(cos(a), sin(a)) * (r * icon_radius))
	return points

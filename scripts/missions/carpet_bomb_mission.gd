class_name CarpetBombMission
extends Mission
## The Bomber's mission: fly to a tile and flatten everything man-made on it
## (foundations, bridges, extractors, conveyors, command points - leaving
## Rubble, or the Chasm for a bridge), or knock 1 off an enemy hub's health
## (see DemolitionBuildable, the same as Infantry demolishing - but in one
## turn, and straight onto the tile).
##
## Flies like a sortie (see SortieMission): out before anyone on the ground
## moves, fights anyone there, and in the air return phase of the same turn
## - if it's still on the mission (didn't die or break) - drops its bombs
## (air_return()) and flies home to refit. So anyone on the tile, and anyone
## who walks onto it that turn, fights it before a bomb falls.
##
## The bombs also do BOMB_DAMAGE to every ground unit on the tile, ours and allies' too
## (not aircraft, nor anyone sheltering inside an FOB there), which can kill
## them; they don't break anyone.

## Damage the bombs do to each ground unit on the tile.
const BOMB_DAMAGE := 4

var target: Vector2i
## What was on the tile when the order was given, for messages.
var _what := ""


func _init(p_target: Vector2i) -> void:
	target = p_target


static func kind_name() -> String:
	return "carpet_bomb"


static func create(_player: Player, _kind: String, p_target: Vector2i) -> Mission:
	return CarpetBombMission.new(p_target)


static func menu_choices(player: Player, unit: Unit) -> Array:
	return [["carpet_bomb", "Carpet Bomb",
		"Pick a tile with something man-made on it, or an enemy hub. Before anyone on the ground moves, flies straight there; if it comes through the battle, it flattens everything man-made on the tile (leaving rubble) or knocks 1 off the health of a hub, FOB or Supply Depot, and does %d damage to every ground unit there (yours too), then flies home that turn and refits for %d turns." % [BOMB_DAMAGE, player.get_refit_turns(unit)], true]]


static func needs_target(_player: Player, _kind: String) -> bool:
	return true


static func target_hint(_player: Player, _kind: String) -> String:
	return "something man-made, or an enemy hub, to bomb"


func get_display_name() -> String:
	return "Carpet Bomb"


func get_kind() -> String:
	return "carpet_bomb"


func get_description() -> String:
	return "Carpet bomb %s at (%d, %d)" % [_what if _what != "" else "structures", target.x, target.y]


func get_progress_text() -> String:
	return "Over (%d, %d) - bombs and flies home at the end of the turn" % [target.x, target.y]


func get_deploying_text() -> String:
	return "Flies out to bomb %s at (%d, %d) at the end of the turn" % [_what, target.x, target.y]


func get_completion_text() -> String:
	var base := DemolitionBuildable.get_damaged_base(unit.map, target, unit.player.id) if unit else {}
	if not base.is_empty() and base["hub"]:
		return "bombed %s (%d/%d health left)" % [_what, base["health"], base["max"]]
	if not base.is_empty():
		return "damaged the %s at (%d, %d) (%d/%d health left)" % [base["name"], target.x, target.y, base["health"], base["max"]]
	return "carpet bombed the %s at (%d, %d)" % [_what, target.x, target.y]


func get_target_hex() -> Variant:
	return target


func get_move_phase() -> MovePhase:
	return MovePhase.AIR


func get_invalid_reason(u: Unit) -> String:
	if not u.flies:
		return "%s can't fly" % u.display_name
	if not u.map.has_tile(target):
		return "off the map"
	var hub := u.map.get_player_at(target)
	if hub:
		if u.player.is_ally(hub):
			return "can't bomb our own hub" if hub == u.player else "can't bomb an ally's hub"
		_what = "the %s's %s" % [Faction.get_colony_name(hub.id).to_lower(), Player.HUB_NAME]  # Saved: the same on every computer.
	else:
		var tile := u.map.get_tile(target)
		_what = DemolitionBuildable.describe(tile)
		if tile.structure_owner != u.player.id and u.map.are_allied(tile.structure_owner, u.player.id):
			return "that belongs to an ally"
	return DemolitionBuildable.new().get_invalid_reason(u.map, target)


## Leaves the hub, but flies only in the air phase (see fly()).
func begin() -> void:
	pass


func prepare() -> void:
	pass


func fly() -> void:
	if phase != Phase.TRAVELLING or unit.engaged:
		return
	unit.fly_to(target)
	on_arrived()


func work() -> void:
	pass


## Bombs away (if there's still something to hit), then home.
func air_return() -> void:
	if unit.hex != target:
		fail("never reached (%d, %d)" % [target.x, target.y])
		return
	var reason := DemolitionBuildable.new().get_invalid_reason(unit.map, target)
	if reason != "":
		fail(reason)
		return
	# On the map the tile changes once the Bomber turns for home, after its
	# flight there and the battle have been shown.
	unit.map.show_as_before(target)
	unit.reveal_when_leaving(target)
	var before := StructureStrikes.snapshot(unit.map, target)
	if before.is_empty():
		before = StructureStrikes.snapshot_flattened(unit.map, target)  # Belts, extractors...
	DemolitionBuildable.new().apply(unit.map, target, unit.player.id)
	var hits := _bomb_units()
	StructureStrikes.record(unit.map, "bomb", target, unit, before, hits)  # For the replay.
	complete()


## BOMB_DAMAGE to every ground unit on the tile (lowest id first);
## the dead are taken out. Returns the hits for the replay: [{"unit",
## "damage", "hp_before", "died"}].
func _bomb_units() -> Array[Dictionary]:
	var hits: Array[Dictionary] = []
	var victims := unit.map.get_units_at(target).filter(func(u: Unit) -> bool:
		return not u.flies and u.health > 0)
	victims.sort_custom(func(a: Unit, b: Unit) -> bool: return a.id < b.id)
	for u: Unit in victims:
		var hp_before := u.health
		if u.player != null and unit.player.is_enemy(u.player):
			unit.player.damage_dealt += mini(BOMB_DAMAGE, u.health)
		u.take_damage(BOMB_DAMAGE)
		hits.append({"unit": u, "damage": BOMB_DAMAGE, "hp_before": hp_before, "died": u.health <= 0})
	for hit in hits:
		if hit["died"]:
			var dead: Unit = hit["unit"]
			dead.player.remove_unit(dead)
	return hits


func to_dict() -> Dictionary:
	var data := super()
	data["what"] = _what
	return data


func load_dict(data: Dictionary) -> void:
	super(data)
	_what = data["what"]

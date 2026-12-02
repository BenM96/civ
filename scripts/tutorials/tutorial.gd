class_name Tutorial
extends RefCounted
## One tutorial tip: a popup that explains something the first time it comes
## up (see Tutorials, which shows them, and Registry.tutorials() for the
## list). Each tip is its own script in scripts/tutorials/ that sets the
## fields below in _init().
##
## A tip is shown once per game, when its `trigger` event happens (see the
## event names in Tutorials) and matches() agrees. The common checks are
## built in - set `after`, `unit_type` or `unlocks` - and a tip with a check
## of its own overrides matches().

## Saved in save files (the tips already seen) - never change one once it's
## in use.
var id := ""
var title := ""
## The text. Paragraphs are separated by a blank line ("\n\n").
var message := ""
## The event that may show it: one of the Tutorials event names, e.g.
## Tutorials.UNIT_TRAINED.
var trigger := ""
## For Tutorials.TIP_CLOSED: the id of the tip this one follows.
var after := ""
## For Tutorials.UNIT_TRAINED: the Unit.UnitType a newly trained unit must
## be, or -1 for any.
var unit_type := -1
## For Tutorials.TECH_RESEARCHED: what the tech must unlock - a unit
## (UnitBlueprint.unit_name), a buildable (Buildable id), a hub building
## (Building id) or a mission kind.
var unlocks := ""


func _init(p_id: String, p_title: String, p_trigger: String, p_message: String) -> void:
	id = p_id
	title = p_title
	trigger = p_trigger
	message = p_message


## Whether this tip should show for `player` (the local player) now that its
## trigger event has happened. `data` is what came with the event (see
## Tutorials.on_event()).
func matches(data: Dictionary, player: Player) -> bool:
	if after != "" and data.get("id", "") != after:
		return false
	if unit_type >= 0:
		var unit: Unit = data.get("unit")
		if unit == null or unit.unit_type != unit_type:
			return false
	if unlocks != "":
		var tech: Tech = data.get("tech")
		if tech == null or not unlocks_it(tech):
			return false
	return true


## Whether `tech` unlocks this tip's `unlocks`.
func unlocks_it(tech: Tech) -> bool:
	return tech.unlocks_unit == unlocks or tech.unlocks_buildable == unlocks \
		or tech.unlocks_mission == unlocks or unlocks in tech.unlocks_buildings


## A picture or animation shown above the text, or null for none. Made
## fresh each time the tip is shown.
func make_illustration() -> Control:
	return null

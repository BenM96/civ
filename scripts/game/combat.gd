class_name Combat
extends RefCounted
## Fighting between colonies, resolved once every unit has moved. Combat
## doesn't go looking for fights itself: the movement phase works out where
## battles broke out and passes them in (see Movement).
##
## A battle starts as an array of hexes where enemies met (its "core"), and
## spreads to every hex right next to them: everyone standing anywhere in
## that area takes part, pooled into one fight whichever hex they're on.
## Battles whose areas overlap are fought as one. Nobody changes hex during
## a battle. Units at a hub (garrisoned, or waiting there) are safe unless
## the hub tile itself is in the core.
##
## One round is fought per turn. Everyone takes part, hurt or not - a unit
## only flees when a hit leaves it at or below half its HP (step 3):
##   1. Each side's units go into a list, in random order - except that
##      civilians always come last (in random order among themselves);
##      military units, aircraft included, are mixed together. A side is
##      a team (Player.team): allied colonies share one list, so they don't
##      get a turn each. The lists are taken highest initiative first - a
##      side's is the highest of its colonies' (Player.get_initiative() -
##      from command points and Initiative techs); sides with the same
##      initiative go in a random order.
##   2. The sides take turns, in that order: each turn, a side's next unit
##      still in the fight fires. A unit killed or broken before its turn
##      came is skipped, and the next one on its side fires instead, so a
##      side never loses its turn while it has units left. A side with no
##      units left to fire is passed over (so the other side's remaining
##      units fire one after another). A side whose initiative is 2 or more
##      above every other side's takes that many turns in a row at the
##      start (2 above: 2 turns, 3 above: 3...; see opening_turns()), then
##      the sides alternate as usual. Every unit fires once, at an enemy
##      unit still in the fight, taking that much HP off it: the attacker's damage against
##      the target's unit type (Unit.damage, Unit.unit_type) - never at an
##      ally (a colony on the same team, Player.team). Armour takes
##      two shots one after the other when its turn comes (Unit.shots_per_turn):
##      the second at the same target if it's still in the fight (each hit
##      can break it - step 3), otherwise at a target picked afresh.
##      Targets: each unit prefers the type it does most damage to, and
##      shoots a random enemy of that type if there is one; otherwise the
##      next most damaged type, and so on. Civilians always come last, so
##      fighters shoot civilians only when nothing else is left
##      (Unit.get_target_preference()). Aircraft always shoot enemy aircraft
##      first (AirUnit). Nobody shoots at a type it does no damage to (a
##      Bomber never fires at ground units).
##   3. A unit hit down to 0 HP or below dies on the spot. One hit leaving it at
##      or below half its max HP (even one already there) breaks it and it
##      flees on the spot. Either way it's out of the
##      fight: it doesn't fire if its turn hadn't come yet, and can't be shot.
##   4. Afterwards the dead are removed, and everyone who fled drops their
##      mission and retreats one tile towards their hub (Unit.break_off());
##      aircraft fly home in the air return phase instead.
## Units still sharing a tile next turn fight again (see Movement).
##
## Sieges: a battle on a tile next to a besieged hub, FOB or depot (its
## ring - see SiegeMission) pulls in the whole ring, so every besieger
## fights. If the defender's own units (or its allies') outside are in it,
## the garrison sallies out too and it's fought - and replayed - as a sally
## (see resolve_sally()). So is a battle that reaches the ring of a base
## whose garrison is ordered to sally out this turn (see Sallies): the
## order is used up there, so it's one battle, not two. (Its reach is wider
## then: a battle on a tile next to the ring pulls the ring in too.)
##
## Each battle also comes back as a report - plain data describing who was
## there and every shot, in order - so the game can replay it (BattleView):
##   {"core": [Vector2i] (where enemies met), "hexes": [Vector2i] (the core
##    and every tile around it), "message": String,
##    "units": {unit id: {"name", "type", "short", "silhouette", "shot", "unit_type", "faction",
##                        "color", "hex", "home",
##                        "hp", "max_hp"}},   # As they were before the battle.
##    "initiative": {faction: int} (its side's, before the battle - allies
##                  show the same), "sides": {faction: side} (allies share one),
##    "opening": int (turns in a row the side that fires first takes at the
##               start - see opening_turns()),
##    "events": [{"type": "shot", "from": id, "to": id, "damage": int,
##                 "hp": int (target's HP after), "result": "hit",
##                 "broken" or "dead"}],
##    "fled_to": {unit id: Vector2i} (where each unit that broke ran to)}
##
## The dice are seeded from the map seed, the turn and the battle, so the
## same game always plays out the same way.
##
## An assault on an FOB or Supply Depot (see Assaults, resolve_assault())
## is fought differently: the defenders are unbreakable - they never break,
## they stand their ground until they die - and rounds are fought one after
## another, straight away in the same turn, until one side has nobody left
## in the fight: there's always a winner. (If neither side can hurt the
## other at all, the attackers give up and withdraw.)
## Its report is a battle report with "kind": "assault" and the extra keys
## listed at resolve_assault().



## Fights every battle in `battles`: an Array of battles, each an Array of
## hexes as [x, y] (see Movement). Returns a report for each (see above).
static func resolve(map: HexMap, battles: Array, turn: int) -> Array[Dictionary]:
	var reports: Array[Dictionary] = []
	var areas := _battle_areas(map, battles)
	for i in areas.size():
		var core: Array[Vector2i] = areas[i][0]
		var hexes: Array[Vector2i] = areas[i][1]
		var rng := RandomNumberGenerator.new()
		rng.seed = hash([map.last_seed, turn, i])
		var sides := _sides_on(map, hexes, core)
		var sally := _sally_for(map, areas[i][2], sides)
		if not sally.is_empty():
			var owner: Player = sally["owner"]
			var at: Vector2i = sally["at"]
			owner.fobs.sallies.erase(at)  # An ordered sally is fought here, not again after (see Sallies).
			reports.append(resolve_sally(map, at, owner, owner.fobs.get_sally_units(at), turn, hexes))
			continue
		var report := {"core": core, "hexes": hexes, "units": _describe_units(sides), "events": []}
		_add_initiative(report, sides)
		var fled := _fight(sides, rng, report["events"])
		var dead: Array[Unit] = []
		for side in sides:
			for u: Unit in sides[side]:
				if u.health <= 0:
					dead.append(u)
		report["message"] = "Battle at %s: %s" % [_describe_hexes(core), _describe_outcome(report["events"], dead, fled)]
		reports.append(report)
		for u in dead:
			u.player.remove_unit(u)
		break_off_all(report, fled)
	for report in reports:
		report["tiles"] = StructureStrikes.snapshot_battle(map, report)  # For the replay.
	return reports


## Sends every unit in `fled` off (Unit.break_off()) and notes in `report`
## where each actually ran to - "fled_to": {unit id: Vector2i} - so the
## replay can show it running that way (see BattleView._flee()).
static func break_off_all(report: Dictionary, fled: Array[Unit]) -> void:
	var fled_to: Dictionary = report.get_or_add("fled_to", {})
	for u in fled:
		u.break_off()
		fled_to[u.id] = u.hex


## Each battle's area: [core, hexes] - the core hexes where enemies met, and
## those plus every tile next to them. Battles whose areas overlap are
## merged, so no unit fights twice in a turn. Sorted, so every computer
## fights them in the same order.
static func _battle_areas(map: HexMap, battles: Array) -> Array:
	var areas: Array = []
	var besieged := _besieged_targets(map)
	for battle: Array in battles:
		var core := {}
		var area := {}
		var sieges := {}  # Besieged targets whose ring the battle is on (or reaches).
		for data in battle:
			var h := SaveGame.hex_from_data(data)
			core[h] = true
			area[h] = true
			for n in Hex.neighbors(h):
				if map.has_tile(n):
					area[n] = true
			for target: Vector2i in besieged:
				if Hex.distance(h, target) <= besieged[target]:
					sieges[target] = true
		for target: Vector2i in sieges:  # The whole ring joins in.
			area[target] = true
			for n in Hex.neighbors(target):
				if map.has_tile(n):
					area[n] = true
		areas.append([core, area, sieges])
	# Merge overlapping areas until none overlap.
	var merged := true
	while merged:
		merged = false
		for i in areas.size():
			for j in range(i + 1, areas.size()):
				var a: Dictionary = areas[i][1]
				var b: Dictionary = areas[j][1]
				if a.keys().any(func(h: Vector2i) -> bool: return b.has(h)):
					areas[i][0].merge(areas[j][0])
					a.merge(b)
					areas[i][2].merge(areas[j][2])
					areas.remove_at(j)
					merged = true
					break
			if merged:
				break
	var result: Array = []
	for entry: Array in areas:
		result.append([_sorted_hexes(entry[0]), _sorted_hexes(entry[1]), _sorted_hexes(entry[2])])
	result.sort_custom(func(x: Array, y: Array) -> bool: return Hex.less(x[0][0], y[0][0]))
	return result


## Every hub, FOB or depot being besieged (see SiegeMission.is_besieging()):
## hex -> how far from it a battle pulls its ring in: 1 (a battle on the
## ring), or 2 when its garrison is ordered to sally out (a battle next to
## the ring too - see the top of this file).
static func _besieged_targets(map: HexMap) -> Dictionary:
	var result := {}
	for u in map.get_units_in_world():
		if u.mission is SiegeMission and (u.mission as SiegeMission).is_besieging():
			var at := (u.mission as SiegeMission).target
			if not result.has(at):
				var owner := _base_owner(map, at)
				result[at] = 2 if owner != null and owner.fobs.is_sallying(at) else 1
	return result


## The colony whose hub, FOB or depot is at `at`, or null.
static func _base_owner(map: HexMap, at: Vector2i) -> Player:
	var hub := map.get_player_at(at)
	return hub if hub else map.players.get(map.get_tile(at).structure_owner)


## Whether a battle on the ring of the besieged targets `sieges` (sorted)
## with `sides` becomes a sally: the first whose garrison is ordered to
## sally out (see Sallies), or whose owner (or an ally) has units out in it.
## {"at": hex, "owner": Player}, or {}.
static func _sally_for(map: HexMap, sieges: Array, sides: Dictionary) -> Dictionary:
	for at: Vector2i in sieges:
		var owner := _base_owner(map, at)
		if owner == null or owner.collapsed:
			continue
		if owner.fobs.is_sallying(at) and owner.fobs.get_sally_refusal(at) == "":
			return {"at": at, "owner": owner}
		for side in sides:
			if (side == owner.id or map.are_allied(side, owner.id)) and not sides[side].is_empty():
				return {"at": at, "owner": owner}
	return {}


static func _sorted_hexes(hex_set: Dictionary) -> Array[Vector2i]:
	var hexes: Array[Vector2i] = []
	hexes.assign(hex_set.keys())
	hexes.sort_custom(Hex.less)
	return hexes


## Everyone out on the map standing on any of `hexes`, as {faction: [Unit]},
## each side in unit id order. Units on a hub tile outside the `core` are
## left out (safe at home), as are QRF units inside an FOB outside the core
## (like a hub, an FOB's units only fight an enemy on the FOB itself).
static func _sides_on(map: HexMap, hexes: Array[Vector2i], core: Array[Vector2i]) -> Dictionary:
	var sides := {}
	for u in map.get_units_in_world():
		if not u.fights or not u.hex in hexes:
			continue
		if u.is_inside_fob() and not u.hex in core:
			continue
		if not u.hex in core and map.get_player_at(u.hex) != null:
			continue
		if not sides.has(u.player.id):
			sides[u.player.id] = []
		sides[u.player.id].append(u)
	for side in sides:
		sides[side].sort_custom(func(a: Unit, b: Unit) -> bool: return a.id < b.id)
	return sides


## Every unit in the battle as it is before the fight, for the report.
static func _describe_units(sides: Dictionary) -> Dictionary:
	var all: Array[Unit] = []
	for side in sides:
		for u: Unit in sides[side]:
			all.append(u)
	return describe_units(all)


## `list` as a report's "units" (see the top of this file): unit id ->
## what it looks like and its HP now.
static func describe_units(list: Array[Unit]) -> Dictionary:
	var units := {}
	for u in list:
		units[u.id] = {
			"name": u.display_name,
			"type": u.unit_name,
			"short": u.get_short_label(),
			"silhouette": u.silhouette,
			"shot": u.shot,
			"unit_type": u.unit_type,
			"faction": u.player.id,
			"color": u.body_color,
			"hex": u.hex,
			"home": u.player.hex,
			"hp": u.health,
			"max_hp": u.max_health,
		}
	return units


## An assault (see the top of this file): `attackers` storm the structure
## at `target` (a hub, FOB or depot, described by `what`, e.g. "Pink
## colony's FOB"), whose
## `defenders` are inside it (unbreakable). Fights rounds until one side is
## out of the fight, removes the dead and sends the broken off, and returns
## the report: a battle report plus "kind": "assault", "structure":
## Structure.Type (NONE for a hub), "hub": true for a hub, "owner":
## defending faction, "attacker": attacking faction, "unbreakable": [defender ids], "won": true if the attackers
## took it (every defender dead, an attacker still fighting).
static func resolve_assault(map: HexMap, target: Vector2i, attackers: Array[Unit], defenders: Array[Unit],
		what: String, turn: int) -> Dictionary:
	var tile := map.get_tile(target)
	var hub := map.get_player_at(target)
	var owner_faction := hub.id if hub else tile.structure_owner
	var attacker_faction := attackers[0].player.id
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([map.last_seed, turn, "assault", target])
	var by_id := func(a: Unit, b: Unit) -> bool: return a.id < b.id
	attackers.sort_custom(by_id)
	defenders.sort_custom(by_id)
	var sides := {attacker_faction: attackers.duplicate()}
	if not defenders.is_empty():
		sides[owner_faction] = defenders.duplicate()
	var core: Array[Vector2i] = [target]
	var hexes: Array[Vector2i] = [target]
	for u in attackers:
		if not u.hex in hexes:
			hexes.append(u.hex)
	var report := {"kind": "assault", "core": core, "hexes": hexes,
		"units": _describe_units(sides), "events": [], "structure": tile.structure,
		"owner": owner_faction, "attacker": attacker_faction, "hub": hub != null,
		"unbreakable": defenders.map(func(u: Unit) -> int: return u.id)}
	_add_initiative(report, sides)
	var fled: Array[Unit] = []
	while sides.size() > 1:
		var hp_before := _total_health(sides)
		fled.append_array(_fight(sides, rng, report["events"], defenders))
		if _total_health(sides) == hp_before:
			# Nobody could hurt anybody: the attackers give up.
			for u: Unit in attackers:
				if u.health > 0 and not u in fled:
					fled.append(u)
			sides.erase(attacker_faction)
			break
		# Whoever's left fights on.
		for side in sides.keys():
			sides[side] = sides[side].filter(func(u: Unit) -> bool: return u.health > 0 and not u in fled)
			if sides[side].is_empty():
				sides.erase(side)
	var won := sides.has(attacker_faction) and sides.size() == 1
	report["won"] = won
	var dead: Array[Unit] = []
	for u in attackers + defenders:
		if u.health <= 0:
			dead.append(u)
	var outcome := "taken by %s" % Faction.get_display_name(attacker_faction).to_lower() if won else "held"
	report["message"] = "Assault on %s at (%d, %d): %s%s" % [what, target.x, target.y, outcome,
		"" if report["events"].is_empty() else " - " + _describe_outcome(report["events"], dead, fled)]
	for u in dead:
		u.player.remove_unit(u)
	break_off_all(report, fled)
	return report


## A sally (see Sallies): `sallying` (`owner`'s units from inside its
## besieged hub or base at `h`) come out and fight everyone out on the
## tiles around it (and, when a battle on its ring set it off - see
## resolve() - on that battle's `battle_hexes`) - one round, as a normal battle (anyone can break). The
## dead are removed; survivors of the garrison (broken or not) are back
## inside, and anyone else who broke runs home - a besieger that does drops
## its siege. If it's a draw (both sides still have someone in the fight),
## the owner's units that were out there go inside too (Unit.take_shelter()).
## Returns the report: a battle report plus "kind": "sally",
## "owner", "hub": true for a hub, "structure", "sallying": [their ids]
## and "went_in": [ids of those who went in after a draw].
static func resolve_sally(map: HexMap, h: Vector2i, owner: Player, sallying: Array[Unit], turn: int,
		battle_hexes: Array[Vector2i] = []) -> Dictionary:
	var hexes: Array[Vector2i] = [h]
	for n in Hex.neighbors(h):
		if map.has_tile(n):
			hexes.append(n)
	for n in battle_hexes:
		if not n in hexes:
			hexes.append(n)
	hexes.sort_custom(Hex.less)
	var core: Array[Vector2i] = [h]
	map.sallied_from[h] = true  # The besiegers lose this turn's work (see SiegeMission.work()).
	var sides := _sides_on(map, hexes, core)
	sides.erase(owner.id)  # Ours out there join the garrison's side.
	var ours: Array = sallying.duplicate()
	for u in map.get_units_in_world():
		if u.player == owner and u.fights and u.hex in hexes and not u.is_inside_fob() and not u in ours \
				and (u.hex == h or map.get_player_at(u.hex) == null):
			ours.append(u)
	ours.sort_custom(func(a: Unit, b: Unit) -> bool: return a.id < b.id)
	sides[owner.id] = ours
	var tile := map.get_tile(h)
	var report := {"kind": "sally", "core": core, "hexes": hexes, "units": _describe_units(sides), "events": [],
		"owner": owner.id, "hub": map.get_player_at(h) == owner, "structure": tile.structure,
		"sallying": sallying.map(func(u: Unit) -> int: return u.id)}
	_add_initiative(report, sides)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([map.last_seed, turn, "sally", h, battle_hexes.size()])
	var fled: Array[Unit] = []
	if sides.size() > 1:
		fled = _fight(sides, rng, report["events"])
	var dead: Array[Unit] = []
	for side in sides:
		for u: Unit in sides[side]:
			if u.health <= 0:
				dead.append(u)
	var what := Player.HUB_NAME if report["hub"] else Structure.get_display_name(tile.structure)
	var ran_out: Array[Unit] = []
	ran_out.assign(fled.filter(func(u: Unit) -> bool: return not u in sallying))
	var ran_in := fled.filter(func(u: Unit) -> bool: return u in sallying)
	report["message"] = "Sally out from %s's %s at (%d, %d): %s%s" % [Faction.get_colony_name(owner.id), what, h.x, h.y,
		_describe_outcome(report["events"], dead, ran_out) if not report["events"].is_empty() else "nobody to fight",
		"" if ran_in.is_empty() else ". Broke and ran back inside: " + ", ".join(ran_in.map(func(u: Unit) -> String: return u.display_name))]
	if sallying.any(func(u: Unit) -> bool: return u.health > 0):
		report["message"] += ". The garrison is back inside"
	# A draw - both sides still have someone in the fight: the defenders who
	# were already out there go in with the garrison (into the hub, or on
	# Garrison in an FOB or depot - those that can't stay out).
	var standing := func(u: Unit) -> bool: return u.health > 0 and not u in fled
	var enemies_left := false
	for side in sides:
		if side != owner.id and sides[side].any(func(u: Unit) -> bool: return not owner.is_ally(u.player) and standing.call(u)):
			enemies_left = true
	var went_in: Array[Unit] = []
	if enemies_left and ours.any(standing):
		for u: Unit in ours:
			if standing.call(u) and not u in sallying and not u.flies \
					and (report["hub"] or u.can_take(GuardMission.kind_name())):
				went_in.append(u)
	report["went_in"] = went_in.map(func(u: Unit) -> int: return u.id)
	if not went_in.is_empty():
		report["message"] += ". A draw: %s went inside too" % ", ".join(went_in.map(func(u: Unit) -> String: return u.display_name))
	for u in dead:
		u.player.remove_unit(u)
	var ran: Array[Unit] = []
	ran.assign(fled.filter(func(u: Unit) -> bool: return not u in sallying))
	break_off_all(report, ran)
	for u in went_in:
		u.take_shelter(h)
	return report


## Every unit's HP in `sides` added up.
static func _total_health(sides: Dictionary) -> int:
	var total := 0
	for side in sides:
		for u: Unit in sides[side]:
			total += maxi(u.health, 0)
	return total


## One round of fire (see the top of this file), recording each step in
## `events`. `sides`: faction -> its units; allies are pooled into one side
## (see _team_sides()). Returns the units that fled.
## Units in `unbreakable` never break (see resolve_assault()).
static func _fight(sides: Dictionary, rng: RandomNumberGenerator, events: Array, unbreakable: Array[Unit] = []) -> Array[Unit]:
	var fled: Array[Unit] = []
	var teams := _team_sides(sides)  # Allies share one list.
	if teams.size() > 1:
		for side in teams:
			for u: Unit in teams[side]:
				u.fought_this_turn = true  # No progress on a siege or demolition this turn.
	var order := _side_order(teams, rng)
	# Side -> index in its list of the next unit to fire.
	var next := {}
	for side in order:
		SeededRandom.shuffle(teams[side], rng)
		_civilians_last(teams[side])
		next[side] = 0
	# A big enough initiative lead takes extra turns at the start (the side
	# that fires first already has one in the first round).
	for k in opening_turns(_initiatives(teams)) - 1:
		_take_turn(order[0], teams, order, next, rng, fled, events, unbreakable)
	var fired := true
	while fired:
		fired = false
		for side in order:
			if _take_turn(side, teams, order, next, rng, fled, events, unbreakable):
				fired = true
	return fled


## One turn for `side`: its next unit still in the fight fires (`next`:
## side -> index of its next unit). Units killed or broken before their
## turn came are skipped - the next one on the side fires in their place.
## Returns false if the side has nobody left to fire.
static func _take_turn(side: Variant, sides: Dictionary, order: Array, next: Dictionary,
		rng: RandomNumberGenerator, fled: Array[Unit], events: Array, unbreakable: Array[Unit] = []) -> bool:
	var list: Array = sides[side]
	var i: int = next[side]
	while i < list.size() and ((list[i] as Unit).health <= 0 or list[i] in fled):
		i += 1
	next[side] = i + 1
	if i >= list.size():
		return false
	var attacker: Unit = list[i]
	# Armour fires twice in a row (Unit.shots_per_turn), at the same target
	# again if it's still in the fight (each hit gives it its chance to break).
	var last: Unit = null
	for shot in attacker.shots_per_turn:
		last = _fire(attacker, sides, order, side, rng, fled, events, unbreakable, last)
		if last == null:
			break
	return true


## How many turns in a row the side with the most initiative takes at the
## start of a battle: its lead over the next highest side, at least 1 (a
## lead of 0 or 1 just means firing first). `initiative`: side -> int.
static func opening_turns(initiative: Dictionary) -> int:
	if initiative.size() < 2:
		return 1
	var values := initiative.values()
	values.sort()
	values.reverse()
	return maxi(1, int(values[0]) - int(values[1]))


## `attacker` fires one shot at a random enemy still in the fight, of the
## type it most prefers to shoot (see Unit.pick_preferred_targets()) - or at
## `again` (the unit its last shot hit) if that's still in the fight and it
## can hurt it. Returns the unit shot, or null if there was nobody to shoot.
static func _fire(attacker: Unit, sides: Dictionary, order: Array, side: Variant,
		rng: RandomNumberGenerator, fled: Array[Unit], events: Array, unbreakable: Array[Unit] = [],
		again: Unit = null) -> Unit:
	var targets: Array[Unit] = []
	for other in order:
		if attacker.player.is_ally(sides[other][0].player):  # Ourselves, or an ally.
			continue
		for u: Unit in sides[other]:
			if u.health > 0 and not u in fled:
				targets.append(u)
	# Only at enemies it can hurt (a Bomber's guns can't touch ground units).
	var hurtable: Array[Unit] = []
	for u in targets:
		if attacker.get_damage_against(u) > 0:
			hurtable.append(u)
	targets = hurtable
	if targets.is_empty():
		return null
	var target: Unit
	if again != null and again in targets:
		target = again
	else:
		targets = attacker.pick_preferred_targets(targets)
		target = targets[rng.randi_range(0, targets.size() - 1)]
	var amount := attacker.get_damage_against(target)
	if target.player != attacker.player:
		attacker.player.damage_dealt += mini(amount, target.health)
	target.take_damage(amount)
	var result := "hit"
	if target.health <= 0:
		result = "dead"
	elif target.is_broken() and not target in unbreakable:
		result = "broken"
		fled.append(target)
	events.append({"type": "shot", "from": attacker.id, "to": target.id,
		"damage": amount, "hp": target.health, "result": result})
	return target


## The sides of a battle whose colonies are `sides` (faction -> units):
## colonies on the same team (Player.team) are one side, with one list of
## units between them, keyed by the lowest faction id on it. Each side's
## list is new; the colonies' own are left as they are.
static func _team_sides(sides: Dictionary) -> Dictionary:
	var teams := {}
	var key_of_team := {}
	var factions: Array = sides.keys()
	factions.sort()
	for faction in factions:
		var list: Array = sides[faction]
		if list.is_empty():
			continue
		var team: int = (list[0] as Unit).player.team
		if not key_of_team.has(team):
			key_of_team[team] = faction
			teams[faction] = []
		teams[key_of_team[team]].append_array(list)
	return teams


## A side's initiative: the highest of its colonies' (Player.get_initiative()).
static func _side_initiative(list: Array) -> int:
	var best := 0
	var seen := {}
	for u: Unit in list:
		if not seen.has(u.player):
			var value := u.player.get_initiative()
			best = value if seen.is_empty() else maxi(best, value)
			seen[u.player] = true
	return best


## Each of `teams`' (see _team_sides()) initiative: side -> int.
static func _initiatives(teams: Dictionary) -> Dictionary:
	var result := {}
	for side in teams:
		result[side] = _side_initiative(teams[side])
	return result


## Notes for the replay each colony's initiative - its side's, so allies
## show the same - ("initiative": faction -> int), which side it's on
## ("sides": faction -> side key, see _team_sides()), and how many turns
## in a row the side firing first opens with ("opening").
static func _add_initiative(report: Dictionary, sides: Dictionary) -> void:
	var teams := _team_sides(sides)
	var by_side := _initiatives(teams)
	var initiative := {}
	var side_of := {}
	for side in teams:
		for u: Unit in teams[side]:
			initiative[u.player.id] = by_side[side]
			side_of[u.player.id] = side
	report["initiative"] = initiative
	report["sides"] = side_of
	report["opening"] = opening_turns(by_side)


## The sides (see _team_sides()) in the order they fire: highest initiative
## first, ties in a random order.
static func _side_order(sides: Dictionary, rng: RandomNumberGenerator) -> Array:
	var order: Array = sides.keys()
	order.sort()
	SeededRandom.shuffle(order, rng)
	var initiative := _initiatives(sides)
	# Stable insertion sort, so ties keep their shuffled order.
	for i in range(1, order.size()):
		var j := i
		while j > 0 and initiative[order[j]] > initiative[order[j - 1]]:
			var swap: Variant = order[j]
			order[j] = order[j - 1]
			order[j - 1] = swap
			j -= 1
	return order


## Moves the civilians in `list` to the back, keeping the order otherwise
## (military units, aircraft included, stay mixed).
static func _civilians_last(list: Array) -> void:
	var military := list.filter(func(u: Unit) -> bool: return u.unit_type != Unit.UnitType.CIVILIAN)
	var civilians := list.filter(func(u: Unit) -> bool: return u.unit_type == Unit.UnitType.CIVILIAN)
	list.assign(military + civilians)


## e.g. "(3, 4), (4, 4)"
static func _describe_hexes(hexes: Array[Vector2i]) -> String:
	var parts: PackedStringArray = []
	for h in hexes:
		parts.append("(%d, %d)" % [h.x, h.y])
	return ", ".join(parts)


## e.g. "Your colony lost 1 Infantry; Pink colony lost 1 Builder. Fled:
## Infantry 2 (Pink colony)"
static func _describe_outcome(events: Array, dead: Array[Unit], broken: Array[Unit]) -> String:
	var hits := 0
	for e: Dictionary in events:
		if e["type"] == "shot" and e["damage"] > 0:
			hits += 1
	if dead.is_empty() and broken.is_empty():
		return "nobody fell (%d hit(s) landed)" % hits if hits > 0 else "no damage done"
	var text := _describe_losses(dead) if not dead.is_empty() else "nobody died"
	if not broken.is_empty():
		var fled: PackedStringArray = []
		for u in broken:
			fled.append("%s (%s)" % [u.display_name, u.player.get_display_name()])
		text += ". Broke and fled: " + ", ".join(fled)
	return text


## e.g. "Your colony lost 2 Infantry; Rival colony lost 2 Infantry, 1 Miner"
static func _describe_losses(dead: Array[Unit]) -> String:
	# faction -> {unit_name -> count}
	var losses := {}
	for u in dead:
		var faction := u.player.id
		if not losses.has(faction):
			losses[faction] = {}
		losses[faction][u.unit_name] = losses[faction].get(u.unit_name, 0) + 1
	var parts: PackedStringArray = []
	for faction in losses:
		var counts: PackedStringArray = []
		for unit_name in losses[faction]:
			counts.append("%d %s" % [losses[faction][unit_name], unit_name])
		parts.append("%s lost %s" % [Faction.get_display_name(faction), ", ".join(counts)])
	return "; ".join(parts)

# How the game fits together

This covers how the code is laid out, what happens when a game starts, and
what happens each turn. The last part is a list of tidy-up ideas found while
working this out. The README says what the game does. This file says where
the code that does it lives.

---

## 1. The scene

There is one scene, `scenes/main.tscn`. Everything else is made in code.

```
Main (Node2D)          scripts/game/game.gd         Game: builds the world, wires everything up
├── HexMap (Node2D)    scripts/map/hex_map.gd       the tiles, pathfinding, drawing the map
│   └── chunks         scripts/map/hex_map_chunk.gd  (made in code: one per 8x8 block, 2 layers)
├── Players (Node2D)   (empty in the scene)
│   └── Player x5      scripts/core/player.gd       added by Game: one per colony, drawn as its hub
│       └── Unit xN    scripts/units/...            each unit is a child node of its Player
├── HexOverlay         scripts/map/hex_overlay.gd   hover, path preview, target markers
├── Camera             scripts/game/camera_controller.gd
├── Hud (CanvasLayer)  scripts/ui/hud.gd            the whole UI, built in code
└── TurnManager (Node) scripts/game/turn_manager.gd added by Game in _setup_turns()
```

`Orders`, `AiController`, `Attention`, `Movement`, `Combat`, `SaveGame`
and every mission, room, building, buildable and tech are `RefCounted`
objects, not nodes.

---

## 2. The folders and how they depend on each other

```
                 ┌──────────────────────────────────────────┐
   input ──►     │  game/   Game  (the controller / glue)   │ ◄── signals ──  ui/  Hud + panels
                 │          TurnManager, Attention, Notices │                    (never changes
                 └───────┬──────────────────┬───────────────┘                     state itself)
                         │ orders           │ end_turn()
                         ▼                  ▼
   ai/ AiController ──► game/Orders  ──►  core/Player  ◄──────────►  units/Unit
     (same orders as                      (one colony:                 (one unit; holds
      the human)                           stockpile, units, rooms,     its Mission)
                                           research, network...)            │
                                              │      │                      ▼
                                              │      └─► rooms/   buildings/     missions/
                                              │          techs/   structures/    (what a unit
                                              ▼                                   goes out to do)
                                          map/ HexMap, HexTile, Terrain, ResourceDeposit
                                          resources/ (one file per resource)
                                          core/ Hex (hex maths), Faction (names/colours)
```

What each folder is for:

| Folder | What's in it | Depends on |
|---|---|---|
| `core/` | `Player` (a colony and its hub), `Hex` (axial hex maths), `Faction` (colony names/colours) | almost everything |
| `game/` | `Game` (setup and glue), `TurnManager` (the turn loop), `Orders` (the only way to change state), `Movement` and `Combat` (the movement phase and battles), `Attention` (what's waiting on the player), `Notices` (banner texts), `SaveGame`, `CameraController` | everything |
| `map/` | `HexMap` (tiles, generation, pathfinding, drawing), `HexTile`, `Terrain`, `ResourceDeposit`, `UnitStackLayout`, `HexOverlay`, `HexMapChunk` | `core/`, `structures/`, `resources/` |
| `resources/` | One `ResourceType` per resource: where it spawns, what it yields, its icon | `map/` |
| `structures/` | `Structure` (the list of tile structure types) and a `Buildable` per thing a Builder makes (foundation, bridge, belt, extractor, command point, FOB, plus the demolition and FOB-repair "buildables") | `map/`, `core/` |
| `units/` | `Unit` base, `UnitBlueprint` (what a hub can train), and one file per unit in `civilian/`, `infantry/`, `armour/`, `air/` | `missions/`, `core/`, `map/` |
| `missions/` | `Mission` base, one file per mission kind (each holding its own kind name, menu entries and target hint), and `MissionRegistry` (the list of them) | `units/`, `map/`, `core/`, `structures/` |
| `rooms/` | `Room` base plus one file per hub room. Rooms decide what happens to units at home (healing, refitting, waiting) | `units/`, `core/` |
| `buildings/` | `Building` base plus hub buildings (Greenhouse, Barracks...). Mostly data; the Greenhouse produces | `core/` |
| `techs/` | `Tech`, `TechList` (finds every tech by scanning `tier_N/` folders), `TechTrees` (deals them into 3 trees from the map seed) | read through `Player` |
| `ai/` | `AiController`: plays a colony by sending `Orders` | `game/Orders` and read-only use of everything |
| `ui/` | `Hud` (frame, bars, popups, log), one `HudPanel` per section, `BattleView` (battle replay), `UiStyle`, `TopBarIcon` | reads everything, writes nothing |
| `tools/` | `generate_tech_doc.gd` (writes TECHS.md) | `techs/` |
| `disabled/` | Removed units and techs kept for later. Godot ignores it | - |

### The rules the code follows

1. **Only `Orders.submit()` changes the game between turns.** The HUD emits
   a signal, `Game` turns it into an order dictionary and calls
   `_submit()`. The AI calls `orders.submit()` directly. Either way
   `Orders` checks the order and calls `Player`. Orders are plain data, so
   network play could be added later.
2. **Only `TurnManager.end_turn()` moves time forward.** It calls the turn
   steps on every `Player`, and each `Player` passes them on to its units,
   rooms and buildings.
3. **The UI only reads.** Panels read `Player`/`Unit` and emit signals.
   They refresh when `Player` emits `units_changed`,
   `inventory_changed` and so on.
4. **Each kind of thing has its own file** (unit, mission, room, building,
   buildable, resource, tech), and a list registers it (see section 6).

---

## 3. Setting up a game (`Game._ready()`)

```
Game._ready()
│
├─ new game ─► _new_world()                       (up to WORLD_TRIES = 20 maps)
│              ├─ _generate_world()               (up to 20 tries)
│              │   ├─ HexMap.generate()           noise → terrain, scatter deposits, build pathfinding + chunks
│              │   └─ _pick_hub_spots(5)          biggest landmass, ≥10 apart, ≥5 from the edge
│              ├─ HexMap.clear_deposits_around()  no deposit right next to a hub
│              ├─ HexMap.guarantee_deposits_near()   every resource within 4 tiles
│              ├─ HexMap.place_remote_deposits()  Electrum: far from everyone, ≤20 from each hub
│              │                                  (failure → try a new map)
│              ├─ HexMap.place_control_points()   one per colony, 5–10 tiles out
│              └─ _create_player() ×5             Player.new → place() on map → Miner + Greenhouse
│                                                 (Player._init made its blueprints, buildables,
│                                                  rooms and building types)
│
├─ load game ─► _load_world(save)                 HexMap.load_dict, then Player.new/place/load_dict
│                                                 (Player.load_dict rebuilds units and missions)
│
├─ TechTrees.new(map seed) → shared by every Player
├─ pick local_player (first human) → Faction.local_faction
├─ Orders.new(map, players)
├─ AiController.new() for each AI colony that hasn't collapsed
├─ _setup_turns()  → makes TurnManager + Attention, connects turn signals to Game
├─ UnitStackLayout.arrange(map)
├─ connect HUD signals → Orders (~20 lambdas), Player signals → HUD
└─ camera to hub, HUD shows turn/inventory, first log line
```

---

## 4. A turn

### 4a. While the turn is open (the player plans)

* Every frame, `TurnManager._process()` lets **one AI** plan
  (`AiController.take_turn()`), so the AIs' work is spread over frames.
* `Game._process()` refreshes the Next button and "Waiting on you" list
  (from `Attention`) every 0.2 s, and updates the hover info and path
  preview.
* Player clicks → HUD signal → `Game` → `Orders.submit()` → `Player`.
  Giving a mission: `Player.assign_mission()` pays the cost into
  `unit.materials`, sets the unit to `DEPLOYING` and moves it to the
  Airlock (or the QRF room).
* If auto-skip is on and `Attention` reports nothing waiting, nobody is
  in enemy territory, and something is under way, `_process()` ends the
  turn by itself.

### 4b. Ending the turn (`TurnManager.end_turn()`)

| # | Step | Calls | What happens |
|---|---|---|---|
| 1 | Orders | `AiController.take_turn()` | Any AI that hasn't planned yet plans now |
| 2 | Set out | `Player.start_units_turn()` → `Unit.start_turn()` | Movement points refreshed. `DEPLOYING` → `ON_MISSION` + `Mission.begin()` (plans the route). Units already out: `Mission.prepare()`. Escorts go last (`sets_out_last()`) |
| 3 | Movement + combat | `Movement.run()` → `Combat.resolve()` | Units are sorted by `Mission.get_move_phase()`. Battles already in progress are found first. Then **AIR** (`Mission.fly()`), **INTERCEPT**, **NORMAL** (tick by tick, meeting or crossing an enemy starts a battle), **REACTION** (QRF: `Mission.react()`). Battles are merged and fought one round each. Returns plain-data reports for the replay |
| 4 | Air return | `Movement.return_aircraft()` → `Unit.return_from_air()` → `Mission.air_return()` | Carpet bombs drop, then every aircraft flies home |
| 5 | Layout | `UnitStackLayout.arrange()` | Icons on shared tiles are spread out |
| 6 | Work | `Player.units_work()` → `Unit.do_work()` → `Mission.work()` | Units that didn't move this turn build, harvest, demolish or capture |
| 7 | Production | `Player.produce()` | Extractors deliver, buildings produce |
| 8 | Hub | `Player.run_hub()` | Research finishes, buildings finish, training moves on, `Room.process_turn()` (heal, refit, wait timers), FOB healing, regroup check, `repeat_orders()` (duties are taken up again, regroup joins, repeats, builder group) |
| 9 | Starvation | `Player.starve()` | Biomass production below zero: one unit dies (seeded RNG) |
| 10 | Victory | `_winners()`, `Player.is_wiped_out()` | Control-point win, eliminations |
| 11 | Next turn | `Player.finish_turn()` | Network recalculated, `turn += 1`, `Attention.new_turn()` |

Then come the signals, in this order: `turn_started`, `battles_fought`,
`unit_starved`, `colonies_eliminated`, `win_goal_reached`. `Game` handles
them:

```
turn_started      → HUD turn/inventory, _check_intruders(), queue notices
battles_fought    → _show_battles(): hold results on the map, wait for moves to animate,
                    camera to each battle we were in, Hud.play_battle() (BattleView), reveal results
                    → then the starvation popup → then the notice banners
unit_starved      → popup (after the replays)
colonies_eliminated → game over, or collapse the rival (+ popup if we killed its hub)
win_goal_reached  → win popup (play can go on)
```

The game state is final the moment `end_turn()` returns. Everything after
that (animations, replays, banners) only shows what already happened.
`Unit.hold_battle_results` and `hold_air_return` stop the map giving away
the results before the replay.

### 4c. A unit's life

```
            assign_mission()                   start_turn()                mission complete/failed,
 IN_HUB ─────────────────────► DEPLOYING ───────────────────► ON_MISSION ──or broke in battle──► RETURNING
 (a room:                      (Airlock / QRF room;           (begin → prepare → travel →              │
  Mission Briefing,             cancel = refund)               on_arrived → work... )                  │
  Med Bay, Garage,                                                                                     │
  quarters...)  ◄──────────────── _on_unit_returned(): unload cargo, refund materials, ◄───────────────┘
                                  choose room (heal / refit / Mission Briefing)
                                  → run_hub().repeat_orders() may send it out again
```

---

## 5. Where common changes go

| To add... | Write | Then register it in |
|---|---|---|
| A unit | `scripts/units/<type>/<name>.gd` (set everything in `_init()`) | the list in `Player._init()` |
| A mission | `scripts/missions/<name>_mission.gd`, with its static mission info (`kind_name()`, `create()`, `menu_choices()`, `needs_target()`, `target_hint()`) | `MissionRegistry.all()`, and the unit's `allowed_missions` |
| A map structure | `scripts/structures/<name>_buildable.gd` + a `Structure.Type` value | `Player._init()` **and** `Structure._create_all()`, plus a `_draw_<name>()` in `HexMap._draw_features()` |
| A hub building | `scripts/buildings/<name>.gd` | `Building.create_all()` |
| A room | `scripts/rooms/<name>_room.gd` | `Room.create_all()` |
| A resource | `scripts/resources/<name>_resource.gd` + `ResourceDeposit.Type` value | `ResourceDeposit._type_scripts()` |
| A tech | `scripts/techs/tier_N/<name>.gd` | nothing (found by folder scan); keep 6 per tier; run the tech doc tool |
| An order | helper + `match` case in `Orders` | HUD signal + `Game` lambda |
| A turn step | a `Player` method | `TurnManager.end_turn()` |
| A banner | `Notices.Kind` + `LIST` entry | a `_notify()` call in `Game` |

The structure row is long, and that's one of the things the tidy-up below
is about.

---

## 6. Tidy-up findings

Biggest payoff first. Sizes are line counts today.

### 6.1 Code split across several files that would be better in one place

**A. Done: each mission now holds its own info.** It used to be spread
over four or five places. For "Carpet Bomb":
the class is `carpet_bomb_mission.gd`, but its kind string → class is in
`Orders.make_mission()`, whether it needs a target is in
`Orders.needs_target()`, its dropdown label and tooltip are in
`MissionBriefingPanel._mission_choices()`, its "Choose ... for X" hint is
in `Game._begin_targeting()`, and who can do it is the string in each
unit's `allowed_missions`.
*Done:* each mission has static info: `kind_name()`, `create()`,
`menu_choices(player, unit)`, `needs_target()` and `target_hint()`.
`MissionRegistry` lists the missions and makes them from a kind
(`MissionRegistry.create()`, used by orders, saves and repeats). The
dropdown and the targeting hint go through it too. Which units can do a
mission stays in each unit's `allowed_missions`. This is also the
groundwork for **battle groups** ("a group can do a mission if one of its
units can").

**B. Structures are drawn in `HexMap`, not in their own file.**
`hex_map.gd` has `_draw_fob`, `_draw_extractor`, `_draw_command_point`,
`_draw_bridge` and `_draw_foundation` (about 300 lines). The README says
"each structure keeps all of its data in its own file". Resources already
work that way (`ResourceType.draw_icon()`).
*Fix:* add `Buildable.draw(canvas, centre, size, owner_colour)` and move each
drawing into its buildable. **Fog of war** needs this anyway: "see the
structure but not its owner" becomes passing a neutral colour.

**C. FOB logic is spread over about 12 files.** `Player` has FOB health,
the healing queue, bases and `_heal_at_fobs` (32 references).
`Player.FOB_MAX_HEALTH` is read in 8 files. `HexMap` draws it and has
`is_closed_to()`. `Unit.is_inside_fob()`, `QrfMission.base`,
`fob_buildable`, `fob_repair_buildable`, `RepairMission` and `fob_panel`
cover the rest.
*Fix:* move `MAX_HEALTH` into `FobBuildable`, and move the per-player FOB
state and logic into one `Fobs` component (see 6.2-A) that `Player` holds.
Better still, see 6.3-C.

**D. "Go back to my duty after healing" is spread out.** `Unit` has three
fields for it (`rejoin_kind`, `rejoin_turns`, `rejoin_base`),
`QrfMission`/`InterceptMission` fill them in, and
`Player._rejoin_duties()` matches on the strings `"regroup"` and
`"intercept"` to rebuild the mission.
*Fix:* the mission makes its own follow-up: one `unit.rejoin_mission`
(or the mission's `to_dict()`), which `Player` just assigns again.

**E. The registries are scattered and one is duplicated.** Units and
buildables are listed in `Player._init()`, structures in
`Structure._create_all()` (the same buildables a second time), rooms in
`Room.create_all()`, buildings in `Building.create_all()`, resources in
`ResourceDeposit._type_scripts()` and missions in `MissionRegistry.all()`.
Techs are found by scanning their folder.
*Fix:* do one of these, and use it everywhere:
(a) scan folders like `TechList` does, so a new file just works; or
(b) one `scripts/core/registry.gd` with every list.
Removing the duplicate buildable list is worth doing either way.

**F. Small helpers are copied in several places.**
* `_hex_less()` is in `movement.gd`, `combat.gd` and `qrf_mission.gd`. It
  belongs in `Hex`.
* A Fisher-Yates shuffle with a seeded RNG is in `game.gd`, `hex_map.gd`,
  `tech_trees.gd` and `combat._shuffle()`. Make it one static helper.
* `_ordinal()` is in `room.gd` and `central_hub_panel.gd`.
* Cost-dictionary maths (`can_afford`, `_fits`, `_covers`, two
  `_shortfall`s, `_total`, `format_cost`) is spread across `Player`,
  `AiController`, `LineBuildMission` and `ResourceDeposit`. A small static
  `Cost` class would hold it all.

### 6.2 Large files that could become an orchestrator plus parts

The pattern: keep the class people call, hold the parts as plain
`RefCounted` fields, and leave short forwarding methods at first, so that
callers don't all have to change at once.

**A. `core/player.gd` (1,823 lines): the top candidate.** It already has
clear sections:

| Part | Takes | ≈ lines |
|---|---|---|
| `PlayerResearch` | has_tech, limits, bonuses, research queue | 200 |
| `PlayerEconomy` | inventory, pay/afford, income, biomass, extractors | 150 |
| `SupplyNetwork` | update_network, is_supply_connected, command-point links | 120 |
| `Fobs` | health, repair, bases, healing queue (6.1-C) | 150 |
| `UnitDuties` | repeat orders, builder group, regroup, rejoin, recall/RTB | 300 |
| `Training` | queue, costs, refusals | 100 |
| `HubView` (child Node2D) | `_draw`, `_draw_hub_dome` | 80 |

`Player` keeps its identity, units, rooms, the turn-step methods
(`start_units_turn`, `run_hub`...) and saving, and passes the work on to
the parts.

**B. `map/hex_map.gd` (1,124).** Split into three:
* `MapGenerator`: `generate`, terrain, deposits, remote deposits, control
  points, about 300 lines. **Also move hub placement here from `game.gd`**
  (`_new_world`, `_generate_world`, `_pick_hub_spots`, `_hub_candidates`,
  `_distance_from_edge`, about 140 lines).
* `HexMapRenderer`: chunks and drawing, about 500 lines, which mostly goes
  to buildables (6.1-B).
* `HexMap` keeps tiles, queries, pathfinding, `set_structure` and saving.
  Fog of war fits in as its own `Visibility` part plus a renderer tweak.

**C. `units/unit.gd` (1,111).** About 300 lines are presentation (icons,
silhouettes, tweens, heading, hold/reveal for replays). The static icon
code (`draw_icon`, `draw_aircraft`, `SILHOUETTES`, `shape_points`) can
become `UnitIcons`, which `BattleView` can use too. The data, state machine
and movement stay in `Unit`.

**D. `ui/hud.gd` (1,069).** The popups (starvation, game over, winner,
colony destroyed, notice banners, about 450 lines with the SVG strings)
can become `HudPopups`/`NoticeBanner`. The top and bottom bar builders can
become their own small scripts. `Hud` keeps the section switching and the
public API.

**E. `game/game.gd` (978).** After 6.2-B takes world creation, two more
parts come out:
* `TargetingController`: `_begin_targeting`, hover info, preview, about
  170 lines.
* `TurnEvents`: intruders, hub hits, lost structures, notices, about 150
  lines.

The fog-of-war plan changes intruder warnings to "enemy sighted", so it
helps to have that code in one place first. `Game` would then just be setup
and wiring.

**F. `ai/ai_controller.gd` (1,029).** It's already well sectioned. It can
be split later into `AiEconomy` (phases and projects), `AiHarvest` and
`AiMilitary` (QRF, waves, air), sharing an `AiBudget`. This is lower
priority.

**G. `missions/line_build_mission.gd` (673).** Route planning and the job
layers (`plan_route`, `_layers`, `_expand`, `_step_cost`, `_count_jobs`)
could become a `LinePlan` helper, leaving the mission lifecycle. This is
also lower priority.

### 6.3 Classes that could hold more of their own information

**A. `Mission`.** Its menu, hint and target info, as in 6.1-A.

**B. `Buildable`:**
* `blocks_movement`. Today `Structure.blocks_movement()` hard-codes
  COMMAND_POINT and FOB.
* `max_health`, `can_be_captured` and `draw()`.

With those, the hub/FOB/command-point special cases in pathfinding,
capture, demolish and the panels become data lookups.

**C. `HexTile`: put structure health on the tile.** FOB health lives in
`Player.fob_health` (a hex → health dict), which has to be kept in sync
(`_forget_lost_fobs()`). A `structure_health` field on `HexTile` would
go away along with the structure, get saved with the map, and need no
syncing.

**D. A `UnitTypeInfo` per `Unit.UnitType`.** Today facts about a type are
spread out:
* its name is in `get_type_name()`
* its icon shape is in `shape_points()`
* its quarters room is matched by type in `QuartersRoom`
* the healing room is in `Room.heals`
* "infantry heal at FOBs" is in `Player.fob_heals()`
* "is civilian" is `u is Builder or u is Miner` in `starve()`

One small data class per type (like `ResourceType`) would hold all of it.
The battle-group pseudo-unit fits into that table too.

**E. A `Hub`.** The hub is `Player` itself: its health, repair cost,
drawing and "closed to others" check are all in `Player`. Pulling them
into a `Hub` (alongside the FOBs, both "bases with health") would let
demolish and carpet bomb use the same "damage this base" path for both.

### 6.4 Dead code and small fixes

* **Done: the Guard mission is in `disabled/missions/`**, next to
  `guard_unit.gd`, with its other references removed.
* **Old-save compatibility code**, which your own rule says isn't needed
  until release:
  * `Terrain.RENAMED`
  * `human_factions` and `colonies` in `Game._load_world`
  * the save key `gold_goal_reached`, an old name for the control-point
    win
* **The AI isn't repeatable.** `AiController` calls `_rng.randomize()`,
  while the map, combat, starvation and tech trees all use seeded RNGs. If
  network play or replays ever matter, seed it from the map seed + turn +
  faction id.
* **Comment fixes:**
  * `Player.get_network_parent()` has the doc comment copied from
    `is_supply_connected()`.
  * The `Hud` header's panel list is missing Research and FOB.

### 6.5 Suggested order

1. **Quick, safe tidy-ups:** dead Guard code, old-save code, duplicate
   helpers (6.1-F), comment fixes and the duplicate buildable list.
2. **Done: mission info into `Mission` + a registry (6.1-A).**
3. **Structure drawing into `Buildable`, and `MapGenerator` /
   `HexMapRenderer` out of `HexMap` (6.1-B, 6.2-B).** Do this before fog
   of war.
4. **`Player` into parts (6.2-A), with FOBs (6.1-C/6.3-C) and duties
   (6.1-D).**
5. Then `Game`, `Hud` and `Unit` presentation, and later the AI and
   LineBuild.

Each step should change no behaviour. A good check after each one: a
headless run, a save/load round-trip and a few auto-skipped turns.

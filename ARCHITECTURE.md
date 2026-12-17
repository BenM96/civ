# How the game fits together

This covers how the code is laid out, what happens when a game starts, and
what happens each turn. The last part records the tidy-up that gave the code
its current shape. The README says what the game does. This file says where
the code that does it lives.

---

## 1. The scene

There are two scenes. The game opens on `scenes/main_menu.tscn` (`MainMenu`,
`scripts/ui/main_menu.gd`): the title, then the Single player menu (ready-made
games from `GameSetup.PRESETS`, or Custom game: the game setup screen - map size,
and each colony's colour and team). Start game puts the choices in a
`GameSetup` (`scripts/game/game_setup.gd`), hands it over in the static
`Game.pending_setup` and switches to `scenes/main.tscn`, the game itself,
drawn below. (Run `main.tscn` on its own and it uses
`GameSetup.default_setup()`.) Everything else is made in code.

```
Main (Node2D)          scripts/game/game.gd         Game: builds the world, wires everything up
├── HexMap (Node2D)    scripts/map/hex_map.gd       the tiles and pathfinding (drawn by HexMapRenderer)
│   └── chunks         scripts/map/hex_map_chunk.gd  (made in code: one per 8x8 block, 3 layers)
├── Players (Node2D)   (empty in the scene)
│   └── Player xN      scripts/core/player.gd       added by Game: one per colony, on its hub's tile
│       ├── HubView    scripts/core/hub_view.gd     draws the hub (first child, under the units)
│       └── Unit xN    scripts/units/...            each unit is a child node of its Player
├── HexOverlay         scripts/map/hex_overlay.gd   hover, path preview, target markers
├── Camera             scripts/game/camera_controller.gd
├── Hud (CanvasLayer)  scripts/ui/hud.gd            the whole UI, built in code
│   └── HudPopups      scripts/ui/hud_popups.gd     popups and event banners
└── TurnManager (Node) scripts/game/turn_manager.gd added by Game in _setup_turns()
```

`Orders`, `AiController` (and its parts), `Attention`, `Tutorials` and every tip, `Movement`, `Combat`,
`SaveGame`, `Player`'s and `Game`'s parts (below), and every mission,
room, building, buildable and tech are `RefCounted` objects, not nodes.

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
| `core/` | `Player` (a colony) and the parts it holds - `PlayerResearch`, `PlayerEconomy`, `SupplyNetwork`, `PlayerTraining`, `UnitDuties`, `Fobs`, `Hub`, `BattleGroups`, `HubView` - plus `Registry` (every content list), `Hex` (axial hex maths), `Faction` (the colour palette, and each colony's name/colour), and small helpers: `Cost`, `SeededRandom`, `Words` | almost everything |
| `game/` | `Game` (setup and glue), `GameSetup` (the new game the main menu hands it) with `TargetingController` (hover info, picking targets) and `TurnEvents` (sightings, hub hits, banners, fog), `TurnManager` (the turn loop), `Orders` (the only way to change state), `Movement` and `Combat` (the movement phase and battles), `Attention` (what's waiting on the player), `Notices` (banner texts), `Tutorials` (shows the tutorial tips), `SaveGame`, `CameraController` | everything |
| `map/` | `HexMap` (tiles, pathfinding, saving), `MapGenerator` (new maps and worlds), `MapSize` (the map sizes and how many colonies each holds), `HexMapRenderer` (drawing), `Visibility` (fog of war), `HexTile`, `Terrain`, `ResourceDeposit`, `UnitStackLayout`, `HexOverlay`, `HexMapChunk` | `core/`, `structures/`, `resources/` |
| `resources/` | One `ResourceType` per resource: where it spawns, what it yields, its icon | `map/` |
| `structures/` | `Structure` (the list of tile structure types) and a `Buildable` per thing a Builder makes (foundation, bridge, belt, extractor, command point, FOB, Supply Depot, plus the demolition and FOB-repair "buildables"). Each holds its own data (`blocks_movement`, `max_health`, `can_be_captured`, `can_be_demolished`...) and draws itself (`draw()`) | `map/`, `core/` |
| `units/` | `Unit` base, `UnitTypeInfo` (everything about a unit type), `UnitIcons` (drawing units), `UnitBlueprint` (what a hub can train), and one file per unit in `civilian/`, `infantry/`, `armour/`, `air/` | `missions/`, `core/`, `map/` |
| `missions/` | `Mission` base, one file per mission kind (each holding its own kind name, menu entries and target hint), `MissionRegistry` (lookups by kind) and `LinePlan` (a line build's route and jobs) | `units/`, `map/`, `core/`, `structures/` |
| `rooms/` | `Room` base plus one file per hub room. Rooms decide what happens to units at home (healing, refitting, waiting) | `units/`, `core/` |
| `buildings/` | `Building` base plus hub buildings (Greenhouse, Barracks...). Mostly data; the Greenhouse produces | `core/` |
| `techs/` | `Tech`, `TechList` (finds every tech by scanning `tier_N/` folders), `TechTrees` (deals them into 3 trees from the map seed) | read through `Player` |
| `ai/` | `AiController`: plays a colony by sending `Orders`, with its parts `AiBudget`, `AiEconomy`, `AiHarvest`, `AiMilitary` and `AiSites` (what lines would cost) | `game/Orders` and read-only use of everything |
| `ui/` | `Hud` (frame, section panel, log) with `HudTopBar`, `HudBottomBar` and `HudPopups` (popups, banners and tutorial tips), `GameMenu` (the Esc menu), one `HudPanel` per section, `BattleView` (battle replay), `UiStyle`, `TopBarIcon` | reads everything, writes nothing |
| `tutorials/` | `Tutorial` (one tip: its trigger, text and optional picture) and one file per tip, in folders by kind; `SupplyDepotDiagram` (the Supply Depot tip's animation). `Registry.tutorials()` lists them | `core/`, `units/`, `techs/` |
| `audio/` (scripts) | `GameAudio`, the autoload "Sound": background music (ducked under battle replays), sound effects by name (`GameAudio.play("warning")`), a click on every button, and the music/effects volume sliders (saved in `user://settings.cfg`). Call its static functions, not `Sound.`: they do nothing without the autoload, e.g. in `-s` test scripts. The sounds themselves are in `res://audio/`, all made by `tools/make_sounds.gd`; any file can be swapped for a recording of the same name | nothing (UI calls it) |
| `disabled/` | Removed units and techs kept for later. Godot ignores it | - |

### The rules the code follows

1. **Only `Orders.submit()` changes the game between turns.** The HUD emits
   a signal, `Game` turns it into an order dictionary and calls
   `submit()`. The AI calls `orders.submit()` directly. Either way
   `Orders` checks the order and calls `Player`. Orders are plain data, so
   network play could be added later.
2. **Only `TurnManager.end_turn()` moves time forward.** It calls the turn
   steps on every `Player`, and each `Player` passes them on to its units,
   rooms and buildings.
3. **The UI only reads.** Panels read `Player`/`Unit` and emit signals.
   They refresh when `Player` emits `units_changed`,
   `inventory_changed` and so on.
4. **Each kind of thing has its own file** (unit, mission, room, building,
   buildable, resource, tech), and `Registry` lists it (techs are found by
   folder instead).
5. **Big classes pass work on to parts** they hold (`Player`, `Game`,
   `Hud`, `AiController`, `HexMap`), keeping one-line forwards so callers
   only talk to the class itself.

---

## 3. Setting up a game (`Game._ready()`)

```
Game._ready()
│
├─ new game ─► _new_world()                       pending_setup (or GameSetup.default_setup()):
│              │                                  map size from MapSize, one colony per entry
│              MapGenerator.create_world()        (up to WORLD_TRIES = 20 maps)
│              ├─ _generate_world()               (up to 20 tries)
│              │   ├─ HexMap.generate()           MapGenerator.fill_tiles(): noise → terrain, deposits;
│              │   │                              then pathfinding + chunks
│              │   └─ _pick_hub_spots(N)          biggest landmass, ≥10 apart, ≥5 from the edge
│              ├─ clear_deposits_around()         no deposit right next to a hub
│              ├─ guarantee_deposits_near()       every resource within 4 tiles
│              ├─ place_remote_deposits()         Electrum: 7+ from every hub, ≤10 from each
│              │                                  (failure → try a new map; the last try bends the rules)
│              ├─ place_control_points()          one per colony, 5–10 tiles out
│              └─ Game._create_player() ×N        Player.new (is_ai, team, colour from the setup) → place() → Miner, 3 Guards, Greenhouse
│                                                 (Player._init made its blueprints, buildables,
│                                                  rooms and building types)
│
├─ load game ─► _load_world(save)                 HexMap.load_dict, then Player.new/place/load_dict
│                                                 (Player.load_dict rebuilds units and missions)
│
├─ Faction.set_colours(each Player.colour) → colony names and colours follow the picks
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
  (`AiController.take_turn(turn)`, its dice seeded from the map seed, turn
  and colony), so the AIs' work is spread over frames.
* `Game._process()` refreshes the Next button and "Waiting on you" list
  (from `Attention`) every 0.2 s, and `TargetingController` updates the
  hover info and path preview.
* Player clicks → HUD signal → `Game` → `Orders.submit()` → `Player`.
  Giving a mission: `Player.assign_mission()` pays the cost into
  `unit.materials`, sets the unit to `DEPLOYING` and moves it to the
  Airlock (or the QRF room).
* After every order carried out, `Orders.submit()` calls `Player.settle()`:
  the rules that follow from it run straight away, not at the next Hub
  step, until nothing more changes - the army's regroup check, battle
  groups (`BattleGroups.update()`) and units walking back to their base
  (`UnitDuties.return_to_bases()`). These never give a unit waiting in
  Mission Briefing an order; rules that do (repeats, duties, Builder jobs)
  run only in the Hub step. "Still to heal" everywhere is
  `Player.needs_healing()`. A battle group's units always share its base
  (`BattleGroups.update_group()` puts them back on it), and a unit walking
  home that's already standing there arrives (`Unit.arrive_if_home()`).
  `tools/fuzz_ready.gd` plays a whole game - the AIs for real, our colony
  with random orders of every kind - and checks every colony for units,
  battle groups, aircraft, Builders and regroups left stuck. Run it (a few
  seeds) after changing any of these rules:
  `godot --headless --path . -s res://tools/fuzz_ready.gd -- seed=1 turns=200`.
  To watch replays as the game shows them, `tools/battle_run_demo.gd`
  (windowed: `godot --path . -s res://tools/battle_run_demo.gd`) lets the AI
  play every colony and shows the first turns with several replays in one
  place.
* If auto-skip is on and `Attention` reports nothing waiting, nobody is
  in enemy territory, and something is under way, `_process()` ends the
  turn by itself.

### 4b. Ending the turn (`TurnManager.end_turn()`)

| # | Step | Calls | What happens |
|---|---|---|---|
| 1 | Orders | `AiController.take_turn()` | Any AI that hasn't planned yet plans now |
| 2 | Set out | `Player.start_units_turn()` → `Unit.start_turn()` | Movement points refreshed. `DEPLOYING` → `ON_MISSION` + `Mission.begin()` (plans the route). Units already out: `Mission.prepare()`. Battle group stars, then escorts, go last (`Mission.get_set_out_order()`) |
| 3 | Movement + combat | `Movement.move_units()` → (`before_battles`: the game lets the moves play and takes its map picture) → `Combat.resolve()` → `Sallies.resolve()` | Units are sorted by `Mission.get_move_phase()`. Battles already in progress are found first. Then **AIR** (`Mission.fly()`), **INTERCEPT**, **NORMAL** (tick by tick, meeting or crossing an enemy starts a battle), **REACTION** (QRF: `Mission.react()`). Battles are merged and fought one round each; then any sally ordered last turn that no battle took in. Returns plain-data reports for the replay |
| 4 | Air return | `Movement.return_aircraft()` → `Unit.return_from_air()` → `Mission.air_return()` | Carpet bombs drop, then every aircraft flies home |
| 5 | Layout | `UnitStackLayout.arrange()` | Icons on shared tiles are spread out |
| 6 | Work | `Player.units_work()` → `Unit.do_work()` → `Mission.work()` | Units that didn't move this turn build, harvest, demolish or capture |
| 7 | Production | `Player.produce()` | Extractors deliver, Research adds Electrum, buildings produce |
| 8 | Hub | `Player.run_hub()` | Research finishes, buildings finish, training moves on, `Room.process_turn()` (heal, refit, wait timers), FOB healing, Guard Rooms (`Fobs.update_guards()`: Guards heal, new ones arrive), the army's regroup check, battle groups (`BattleGroups.update()`: their own regroups), `repeat_orders()` (duties are taken up again from `Unit.rejoin_mission`, regroup joins, repeats, builder group), then `settle()` |
| 9 | Starvation | `Player.starve()` | Biomass production below zero: one unit dies (seeded RNG); a colony that lost or hurt a unit settles again (`Player.settle()`) |
| 10 | Victory | `_winners()`, `Player.is_wiped_out()` | Control-point win, eliminations |
| 11 | Next turn | `Player.finish_turn()` | Network recalculated, `turn += 1`, `Attention.new_turn()` |

Then come the signals, in this order: `turn_started`, `battles_fought`,
`unit_starved`, `colonies_eliminated`, `win_goal_reached`. `Game` handles
them:

```
turn_started      → HUD turn/inventory, TurnEvents.update_fog() and check_sightings(), queue notices
battles_fought    → _show_battles(): hold results on the map, wait for moves to animate,
					replays in one place split into runs (Game.split_runs()); for each run the camera
					glides there and the first replay grows out of the map, then each plays in turn in
					the run's one area with no break (Hud.play_battle(): BattleView / StrikeView), reveal results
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

"Home" is the unit's base (`Unit.base`: null for the hub, or one of its
FOBs - set by `RebaseMission`). `Unit.home_hex()` is where it sets out from
and waits; `Unit.return_hex()` is where it heads when it comes back - its
base, or the hub if it's hurt and the hub can heal it. A unit waiting at
its FOB is `IN_HUB` on the FOB's hex (`Unit.is_inside_fob()`), still in
Mission Briefing. `UnitDuties.return_to_bases()` walks units healed at the
hub back to their FOB, and `Fobs.check_bases()` bases everyone at the hub
again when an FOB is lost or cut off.

---

## 5. Where common changes go

| To add... | Write | Then register it in |
|---|---|---|
| A unit | `scripts/units/<type>/<name>.gd` (set everything in `_init()`) | `Registry.units()` |
| A mission | `scripts/missions/<name>_mission.gd`, with its static mission info (`kind_name()`, `create()`, `menu_choices()`, `needs_target()`, `target_hint()`) | `Registry.missions()`, and the unit's `allowed_missions` |
| A map structure | `scripts/structures/<name>_buildable.gd` (its data and its `draw()`) + a `Structure.Type` value | `Registry.buildables()`, plus its drawing pass in `HexMapRenderer._draw_features()` |
| A hub building | `scripts/buildings/<name>.gd` | `Registry.buildings()` |
| A room | `scripts/rooms/<name>_room.gd` | `Registry.rooms()` |
| A resource | `scripts/resources/<name>_resource.gd` + `ResourceDeposit.Type` value | `Registry.resources()` |
| A unit type | a `Unit.UnitType` value | `UnitTypeInfo._make_all()` |
| A tech | `scripts/techs/tier_N/<name>.gd` | nothing (found by folder scan); keep 6 per tier; regenerate TECHS.md |
| An order | helper + `match` case in `Orders` | HUD signal + `Game` lambda |
| A turn step | a `Player` method | `TurnManager.end_turn()` |
| A banner | `Notices.Kind` + `LIST` entry | a `notify()` call in `TurnEvents` |


---

## 6. The tidy-up (done)

These were the findings from working out the sections above. Every one has
been done, each step on its own commit with no change in behaviour: fixed-
seed all-AI games, the rendered map, the HUD's popups and bars and the
battle replay were all checked identical before and after.

**Code that was split across files, now in one place**
* Each mission holds its own info; `MissionRegistry` makes them by kind.
* Each structure draws itself (`Buildable.draw()`) and holds its own data
  (`blocks_movement`, `max_health`, `can_be_captured`).
* FOBs: `Fobs` (`Player.fobs`) holds bases (which FOBs units can be based
  at, who is based where, and what happens when one is lost), health,
  damage, repair and healing; FOB health lives on its tile (`HexTile.structure_health`), so it
  goes with the structure. `FobBuildable.MAX_HEALTH`.
* Going back to a duty after healing: one `Unit.rejoin_mission`, made by
  the mission itself (`make_rejoin()` / `on_rejoin()`).
* One `Registry` of every content list (techs are still found by folder).
* Shared helpers: `Hex.less()`, `SeededRandom.shuffle()`, `Words.ordinal()`,
  and `Cost` (fits, shortfall, total, format).

**Large files split into a class plus parts**
* `Player`: `PlayerResearch`, `PlayerEconomy`, `SupplyNetwork`,
  `PlayerTraining`, `UnitDuties`, `Fobs`, `Hub`, `HubView`.
* `HexMap`: `MapGenerator` (with hub placement from `Game`) and
  `HexMapRenderer`.
* `Game`: `TargetingController` and `TurnEvents`.
* `Hud`: `HudPopups`, `HudTopBar`, `HudBottomBar`.
* `Unit`: `UnitIcons` (shared with `BattleView`).
* `AiController`: `AiBudget`, `AiEconomy`, `AiHarvest`, `AiMilitary`, `AiSites`
  (each holding the controller weakly, so they're freed together).
* `LineBuildMission`: `LinePlan` (route and job layers).

**Classes holding their own information**
* `UnitTypeInfo`: a unit type's name, icon shape, quarters and healing
  rooms, FOB healing, and whether it starves last.
* `Hub`: the hub as a base with health, like an FOB;
  `DemolitionBuildable.get_damaged_base()` is the one "which base was hit"
  for demolish and carpet bombing.

**Small fixes**
* The AI's dice are seeded (map seed + turn + colony), so a game always
  plays out the same way.
* Old-save compatibility code is gone (`Terrain.RENAMED`,
  `human_factions`/`colonies`, defaulted save keys); the save key
  `gold_goal_reached` is now `win_goal_reached`.
* The comment fixes (`Player.get_network_parent()`, the `Hud` header).

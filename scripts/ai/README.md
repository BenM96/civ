# The computer players (AI)

Every computer colony is played by an AI. It plays by the same rules as a
person: it only gives orders through `Orders`, pays the same costs, and its
units walk out and back on their own. Its dice are seeded from the map seed,
the turn and the colony, so the same game always plays out the same way.

The game uses the **`tk_elec`** AI (`AiVersions.GAME_AI`): `tk_army`
(below) going for Electrum the way a player does, and training the best
unit it can afford. It came out best in the tests below.

## The base AI (`scripts/ai/`)

The original AI, made of one controller and five parts. Every turn,
`AiController.take_turn()` runs them in order, highest priority first.

| File | Class | What it does |
|---|---|---|
| `ai_controller.gd` | `AiController` | The turn: works out what's affordable, then asks each part for its orders. It also has shared helpers: rivals by distance, `send()` (routes a unit via one of our bases on the way), and `_order()`. |
| `ai_budget.gd` | `AiBudget` | What the AI can spend this turn. Each aim, highest first, either spends or holds back what it can't afford yet (`save_for()`), so lower aims can't spend it. Holding back also tells the Miner what to fetch. |
| `ai_economy.gd` | `AiEconomy` | The economy's phases (Workforce, Core, Gold, Near, Electrum, Expansion), the Builders' project each turn (food, repair, link, FOB, then the cheapest extractor or command point), hub buildings and research. |
| `ai_harvest.gd` | `AiHarvest` | Where the Miner goes: what the budget is short of, then Electrum, then Research once Labwork is in. |
| `ai_military.gd` | `AiMilitary` | Which units to train, QRF at threatened bases, escorts for Builders, healing, Medics, raids on the nearest rival, and aircraft. |
| `ai_sites.gd` | `AiSites` | What belt lines cost (a search from the hub each turn), where a Supply Depot would make a line cheaper, and where an FOB would cover exposed extractors. |

The phases and priorities are described in full at the top of
`ai_controller.gd` and `ai_economy.gd`.

## AI versions (`ai_versions.gd`, `scripts/ai/versions/`)

Each colony can be played by a different AI, so they can play against each
other.

- `Player.ai_version` (saved with the game) and `GameSetup.Entry.ai_version`
  name the AI. A new colony gets `AiVersions.GAME_AI` unless it's told
  otherwise.
- `AiVersions.create(version, ...)` makes the AI. `"base"`
  (`AiVersions.DEFAULT`) is the AI in `scripts/ai/` itself. Any other name
  is a folder in `scripts/ai/versions/`.
- A version folder holds `controller.gd` plus only the parts it changes.
  `controller.gd` extends `AiController`, or another version's controller.
  In its `_init()` it swaps in its own parts, for example
  `military = preload("military.gd").new(self)`. Those parts extend the
  base part, or another version's.
- So a version holds only what it does differently, and versions build on
  each other. For example, `tk` builds on `exp_early`, which builds on
  `exp_open`, which builds on the base AI.

To make a new version:
1. Make a folder, e.g. `versions/my_ai/`.
2. Add a `controller.gd` that extends the version to start from.
3. Override what you want to change, or swap in your own `economy.gd`,
   `military.gd` or `sites.gd`.

`AiVersions.names()` lists every version.

To change which AI the game uses, set `AiVersions.GAME_AI`.

### The `tk` AI

`tk` is built from these layers:

1. **Base AI** (`scripts/ai/`).
2. **Expansion** (`exp_open`; `exp_early` starts sooner).
   - Once nothing near home is worth building on (the economy reaches its
     Electrum phase), it picks a region to expand into: its open deposits,
     weighted by type, minus distance; no rival structures or hub nearby;
     at most 16 tiles away.
   - It builds an FOB there first, which needs no belt, so the area is
     guarded early.
   - Then it builds a Supply Depot linked back to the network, so belts in
     the region are cheap.
   - Then its usual extractor choice fills in the region. When the region
     runs dry, it picks the next one.
   - The FOB and depot techs become research priorities once it wants to
     expand.
3. **All-in raids** (`exp_all/military.gd`).
   - The whole army at home raids whenever there's a target it can beat.
     The party only has to outnumber the defenders that could reach that
     target, and every rival is tried, not just the nearest.
   - The base AI only raids once it outnumbers everything the rival has on
     QRF anywhere, which left armies of 10 sitting at home.
   - Only enemies on the move count as a threat to a base. A rival's
     Guards and QRF standing at their own base nearby don't keep our QRF
     tied up.
4. **Takeovers** (`tk/`).
   - Once it has 6 soldiers, it picks a rival area: rival extractors,
     depots, FOBs and command points within 4 tiles of a centre, valued
     against distance and defenders. It only picks one its army can
     already beat (defenders + 3).
   - **Stage:** it builds an FOB about 6 tiles from the area, on our side
     and out of the rival's QRF range, then rebases its attackers into it.
     It raids all-in while the FOB goes up.
   - **Assault:** with defenders + 3 at the FOB, its Infantry go for the
     area's depots and FOBs first, then extractors and command points, then
     belts. Each is captured where possible, else demolished. The rest of
     the party escorts them.
   - **Take:** once the rival has no depots, FOBs, extractors or command
     points left there, the area becomes the expansion target, so our
     depot goes up and our Builders link what we captured.
   - Every 25 turns it checks that its army can still win; if not, it
     drops the area rather than leave the army waiting.

### The `tk_elec` AI (the game's AI)

`tk_elec` is `tk_army` (below) going for Electrum the way a player does:

- **Every Electrum deposit.** Once every deposit near the hub has an
  extractor, every Electrum deposit it can reach gets one before it
  expands further (`tk_army` stops after the first).
- **The Miner on Electrum.** Once a Titanium and a Sediment extractor are
  online, the Miner fetches one load of Gold, then only Electrum (Research
  once Labwork is in, which makes Electrum too).
- **The best unit it can afford.** Of the units it can afford now, it
  trains the one doing most damage to the army of the rival it's after
  (it may look at the rival's units, seen or not), the dearer on a tie;
  if it can afford none, it saves for the best of them. Every military
  unit makes the next cost 1 more Gold, so each one counts.

These came from a 3v1 game a person won with 8 trained units: the AIs had
trained 2-6 each in 415 turns and gathered about half the person's
Electrum, and one sat on 6 Gold saving for an Assault Infantry it had no
Electrum for. In testing (round 15 in `ai_test_results.txt`) it beat
`tk_army`: 31 extractors and 55 units at the end against 23 and 42.

### The `tk_army` AI, and `hop` and `tk_army_e`

`tk_army` is `tk` with a different army:

- **Army before buildings.** Once it has a Barracks and a Med Bay, it
  trains (or saves for) its next unit before ordering hub buildings.
- **An even mix.** It trains the unit it has fewest of, among every
  fighting unit it can train (saving up if need be).
- **Raids when healthy.** If `tk`'s raid rule sent nobody, and every land
  fighting unit it has is at full health (so nothing is threatening it),
  the party at home (at least 2, with Infantry) raids anyway: the target
  with the fewest defenders. Not while gathering for a takeover.

`hop` is `tk_army` with a different way of growing:

- **Depot hopping instead of regions.** It takes every deposit within the
  cheapest price band of the hub or one of its depots (build distance 5 or
  less, where foundations and belts cost 1), cheapest first. With none
  left there, it puts a Supply Depot on a tile in the next band (distance
  6–10, cost 3) where it brings the most deposits into the cheap band, then
  takes those and hops on again. Hops keep 7 tiles from rival hubs. It
  doesn't open regions with an FOB first. A takeover's captured area still
  gets its depot and links the `exp_open` way.
- **Electrum counts as 4 deposits** when choosing a hop.
- **Enough is enough.** With 30 or more of a resource in store, it doesn't
  want that resource's deposits, near or far.

`tk_army_e` is `tk_army` with two of `hop`'s ideas but `tk`'s regions:
Electrum counts as 4 deposits when it picks a region, and with 30 or more
of a resource in store it doesn't want that resource's deposits.

These came from a game where a `tk` AI trained 4 soldiers in 400 turns: it
saved Titanium for a Garage at 0.4 Titanium a turn while 65 Sediment sat
unused, and never raided because every target had more defenders nearby.

In testing (rounds 12–14 in `ai_test_results.txt`) `tk_army` beat `tk`
clearly: about 29 extractors and 46 units at the end, against 17 and 33.
`hop` grew far slower (14 extractors, 26 units), and so did `tk_army_e`
(12 extractors, 24 units, 3 of 8 colonies collapsed), so neither is used.

## Testing AIs against each other (`tools/ai_tournament.gd`)

`tools/ai_tournament.gd` plays one game, headless, between AI versions. All
the colonies are AIs, each on its own team. Run it like this:

```
Godot_v4.7.2-stable_win64_console.exe --headless --path . -s res://tools/ai_tournament.gd -- versions=tk,base,exp_early,tk_bases,exp_cluster game=0 seed=1001 turns=1500 out=C:/somewhere/game_0.json
```

- Colonies are dealt the versions in order, rotated by `game`, so over
  several games each version starts from different spots.
- The game stops when someone wins (the win goal, or every rival gone),
  or after `turns` turns.
- Every 100 turns it prints a progress line. For each colony it shows:
  - extractors (x), units (u), unit damage dealt (d) and structure hits
    (s);
  - FOBs (f) and depots (dp) built;
  - its expansion target (e), with `!` when it's expanding against a
    rival.
- At the end it writes JSON with each colony's version, extractors,
  units, unit damage (`Player.damage_dealt`), structure hits
  (`Player.structure_damage`), FOBs and depots, takeovers, whether it
  collapsed and how (`hub` or `units`), and the winners.
- A 1500-turn game takes 10–16 minutes. A 4-core machine can run 4 at once.

The tests ran in rounds of 4 games of up to 1500 turns, with 5 versions per
game. Each colony was ranked 1–5 in its game on extractors, on units, and on
damage (unit damage + 10 × structure hits); "Avg rank" averages those three
across its games. Lower is better.

## What the testing found

These are the first 11 rounds (45 games), with `base` in every round as the
control. Rounds 12–14 (`tk_army`, `hop`, `tk_army_e`) are above.
Round by round results are in `ai_test_results.txt` in the project folder.

| Version | Games | Avg rank | Extractors | Units | Collapsed |
|---|---|---|---|---|---|
| **tk** | 12 | **2.03** | 21.1 | 41.1 | 0 of 12 |
| exp_early | 8 | 2.21 | 18.4 | 31.0 | 1 of 8 |
| exp_cluster | 8 | 2.25 | 17.6 | 29.0 | 2 of 8 |
| tk_bases | 12 | 2.36 | 17.5 | 31.8 | 1 of 12 |
| garrison | 20 | 2.58 | 17.0 | 23.6 | 0 of 20 |
| base | 45 | 2.76 | 16.0 | 24.1 | 8 of 45 |

The other versions in `versions/` did worse than base. They're kept so the
tests can be repeated, and as building blocks.

What worked:
- **Second bases, early.** Expanding with an FOB, then a depot, then
  extractors, as soon as nothing near home is worth building on, was the
  first change to beat base. Preferring big clusters close by helps
  (`exp_cluster`). Going for far, rich regions (`exp_rich`) or into
  rivals' land without clearing it first (`exp_raid`) did badly.
- **No idle armies.** Raiding with the whole army whenever a target can be
  beaten, and not keeping QRF up against a rival's Guards standing at their
  own base, gave the biggest armies seen: `tk` averaged 41 units, against
  base's 24.
- **Staging FOBs for attacks.** Basing attackers in an FOB near the target
  area works.
- **Never going without an army.** The main way AIs collapse is going
  hundreds of turns with no soldiers while saving for buildings and belt
  lines. A neighbour then destroys the hub. `garrison` (buys a minimum
  army first) never collapsed in 20 games. `tk` never collapsed either,
  without that rule.

What didn't:
- Waiting for a big army before raiding (`massed`), keeping soldiers home
  during raids (`wf_g_home`), training the army before extractors
  (`army_first`), and pushing FOBs toward the rival front (`g_fob`).
- Cutting rival belt choke points (`tk_cut`, `exp_cut`) and scoring every
  rival target (`tk_hunt`, `exp_hunt`) haven't beaten plain all-in raids
  yet. Both had unlucky starting spots, so they deserve another round.

Things to know:
- **Starting spots matter a lot.** On some spots a colony is overrun by
  turn 350–500 whatever its AI, so a single round can put any version
  first or last. Trust patterns across rounds, and move the control
  (`base`) between list slots from round to round.
- **No game reached the win goal in 1500 turns.** The score decided every
  one.

Open issue:
- **Takeovers rarely complete in real games.** In round 11, `tk` started 2–4
  per game but finished none. In a turn-by-turn test game they did
  complete. Most likely the rival pulls defenders in once the attack
  starts, and the 25-turn check then calls it off. The next step is to
  commit once the assault has begun, and only pull out when actually
  losing.

## Testing helpers in the game

- **Main menu, "Test: all techs":** when on, every colony starts the next
  single player game with every tech researched (`GameSetup.all_techs`,
  `PlayerResearch.research_all()`).

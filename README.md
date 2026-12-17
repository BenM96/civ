# Extracting Mars

A turn-based colony strategy game on Mars, played on a hex map. You run one
colony against computer-controlled rivals: gather resources, build a
supply network, grow your workforce and race to be the first to hold a
**command points on a majority of the control points** on the map.

Made with [Godot 4.7](https://godotengine.org/).

## Starting a game

The game opens on the main menu. **Load game** continues your saved game (see
Controls); **Single player** opens a menu of ready-made games and **Custom
game**.

The ready-made games start straight away, with you alone on team 1 against
allied AI teams: **1v1**, **1v2**, **1v3**, **1v4**, **1v5**, **1v2v2v2v2**
(four teams of two) and **1v3v3v3** (three teams of three). Each is on the
smallest map best suited to that many colonies (Small for 1v1, Medium for
1v2, Large for 1v3 and 1v4, Huge for the rest).

**Custom game** leads to the game setup:

- **Map size**: Small, Medium, Large (the default) or Huge. Each says how
  many colonies it suits and the most it holds:

  | Size | Tiles | Best with | Holds up to |
  |---|---|---|---|
  | Small | 28 x 18 | 2 | 3 |
  | Medium | 34 x 22 | 3 | 4 |
  | Large | 40 x 26 | 5 | 6 |
  | Huge | 52 x 34 | 8 | 10 |

- **Colonies**: one row per colony, yours first. Click a colony's colour to
  move it to the next one nobody else has (its name goes with it: "Pink
  colony"), and its team to move it to the next team. **Add AI player** adds
  a computer colony on a team of its own; **Remove** takes one out. A new
  setup has you alone on team 1 against four AIs in two pairs (teams 2
  and 3).

**Start game** needs at least two teams, and no more colonies than the map
holds.

- **Tutorial tips** (on by default): popups that explain things the first
  time they come up (see Tutorial tips).

## How to play

Each colony starts with a hub, a single Miner and 3 Guards. During a turn you give
orders to units waiting at your hub; when you press **End Turn**, every
colony's orders play out at the same time. Units walk out, do their job and
come home on their own.

The top bar shows each resource as its icon and amount, e.g. the Titanium
icon then "5 (+1)" (hover over one for its name), then your command points
(flag) and initiative (lightning bolt).

### Winning and losing

- **Win:** be the first colony with command points on a majority (more than half) of the control points
  at the end of a turn, each one linked to your hub by conveyor belts (see
  Control points). You can keep playing afterwards.
- **Lose:** your hub is stormed (see Sieges). Losing every unit doesn't
  knock you out: you can always train a Miner and start again.
- A rival whose hub is stormed collapses. Its units vanish, and the colony
  that stormed it takes over everything it had left - its belts,
  extractors, FOBs, Supply Depots and the rest are theirs now. Outlast
  every rival and you also win.

### Teams

Colonies on the same team are allies (teams are picked when the game is set
up - see Starting a game). Allies never fight each other: their
units share tiles and pass each other without starting a battle, and in a
battle they never shoot each other. They can't capture, demolish, besiege or carpet
bomb each other's structures or hubs, and their QRF and interceptors only go
after enemies. A team wins together: the control-point win counts command
points held by any colony on the team (each linked to its own hub).

### Hub health

Every hub has **10 health**. Enemy Infantry **besiege** it (see Sieges):
each blast knocks 1 health off, and at 0 they storm it - if they win, the
hub becomes their FOB and the colony is knocked out and collapses. A
Bomber run takes 1 too, but never the last.
A damaged hub shows a health bar on the map; you can repair it in the
Central Hub panel for 10 Titanium and 10 Sediment per health, once a turn.
A banner warns you whenever your hub is hit (and cheers when your Infantry
hit someone else's), and knocking out a rival gets its own popup. QRF units
also go after enemies standing next to your hub.

### Control points

Every map has one **control point** per colony, 5 to 10 tiles from its hub
(and nearer that hub than any other): a gold-ringed tile with a white flag.
To win you need a **Command Point** on all of them - yours and every
rival's.

- Once you've researched **Command Points** (tier 4 - see Research), a Builder
  builds one with **Build Command Point** in Mission Briefing: pick
  a control point and, like an extractor, it lays foundations and conveyor
  belts from the hub out to it, then builds the command point on the end.
  It costs 10 Titanium and 10 Sediment.
- A command point only counts while it's linked to your hub by belts. Its
  light shows green when it is and red when it isn't. Cutting or capturing
  a belt on the way stops it counting until the link is restored.
- Infantry can **capture** another colony's command point (it then needs
  your belts to count) or **demolish** it, freeing the control point.
- Nobody can walk through another colony's command point, FOB, Supply Depot or hub
  (allies' included): units route round them. They can stop on a command
  point to capture or demolish it, but never on another colony's hub, FOB
  or Supply Depot - those are besieged from a tile next to them (see
  Sieges).
- Each linked command point also gives you **+1 initiative**. Initiative
  isn't stored - like biomass, it's worked out each turn from your linked
  command points plus your Initiative techs. In a battle, the colony with
  the most initiative fires first (see Combat).
- The top bar shows how many you hold by the flag icon (e.g. "2/5") and
  your initiative by the lightning bolt.

The computer colonies go for control points once they reach their last phase
(see Units).

### Forward Operating Bases (FOBs)

Once you've researched **Forward Bases** (tier 2), a Builder can build an
**FOB** - a small fort - on any open land tile it can walk to (not on a
deposit, control point or hub, nor in another colony's territory - on one
of its structures, or on or next to its hub), and not within 3 tiles of any
FOB or hub (anyone's). It needs **no belts or foundations**: the
Builder just walks there and builds it (built on one of your belts, it
replaces the belt and still carries resources). The first costs 5
Titanium + 5 Sediment, and every FOB you build adds 5 of each (losing one
doesn't lower the price). Supply Depots are priced the same way but
separately: building one doesn't change the other's price.
While you pick where to put one, the tile under the mouse is outlined (the
Builder's walk isn't drawn) with a gold ring showing its QRF range (5
tiles).

Every FOB you build comes with **3 free Guards** inside it, on QRF duty
there with no time limit (like the hub's own - see Guards below), and
every Supply Depot with 3 in its Guard Room. A captured one doesn't.
Every FOB also comes with a **free foundation** under it.

**Rebasing.** Once you have an FOB, you can give a ground military unit
(infantry or armour, not Guards) **Rebase** in Mission Briefing and pick
the FOB (or, later, your hub) on the map. It walks there and is based
there from then on. Nobody can be based at a **Supply Depot** but its
Guards - send units there on **Garrison** instead (below):

- It waits **inside**: off the map, like a unit in the hub, so it's
  hidden and isn't drawn into battles next to it. At an FOB it still
  shows in **Mission Briefing**, marked "(FOB)", and its orders set out
  from the FOB (the route preview on the map starts there) and come back
  there. Only units based there go inside - anyone else stopping on it
  stays out on the tile.
- **Garrison** (Mission Briefing) sends a unit to one of your FOBs or
  Supply Depots for **40 turns**: it walks there, waits inside (in the
  **Billet**), hidden and defending the base if it's stormed, then walks
  home. Its home doesn't change. It can't be given other orders while it's
  there: **Recall** (the button on its card in that base's panel, or the
  Recall order) ends it early and sends it home, and at its own FOB you can
  drag it to Mission Briefing. Hurt, it stays on (healing there if a
  Medic is there); only once it's down to half its HP or less - where it
  would break in battle - with no Medic there, does it end its Garrison
  and go home to heal. A battle group goes as a whole,
  its star and units all in the Billet.
- **QRF** stands by at the unit's base: in the QRF room for a unit based at
  the hub, inside the FOB for one based there (it sets off after enemies
  on your structures, or next to your hub or any FOB, within 5 tiles of
  the FOB).
  Depots have no QRF.
- **QRF picks a base too.** Giving it in Mission Briefing, you pick your
  hub or one of your FOBs on the map (the QRF's 5-tile range is outlined
  round the tile under the mouse). The base it's already in starts the
  duty there and then; anywhere else, it rebases there first (its order
  reads e.g. "QRF at the FOB at (3, 4)") and takes the duty up once it's
  home there - after healing, if it went to the hub to heal. A battle
  group goes as a whole: it's based there from then on, and once
  everyone's home its star gives the group the duty.
  Guards take no orders at all (see Guards below).
- **Hurt**, it goes to the hub to be healed (if the hub has a Med Bay or
  Garage for it), then walks back to its base by itself. While a Builder
  is on **Medic** duty at the FOB (see Medics and Mechanics, below), hurt
  infantry go back there and heal in its **Billet** instead (armour too,
  in its **Workshop**, with a **Mechanic** there). A hurt unit waiting
  inside a base that can't treat it heads to the hub to heal by itself.
- **Broken** (in battle), it runs back to its own base - its FOB, not the
  hub - never stepping onto a tile the enemy holds.
- **Regroup**: units based at an FOB regroup there, standing by inside it.
- **Battle groups** have one base: give the group's star Rebase and the
  whole group moves, and a unit that joins a group walks to its base.
  Units at home in the hub or an FOB can be moved between groups.
- If the FOB or depot is **destroyed or taken**, everyone based there
  is based at the hub again: anyone inside comes out (unhurt) at once and
  walks home, and the rest come home to the hub after their mission.
  Units there on Garrison go home. Its Guards are lost with it.

**Click your FOB or depot** to open its panel: its health, its Guards
(with the **Sally out** button, greyed out unless it's under siege - see
Sieges), a **Request repair** button - while it's lit, idle Builders (in
Mission Briefing, with nothing of their own to repeat) come and repair the
base whenever it's damaged, one Builder at a time (greyed out while the base
is at full health) - and its rooms, holding the
units inside - drag a unit between them like the hub's rooms. An FOB has
all of these; a depot only the Guard Room, Airlock and Billet:

- **QRF** (FOB only): on QRF duty, standing by inside the FOB.
- **Mission Briefing** (FOB only): waiting for orders (dragging a unit here
  from QRF takes it off duty).
- **Guard Room**: Guards only, and they come and go by themselves: a hurt
  Guard heals here (1 HP every 2 turns, one at a time, in a green box) - see
  Guards below. Every unit inside a base is on QRF or Garrison, or
  healing, or (FOB only) waiting for orders.
- **Airlock**: units given a mission here (Heal at hub, Rebase, any order
  from Mission Briefing) wait in it to set out at the end of the turn;
  drag one out to call the mission off.
- **Billet**: where Builders on **Medic** duty here work (each with a
  **Recall** button), and where units on **Garrison** wait. While a Medic is here
  it heals one injured infantry unit at a time for each Medic, like a hub
  room (the units being healed in a green box, the rest waiting in line -
  drag one onto another to change the order), and healed units move on to
  Mission Briefing (or back to waiting, on Garrison). Infantry coming back
  hurt go straight in. With no Medic nobody heals here: if the last Medic
  leaves, anyone hurt goes back to the hub to heal. A depot's Billet never
  heals - Medics and Mechanics work only at FOBs.
- **Workshop** (FOB only): the same for armour - Builders on **Mechanic**
  duty work here, each repairing one armour unit at a time.

Each base shows a **red cross** for each Medic and a **wrench** for each
Mechanic along the bottom left of its tile.

To send a unit back to the hub, give it **Rebase** (Mission Briefing) and
pick the hub.

Every hurt unit inside has a **Heal at hub** button (the Heal at hub
mission): it goes to the Airlock, sets out at the end of the turn, heals
(or, armour, is repaired) at the hub and walks back - still based there
the whole time. Without a Mechanic there, armour can only be repaired this way. A battle group's
block has the button too when any of its units there is hurt: only its
hurt units go. Units based there but out on a mission, or away healing at
the hub, are listed underneath.

An FOB has **5 health**. Like a hub, enemy Infantry
besiege it (see Sieges) and each Bomber run takes 1 (never the last). A
damaged FOB shows a health bar. Give a Builder **Repair**
(5 Titanium + 5 Sediment) to restore 1 health a trip; repeat it for more.
Your own Infantry demolish your own FOB in one go. Enemy ground units can't
stand on it (they go round); a Bomber that flies onto it fights the QRF
units inside. **Recall** (Field) brings an
FOB's QRF unit home.

### Sieges

Hubs, FOBs and Supply Depots can't be demolished or captured: they're
taken by **Siege** (Infantry, Assault, AT and Stinger Infantry). Each
besieger walks to the target and stops on the first tile next to it. The
**siege begins the turn after** it gets there (until then the target isn't
besieged, and a fight on the way in is an ordinary battle); from then on it
works there without going home in between: every **3 turns** it sets off explosives -
first at the owner's **conveyor belts and extractors** on the tiles round
the target, one a blast (cutting it off its network), then, once those are gone, at the
target itself, knocking 1 off its health. Each blast has its own replay. Their
timers are staggered - each besieger that starts after another is a turn
behind it - so the blasts go off in turn rather than all at once. Each
besieger claims a **post** round the target as it arrives - the tile with
the fewest of your besiegers - and stays there (battle groups too, their
armour taking posts of its own alongside the Infantry), so they end up
spread out evenly, even onto tiles where its defenders stand (which
starts a fight). Bombers can still hit a base,
but never take its last health.

- **Nobody inside can leave** while besiegers are at their posts - not even
  QRF (aircraft still fly) - though your other units can still come **in**
  to help. A popup warns you when one starts (**Acknowledge** or **Show
  me**), the first siege brings up a tutorial tip, and every siege you're
  in (yours or theirs) is listed under **Waiting on you** and stops Skip
  idle turns.
- **Storming.** At 0 health **every** one of the besiegers' Infantry next
  to it (whatever its orders) goes in and fights everyone inside: in an
  FOB or depot, QRF units, units in Mission Briefing, the Guard Room,
  the Billet and Workshop, and Medics; in a hub, everyone home. Not armour or
  aircraft, which can't fight in there: armour in an FOB shelters out of
  the way, and if it falls it breaks and heads home. The defenders are
  **Unbreakable**: they fight until they die. Rounds are fought one after
  another until one side is gone, so there's always a winner. If the
  attackers win (or nobody was inside), an FOB or depot is theirs at
  **1 health**; a hub becomes **their FOB** at 1 health, and its colony is
  knocked out. Either way the besiegers **rebase into it**. If every
  attacker dies or breaks, it holds - still at 0 health until it's
  repaired, so the next besiegers storm it as soon as they're in place.
  (If neither side could hurt the other, the attackers withdraw.)
- **Fights round a siege.** A battle on a tile next to a besieged target
  pulls in every besieger round it. If the defender's own units outside
  (or its allies') are in it - a relief force, say - the garrison sallies
  out too, and it's fought and replayed as a sally. So is a battle that
  reaches the ring (or a tile next to it) while a sally is ordered there:
  relief walking into the siege fights alongside the sally, as one battle.
- **Sally out.** The Central Hub and every base's panel show a **Sally
  out** button next to the Guards count, usable while it's besieged - the
  only order that reaches its Guards (the siege warning popup has the
  button too). Next turn, once everyone has moved, everyone
  inside who can fight comes out and fights everyone on the tiles around
  it - a normal battle, so anyone can break. Your units that walked onto
  the tiles round it that turn fight beside them. Survivors go back inside;
  besiegers that break run home and drop the siege. A turn with a sally
  doesn't count towards the besiegers' next blast (their timers stand
  still that turn), and nor does any turn a besieger fights in a battle:
  a blast needs 3 uncontested turns. (The same goes for Infantry
  demolishing something.) If it's a draw (both
  sides still have someone fighting), your units that were already out
  there go inside with them - into the hub, or on Garrison in an FOB or
  depot (Builders and Miners can't Garrison, so they stay out) until the
  siege is over, when they come home. In the replay the
  garrison bursts out of the base one at a time, each as it first joins
  the fight.

### Biomass

Biomass is food, and it isn't stored: it's a rate. Your **biomass
production** is what your Greenhouses (3 a turn each) and Biomass extractors
(2 a turn each) make, less what your units eat (1 each a turn, counting units in training from
the moment they're ordered). The top bar
shows it by the Biomass icon, e.g. "+2/turn".

- You can't train a unit you couldn't feed: Training is blocked while the
  new unit (and any already training) would push production below zero.
- Production can still go below zero (say an extractor is captured,
  demolished or runs dry). Then you can't train any more units, and at the
  end of every turn one unit goes hungry and **loses 1 HP** - the most
  injured military unit first (ties at random), the Miner and Builders only
  once nobody else is left; Guards and battle group stars eat nothing. A
  unit at 0 HP starves to death. It goes on until you bring production back
  to zero or above (a Greenhouse, or another Biomass extractor). The top bar
  shows it in red meanwhile, and a popup warns you when starving starts and
  whenever a unit dies of it.

### Resources

| Resource | Used for |
|---|---|
| Biomass | Feeding your units (production per turn, not stored - see above) |
| Gold | Training units only (rising with each military unit). The stockpile holds at most the most a new unit costs - see below |
| Titanium | Training units, conveyor belts, extractors, bridges, hub buildings, command points, Supply Depots |
| Sediment | Foundations, extractors, bridges, hub buildings, command points, Supply Depots |
| Electrum | Research, specialist units, aircraft other than the Chopper |

**Gold** is only used to train units, so the stockpile holds at most what
the most expensive new unit costs in Gold: 1, plus 1 for every military unit
you've trained (see Units). Gold harvested or extracted past that is lost.
The top bar shows the limit after your Gold, e.g. "3/4", in orange when it's
full. (Gold you get back from a cancelled unit is kept even if it's over.)

Every hub has exactly 7 deposits within 5 tiles: 2 Titanium, 2 Sediment, 2
Biomass and 1 Gold - one 2 tiles away, two 3 tiles away, two 4 tiles away and two 5 tiles
away (which is which is random), none right next to the hub, and none
next to each other where there's room (so no colony starts with a tight
cluster and short belt lines). Beyond 5
tiles deposits are scattered at random. Electrum is different: its deposits are only found more than
10 tiles from every hub and from each other - but every hub has one within
15 tiles (a map that can't manage that is thrown away and a new one
generated; if that keeps failing, the rules are bent so every hub still
gets one). The Miner can carry it home 1
a trip, or an extractor at the end of a belt line brings in 0.1 a turn.
Deposits never run out.

### Research

Open **Research** on the bottom bar (or press R). Every game deals the 36
techs out into **3 tech trees**, shuffled fresh each game but the same for
every colony. Each tree has 2 tier-1 techs, then 2 tier-2, and so on up to
tier 6.

- A tree is researched in order: each tech needs the one before it. The 1st
  tech on a tree costs 1 Electrum, the 2nd costs 2, and so on.
- Some techs also need another tech, on any tree, always from a lower tier
  (e.g. Field Medicine needs the Forward Bases tech). The panel says what's missing.
- You pay when you start it and it's done at the end of the turn (cancel
  before then for a refund). You can research on all three trees in the same
  turn, but only one tech per tree.
- The panel shows the tech you can research next on each tree, the two after
  it (greyed out), and what you've researched.
- Techs only unlock things - researching Barracks lets you build a Barracks;
  it doesn't build one.

Every tech, tier by tier, with what it does and what it needs, is listed in
[TECHS.md](TECHS.md). That file is generated from the game's tech list -
after changing techs, run:

```
Godot_v4.7.2-stable_win64_console.exe --headless --path . -s tools/generate_tech_doc.gd
```

**Labwork** (tier 3) gives the Miner the Research mission (see Missions).
Each **Workforce** tech raises your Builder limit by 1 (you start limited to
1 Builder, counting any in training). **Infantry, Armour and Air Weapons** each
give every unit of that type +1 damage against everything; **Civil Defence**
arms civilians: Miners and Builders get +5 HP and fire like Infantry,
against every unit type. Each
**Initiative** tech (tiers 1, 4 and 6)
adds 1 initiative (see Combat). Techs taken out of the game are kept in
`disabled/` (which Godot ignores) so they can be put back. The computer colonies follow the same rules
and research techs too (see Units).

### Buildings

Buildings live inside your hub rather than on the map. Open **Buildings** on
the bottom bar (or press B) to see what you can build and what your hub
has. Each needs its tech first (see Research). A building is paid for when
you order it and is ready at the end of the turn (you can cancel it before
then for a refund). Buildings cost more the more you have built: your first
costs 5 Titanium + 5 Sediment, and each one after costs 5 more of each (10 +
10, then 15 + 15...), whatever the type. The Greenhouse you start with
doesn't count. Cancelling one gives back what the latest one cost, and the
next costs that again.

| Building | Tech | Needs | Most | What it does |
|---|---|---|---|---|
| Greenhouse | - | - | 1 (2 with Hydroponics II) | Grows 3 Biomass a turn. Every colony starts with one. |
| Barracks | Barracks | - | 1 | Opens the Barracks room. Needed to train infantry. |
| Garage | Garage | - | 1 | Opens the Garage room. Needed to train armour; repairs damaged armour. |
| Hangar | Hangar | - | 1 | Opens the Hangar room. Needed to train air units. |
| Med Bay | Med Bay | - | 1 | Opens the Med Bay room, which heals infantry and civilians. |
| Regen Lab | Rapid Recovery | Med Bay | 2 | Units in the Med Bay heal 1 HP a turn faster. |
| Surgical Ward | Rapid Recovery | Med Bay | 2 | One more unit heals in the Med Bay at a time. |
| Machine Shop | Rapid Recovery | Garage | 2 | Vehicles in the Garage are repaired 1 HP a turn faster. |
| Repair Bay | Rapid Recovery | Garage | 2 | One more vehicle is repaired in the Garage at a time. |
| Flight Crew Quarters | Flight Crews | Hangar | 3 | Aircraft refit 1 turn faster after every flight. |

### The central hub's rooms

Every unit at home is in one of the hub's rooms. Open **Central Hub** on the
bottom bar (or press H, or click your hub) to see them, and drag a unit onto
another room to move it there. While you drag, rooms the unit can go to
light up green and the rest get a red cross; the card under the mouse says
what dropping it there would do, or why it can't go there.

The big red **RTB** (return to base) button at the top of the panel calls
everyone home: every unit drops its mission and repeats. Units still waiting
to set out, the QRF and Builders waiting at the hub for resources are stood
down at once (getting back what they were given for the job); units out on
the map turn for home with whatever they carry. Units off duty stay put.
To call just one unit home, press **Recall** next to it in **Field** (this also
calls off its repeats). A Builder back at the hub between jobs stops there
and then. A unit already heading home (aircraft too) still has Recall: it
carries on home but won't go out again - no repeats, and no duty (QRF,
Intercept) taken up again after healing or refitting. A recalled unit waits in Mission Briefing for your next order: it
doesn't pick up the Builders' shared line job by itself, and if it was the
last Builder on that job, the job ends. A unit in a battle group can't be
recalled on its own: recall its group's star to bring the whole group home.

Next to it, **Regroup** gathers the ground army (infantry and armour -
never aircraft). Nobody's mission is called off: units waiting to set out
still go and units out on the map carry on, but none repeats its order -
each joins the regroup when it's next home. QRF units carry on with their
QRF job. Every one of them goes on Regroup - standing by in
the QRF room, defending like the QRF and going off to heal when hurt -
until all of them are home and at full health (hurt units the hub has
nowhere to heal count as healed). Then the regroup ends and the whole army
comes to Mission Briefing together (units in a battle group go to their
quarters, and each group's star to Mission Briefing). Giving any one unit
Regroup in Mission Briefing does the same. While it runs the button shows
how many are home. A battle group runs the same regroup for just its own
units every time it comes home (see Battle groups).

Mission Briefing, the Airlock, the QRF room and the Break Room are open from
the start. The others show a padlock until you build their building, and sit at the end of the panel until then (after the Guard Room, the last of the open rooms).

| Room | What it's for |
|---|---|
| Mission Briefing | Idle units wait here for orders. Only units in Mission Briefing can be given a mission. Units come here when they get home. |
| Airlock | Units given a mission wait here to leave at the end of the turn. Drag one out to call its mission off. |
| Med Bay | Heals injured infantry and civilians (see Healing) - but never Guards, who heal in the Guard Room. Only injured infantry and civilians are allowed in. |
| Quick Reaction Force | Units on QRF duty (or Regroup) stand by here (see Missions). Drag a unit in to put it on QRF duty (no time limit); drag one out to take it off. The hub's Guards stand by here too. |
| Guard Room | Guards only: a hurt Guard comes here by itself to heal, 1 HP every 2 turns, one at a time, then goes back on QRF. Nobody can be dragged in or out (see Guards). |
| Break Room | Off-duty civilian units (Miner, Builders). Civilians in training are shown here. |
| Barracks | The same, for infantry. Infantry in a battle group wait here for their group's orders, and each group's star waits here while its group regroups (see Battle groups). |
| Hangar | Where aircraft live: they never go to Mission Briefing, and get their orders in Air Command (C) instead. Back from any flight they refit here for 10 turns (1 less per Flight Crew Quarters, plus 2 more for every HP they came back missing), which repairs them fully, then go back on Intercept or Standby. |
| Garage | The same, for armour units (armour in a battle group waits here too). Also repairs damaged armour (see Healing). |

Units only get to the Airlock by being given a mission, and to the QRF
room by being given QRF or Regroup (or dragged in).
Units in the Break Room, Barracks, Hangar or Garage don't need orders, so
idle turns can be skipped. The **Wait** order in Mission Briefing (in a
unit's mission dropdown) sends a unit there for the number of turns picked
in the next dropdown (1, 5, 10 or 20), after which it comes back to Mission
Briefing by itself; INF keeps it there until you drag it out. An injured
unit also gets a **Heal** order, which sends it to the Med Bay (or, for
armour, the Garage) - greyed out, saying why, if that isn't built yet.

### Air Command

Aircraft live in the Hangar and never go to Mission Briefing. **Air Command**
(C, the fighter-bomber button at the right end of the bottom bar - its number
is how many aircraft aren't refitting) shows every aircraft in
three places to drag them between:

- **Intercept**: stands by in the Hangar to go after enemy aircraft that
  come into your territory (see Intercept, under Missions). New aircraft
  start here.
- **Standby**: waits in the Hangar. Bombers start here - they can't
  intercept.
- **Refitting**: aircraft refitting after a flight. Drag one here to refit it
  now, repairing it fully.

Any aircraft that isn't refitting has a **Sortie** button (Carpet Bomb for a
Bomber): click it, then the target tile on the map. One on Intercept comes off
it for the flight. After every flight an aircraft refits, then goes back to
Intercept or Standby, whichever it was on. Dragging a refitting or flying
aircraft to Intercept or Standby changes where it goes back to.

### In the Field

**In the Field** (F) shows every unit out on the map - not those at home in
the hub, or inside an FOB or Supply Depot - as tiles in four columns:
Civilian, Battle Groups, Ground and Air. Every tile has **Show** (centre the
map on it) and **Recall**. A battle group is one tile with one Show and one
Recall for the whole group; any of its units away from its star's tile get a
bigger row of their own in it, with their own Show. The Battle Groups panel
has the same Show and Recall for each group (Recall also takes a group off
**QRF**), shows where each group is based, and has a **Rebase** button: pick
your hub or an FOB on the map and the group - star and every unit - is based
there straight away (the star is there at once; its units walk over, setting
out straight away rather than waiting in the Airlock), even while
some are healing or still on their way to it. Any rebase already given or
under way is dropped; units at home walk over now, the rest once they're
done. (Rebasing from Mission Briefing also turns round units still
walking to the old base, and skips any already based there.)

### Battle groups

The **Battle Groups** panel (G) puts ground military units (infantry and
armour) into up to 9 groups that get their orders together. Drag a unit from
the list of ungrouped units onto a group, or back onto the list to take it
out - at any time:
- **Joining at home** calls off whatever the unit was about to do
  (refunded); it goes to the group's base (rebasing there if it's based
  elsewhere) and waits in its quarters. If the group is out, or has orders,
  it goes out with the group's next order; a group on QRF standby puts it on
  its QRF once it's home and healed.
- **Joining while out** on a mission of its own, the unit drops it and
  heads straight back to the group's base. The group waits for it
  meanwhile: the star can't take orders until it's home (and healed) with
  the rest.
- **Leaving at home** takes it off the group's duty (its regroup or QRF) and
  sends it to Mission Briefing. If the last unit that can do QRF leaves, the
  group's QRF is called off.
- **Leaving while the group is out**, the unit drops the group's mission
  and heads straight back to base. If it was the last unit on the group's
  mission, the group breaks and comes home.

In each group's box (and the list of ungrouped units) hurt units are listed
first. **Skip healing** under a group's buttons takes every unit of it
waiting in a Med Bay or Garage out unhealed at once, as Skip healing does
for one unit.

A group's hurt units at an FOB heal
in its Med Bay while a Builder is on Medic duty there (armour: repaired
while a Builder is on Mechanic duty there, in its Workshop), otherwise they
go to the hub to heal by themselves and come back.

Each group is shown on the map by a gold **star** with its number. The star
is a unit of its own: it can't be trained, eats nothing, and appears with
the group's first unit and goes with its last.

- **Orders.** Units in a group never go to Mission Briefing: they wait in
  their quarters (infantry in the Barracks, armour in the Garage). You can
  only drag them to be healed (the Med Bay, or the Garage) and back. Once
  every unit in the group is home and fully healed, the star goes to
  Mission Briefing and gets the group's order. It can take any mission one
  of its units can do. Every unit that can do it gets that mission, and the
  rest escort the star. The order can repeat, like a civilian's. **Wait
  (off duty)** sends the star off duty in the Barracks (the Garage if
  there's no Barracks) for the chosen number of turns (INF: until you drag
  it back to Mission Briefing).
- **Out on the map**, the group moves as one: the star and every unit with
  it walk the same route, at the pace of the slowest, and end each turn on
  one tile (on the way home too). The star never fights. It's never in a
  battle and can't be shot, and isn't shown in assault or demolition
  replays. A unit that breaks heads home by itself while the rest carry
  on; they all regroup once the mission's over. Hovering over the tile
  lists the group as one, its units under the star. On **QRF** duty the
  star picks which intruder to go after and the whole group goes together.
- **Breaking.** If every unit doing the group's mission breaks or dies,
  the group breaks too: the star goes straight home, its escorts follow, and
  the group regroups. If every unit in the group dies, the star goes.
- **Coming home**, the group regroups - the same Regroup as the whole
  army's, just for its own units. They stand by in the QRF room, defending
  the hub, and hurt ones go off to heal and come back. Meanwhile the star
  waits in the Barracks, showing how many are home and healed. Once they
  all are, the units go to their quarters and the star to Mission Briefing
  (or it takes up its repeat order). A unit that gets hurt while waiting
  at home goes off to heal by itself, and its group regroups until it's
  better. On QRF duty, a unit that's healed rejoins the group's QRF
  straight away.
- **Regroup** and **RTB** treat a group as one unit: in the army's Regroup
  the group regroups with everyone else. Drag a star from the
  Airlock (or the QRF room) to Mission Briefing to call off its group's order.

### Healing

Injured infantry and civilians heal in the **Med Bay**, and damaged armour is
repaired in the **Garage**. Units that come home hurt go straight there (if
you've built it), and move on to Mission Briefing once fully healed. If you
haven't built one, they go to Mission Briefing and stay hurt.

Only one unit heals at a time, 1 HP a turn; the rest wait their turn. The
ones waiting are listed at the top of the room in healing order. Drag a unit
onto another one in the queue to put it in that place. Surgical Wards and
Repair Bays heal more units at once; Regen Labs and Machine Shops heal
faster (all four come from the Rapid Recovery tech).

**Skip healing** (Skip repair for armour) on a unit's card in the Med Bay or
Garage - or an FOB's Med Bay - sends it out still hurt, on to whatever it
would do once healed: Mission Briefing, its battle group, a duty it left to
heal (QRF, say), or back to its base. Nothing sends it to heal again until
it next goes out; when it comes home hurt after that, it heals as usual.
Drag it back into the Med Bay to heal it after all. Aircraft are repaired by refitting in the **Hangar** after every
flight (see Missions): they come out of it at full HP.

### Units

Train units from **Training** on the bottom bar. Every unit takes 1 turn to
train - what holds you back is resources, not time. Your work is split between two civilians:

- The **Miner** harvests deposits. You start with one and can never have
  more. If it dies, a new one costs no resources (only its biomass), so you
  can never be left with no way to gather anything.
- **Builders** build foundations, bridges, conveyor belts, extractors,
  command points, FOBs and Supply Depots, paying from your stockpile. You start with none and may
  have 1 (raised by the Workforce techs); each costs 1 Gold + 1 Titanium.

Give the Miner a repeating harvest order (see Missions) and it gathers on
its own while your Builders build.

**Medics and Mechanics.** Once you've researched **Field Medicine** (tier 3),
a Builder can go on **Medic** duty (for infantry) or **Mechanic** duty (for
armour) from Mission Briefing: pick one of your FOBs (not a Supply Depot), or
your hub. It goes there and stays until you recall it (or, at the hub,
drag it out of the Med Bay or Garage):

- **At an FOB** it goes inside, and the FOB shows a **red cross**
  for each Medic and a **wrench** for each Mechanic. Each Medic opens the
  Billet and heals one injured infantry unit inside 1 HP a turn, so two
  Medics heal two at once. Each Mechanic repairs one damaged armour unit
  inside 1 HP a turn, wherever it's waiting in the FOB. An FOB with no
  Medic doesn't heal infantry, and one with no Mechanic doesn't repair
  armour. Hurt infantry already inside with nothing to do when a Medic
  arrives go to the Billet by themselves. They show in the base's panel -
  Medics in the Billet, Mechanics in the Workshop - each with a **Recall**
  button. (Guards are never healed by them.)
- **At the hub** (which needs a Med Bay for a Medic, a Garage for a
  Mechanic) it works in that room: one more unit heals (or vehicle is
  repaired) there at a time for each.
- If its FOB or depot is lost, it comes home.

Every hub also starts with 3 **Guards**, its defence against early rushes,
and every FOB and Supply Depot you build comes with 3 more. They hit 1 less
than Infantry against everything, and are infantry, but eat no Biomass, aren't trained, and
**look after themselves - you can't give them any order**, drag them
between rooms or send them anywhere. The only say you have over them is
**Sally out** from a besieged hub, FOB or depot, which takes everyone
inside (see Sieges). That button sits next to the Guards count in the
Central Hub and each base's panel, greyed out unless the place is under siege.

- At the hub or an FOB they stand by on **QRF** there with no time limit,
  so they defend your structures from turn 1 (see QRF under Missions); at a
  Supply Depot they wait in its **Guard Room**.
- A hurt Guard comes off QRF and goes to its base's **Guard Room** (the hub
  has one too). The Guards there heal **1 HP every 2 turns (half an HP a turn), one at a time** - the
  one healing is in a green box, like a Med Bay - and go back on duty once
  healed. Nothing else heals them: not a Med Bay, a Medic or Heal at hub.
- While nobody is healing in a Guard Room and its place has fewer than 3
  Guards, a **new Guard arrives there at 1 HP** - but not while the place
  is under siege (healing goes on). So a lost Guard is replaced by itself,
  slowly.
- Guards are **lost with their FOB or depot** if it's destroyed or taken.
- No one else goes in a Guard Room, and Guards take no part in Regroup,
  RTB or battle groups.

Other units: Infantry cost 1 Gold + 2 Titanium,
armour 1 Gold + 3 Titanium + 2 Sediment, and aircraft 1 Gold + 2 Titanium.
Specialist units (every infantry, armour or air unit except
Infantry, APC and Chopper) cost 1 Electrum on top. Every military unit
(anything but Miners and Builders) also costs 1 more Gold for each
military unit you've trained before: the 1st Infantry costs 1 Gold, the
2nd 2 Gold, and so on.

Infantry need a Barracks, armour a Garage and air units a Hangar before you
can train them (see Buildings). Infantry, APC and Chopper need only their
building; every other infantry, armour and air unit also needs its own tech
(see Research).

Each unit has a type, which decides its icon's shape, how much damage it
takes, how it moves and fights, and which room it waits in:

| Type | Icon | Special |
|---|---|---|
| Civilian | Circle | - |
| Infantry | Pentagon | - |
| Armour | Square | Fires **twice** each time its turn comes in a battle. Can't capture or demolish. |
| Air | Top-down outline of the aircraft | Flies straight to its target and home again in one turn (see Missions), then refits in the Hangar for 10 turns. Drawn above the ground units on its tile, pointing the way it flies. |

Each ground unit's icon shows its short name, e.g. W, I, AA. Aircraft show no label: each has its own outline - Chopper a helicopter, Fighter a Spitfire, Fighter Bomber a Eurofighter, Bomber a Lancaster.

| Unit | Type | Label | Cost | Turns | Missions |
|---|---|---|---|---|---|
| Miner | Civilian | MI | Free (only 1) | 1 | Harvest |
| Builder | Civilian | BU | 1 Gold, 1 Titanium | 1 | Build, Repair, Medic, Mechanic |
| Guard | Infantry | G | Not trained: 3 at the start, 3 with every FOB or depot, replaced by themselves (no Biomass) | - | None - they look after themselves |
| Infantry | Infantry | I | 1 Gold, 2 Titanium | 1 | Move, garrison, escort, capture, demolish, siege, QRF |
| Assault Infantry | Infantry | AS | 1 Gold, 2 Titanium, 1 Electrum | 1 | As Infantry |
| AT Infantry | Infantry | AT | 1 Gold, 2 Titanium, 1 Electrum | 1 | As Infantry |
| Stinger Infantry | Infantry | ST | 1 Gold, 2 Titanium, 1 Electrum | 1 | As Infantry |
| APC | Armour | APC | 1 Gold, 3 Titanium, 2 Sediment | 1 | Move, garrison, escort, QRF |
| Tank Destroyer | Armour | TD | 1 Gold, 3 Titanium, 2 Sediment, 1 Electrum | 1 | As APC |
| Tank | Armour | T | 1 Gold, 3 Titanium, 2 Sediment, 1 Electrum | 1 | As APC |
| Anti-Aircraft Gun | Armour | AA | 1 Gold, 3 Titanium, 2 Sediment, 1 Electrum | 1 | As APC |
| Chopper | Air | CH | 1 Gold, 2 Titanium | 1 | Sortie, intercept |
| Fighter | Air | F | 1 Gold, 2 Titanium, 1 Electrum | 1 | Sortie, intercept |
| Fighter Bomber | Air | FB | 1 Gold, 2 Titanium, 1 Electrum | 1 | Sortie, intercept |
| Bomber | Air | B | 1 Gold, 2 Titanium, 1 Electrum | 1 | Carpet bomb |

The computer colonies (`scripts/ai/ai_controller.gd`) build up in phases,
each ending at a milestone, and drop back a phase if they lose what got them
there: first a Miner (if they've lost theirs) and Builders up to their
limit, then a Titanium and a Sediment extractor, then a Gold one, then one
on every deposit within 5 tiles of their hub or a Supply Depot (where
foundations and belts cost 1), then an Electrum one - started only once
they can pay for the whole line, the Miner fetching Electrum by hand until
then - then any deposit. Within a phase they go for the objective that's
**cheapest to build** (by what its line would cost, not by distance), with
no range limit; once they have the Command Points tech, control points
compete too. If a **Supply Depot** on the way would make it cheaper overall,
they build the depot first. Before any of that comes, most urgent first:
food while they're short of biomass, **relinking** their own cut-off extractors,
command points, depots and FOBs, **linking** structures they captured (they
give up if it's taken back or destroyed first), and an **FOB** wherever one
of their extractors is out of QRF range and an FOB could cover at least 3
of their extractors, deposits, command points and depots. Builders going to
relink or link a line take an escort if one is free. If a rival holds a
deposit cheaper to reach than their project, they send Infantry to capture
it. All their Builders work on one job at a time.

The Miner fetches what they're short of - until a Titanium and a Sediment
extractor are online, after which it only fetches Electrum, and once they
have Labwork it only does Research. Either way, while they have no Gold
extractor it fetches Gold when they're short. They only build Biomass
extractors while biomass production is below +3, and Gold extractors only
while their Gold isn't full (see Resources). Alongside, they train an army to use up their biomass and research what
they can afford: first the Barracks and Med Bay techs (and any tech before
them on their trees), with the Miner fetching the Electrum for them once a
Titanium and a Sediment extractor are online, then whatever is cheapest. Hub buildings come first of all (after repairing their hub
whenever it's damaged): they order every building they're allowed as soon as
it's unlocked, saving up and sending the Miner for any they can't afford yet.

**QRF** only where it's needed: a base (their hub or an FOB) with enemy
ground units within 8 tiles gets one more unit on QRF than there are
enemies (Guards count at the hub), and stands them down once the enemies
have gone. **Raids** go for one rival: the nearest - unless one colony is
winning by a mile (at least twice the size of the next, counting its
extractors, depots, FOBs, units and command points), when they go for that
one instead. Once their land units at home (idle or on QRF, not Guards)
outnumber that rival's units on QRF, all of them go together, armour escorting the Infantry. With at least twice the defenders
at one of the rival's bases, they besiege that base (its hub, an FOB or a
Supply Depot); otherwise they go for its nearest other structure - capturing it if it's within
5 tiles of their own belts (and then linking it), demolishing it if not.
Then they come home. If a rival's team is **one command point short of
winning**, they drop everything to stop it: the raid goes at once, however
few they are, straight for that colony's command points (capturing or
demolishing them), and their Bombers hit its command points first. Their own besieged bases sally out when those inside
have more HP between them than the besiegers, and otherwise sit tight. When a teammate's hub is under siege, their whole
party at home (idle or on QRF, not Guards) marches on the besiegers first, each onto one of their posts, to fight them
off alongside the garrison's sally. A unit whose way to a mission passes one of their
other bases (an FOB, or the hub) rebases there first.
Their aircraft only go for targets they can see (the fog of war): half of those that can intercept stand by on Intercept; Bombers carpet bomb the structures they can see of the rival they're going for, then the nearest others (or a hub); the rest fly sorties at enemy units in sight. Hurt units go to be healed (a Med Bay or Garage, or an FOB's Med Bay while a Medic is there) before they're given anything else to do. With Field Medicine they keep one Builder on Medic duty at each FOB that has infantry based at it, as long as they have another Builder to build with.

### Combat

Every unit has 10 HP, except Miners and Builders: 5 (10 with Civil
Defence). Damage per shot depends on the attacker and the target's type
(hover over a unit in Training to see its numbers). Fighting units do the
same to civilians as to infantry:

| Attacker | vs Infantry | vs Civilian | vs Armour | vs Air |
|---|---|---|---|---|
| Miner, Builder | 1 | 2 | 0 | 0 |
| ...with Civil Defence | 3 | 3 | 2 | 2 |
| Infantry | 3 | 3 | 2 | 2 |
| Guard | 2 | 2 | 1 | 1 |
| Assault Infantry | 6 | 6 | 2 | 2 |
| AT Infantry | 3 | 3 | 8 | 2 |
| Stinger Infantry | 3 | 3 | 3 | 10 |
| APC (x2 shots) | 3 | 3 | 3 | 2 |
| Tank Destroyer (x2) | 2 | 2 | 6 | 0 |
| Tank (x2) | 6 | 6 | 4 | 0 |
| Anti-Aircraft Gun (x2) | 3 | 3 | 1 | 10 |
| Chopper | 6 | 6 | 6 | 6 |
| Fighter | 6 | 6 | 1 | 10 |
| Fighter Bomber | 10 | 10 | 10 | 6 |
| Bomber | 0 | 0 | 0 | 2 |

**Preferred targets.** Each unit would rather shoot the type it does the
most damage to: if any enemy of that type is in the fight it shoots one of
them at random, otherwise the type it does the next most damage to, and so
on. Types it does equal damage to are equally preferred. Civilians always
come last, whatever the damage, so fighting units only shoot civilians when
nothing else is left. The Training tooltips show each unit's order
("Shoots first: ...").

A battle starts when units of different colonies end up on the same tile,
try to walk past each other, or start a turn on the same tile. The battle
takes in those tiles and every tile around them: every unit standing in that
area joins in (units at their own hub stay safe), and battles whose areas
overlap become one. Everyone in it stops for the turn, and one round is
fought:

1. Each colony's units are put in a list in random order - hurt ones too -
   except that civilians always go last (aircraft are mixed in with the
   rest of the military units).
   The lists take turns highest **initiative** first (colonies with the same
   initiative go in a random order). The sides take turns: each turn, a
   side's next unit still in the fight fires. If a unit was killed or broken
   before its turn came, the next one on its side fires instead, so a side
   never loses its turn while it has units left. Once one side has nobody
   left to fire, the other side's remaining units fire one after another.
   A side with 2 or more initiative above its opponent takes that many
   turns in a row at the start (2 above: 2 turns, 3 above: 3, and so on)
   before the sides alternate.
2. Every unit fires once (armour twice in a row - the second shot at the
   same enemy if the first didn't kill or break it), at an enemy still in the
   fight, picked at random from its preferred targets (see above). A unit hit to 0 HP dies at once; one hit leaving it at or below
   half its HP (5 or less) breaks and flees at once - even one that was
   already there, so a hurt unit fights on until it's hit again. Either way it's out of
   the fight and doesn't get to fire.
3. Units that fled abandon their mission, retreat a tile towards their
   hub, then walk home. Aircraft fly home in the air return phase that turn.

Units still sharing a tile next turn fight another round. Damaged units
show a health bar, and heal in the hub once they get home (see Healing).

After each turn the camera moves to every battle and replays it shot by
shot, on its tiles as the map shows them - belts, extractors, FOBs and all. Each unit fires its own kind of shot: Assault Infantry,
Anti-Aircraft Guns and Fighters a machine-gun spray, Tanks a big shell,
Fighter Bombers and Stinger Infantry missiles, and everyone else a single
bullet (looks only - it doesn't change the damage; storming a hub, FOB or
depot shows bullets, or a spray from those that have one). The top of the screen shows each side's initiative (highest fires
first). **Skip** jumps to the end of one battle; **Skip all battles** (or
**Space**) skips the rest for that turn at once. Replays are grouped by
place: whatever happened on the same tiles plays together, in the order it
happened (a fight with a Bomber, then its bombing run). Each battle is shown on its
tiles as they were when it was fought, before anything bombed or blown up
later that turn. Until the replays are over
the map gives nothing away: units keep the health they had, the dead stay
put, and units that broke stay where they stood (sharing their tile as
before) - only then do they step back and the dead fade out. On top of that,
the game takes a picture of the map once the turn's moves have played out,
before any battle is fought: every tile a replay plays on is shown from that
picture - everyone where they fought, before the results - until that place's replays have played, so nothing that happened
there (a sally's outcome, a unit going inside, a belt changing hands) shows
early. Everywhere else the turn's moves play out on the map as usual.

Hubs, FOBs and depots get replays of their own too, played with the
battles (when it's your structure or your units, or you can see it):
- **Siege blasts** (and demolition): the Infantry run up, lay dynamite
  against it, run back and it blows; its health bar drops (or, your own,
  it's flattened).
- **Belts and extractors**: blowing up another colony's conveyor belt or
  extractor (Demolish, or besiegers clearing the belts round their target)
  plays the same way, on the tiles drawn as the map draws them - belts
  linked up, foundations, deposits - and the tile is left as rubble. In a
  siege it's shown as part of it: the besieged base with its health bar and
  every besieger at its post.
- **Bombing**: the Bombers fly slowly over, each dropping a stick of bombs.
  A hub, FOB or depot loses health; anything else they hit (a belt, an
  extractor, a foundation) goes up in one big blast and is left as rubble
  (a bridge falls into the chasm), drawn as the map draws it. Units
  on the tile watch from its edge; their health bars drop as the bombs
  land, and any killed fade away. If anyone fought the Bombers there, it's
  all one fly-past replay (see Air fights below).
- **Air fights**: a fight with aircraft in it (a Bomber's run, a sortie,
  interceptors, or aircraft over a fight on the ground) plays as a
  fly-past: the ground units stand on their tiles and fight there as in any
  battle, and the aircraft fly in one at a time, each in its own lane -
  yours and your allies' from the left, the rest from the right - each as it first
  shoots or is shot at (any that never do come in last), and keep flying
  level across the whole battle, fading in just outside its edge and out
  past the far one, coming round again while still in the fight,
  shooting and being shot at as they go; the shots play out
  as usual - ground fire going up, aircraft shooting each other, the shot
  down spinning in to burn, one that breaks veering off and speeding away -
  and the rest fly off at the end. A Bomber that
  came through drops its bombs as it passes over the tile, as soon as it's
  in and the units
  its bombs hit have done their part in the fight, then the fight carries
  on.
- **Storming** a hub, FOB or depot: the attackers stack up outside the door,
  blow it in and fight inside - the Unbreakable defenders marked with a
  shield - ending **Captured!** (a flag goes up in their colour) or
  **Held!**.
- **Sally out**: a normal battle round the base. If friendly forces outside
  set it off (by walking into the siege), they walk into view first; then
  the garrison bursts out of it one at a time as each joins the fight. At
  the end it runs back in - after a draw, with the friendly forces too.
- **Capture** (a belt or extractor): the Infantry, already on it after
  their turns capturing, lower the owner's flag and raise their own, and it
  turns their colour.
Every unit that did the same thing to the same structure that turn is in
one replay, and anyone else standing nearby watches. Belts and extractors
one colony blows up close together (2 tiles apart or less, or round the same
besieged base) play as one replay: everyone runs to their own target and
they all go up at once. Captures close together play as one the same way,
every flag changing at once.

### Missions

Open **Mission Briefing** on the bottom bar, pick a mission from a unit's
dropdown, press **Select Target** and click a tile. (Escort, QRF, Intercept, Regroup,
Wait and Heal need no tile: the button says **Give Order**.) Once the last
unit waiting there has its orders, Mission Briefing closes by itself.

The second dropdown says how many times to do it: 1 (the default), 5, 10,
20 or INF for forever (for Intercept and Wait it's the number of turns).
Only civilians repeat orders: military units do each order once, so for
them the dropdown only shows for Wait and Intercept. QRF never shows it:
QRF duty has no time limit. Each time the unit is back in Mission Briefing (hurt units
once healed, aircraft once refitted) it's given the same order again at the
end of the turn, and sets out the turn after. If the hub can't pay for it
yet, the unit waits until it can. If the order can't be given any more (e.g.
the deposit is gone), it stops repeating. To stop a unit repeating, press
**Cancel** next to it in **Field** while it's waiting to set out, or use
**RTB** (see The central hub's rooms).

Builders work as a team: when you give one Builder a line job
(foundations, belts, an extractor or a command point), every Builder
waiting in Mission Briefing joins it, and so does any Builder that gets
home or finishes training before it's done - they split the tiles between
them. A bridge order goes to just the Builder you picked.

| Mission | Who | What it does |
|---|---|---|
| Move | Infantry, armour | Walk to a tile, then come home |
| Patrol | Infantry, armour | Walk to a tile and patrol it for 20 turns: it holds the tile, fighting any enemy that comes onto it or tries to slip past, and goes after any enemy unit it can see (not in the fog) within 3 tiles of it (after everyone else has moved, like QRF), then walks back to the tile. When the 20 turns are up it finishes any chase it's on, then comes home |
| Garrison | Infantry, armour | Pick one of your FOBs or Supply Depots: go there and stay inside for 40 turns (in its Billet), defending it if it's stormed, then go home. Its home doesn't change. Recall sends it home sooner |
| Harvest | Miner | Bring back 1 resource from a deposit. Not Gold while your Gold is full (a Miner already out on one comes home) |
| Research | Miner (needs Labwork) | Stay in the hub (Break Room) working in the lab: +0.1 Electrum a turn, with no time limit, until you drag it out. It can't harvest meanwhile |
| Build | Builder | Foundation, bridge, conveyor belt, extractor, command point, FOB or Supply Depot. Lines (foundations, belts, extractors, command points) pay as they go; anything else can be ordered before you can afford it - the Builder waits in the Airlock ("Waiting for 5 Titanium to set out (1st in line)"), then pays and sets out once you can. Builders waiting like this are paid for in the order you gave them; one you can't afford yet holds up the ones after it (cancel it to let them go) |
| Medic | Builder (needs Field Medicine) | Go inside one of your FOBs (not a Supply Depot), or the hub's Med Bay, and heal injured infantry there until recalled (see Medics and Mechanics) |
| Mechanic | Builder (needs Field Medicine) | The same for armour: repair damaged armour inside an FOB, or one more at a time in the hub's Garage |
| Repair | Builder | Take 5 Titanium + 5 Sediment to one of your damaged FOBs or Supply Depots and restore 1 of its 5 health (1 turn on the spot), then go again until it's fully repaired (waiting while you can't pay). Only offered while one is damaged |
| Escort | Infantry, armour | Follow a unit from the hub wherever it goes, fighting beside it; done as soon as that unit's mission is over (it heads home too, and stops repeating once that unit has no repeats left). Not aircraft |
| Capture | Infantry | Take over an enemy extractor, conveyor belt or command point (3 turns on the spot). Not hubs, FOBs or depots (use Siege) |
| Demolish | Infantry | Tear down foundations, bridges, belts, extractors or command points (3 turns on the spot), or your own FOB or depot in one go. Not enemy hubs, FOBs or depots (use Siege) |
| Siege | Infantry | Besiege an enemy hub, FOB or Supply Depot from the tiles round it (spreading out evenly): 1 health off every 3 turns each, staggered; at 0 storm it, and if it falls rebase into it - or go home, from a depot (see Sieges) |
| QRF | Infantry, armour | Pick your hub or one of your FOBs (its 5-tile range is outlined): go there (based there from then on), then stand by - the Quick Reaction Force room, or inside the FOB - and defend your extractors, belts and hub (see below) |
| Regroup | Infantry, armour | Gather the whole ground army at home (units out finish their mission first; QRF units keep their job) and stand by like the QRF until every unit is home and healed, then the whole army goes to Mission Briefing (see The central hub's rooms) |
| Rebase | Infantry, armour | Move the unit's base to one of your FOBs linked to the hub, or back to the hub (see FOBs) |
| Sortie | Chopper, Fighter, Fighter Bomber | Fly straight to any tile but a hub and fight there (see below) |
| Intercept | Chopper, Fighter, Fighter Bomber | Stand by in the Hangar and fly at enemy aircraft that come into your territory (see below) |
| Carpet Bomb | Bomber | Fly to a tile and flatten everything man-made on it, or knock 1 health off an enemy hub, FOB or Supply Depot, in one turn; 4 damage to every ground unit there (yours too) (see below) |

**Aircraft.** Aircraft don't walk, and every flight takes one turn. Before
anyone on the ground moves, each aircraft on a sortie or carpet bombing
jumps straight to its target, over anything in between - so it catches
whoever is on that tile at the start of the turn, and they stay to fight. It
starts or joins battles there like anyone else, and enemies that walk onto
it that turn join in. Then interceptors fly (see Intercept), and only then
does everyone on the ground move. After combat comes
the **air return** phase: every aircraft still out flies straight home and
refits in the Hangar for 10 turns (1 less per Flight Crew Quarters, plus 2
more for every HP it came back missing), which repairs it fully. It then goes to Mission Briefing - or, on Intercept duty,
straight back on standby.

In battle, aircraft fire in among the other military units and always
shoot enemy aircraft first. Most ground units do only 2 damage to aircraft; the
Anti-Aircraft Gun and Stinger Infantry do 10. In the battle replay aircraft
fly above their hexes, and ones shot down crash and burn; a fight that's
all about aircraft plays as a fly-past (see the battle replays under Combat).

**Sortie.** Fly to any tile but a hub and fight whoever is there.

**Intercept.** The air force's QRF: the aircraft stands by in the Hangar
(put on and taken off Intercept in Air Command). When
enemy aircraft land in your territory (on one of your structures, or on or next to
your hub), interceptors fly at them the same turn: the enemy nearest your
hub first, sending interceptors until you have one more aircraft there than
they do (counting any of yours already there), then the next. Fighters go
up first, then Choppers, then Fighter Bombers. Interceptors not needed stay
on standby, in reserve for the next turn.

**Carpet Bomb.** The Bomber's only mission. Pick something man-made or an
enemy hub; if the Bomber comes through the battle there, it flattens
everything man-made on the tile (leaving Rubble, or the Chasm for a bridge)
or knocks 1 health off the hub, in the same turn. The bombs also do **4
damage to every ground unit on the tile**, yours and allies' too (not aircraft, nor units
sheltering inside an FOB there), which can kill them. Enemies on the tile, or
who walks onto it that turn, fights the Bomber first: the bombs only fall if
it comes through. A foundation can't go on
Rubble: a Builder laying foundations (or belts over them) clears it first,
by itself - a free turn's work - then carries on. Its guns can't hurt ground
units at all, and do only 2 to aircraft.

**QRF (quick reaction force).** QRF units don't move with everyone else.
Once every other unit has finished moving, each QRF unit heads for the
nearest enemy standing on one of your structures (extractors and conveyor
belts; foundations and bridges can't be owned) or in your **territory** -
right next to your hub or any of your FOBs - hoping to start a battle - but only enemies within 5 tiles of its base (the
hub, or its FOB). It picks again every turn, and walks back to the
QRF room once no enemies are left there. Territories can overlap (two
rivals' FOBs 2 tiles apart): both sides' QRF then answer there. It stays on duty with no time
limit, until you drag it out of the QRF room (or recall it). A hurt QRF
unit standing by goes to the Med Bay or Garage and comes back on duty once
healed; one that breaks in battle does the same once it's home.

### Building an economy

Harvesting by hand brings back 1 resource per trip (not Biomass - only
extractors get that). For a steady income:

1. Lay **foundations** from your hub out to a deposit, and on the deposit.
   Each costs Sediment by its distance from your hub - or from your nearest
   **Supply Depot** linked to it (see below): 1 within 5 tiles, 3 within 10,
   10 within 20 and 20 beyond - so far-off lines (like the ones to Electrum)
   are a big investment unless a depot is near.
2. Build **conveyor belts** on the foundations, including on the deposit.
   Each costs Titanium in the same distance bands (1, 3, 10 or 20).
3. Build an **extractor** on top of the belt on the deposit. It costs
   Titanium and Sediment, as much of each as a foundation or belt on its
   tile (1 + 1 near your hub, up to 20 + 20 far out). A Biomass
   extractor adds 2 to your biomass production while its deposit lasts;
   Titanium, Sediment and Gold extractors deliver 0.2 per turn (1 every 5
   turns) and Electrum extractors 0.1 (1 every 10 turns).

Each resource's numbers (deposit sizes, where it appears, what the Miner
harvests per trip, what an extractor delivers) and its map icon live in its
own file in `scripts/resources/`.

Belts can only go on foundations (never across a bridge), and extractors only on belts.
Ordering a Build Extractor does all three steps for you.

### Supply Depots

Once you've researched **Supply Depots** (tier 1), a Builder can build a
**Supply Depot** on one of your conveyor belts (not on a deposit, control
point or hub, nor in another colony's territory; ordering one lays the belt line out to it, like an FOB). While
it's linked to your hub by belts it's a **new start point for prices**: each
foundation and belt costs by its distance to the nearest of your hub and your
linked depots, in the same bands (1 within 5 tiles, 3 within 10, ...). So a
depot 10 tiles out makes the next 5 tiles cost 1 each instead of 10. Belts
already built keep their price. When a depot is nearer a job than your hub,
the line runs from the hub to the depot and on from there, and Builders
walk out that way (the preview says "Via the Supply Depot at ...").
Builders on a line also **restock** at the nearest of your hub and linked
depots (by walking distance) between steps, rather than walking back to
the hub every time. If the depot a line runs via is cut off from the
hub (its belts broken), the order is **called off** and the Builder comes
home: mend the belts and give it again, rather than paying full price from
the hub.

While you pick where to build anything priced by distance (a foundation,
belt, extractor, bridge or command point) the price bands show on the map:
one outline per band round your hub and linked depots together (merged,
not a ring each), green within 5 tiles (1 each), yellow within 10 (3 each)
and orange within 20 (10 each; 20 beyond), with each tile's own price in
small numbers at its bottom. Placing a depot shows them with the depot
under the mouse counted in.

- The first costs 5 Titanium + 5 Sediment, and every depot you build adds
  5 of each (10 + 10 for the second, 15 + 15 for the third...). FOBs are
  priced separately (captured depots don't count, and losing one doesn't
  lower the price).
- Its light is green while it's linked and red while it's cut off - then it
  doesn't lower any prices until the link is restored.
- Enemy Infantry take it by **Siege**, like an FOB (see Sieges) - it then
  works for them, if linked to their hub. Like an FOB it has **5 health**:
  each besieger's blast or Bomber run takes 1 (a Bomber never the last). A
  damaged depot shows a health bar; give a Builder **Repair** to restore 1
  health a trip. Your own Infantry demolish your own depot in one go.
  Enemy units can't walk through it.

### Movement

Units have 3 movement points. Open ground costs 3 (one tile a turn);
foundations and bridges cost 1, so foundations triple your speed. A unit with
any movement left can always take one more step, whatever the tile costs: two
foundation steps and then one onto open ground is a turn's move, so nobody
gets stuck at the end of a road. Bridges span
chasms: narrow, one-tile cracks in short broken stretches (there are no other
impassable tiles). Every bit of open ground can be walked to without a bridge,
so belt lines can always get round them; a bridge is a shortcut. A bridge
costs Titanium and Sediment, as much of each as a foundation on its tile
(1, 3, 10 or 20 of each by distance - see Building an economy).

### Fog of war

You only see what your colony can see. Tiles out of sight are greyed out:
you still see the ground, deposits and structures there, and no units at
all. Structures (and hubs) in the fog are drawn in the colour of whoever
owned them when you last saw them - so a capture you didn't see shows the
old owner until you look again - or in grey if you've never seen them.
(This memory isn't saved: after loading a game it fills in again as you
look around.)

What gives vision:

- every unit out on the map: its tile and the six around it;
- your hub: its tile and the six around it;

and, once you've researched **CCTV** (tier 1):

- every FOB: its tile and the six around it;
- every extractor linked to your hub: its tile and the six around it;
- every belt linked to your hub: its own tile.

**Radar Masts** (tier 4) lets every structure see 1 tile further. When an enemy
unit comes into view, an "Enemy sighted" banner tells you where. The
computer colonies' aircraft only go for targets they can see (and, like yours, patrols
only chase what they can see); otherwise
they aren't limited by the fog yet.

### Tutorial tips

With tutorial tips on, a popup explains each thing the first time it comes
up, and holds the turn until you close it. The first few walk you through
the opening: training a Builder, connecting a Titanium and a Sediment
extractor, then fetching Electrum for research. After that come tips for
each unit type (and battle groups) as you first train one, each specialist
unit, structure and building as its tech is researched (Supply Depots with
an animated price diagram), and events: food running out, the first enemy
sighted, the first battle, the first siege, your hub being hit, and how to win - and one for
each HUD panel (and the FOB panel) the first time you open it. Each tip
shows once per game. **Turn off tips** on any tip, or the menu, turns them
off; the menu turns them back on. Every tip is its own file in
`scripts/tutorials/`.

## Controls

| Key / mouse | Action |
|---|---|
| WASD / arrow keys | Pan the map |
| Mouse wheel | Zoom |
| Left click | Select a target; click your hub or an FOB to open it, or a tile with your units on it for a box showing what they're doing (with Recall) |
| Right click / Esc | Cancel targeting (Esc also closes the unit box, then the open panel; with nothing open it opens the menu) |
| H / M / G / F / C / T / B / R | Central Hub, Mission Briefing, Battle Groups, In the Field, Air Command, Training, Buildings, Research panels |
| E | Show or hide the event log (hidden at the start) |
| Drag a unit card | Move a unit between the hub's rooms (Central Hub panel) |
| Space | End turn (or Next); while idle turns are being skipped, stop on this turn |
| Enter | End turn (skips Next) |
| F5 / F9 | Save / load (also in the Esc menu) |

**The menu** (Esc with nothing else open): Resume, Save game, Load game,
Tutorial tips on/off, the testing resources button, Main menu and Quit.

The bottom bar's buttons are icons only. Hover over one and the info box
(bottom right) shows its name, key and what it's for. A number on a button's
corner is its count, e.g. units ready for orders on Mission Briefing.

**Skip idle turns** (top bar) moves straight on to the next turn while
nothing needs you, nobody is in enemy territory (your units on a
rival's structures or hub, or theirs on yours), and no siege you're in is
going on. Something needs you when
units are waiting for orders,
when you can train a unit (you can afford it and feed it), when you can
build a hub building (unlocked, room for it and affordable), or when you
can afford a research. Then the End Turn button shows **Next**: clicking it
(or pressing Space) opens Research, Buildings, Training or Mission
Briefing, in that order (right to left along the bottom bar, Mission
Briefing being the leftmost button). Closing that panel counts it as dealt with, and
it stays that way turn after turn: it only stops you again when something
new turns up (a unit, building or tech that wasn't on offer when you
closed it, or one that went off offer and came back).

The **Waiting on you** list down the right of the screen, under Events,
always shows what's stopping turns being skipped: click an entry to open
its panel, or, for units in enemy territory or a siege, to centre the map
on them.

The **End Turn button** is big and round, in the bottom right corner. Its icon says what it does: a **play** triangle ends the
turn; a bouncing **arch arrow** is Next; a **pause** sign shows while idle
turns are being skipped - click it to stop on this turn. Clicking it and
pressing **Space** do exactly the same thing. (Enter always ends the turn,
skipping Next.) While a panel (Central Hub, Mission Briefing, an FOB...),
the menu or a popup is open, the button is greyed out and Space and Enter
don't end the turn: close it first.

To stop on a turn that is being skipped, click the pause button or press
**Space**: play waits on that turn so you can give orders, and ending it
(the button, or Space again) carries on skipping. Opening a panel or the
menu stops on the turn the same way.

Units waiting in Mission Briefing work the same way: closing Mission
Briefing with units still in it lets the turn end, and it only stops you
again when another unit arrives there. Units about to repeat an order
don't count. (Wait parks a unit off duty in its quarters, so it doesn't
count either.)

Some events also stop Skip idle turns and show a banner at the top of the
screen (the full list is in `scripts/game/notices.gd`): your hub being
damaged (or you damaging a rival's), an enemy demolishing, capturing or
taking one of your structures, and - as a milder amber banner - an enemy unit
coming into view out of the fog of war ("Enemy sighted"). Each banner, and
each popup, moves the camera to where it happened.

## Running the game

Open the project folder in Godot 4.7 and press Play (F5 in the editor).

## For developers

- `scripts/game/turn_manager.gd` lists everything that happens in a turn, in
  order.
- Every action, human or AI, is an order sent through
  `scripts/game/orders.gd`.
- Each player (human or AI) is a `Player` (`scripts/core/player.gd`): its
  hub, stockpile, units, training and buildings all live there.
- Each unit and structure keeps all of its data in its own file under
  `scripts/units/` and `scripts/structures/`. Units are in a folder per
  type (`scripts/units/civilian/`, `infantry/`, `armour/`, `air/`); the
  shared `Unit` base is `scripts/units/unit.gd`, and armour and air units
  also share `armour/armour_unit.gd` / `air/air_unit.gd`. Register new
  units in `Registry.units()`.
- Buildings inside the hub (e.g. the Greenhouse) each have a file in
  `scripts/buildings/`; register new ones in `Building.create_all()`.
- Techs are all listed in `scripts/techs/tech_list.gd` (each tier must have
  exactly 6 - see the note at the top); `Player` answers what they unlock
  and raise (`has_tech()`, `get_building_limit()`, `get_builder_limit()`...).
- The hub's rooms each have a file in `scripts/rooms/`, holding what
  happens to the units in them; register new ones in `Room.create_all()`.
- The HUD (`scripts/ui/hud.gd`) is the frame; each bottom-bar panel
  (Central Hub, Mission Briefing, Field, Training, Buildings, Research) has its own
  `*_panel.gd` file, and shared button/box styles live in `ui_style.gd`.
- Saves are JSON in Godot's user folder; each part of the game saves itself
  with `to_dict()` / `load_dict()`.
- The menu's **+50 of every resource (test)** button is for testing only. Search for
  `TESTING ONLY` to find and remove it before release.

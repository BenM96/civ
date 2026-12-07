# Disabled content

Things taken out of the game but kept so they can be put back. Godot ignores
this whole folder (`.gdignore`), so nothing here is loaded.

- `techs/disabled_techs.gd` - removed techs (Workforce III, the old
  per-unit Weapons techs, and the four healing upgrade techs), with how to
  restore them.
- `techs/workforce_2.gd` - an extra Workforce tech (+1 Builder limit) that
  briefly sat in tier 2; its slot went to Labwork. To restore it, move it
  back to `scripts/techs/tier_2/` and swap another tech out of tier 2.
- `techs/regeneration.gd`, `techs/surgery.gd`, `techs/machine_tools.gd` and
  `techs/vehicle_repair.gd` - the old one-building upgrade techs for the
  Med Bay and Garage. Their buildings (Regen Lab, Surgical Ward, Machine
  Shop, Repair Bay) are back in the game, all unlocked by Rapid Recovery (T4).
- `techs/hydroponics_1.gd` - Hydroponics I (+1 Greenhouse limit), taken out of
  tier 1 to make room for CCTV. Hydroponics II (T6) no longer requires it.
  To restore it, see the note at the top of the file.
- `units/worker.gd` - the old shared base class of the Builder and Miner.
  They now extend `Unit` directly, each with its own stats.

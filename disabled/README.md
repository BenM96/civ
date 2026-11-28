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
- `units/worker.gd` - the old shared base class of the Builder and Miner.
  They now extend `Unit` directly, each with its own stats.
- `missions/guard_mission.gd` - the Guard mission (hold a tile for a few
  turns), which no unit could do any more. To restore it, move it back to
  `scripts/missions/`, give it the static mission info (`kind_name()`,
  `create()`, `menu_choices()`, `needs_target()`, `target_hint()` - see
  `Mission`), add it to `MissionRegistry.all()`, and add `"guard"` to a
  unit's `allowed_missions`.

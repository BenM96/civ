# Disabled content

Things taken out of the game but kept so they can be put back. Godot ignores
this whole folder (`.gdignore`), so nothing here is loaded.

- `techs/disabled_techs.gd` - removed techs (Workforce II and III), with how
  to restore them.
- `techs/surgery.gd` and `buildings/surgical_ward.gd` - Surgery (T3) and the
  Surgical Ward it unlocked (Med Bay upgrade: one more unit heals at a time).
  Its slot went to CCTV. See `techs/disabled_techs.gd` for how to restore them.
- `techs/machine_tools.gd` and `buildings/machine_shop.gd` - Machine Tools (T4) and
  the Machine Shop it unlocked (Garage upgrade: vehicles repaired 1 HP a turn
  faster). See `techs/disabled_techs.gd` for how to restore them.
- `units/guard_unit.gd` - the Guard (civilian security unit). To restore it,
  move it back to `scripts/units/civilian/` and add `GuardUnit` to the
  blueprint list in `Player._init()`.
- `units/worker.gd` - the old shared base class of the Builder and Miner.
  They now extend `Unit` directly, each with its own stats.
- `missions/guard_mission.gd` - the Guard mission (hold a tile for a few
  turns), which no unit could do any more. To restore it, move it back to
  `scripts/missions/`, give it the static mission info (`kind_name()`,
  `create()`, `menu_choices()`, `needs_target()`, `target_hint()` - see
  `Mission`), add it to `MissionRegistry.all()`, and add `"guard"` to a
  unit's `allowed_missions`.

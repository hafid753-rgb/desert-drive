# Desert driving test (separate prototype)

This is a top-down driving test set in the Hafid desert. It uses the same
courtyard, oasis, dunes, Journey-style sand, wind, dust, light and lens
flare as the main game.

Run it:
- `godot --path . res://game/drive/drive_test.tscn` to drive it yourself.
  Arrow keys or the touch stick steer and accelerate; Space is the
  handbrake.
- `... -- teaser` runs the scripted teaser: drifts, the oasis pond, then
  stuck in soft sand.

## Files
- `voxel_car.gd` is an original boxy 1980s sedan made of 0.1 m voxels. It
  is built in code and carries no brand marks.
- `desert_car.gd` is the arcade handling:
  - Slip model: engine force along the heading, lateral grip, and a
    handbrake drift.
  - Four sampled wheel contacts drive spring/damper chassis support over
    dunes, with separate tyre travel and a centre clearance constraint.
  - Heavy wheel slip throws narrow sand streaks while the larger dust lobes
    merge in a bounded, sunlit 3D volume.
  - Water: drag, spray and ripples on the pond.
  - Soft-sand pits: the wheels spin, the car digs in and gets stuck.
  - It joins the "player" group, so the tyre grooves, grass parting and
    oasis splash come from the game's shared systems.
- `drive_test.gd` builds the world, the top-down chase camera, and the
  teaser autopilot (pure pursuit along a smoothed route).

## Dune climb preview

`godot --path . res://game/drive/dune_run.tscn -- climb-demo` plays the
straight-climb/stall, reverse, and angled retry on the rendered dune sea.
The same scene without `-- climb-demo` is manually drivable. The 1980s sedan
visual is a CC0 asset from Grab3D; it is a temporary, unbranded stand-in for
the requested Mercedes 190. Its source and license are in
`game/art/vehicles/grab3d_1980s_sedan/`. The physics, terrain sampling,
hitbox, controls and sand interaction still come from this project.

The lighter merged dust now starts at the two rear tyre contacts. Wheel-spin
puffs and the brief heavy-slip grain streaks originate there too. The tech
demo recording combines this climb with the existing top-down oasis drive,
water spray, tyre grooves and soft-sand trap.

See `docs/DUNE_DRIVING.md` for the sampled-grade model, sources and the
repeatable gameplay check. `docs/VEHICLE_SUSPENSION.md` and
`docs/METABALL_DUST.md` describe the later driving and dust changes.

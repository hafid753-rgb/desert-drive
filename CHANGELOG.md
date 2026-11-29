# Changelog

## 2026-11-27 — Dune light and sedan showcase

- Replaced the tallest swells with wider asymmetric dunes and retained the
  dedicated traction challenge. Driving physics and rendering share the
  same terrain samples.
- Added a broad, warm sun reflection, filtered mineral glints and an
  approximate diffuse light bounce between facing slopes. Reduced shadow
  striping in the low sun.
- Added sparse clusters of sun-catching facets with a soft optical halo and
  a low tracking shot. Their position stays fixed on the ground as the camera
  and sunlight change the reflection.
- Finished the CC0 sedan with petrol-green enamel, dusty lower panels and
  tinted glass. Aligned the wheels, grooves and dust with the imported hubs.
  The suspension now damps wheel travel relative to the moving contact on a
  slope, and sand spray follows the direction of the ejected grains.
- Added the `sand-showcase` camera route, an in-game descent regression
  and replay instructions in [Car systems tech demo](docs/CAR_TECH_DEMO.md).
- Wired the existing GitHub Actions workflow to the two driving regressions.

## 2026-11-27 — Dune-driving preview

- Added a playable scripted route that first stalls against a steep dune,
  backs up, then crosses a lower line with enough momentum to continue.
- Measured front/rear and side-to-side grade at four wheel supports. Engine
  thrust, gravity, rolling resistance, visual wheel spin, and sand dust now
  respond to the sampled grade and traction estimate.
- Fixed a suspension correction that launched the car into the air at spawn.
  Added limited visual wheel travel to keep tyres in contact with curved dunes.
- Replaced the voxel display car with Grab3D's CC0 1980s sedan, including
  separately animated wheels. This generic model is a licensed stand-in;
  the requested Mercedes 190 model has not been obtained yet.
- Added a warm golden-hour lighting preset for the climb route, calmer sand
  glitter, a darker sand-toned dust trail, and readable slope/grip telemetry.
- Kept destructible crates and the shed confined to the legacy scripted
  teaser; manual driving and the climb preview contain no destructible props.
- Added an in-scene regression route, source/license notes, gameplay captures,
  and a Linux pack export preset.

The route and imported car were run in Godot 4.7.2. The regression checks
passed. Gameplay screenshots and the recording were captured at 1280×720.
The recording used software OpenGL in this workspace, so its render time is
not a hardware performance benchmark.

## 2026-11-27 — Merging dust volume

- Replaced the large car particle plume with a bounded 3D density field.
  Individual moving lobes blend into a connected cloud when they overlap.
- Added front-to-back opacity integration and approximate sunlight
  attenuation inside the dust. Kept a smaller tyre-level spray for contact.
- Documented the density and light equations in `docs/METABALL_DUST.md`.

## 2026-11-27 — Suspension and tyre spray

- Added four spring/damper wheel supports with chassis pitch, roll and
  airborne motion. A centre-height constraint keeps the floorpan above dune
  geometry while wheels travel independently over curved ground.
- Added short sand-grain streaks from both rear wheels under heavy throttle
  and slip, separate from the larger merging dust volume.
- Extended the gameplay regression route to check wheel support, chassis
  clearance and active tyre spray at the stalled climb.

## 2026-11-27 — Wheel-sourced dust and car tech demo

- Moved each merged-dust lobe's origin to one of the two rear tyre contacts,
  alternating emitters. The wheel-spin sand puffs now originate at the tyres
  too, rather than from the centre behind the car.
- Reduced the merged cloud's bound, lobe size, lifespan and opacity, plus the
  size and lifetime of the small tyre puffs. Sand streaks remain visible under
  heavy slip.
- Added a filmed tech demo and a playable preview covering dune traction,
  suspension, tyre tracks, oasis water and the soft-sand trap.

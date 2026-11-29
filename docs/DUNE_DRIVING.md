# Dune driving model, 2026-11-27

The current playable route is `res://game/drive/dune_run.tscn`. Run it with
`-- climb-demo` for the scripted straight climb, recovery and angled retry.
Without that flag the scene remains manually drivable with the arrow keys and
Space handbrake. The older fast teaser still uses `-- teaser`.

## Evidence and design

- Terramechanics describes available drawbar pull as gross traction minus
  motion resistance, with slip and contact pressure central to sand driving:
  [Mason et al. (2018)](https://www.hpc.msstate.edu/publications/docs/2018/05/15870Mason_et_al._2018_traction_wheel_sand_Terramechanics.pdf).
- Godot documents limitations in `VehicleBody3D`'s realism, so this prototype
  keeps the existing four-wheel terrain sampler and handling system:
  [Godot documentation](https://docs.godotengine.org/en/stable/classes/class_vehiclebody3d.html).
- Maintaining momentum on sand is consistent with
  [Land Rover's off-road guidance](https://www.landrover.com/ownership/off-road/index.html).
  The scripted retry is an *in-game* route-choice demonstration. In real-world
  driving, crossing a dune side slope can be hazardous; this is not advice
  to drive diagonally across one.

## Current approximation

Each physics step samples the dune under the four wheels. Front/rear height
difference over wheelbase gives longitudinal pitch `theta`; side-to-side
difference over track gives roll `phi`. The longitudinal acceleration is

```
a_forward = throttle * engine * traction(theta) - g * sin(theta) - drag * speed
traction(theta) = 1 - 0.86 * smoothstep(0.04, 0.41, max(0, sin(theta)))
```

There is a corresponding `-g * sin(phi)` side force. This traction curve is
an **art-directed heuristic**, calibrated on the game's dune. It is not a
calibrated tyre or soil model. The wheel spin and dust intensity respond to
its slip estimate. Momentum is integrated, so a car approaching a shallower
line with speed can crest while a direct low-speed attempt loses traction.

The same height field supplies render mesh, terrain collision and the
long-jump height fallback. Terrain correction no longer injects upward
velocity into the car; it only positions the car on the sampled support.

## Reproducible check

```
godot --headless --audio-driver Dummy --fixed-fps 60 --path . \
  res://tests/dune_climb_test.tscn -- climb-demo
```

The integration check uses the actual game scene. Its checkpoints require a
clean ground start, a stalled direct climb with wheel slip, an angled retry
over the crest, and renewed acceleration on flat sand. The observed route
reached about 0.6 m/s on the 21.5° direct climb at 4 s, then 18.9 m/s after
the crest at 15.5 s. These are simulation speeds, not car-spec claims.

The captured gameplay screenshots and movie are in
`/workspace/shared/desert-drive/dune-climb-2026-11-27/`. Captures were made
from the running Godot scene at 1280×720 and 30 recorded frames per second.

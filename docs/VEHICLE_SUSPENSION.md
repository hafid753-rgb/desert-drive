# Four-wheel sand suspension

The sedan keeps its existing driving and terrain system. Four sampled wheel
heights now support a dynamic chassis. Each wheel applies a vertical spring
and damper force when it can reach the ground:

```
F_i = clamp(k * (sag - stretch_i) - c * point_speed_i, 0, F_max)
m * vertical_acceleration = sum(F_i) - m * g
I_pitch * pitch_acceleration = sum(-wheel_z_i * F_i)
I_roll * roll_acceleration = sum(wheel_x_i * F_i)
```

`stretch_i` measures chassis anchor height relative to the wheel's terrain
sample and the 0.28 m ride height. `sag = g / omega²` balances the car's
weight on level ground. The current tuning uses a 1,300 kg reference mass,
`omega = 11 rad/s`, and 0.82 damping ratio. Semi-implicit Euler integrates
velocity before position at Godot's fixed physics step. Springs push upward
but never pull the vehicle into the sand. The car can lose contact over a
crest and land again.

This follows the spring/damper and wheel-contact structure in
[Bullet's raycast vehicle](https://github.com/bulletphysics/bullet3/blob/master/src/BulletDynamics/Vehicle/btRaycastVehicle.cpp)
and the stable integration approach described by
[Gaffer on Games](https://new.gafferongames.com/post/integration_basics/).
The numbers are gameplay tuning, not a calibrated Mercedes 190 suspension.
Godot's [VehicleBody3D documentation](https://docs.godotengine.org/en/4.7/classes/class_vehiclebody3d.html)
notes known realism limitations; retaining this project's sampled terrain
also preserves its dune traction, tyre grooves and controls.

A chassis clearance constraint samples the heightfield under the centre as
well as the wheel contacts. This prevents the floorpan clipping into curved
dunes. Visual wheels travel independently within a bounded range; no per-stone
physics bodies are introduced. Strong throttle with measured slip emits
short ballistic sand-grain streaks from each rear wheel. Normal flat driving
keeps those emitters off.

`tests/dune_climb_test.tscn` checks support, clearance, tyre spray and the
original stall/retry/flat acceleration route in the actual game scene.

# Car systems tech demo

## Dune light and handling

The 22-second sand showcase follows a single car across the western dune
field. The camera circles the car during the climb, drops to tyre height
for the sunlit grains, then follows the descent and pulls back across the
next crest. Run the filmed route with
Godot 4.7.2.

```sh
godot --path . res://game/drive/dune_run.tscn -- sand-showcase
```

Launch the same scene with no arguments to drive. Use the arrow keys for
throttle, reverse and steering, and Space for the handbrake.

The sun reflection follows the continuous dune normal. A coarse terrain
texture stores the amount and direction of diffuse light that neighbouring
slopes can return. Close mineral facets catch the sun as the view changes,
then fade smoothly as they occupy less than a pixel. The sand rendering
draws on Alan Zucconi’s studies of Journey’s [sand reflection](https://www.alanzucconi.com/2019/10/08/journey-sand-shader-4/)
and [glitter](https://www.alanzucconi.com/2019/10/08/journey-sand-shader-5/).

Across 12,432 western-field samples at four-metre intervals, the median
grade fell from 20.4° to 8.8° and the 95th percentile from 44.7° to 18.5°.
The comparison uses central height differences in both horizontal axes
over the rectangle from x = −524 to −80 m and z = −220 to 220 m. The
separate steep climb remains available with `-- climb-demo`.

## Earlier climb and oasis preview

The video uses footage recorded from the actual Godot 4.7.2 game camera at
1280 × 720, 30 FPS. It combines the dune climb and oasis driving scenes.
The opening dune view is also recorded in Godot. The edit only adds titles,
cuts and fades; none of the gameplay frames are generated illustrations.

Play the source scenes:

```
godot --path . res://game/drive/dune_run.tscn -- climb-demo
godot --path . res://game/drive/drive_test.tscn -- teaser
```

The first route demonstrates the straight climb losing traction, tyre slip,
spring-supported wheel travel, a reverse, an angled retry and a fast flat
section. The second shows handbrake turns, tyre grooves, oasis water spray
and ripples, then a soft-sand trap. `-- teaser` runs the existing scripted
routes; launch either scene without that flag to drive manually.

All dust sources are at the rear tyre contacts. The small 3D density volume
alternates lobes between those contacts and has deliberately restrained
opacity. Brief grain streaks remain when the driven wheels slip heavily.

The bundled sedan is a generic CC0 1980s model from Grab3D; the requested
Mercedes 190 model is still pending. Source and licensing are recorded under
`game/art/vehicles/grab3d_1980s_sedan/`.

The recording uses software OpenGL Compatibility in this workspace. Its
capture time does not establish desktop GPU frame rate or mobile performance.
The dune regression test also checks that both tyre contacts emit dust.

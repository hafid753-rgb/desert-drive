# Merging, sunlit dust volume

The driving preview's large trail now uses `metaball_dust.gd` and
`metaball_dust.gdshader`. The smaller tyre spray remains a particle effect.
The two rear tyre contacts alternately emit at most 12 moving lobes, each
with a position and radius. Their field is summed inside one bounded 3D proxy:

```
q_i(p) = |p - c_i| / r_i
rho(p) = sum_i max(0, 1 - q_i(p)^2)^2
```

The connected high-density region grows when the lobes approach each other,
giving a metaball-like merge without replacing them with one uniform sphere.
Each view ray takes 16 samples through the local box. For sample length `ds`,
opacity follows `1 - exp(-0.55 * rho * ds)`. The shader composites those
samples from front to back. A second density sample toward the directional
sun reduces its transmitted light; warm lit color and cooler shade color
produce approximate volume lighting. This is an intentionally bounded
single-light approximation, not a full atmospheric scattering simulation.
The ray stops at the opaque scene depth, so the trail can pass behind the car
and terrain instead of coloring their foreground pixels.

The design uses [Godot's spatial shader API](https://docs.godotengine.org/en/4.7/tutorials/shaders/shader_reference/spatial_shader.html).
Godot's built-in [volumetric fog](https://docs.godotengine.org/en/4.7/tutorials/3d/volumetric_fog.html)
only works in Forward+. A small custom volume lets this effect render in the
existing Mobile project and Compatibility capture without changing renderer.

The volume has a fixed bound and bubble count. After gameplay review, its
proxy was reduced to 8 × 7 × 26 m; lobes are 1.15–1.6 m at birth and last
0.8–1.15 s. The final opacity cap is 0.4. The smaller tyre particles also
fade sooner, while heavy wheel slip retains brief grain streaks from each
rear tyre. The actual gameplay-camera review and tech demo are in the shared
`tech-demo-2026-11-27` folder. Software OpenGL capture timing is not a
discrete-GPU performance result. Future mobile profiling should tune the
sample count and resolution against a physical device.

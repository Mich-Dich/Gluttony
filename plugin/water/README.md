# Water plugin (`water`)

Squares of ocean for Gluttony, made to look a bit like Sea of Thieves' water: wind waves on a rolling swell, waves that
rear up, curl over and crash, glowing crests, foam, boat wakes, turquoise shallows with caustics, and a proper look
from under the surface. One draw per square, detailed
where the camera is, the same surface on the CPU for whatever floats on it. An extension (no target); it runs
wherever it was built.

## Using it

Put a `water::ocean` ("Ocean" in the Inspector) on an entity with a transform:

```edax
ctx.world.spawn(GLT::render::transform{ .world = std::math::mat4x3::translation(std::math::vec3::make(0.0, 0.0, 0.0)) },
    water::ocean{ .size = 2048.0, .wind_speed = 9.0, .swell_height = 0.8 });
```

The square is centred on the entity, at its height (the water level); the entity's rotation and scale are left out.

| Group | Fields |
|---|---|
| | `preset`: a ready-made sea (below); picking one sets the waves and the look |
| Area | `size` (the square's side), `detail` (the cells at a camera near the water, rounded to a power of 2), `resolution` (how far out the mesh shows the waves: cells across a ring, 128 by default; a wave starts to rise a sixteenth of this many of its lengths from the camera, so 128 shows a 10 m wave from 80 m, 256 from 160 m, for four times the triangles) |
| Waves | `wind_speed`, `wind_direction`, `fetch` (how far the wind blew over water), `depth` (shallow water slows long waves), `choppiness` (how sharp the crests are), `swell_height` / `swell_length` / `swell_direction` (long rolling waves from far away), `breaking` (how many of the wave groups break, 0: none) and `breaker_height` (how high the breaking waves stand, crest to trough; they are about nine times as long), `speed` (time), `seed` |
| Look | `water_color` (deep water), `absorption` (light taken per meter, per channel: red first, so shallow water is turquoise), `glow_color` / `glow` (light through crests with the sun behind them), `sky_horizon` / `sky_zenith` (what it reflects), `roughness`, `foam` (how much), `foam_start` (how steep a crest gets before it foams), `foam_size` (the patches' and streaks' size), `caustics` |

The colours have a colour picker (a click on the swatch). The material on the ocean's entity shows the same colours
and amounts: changing them there changes the ocean (the plugin copies an edit on the material back into the ocean).

**Presets:** `open_ocean` (the defaults: deep blue, a steady wind, a long swell, 1.6 m breakers now and then),
`tropical` (turquoise and clear, a light swell, 1 m breakers), `calm_lagoon` (almost still, shallow and bright, nothing
breaks), `choppy_bay` (a strong wind over a short fetch: short steep waves and whitecaps, many 1.2 m breakers) and
`storm` (a gale, a 3 m swell, grey water, 3.5 m breakers). Picking one sets its values; change
any of them and the ocean says `custom`.

The plugin gives the entity its mesh (`GLT::render::geometry`, not saved) and the material `water:surface` with the
ocean's values and the sun (the first directional light), every pass, and describes every ocean to the renderer in the
world's `GLT::render::water_volumes`.

**A boat's wake:** put a `water::wake` ("Wake" in the Inspector) on the boat's entity: its `beam`, where its `bow` and
its `propeller` are and where it heads (`forward`, all in the entity's space), how high its waves are (`strength`), and
`wash`: how hard the propeller works right now, 0 to 1, which the game sets every pass (Storm Keeper's `boat_controller`
does, from the throttle). The ocean then shows the water piled up at the bow, the V of waves behind the boat with the
churned water between its arms, and the white water the propeller throws back (it boils behind a boat that pulls hard
without getting anywhere). One wake is drawn: the one nearest the active camera. It is the far view of a wake: where
the boat is in the stirred water (below), that water has its wake and this drawn one gives way.

**The water reacts to what is in it** (the stirred water, `src/stir`): nothing has to be set up. Every body with a
collider takes part: what falls in or slams down throws a wave out to all sides, turns the water white where it hit
and throws spray up; a hull that drives through it has a wave beside its bow, a trough and churned white water behind
its stern and its wake's waves running out to both sides. What stands still (a shore, a rock, a quay, a post) is a
wall to it: its waves turn back from it and the sea whitens against it (next point but one). A boat's `water::wake`
adds the one thing a collider cannot show: where the propeller is and how hard it works (`wash`), which churns the
water behind it.

- It is real water on a grid: a square of 64 m with cells of 25 cm, moved on by the wave equation every pass on the
  CPU and drawn into a texture the material reads. It lies around the water the view's camera looks at
  (`GLT::render::view_camera`, the camera that is drawn: with several active cameras the one with the lowest order,
  as a steered boat's own), at most 20 m before that camera, so a camera that follows a boat has the boat in the
  middle of it. The ocean under that point has it.
- **Which colliders move the water:** boxes, spheres, capsules, cylinders, a hull around the entity's geometry, and
  compound colliders with their boxes and convex hulls (a procedural mesh's collider nodes: plates, or a hull cut
  into convex pieces as Storm Keeper's boats have). The pieces of one body are one shape, filled from its lowest
  piece to its highest, so a boat is a hull and not a set of thin plates. A hull of up to 24 corners is taken as it
  is; one of more by the planes that touch it from 128 sides, which is its shape to about a cell. Not sensors, and
  not triangles that move (a mesh collider on a body that is not still).
- **Shores, rocks and quays:** what the physics takes as standing still (a collider without a rigid body, or with a
  still one) does not push water around, it stands in it. Where it goes through the surface there is no stirred
  water: a wake or the ring of a splash turns back from a quay, the water behind a breakwater stays calm. And where
  the sea runs against it, the water before it whitens, piles up and runs back as small waves; a crest that hits
  hard throws spray up the wall. Every kind of collider stands: the ones above, triangle meshes (the entity's
  geometry, a compound's mesh pieces) and height fields (the terrain). Of triangles, what they close in stands
  where the water level is inside it, and so does everything under an open sheet of them (ground made as a mesh); a
  bridge over the water does not. How hard the sea hits is how fast its water runs at the wall times how high the
  wave stands there, so a lagoon's ripples leave a quay alone and a swell's crest does not.
  - **A collider that code moves needs a rigid body with `motion = kinematic`** (the physics wants that too).
    Without one it counts as standing: it makes no waves, and the walls are put up again every time it moves.
  - The sea's own waves (the ocean's, not the stirred water's) still go through a quay as before: only what is
    stirred is turned back and sheltered.
- **When nothing shows:** the log says at debug level where the water is and what is in it (`water: the stirred water
  around (x, z) has [n] bodies in it ([m] pieces), [k] stand in it ([c] cells of shore)`). No such line: no ocean
  under the view. 0 bodies: the colliders near it are of a kind that does not take part, or too far from that point.
  Something stands in it but there are 0 cells of shore: it does not go through the water level there.
- **`water::stir::stirring`** ("Stirring" in the Inspector), only where the default is not wanted: `enabled` (off:
  the body leaves the water alone), `waves` (how high its waves are, 1 as its shape makes them) and `spray` (how
  much water it throws up, 0 for none).
- **The spray** is one entity the plugin makes when the first water is thrown up ("Ocean spray": a
  `GLT::render::particle_emitter` whose particles the plugin adds; marked `made_at_run_time`, so no file keeps it).
  Change the emitter's values on it to change how the drops look.
- It needs no physics plugin: how fast a body moves is taken from where its collider was a pass ago.
- What it costs: nothing while nothing moves in the water. With something in it, about 1.7 ms a pass in a debug
  build on the cloud's slow core (0.1 ms the bodies, with a boat of 400 plates; 0.9 ms the waves; 0.7 ms the
  texture's pixels); not measured on a real machine yet. The walls are put up when the grid moves on (every 2 m of
  the point it lies around) and when what stands in it changes, not every pass: on the same core 0.6 ms for ground
  under all of the grid, 1.8 ms for a mesh of 100,000 triangles that lies in it (0.7 ms when it reaches into the
  grid's surroundings only), 0.2 ms for the shore. The sea is looked at at 64 cells of the shore a pass.
- **Not yet:** it ends 32 m from the point it lies around (so about 50 m before the camera and 12 m behind it), and
  one speed carries all its waves (2.6 m/s: a wake's angle goes by the boat's speed alone). A wall stands where
  the still water level is: the sea's waves do not move the waterline of a beach in it.

**Bodies float by themselves** (`src/buoyancy`): every dynamic body in an ocean is carried by the water, from its
collider's shape and its mass. No sensors, no areas, no script.

- It lies as deep as its mass says (the weight of the water it takes the place of), rights itself, and follows the
  sea under each part of it: the waves, and the stirred water, so a boat rides another boat's wake and is lifted by
  the water it piles up itself.
- Moving up and down it is held gently when it bobs and hard when it slams in, which is what makes a landing: it
  dives under its depth, comes back and settles in a few swings.
- Moving along the water it is held little along its longer side and much across it (a long hull about ten times
  harder), so a boat holds its course without the game saying so.
- **`water::buoyancy::floating`** ("Floating" in the Inspector, or a script graph's *Add component*), only where the
  default is not wanted: `enabled` (off for a body with a float script of its own), `lift`, `damping`, `drag` (its
  top speed for a given push) and `side_drag` (its grip).
- The same colliders as above. A body's mass and center of mass decide how it lies: a hull whose center of mass is
  not over the middle of what it has under water trims by the bow or the stern.
- It needs the physics plugin (it is a physics step hook, `GLT::physics::step_hook`); what it costs is small (a
  boat of 240 columns: 20 µs a step unoptimized).
- **A script that floats a body must go** (or the body's `floating` be off): two pushes lift it twice. The script
  graphs' *Float on water* node is such a script.

The surface on the CPU (buoyancy, a boat's hull, splashes) is `water::sample(sea, x, z, seconds)`: the height over the
water level, the normal and the water's velocity at a world point. `water::sea_of(ocean)` makes the waves;
`seconds` is the session's `water::clock` times the ocean's `speed`.

## How it works

**The mesh** (`src/clipmap`): rings of cells around the camera, each ring's cells twice as big as the ring inside it
(a geometry clipmap, 9 rings of 128 × 128 cells for a 2 km square: 0.25 m cells at the camera, 64 m at the edge). It
is made once and never moved; every vertex carries its ring and its corner of its cell, and the material's `vertex()`:

1. puts each ring on its own grid at the camera (snapped to twice its cell size, so nothing swims),
2. collapses the cells a finer ring covers and those outside the square (their corners meet: no triangles),
3. slides every other vertex near a ring's outer edge onto its neighbour, so the edge is exactly the next ring's grid
   (no cracks, no popping),
4. moves the vertex with the waves, leaving out waves shorter than about four cells there (the normals show them).

The rings grow with the camera's height over the water: all of them by the same power of 2, from the height that is
half the innermost ring's side (16 m with the defaults), so a camera 80 m up has 1 m cells under it instead of 0.25 m
ones it can't tell apart, and the triangles it would have spent there are not drawn. Before the rings double, the
innermost ring's vertices slide onto the grid of twice its cells, so nothing jumps when they do; which waves the mesh
shows goes by the distance to the camera, its height counted in (`placement_for` in `src/clipmap`, `ring_placement()`
in the material).

The camera's place comes from the GPU (the contract's `camera_world`), so the detail follows every camera that looks at
the water: the editor's, the game's, several views at once, with nothing to do on the CPU per frame. One draw call;
about 590,000 vertices for a 2 km square (160,000 with `resolution` 64), a quarter of them collapsed.

Hardware tessellation would also put detail near the camera, but the renderer has no tessellation stage, its cost
grows with the screen and its patches still need crack fixing; the rings are cheaper, work with the engine's
materials as they are, and leave the GPU's tessellator alone.

**The waves** (`src/ocean`): up to 22 Gerstner waves move the surface (3 of the swell, 6 of the breakers, 13 of the
wind in seven fixed bands from 200 m down to 1.2 m; 16 of the wind in eight bands without a swell), 16 ripples (eight
bands from 1.2 m down to 5 cm) only the normals show. A band has two waves: its main one runs nearly with the wind, a
lower one crosses it from the other side (a quarter of the band's energy in the long bands, nearly half in the short
ones). Crests of one length that all run one way are ruled lines, which no sea has; crossed by a second train they
are the short crests of a wind sea. The waves under 5 m and the ripples are also read on a sheet that is gently bent
and creeps (`bend_of()` in the material), so their crests bend, crowd and part instead of making a lattice;
`water::sample` leaves that out (those waves are a few centimeters high). The bands are the same for every wind: a wind sea spectrum (JONSWAP: the
wind's speed and fetch) only decides how high each band's wave is, so more wind makes the long waves grow out of the
calm, it never stretches the whole pattern. They spread around the wind (the short ones more) and are slowed by the
depth (w² = g k tanh(k d)). Every wave's
wave numbers are whole numbers of waves per 4096 m, so the surface repeats across the world's tiles: the GPU
evaluates it exactly however far from the origin the camera is, and the CPU (f64) gives the same surface. The waves'
phases are worked out on the CPU every pass from the plugin's clock and passed as material values.

**The breakers** (`GLT::render::water_breaker` in core, `breaker_at` and `breaker_shift` in the material): two trains
of waves run with the wind, the second smaller and turned a little. A train is a wave and two side waves (one group
vector more and less), which is all it takes for it to travel in groups: five waves long, 1.75 times as high at a
group's top, moving at half the waves' speed, so every crest runs through its group from the back to the front. That
is a breaker's life, and it only goes one way: coming up to the group's top the crest gets sharp and its upper part
leans forward until the face in front is steep; at the top its tip is thrown forward along an arc, the lip, which
curls over a hollow; just past the top the lip falls apart into white water that tumbles down the face, and what is
left of it stays behind on the water for a few seconds. A group is split into lobes along the crest (four waves long,
`breaking` of them break, picked by the seed), and one side of a lobe goes a little earlier, so the break runs along
the crest. The three waves are plain waves of the sea, so their height is in `water_height` like any other; the lean
is counted in too (a boat rides the leaning crest), the lip itself is only drawn. It needs cells a twelfth of the
wave's length or smaller: about 32 m out for 1.4 m breakers with the default mesh, twice as far with `resolution`
256.

**The wake** (`src/wake`, `wake()` in the material): the plugin keeps where each boat's bow has been for the last ten
seconds (a place every second) and the water its propeller threw back (a patch every third of a second, drifting back
and slowing down for four seconds), and gives the wake nearest the active camera to the material as values. From the
trail the material makes the V (a ridge on each side, a third of the way back wide, lower and wider with age), the
waves following between its arms, the dip and the foam of the churned water behind the hull, and the pile at the bow;
from the patches the wash: ragged white water that heaves. Its height moves the mesh where the cells are under two
meters; its foam and its slopes are per pixel.

**The stirred water** (`src/stir`, `stirred_at()` in the material): a grid of 256 × 256 heights, 25 cm apart, that
follows the point the view looks at (above) in steps of eight cells (the water in it stays where it is in the world).
Each pass:

1. The plugin makes the bodies (`water::stir::solid`) from the session's colliders: a shape per collider, made once
   and kept until the collider changes (a compound's convex hulls with their faces, `water::stir::faces_of`), placed
   where the entity is now, with its speed (from where it was a pass ago) and the sea's own surface under it
   (`water::sample`; under a body of many pieces every two meters). What stands still is kept apart, with a key of
   what stands where.
2. The walls, only when the grid moved or that key is another: `clear_standing`, then everything that stands is
   added (`stand_solids` for pieces, as `press` takes them; `stand_ground` for a height field, solid all the way
   down; `stand_triangles` for meshes), and `wall_up` makes a wall of every cell whose still water surface is inside
   one of them and lists the shore: the cells of water next to a wall, each with the way its wall is (from the walls
   two cells around, so a shore that runs askew has no steps). Triangles are counted over each cell's middle: those
   over the water level that look up less those that look down; not zero means inside (a closed mesh around the
   surface: one more up; a bridge: one up, one down; open ground over the water: one up). A cell's middle on an edge
   two triangles share counts for exactly one of them (the edge is always looked at from the same end), or a closed
   mesh would leak there. A mesh collider's positions are read from its geometry (`GLT::render::positions_of`) when
   it first stands in the grid and kept.
3. `press`: over every cell a body is over, how far the body's underside is under the sea (of all of a body's pieces:
   the lowest underside and the highest top, so plates are a hull; what is wholly under water is closed over by the
   sea). Where a body went further under since the last pass, the water it took the place of is added to the grid;
   where it came out, the water is taken away. That is all a wave needs: the heap runs off to all sides. Where a body
   met the water faster than 1.8 m/s (all of its speed up and down, a quarter of its speed along the water: a bow
   cuts, an underside slams) the water turns white and some of it is thrown up (`splashes`), and the water a body
   leaves behind at more than 1.5 m/s is left white, more so the faster it went. A body that moves along the water
   piles more of it up than its depth alone (the water has no time to get out of its way): up to twice as much, at
   7 m/s and faster.
4. `churn`: a working propeller under water (`water::wake`) whitens and shakes the water around it.
5. `wash`: the sea against the shore. The plugin looks at the sea (`water::sample`) at 64 cells of the shore a pass,
   in turn, and gives how hard it comes at the wall there: its speed towards the wall times the height it stands at
   (a crest of 0.4 m counts whole, 0.8 m and more double). Over 0.2 m/s (the stirred water's own rise at the wall
   counted in, so a wake whitens a quay too) the three cells before the wall whiten and the water piles up, unevenly,
   which runs back as small waves; over 0.7 m/s some of it is thrown up the wall and back. Each look stands for the
   time until that cell's turn comes again, so a long shore gets as much as a short one.
6. `advance`: the wave equation moves the heights on (2.6 m/s, in steps short enough to stay stable), the waves lose
   35 % of their speed per second, foam 22 %, and the last cells before the edge take waves away instead of
   throwing them back. A wall takes no water and counts as being as high as the water before it, so nothing flows
   into it and the wave turns back. A grid in which nothing moves is skipped altogether.
7. `picture`: the grid as a texture (height, slope along x and z, foam), written with the material library's
   `write_texture` (a live texture: the same GPU image gets new pixels). The material moves the mesh by the height
   where the cells are small enough, tilts the surface per pixel by the slopes and draws the foam with the wake's.
   The heap under a body itself is not drawn, so the water does not come up through a hull.

The splashes become particles of the spray entity. The drawn wake of `water::wake` (above) gives way inside the grid
when its boat is one of the bodies.

**The surface** (`shader/water.material`): the normal per pixel from the waves and ripples (what is too small to see
roughens the surface instead); the wind's gusts roughen the water in patches that drift with it, with calmer, glossier
water between them. From above: reflection of a sky gradient and of the sun (its glitter sharpens
and blurs with the roughness). How much the water mirrors is taken over the whole pixel: rough water seen low shows
the faces of its waves, so it mirrors far less than a flat sheet would (Bruneton and Neyret's mean Fresnel), mirrors
the sky from higher up, and a reflection that runs downwards meets the sea, not the sky. Then crests that glow in `glow_color` where the sun is behind them, and foam where the crests are steep and high: the
crests' steepness at that pixel (so far crests foam too) eats into a pattern of streaks along the wind with holes in
it, so foam breaks into patches instead of fading as a whole; detail smaller than a few pixels fades to its average.
A patch has no outline: it thins out to a film of bubbles the water shows through, and thick foam is not one flat white. The foam's
noise is only worked out where there is foam (most of the sea has none), and the breakers pick their carrier wave by
comparing, not by an index known only at run time (an array indexed so goes to slow memory on Intel GPUs).
The material writes its depth first (`depth_write`): only the nearest layer of the water is drawn, so a near crest
hides the water behind it at low angles. A wave is water all the way through: where the view goes on above the water
level behind the surface (a crest seen from the side, in front of the sky, a quay or the sea behind it), the surface
shows the water's own colour and hides what is behind it, and a breaker's thin lip glows in `glow_color`; only where
the view goes down into the water is what is under it left to the renderer. From below: inside Snell's window (48.6° around straight up) the sky shows through,
outside it the surface mirrors the water (total internal reflection). The surface only adds what it reflects and
glows; what is behind it the renderer draws.

**The water** (the renderer, from `GLT::render::water_volumes`): whatever is under the surface is coloured by how much
water the light went through: on its way down from the sun and the sky (absorbed, red first) and on its way to the
camera (absorbed, and the water's own colour where it is thick), so a sandbank 1.5 m down is turquoise and the floor
12 m down is deep blue, and the waves' caustics play on it: a fine sharp net just under the surface, wider and
softer the deeper it is, gone by about 30 m (small ripples focus in shallow water, long waves far down). Where the view goes down into the water and meets nothing,
it shows deep water. Under the surface (the camera's height against the waves at its place, on the CPU) the whole view
is seen through water instead of the air's fog, and the sky through the surface above.

**In the path tracer** (`PATH_TRACED`): the material leaves the faking to it. The surface is plain water (2 % head-on,
index of refraction 1.333) that refracts, foam is white and hides it; under it the water takes `absorption` and scatters
about what shows `water_color` under the sun (2 × absorption × colour / (1 − colour) per metre), so the colour, the
sea floor's tint, real reflections and refraction and the light under the surface come from the paths. A camera under
the surface starts its paths in the water (`GLT::render::water_volumes`). The sun's caustics on what is under the
water come from the path tracer's caustics map (rays from the sun through this surface).

**With forward_plus's traced reflections** (Game settings, Ray tracing): the surface seen from above reflects what the
path tracer traced for it where that is a surface (`traced_reflection_share`: the boat, the coast, a buoy, mixed in by
the share of the reflections around a pixel that met them); the sky and
the waves beyond stay `sky_horizon` and `sky_zenith`, and the sun's glint the material's own.

**Not yet** (forward_plus): refraction (the renderer can't hand a material the scene behind it), reflections of the real sky and of
what stands around without the traced reflections (no reflection probes), the waterline across the lens when the camera is half under, god rays,
spray thrown off a breaker's lip, breakers that know the sea floor (they break anywhere, not only where it gets
shallow), more than one drawn wake at a time (the stirred water has every boat's near the camera), wakes that move
what floats.

## Where it lives

The plugin builds wherever it is:

- **In a project** (`<project>/plugin/water`): `edaxc build` puts `water.so` into `<project>/build/plugin`, where the
  engine runs the project's own plugins (they need no entry in `project.edp`). The engine's core comes from
  `-Dengine=<path to Gluttony/core>` or the environment variable `GLT_ENGINE_CORE`:

  ```sh
  cd plugin/water
  GLT_ENGINE_CORE=/home/mich/workspace/Gluttony/core edaxc build
  ```

- **In the engine** (`Gluttony/plugin/water`, where it is now): the engine's build walks it with the other plugins
  (core is `../../core`), and a project turns it on with `water` in the `plugins` line of its `project.edp`
  (water_racer and storm_keeper do).

Its modules are exported as `water`: game code that makes oceans imports them (`graph.import_modules(game, water,
"water")` and `import water::ocean;`), as Storm Keeper's harbour does.

## Files

| File | Content |
|---|---|
| `src/plugin.ed` | The plugin: the Inspector entry, the material, each session's clock, the oceans' meshes, values and volumes; the demo |
| `src/ocean.edh/.ed` | `water::ocean`, the spectrum, the swell, the breakers' trains and the waves, `water::sample`, the material's values, the renderer's volume |
| `src/wake.edh/.ed` | `water::wake`, a wake's trail and wash (`water::advance`), the material's values for it |
| `src/buoyancy.edh/.ed` | What floats: a body's columns (`profile_of`), the water's push on it (`push_of`: lift, damping, drag); `water::buoyancy::floating` |
| `src/stir.edh/.ed` | The stirred water: the grid (`water::stir::layer`), bodies as it sees them (`solid`, a hull's faces), `press`, `churn`, its walls (`clear_standing`, `stand_solids`, `stand_ground`, `stand_triangles`, `wall_up`) and the sea against them (`wash`), `advance`, its texture (`picture`) and the material's values; `water::stir::stirring` |
| `src/clipmap.edh/.ed` | The rings' mesh, and the shader's choice of cells on the CPU (for the test) |
| `shader/water.material` | The material: `vertex()` places the rings and moves them (waves, breakers, wake, stirred water), `surface()` shades |
| `test/water_test.ed` | Without a window: the waves a wind makes (the same lengths for every wind), the swell, depth, the CPU surface, one ring over every point of the square, the material's values, presets and edits on the material, the renderer's surface, the breakers (trains, which lobes break, the lean), a wake's trail and wash, the stirred water (where a line goes through each shape, a hull's faces, a crate dropped in, plates as a hull, a driven hull's bow wave, trough and white water, a propeller's churn, the texture), floating (a body's columns, how deep it lies, slamming in, a tipped raft, a hull's drag along and across, a dropped cube with and without the stirred water under it), walls (a quay: calm behind it, the wave piled up before it; a beach as a height field, turned too; a block of triangles, the same as a bridge and on its side; an open sheet of ground; the sea washing against a wall), and that the material's code compiles |

In the engine: `core/src/render/water.edh` (the volumes, `water_height`, and the breakers' life: `breaker_at`,
`breaker_lean`), and in forward_plus `shader/common.glsl`
(`water_path`, `through_water`, `water_caustics`), `forward.frag` and `sky.frag`.

`edaxc test` runs the test (with `GLT_ENGINE_CORE` set as above). `GLT_WATER_DEMO=1` gives a session without a camera
a camera, a sun, a sandy floor 12 m down with a sandbank and rocks, and an ocean; `GLT_WATER_DEMO_VIEW=0..7` picks the
camera (low, high, towards the sun, down at the sandbank, under water along the floor, under water up at the surface, at
the buoys, at a boat's height). `GLT_WATER_DEMO_BUOYS=n` adds n buoys (dynamic bodies dropped
from a little over the water, which float by themselves: it needs the physics plugin), `GLT_WATER_DEMO_PRESET=<name>` gives the ocean a preset,
and with `GLT_TERRAIN_DEMO=1` the terrain plugin makes the floor instead. For pictures of a moment: `GLT_WATER_DEMO_EYE="x y z"` and
`GLT_WATER_DEMO_TARGET="x y z"` put the camera anywhere, `GLT_WATER_DEMO_CLOCK=<seconds>` stops the waves at that
second, `GLT_WATER_DEMO_BREAKING="share height"` sets the breakers, and `GLT_WATER_DEMO_WAKE="speed wash"` lets a wake
run along -z past the origin (a boat that has gone at `speed` for six seconds, its propeller at `wash`).
`GLT_WATER_DEMO_STIR=<speed>` shows the stirred water: a crate falls into the sea from five meters every six seconds
and a hull drives in a circle at that speed in m/s (both are kinematic colliders the demo moves, so it needs no
physics plugin; view 6 looks at them), around a quay (a box), a rock (a mesh collider) and a sandbank (a height
field) that stand in the water: `GLT_WATER_DEMO=1 GLT_WATER_DEMO_VIEW=6 GLT_WATER_DEMO_STIR=7`, from above with
`GLT_WATER_DEMO_EYE="5 16 2" GLT_WATER_DEMO_TARGET="4 0 -14"`.

## Floating things on it

The plugin floats every dynamic body itself ("Bodies float by themselves" above). For code that needs the surface:
each pass the plugin puts every ocean into `GLT::render::water_volumes` with its waves as they are now, and
`GLT::render::water_height` gives the surface over any point (the one that is drawn).

# Water plugin (`water`)

Squares of ocean for Gluttony, made to look a bit like Sea of Thieves' water: wind waves on a rolling swell, waves that
rear up, curl over and crash, glowing crests, foam, boat wakes, turquoise shallows with caustics, and a proper look
from under the surface. One draw per square, detailed
where the camera is, the same surface on the CPU for whatever floats on it. An extension (no target); it runs
wherever it was built.

## The world's wind

In a world with a wind (`GLT::wind::settings` on the World entity, or weather that sets `GLT::wind::forced`) an ocean's
waves are that wind's, taken 10 m over the water without its gusts, unless its `follow_wind` is off. When the wind
turns the sea follows wave by wave (`src/follow.edh`): a standing wave can't be turned (its crests would swing round
the middle of the world tile), so a wave that runs the wrong way sinks, gets its new way while it is flat and rises
again, a quarter of the waves at a time. A wind that jumps by 90 degrees has turned the sea after about 15 seconds. A
wind that only changes its strength makes the waves higher or lower where they are. What the land leaves of the
changed sea is worked out on the engine's workers meanwhile. The swell comes from far away: it keeps its own way.

## Another sea in one place

**Sea area** (`water::sea_area`, on any entity) gives the oceans another sea inside an area: a storm's around an island, a calm bay. It has nothing
to do with the weather: a stormy sky (the sky plugin's *Weather area*) doesn't make it, and it doesn't make a stormy sky. Put both on one
entity for a storm with its sea.

- **Where:** a circle around the entity, or an outline through *Outline points* (child entities that you move in the Scene; it gets six to begin
  with), filled or only a ring along its edge, with a transition around it in meters.
- **What:** a preset (calm lagoon to storm) or your own wind, fetch, choppiness, swell, breakers, foam and roughness. The wind only makes the waves;
  nothing else feels it. The waves run the way the ocean's do, and the water keeps the ocean's colours.
- **When:** switched on, off or changed it takes its transition time (while editing a second at most).
- **Several:** areas whose seas differ by less than a tenth are one where they overlap; of others the one changed or switched on last counts.
  Four can lie in one ocean at a time (the last changed ones); each change of one counts as another until it is done.

There is no seam: the sea in an area is the ocean's own waves, one by one, with other heights (`src/places`). What floats, the shore, the renderers'
caustics and the CPU's `water_height` all know it. One thing changes outside: the ocean's breakers get as long as the highest
that it or one of its areas asks for (9 m a meter of height), so that a storm's breakers are not too steep; the ocean's own keep their height.

## Rain and gales

While it rains (the world's `environment.rain`, set by whoever makes the weather) the sea shows the drops' rings and white crowns from close by, specks further off
and a paler, rougher sea far out, in sheets that sweep with the wind. From 12 m/s on the wind that makes a sea's waves takes **spray** off
the sharp, high crests, all of it at 24 m/s (`src/spindrift`): sheets of fine drops that fly downwind. It is one mesh whose vertices look for
a crest with the material's own wave functions, so it comes from the waves that are drawn; it costs nothing under that wind.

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
| Waves | `follow_wind` (in a world with a wind, `GLT::wind`, that wind makes the waves and the next two wait), `wind_speed`, `wind_direction`, `fetch` (how far the wind blew over water), `depth` (shallow water slows long waves), `choppiness` (how sharp the crests are), `swell_height` / `swell_length` / `swell_direction` (long rolling waves from far away), `breaking` (how many of the wave groups break, 0: none) and `breaker_height` (how high the breaking waves stand, crest to trough; they are about nine times as long), `run_up` (how far the waves carry on where the water gets too shallow for them and over the land: 1 as the plugin has it, 2 twice as far, 0 and they give way with the water's own depth, so the waterline stays where the still water has it), `speed` (time), `seed` |
| Look | `water_color` (deep water), `absorption` (light taken per meter, per channel: red first, so shallow water is turquoise), `glow_color` / `glow` (light through crests with the sun behind them), `sky_horizon` / `sky_zenith` (what it reflects), `roughness`, `foam` (how much), `foam_start` (how steep a crest gets before it foams), `foam_size` (the patches' and streaks' size), `caustics` |
| Splashes | What bodies do to this water (the stirred water, below). `stirred` (off: they leave it alone, and that part costs nothing), `splashing` (how much water a hit throws up, 0: none), `splash_from` (how fast a body has to meet the water before any is thrown up, 1.8 m/s; lower and a boat throws spray at every wave), `splash_force` (how hard it is thrown: how high and far it flies), `drop_size` (the drops and the mist), `wall_splashing` (the spray the sea itself throws up at walls, rocks and steep shores), `body_waves` (how high a wake and the ring around a splash are), `body_foam` (how much white water bodies leave). A body's own `water::stir::stirring` scales its waves and its spray once more |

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

- It is real water on a grid: a rectangle of it, moved on by the wave equation every pass on the CPU and drawn into a
  texture the material reads.
- **Where the grids are: `water::stir::area`** ("Stirred water area" in the Inspector) on any entity puts one
  around that entity. Its values:

  | Value | What it is |
  |---|---|
  | `size` | How long it is along the entity's x (m). 64 by default. |
  | `cell` | The size of a cell of its grid (m), 0.25 by default. size / cell cells along it (32 to 1024). The smallest wave a grid carries is about two cells long. |
  | `width` | How wide it is, along the entity's z (m). 0 (the default): as wide as it is long, a square. A boat's wake is long and narrow: 48 by 16 has a third of the cells of 48 by 48. |
  | `levels` | 1 to 4. Each further level is a grid with the same number of cells whose cells are twice as large, so it reaches twice as far each way: detail at the entity, less of it further out. The levels are one water (below). 1 by default. |
  | `turns` | On (the default): the grid lies along the entity, x along its x. Off: along the world's x and z, however the entity is turned. |

  - **On a boat:** make a child entity of the boat and give it the component. As a plain child it goes with the
    boat; moved back along the boat it lies behind it (little happens before a bow: a grid whose middle is behind
    the boat has a longer wake for the same cells). `size` is along the child's x: Storm Keeper's ship drives along
    its x, so there `size` is along the ship as the child is. For a boat that drives along its z, turn the child
    a quarter about y.
  - **It turns in steps.** A grid keeps the way it lies while its entity turns a little, and is laid anew along
    the entity when that is more than 20 degrees off (`water::stir::turn_step`): its water is read over into the
    new grid once (it stays where it is in the world; about 2 % of a wave's height is lost at each such step), the
    bodies in it are taken as they are found (they push no water for it), and the walls are put up again. A
    boat that turns hard does that 18 times a round. A square that never needs to lie along anything can have
    `turns` off and is then never laid anew.
  - **Levels are one water.** Under the fine grid the coarser one carries the same waves (every pass the fine one
    hands its water down: a coarse cell becomes what the fine cells in it have together), and over its last cells
    the fine one's water goes over into the coarser one's. So a wake that leaves the fine grid runs on in the
    coarser one, and a wave that comes through the coarser one comes into the fine one; next to nothing comes back
    from the fine grid's edge. What the coarser grid cannot carry (waves shorter than about two of its cells) ends
    at the fine grid's edge. Only the last level's edge takes the waves away. Each level is one of the four grids
    (below): an area with 3 levels uses three.
  - **From a graph:** give the child **Ignore parent** (location) too, and it stays where a graph puts it
    (*Find child with* "Stirred water area", *Get Stirred water area* for its cell size, *Get global location* of
    the boat, a *Formula* such as `round($a / ($b * 8)) * ($b * 8)`, *Set global location*). Storm Keeper's
    `player/player.gscript` does that every pass, with two parameters: `water_step` (the cells of a step) and
    `water_behind` (how far behind the ship's middle the grid's middle is).
  - **On cells, always:** a grid lies on whole cells counted from the world's origin (along the way it lies),
    wherever its entity is (the entity's place is rounded to the cell). Moving a grid moves what is in it by whole
    cells and works nothing out anew: a grid that follows a hull cell by cell has, to the last digit, the water of
    one that stays (`test/water_test.ed` checks it). So a graph does not have to round for the water's sake; it
    rounds to choose how often the grid moves. A step for an area with levels: a multiple of the last level's
    cells (4 cells of the first with 3 levels) moves every level by whole cells at once.
  - **Several areas, also over each other:** every body stirs each grid it is in. Where grids overlap, the
    one with the smallest cells is the water (the surface, the foam, what floats on it, the light under water), and
    over its last cells it gives way to the next one under it. Grids of different areas are one water, as an
    area's levels are, when they lie the same way and the larger cells are a whole number of the smaller ones
    (two areas with `turns` off, cells of 0.25 and 0.5 m); otherwise each has its own waves. Spray is thrown by
    the finest grid at each place only.
  - **At most four** grids are simulated (the material has four places for them: `stirred`, `stirred_b`,
    `stirred_c`, `stirred_d`): with more (every level counts), the four with the smallest cells, and the log
    says so once.
  - **While no entity has one**, the ocean lays one itself (a square of 64 m, cells of 25 cm, along the world's x
    and z) around the water the view's camera looks at (`GLT::render::view_camera`, the camera that is drawn: with
    several active cameras the one with the lowest order, as a steered boat's own), at most 20 m before that
    camera, in steps of 2 m. That one moves whenever the view turns, and a boat at its edge loses its wake: give
    the boat its own.
  - A grid belongs to the ocean its middle is in (and that ocean's `stirred` has to be on).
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
  - The sea's own waves are sheltered by the same land through the ocean's shore map (next point); they are not
    thrown back by it, only the stirred water's are.
- **When nothing shows:** the log says at debug level where the water is and what is in it (`water: the stirred water
  around (x, z) has [n] bodies in it ([m] pieces), [k] stand in it ([c] cells of shore)`). No such line: no ocean
  under the view. 0 bodies: the colliders near it are of a kind that does not take part, or too far from that point.
  Something stands in it but there are 0 cells of shore: it does not go through the water level there.
- **`water::stir::stirring`** ("Stirring" in the Inspector), only where the default is not wanted: `enabled` (off:
  the body leaves the water alone), `waves` (how high its waves are, 1 as its shape makes them) and `spray` (how
  much water it throws up, 0 for none).
- **The spray** is two entities the plugin makes when the first water is thrown up, each a
  `GLT::render::particle_emitter` whose particles the plugin adds (marked `made_at_run_time`, so no file keeps
  them). Both are white water in the air, whiter than the foam on the sea: "Ocean spray drops" are many small bits
  of it that cover what is behind them, drawn as short streaks along their flight; "Ocean spray" is the haze among
  them, dense where it starts and gone in about a second. A splash throws both, more the harder it is. Change an
  emitter's values to change its look.
- **Spray and colliders:** the water a body lands on can't come up through it. It leaves at the body's rim (the
  nearest open water around each place the body hit), up and away from the body: a crown around a crate, sheets
  along a hull's sides. And the spray's emitters have `collide` on, so with a physics plugin what has a collider
  stops the drops: they glance off a hull or a quay and run down it, and a boat that falls onto its own spray, or
  drives into it, pushes it out of its way instead of letting it through. Without a physics plugin the spray flies
  as before.
- It needs no physics plugin: how fast a body moves is taken from where its collider was a pass ago.
- What it costs: nothing while nothing moves in the water. With a boat driving in it, in a release build on the
  cloud's core (`test/water_test.ed` says it for the machine it runs on: `edaxc test --mode=release`), a pass and
  the texture's pixels:

  | Grids | Cells | A pass | Its pixels |
  |---|---|---|---|
  | one square of 64 m, cells of 0.25 m (the default) | 65,536 | 0.20 ms | 0.33 ms |
  | one rectangle of 128 m by 64 m, cells of 0.25 m | 131,072 | 0.35 ms | 0.67 ms |
  | three levels that reach as far: 32 m by 16 m at 0.25 m, 64 m by 32 m, 128 m by 64 m | 24,576 | 0.21 ms | 0.12 ms |

  The square took 1.6 ms and 0.9 ms before: water that calms down halves again and again, and its numbers became
  too small for the processor's fast arithmetic (a pass over such numbers takes several times as long); now a
  height under a billionth of a millimeter is none. The loops go row by row (the compiler makes them work on
  several cells at once), and whether a grid has become still is looked at every eighth pass. Not measured on a
  real machine yet, and not in a session (there the bodies and the walls come on top: about 0.05 ms for a ship).
  What stands in a grid is looked up for 8 to 16 cells more than the grid on every side, so its
  walls are put up from that again while the grid moves, and looked up anew only when the grid
  has moved 8 cells or more, is laid anew, or what stands in it changes: in a debug build 0.6 ms for ground
  under all of a grid of 256 by 256 cells, 1.8 ms for a mesh of 100,000 triangles that lies in it (0.7 ms when it
  reaches into the grid's surroundings only). The sea is looked at at 64 cells of the shore a pass. A body's rim
  costs more than its inside (ten points a cell there).
- **Not yet:** the last grid ends at its edge (waves that leave it are gone, and what comes into it is still water:
  give an area more `levels` to move that edge away), and
  one speed carries all its waves (2.6 m/s: a wake's angle goes by the boat's speed alone). A wall stands where
  the still water level is. The sea's own waves run on over land (below); the stirred water does not follow them
  there: a boat's wake stops at the still waterline, and the sea's wash against a wall (the pile of water, the
  foam, the spray) is as strong as the land there is a wall: all of it at a quay or steep ground, none where the
  ground rises gently and the sea runs up it.

**The sea knows the land** (the shore map, `src/shore`): nothing has to be set up. What stands still in an ocean's
square (the terrain, rocks, quays: the colliders the stirred water takes as walls) is baked into a map of the whole
square, and the sea's own waves follow it everywhere, also far from the camera:

- **Shelter:** behind land the waves are lower, as much as the land takes of the sea that runs there: a harbour
  behind its mole is calm, the lee of an island is quieter than its weather side, and the shelter fills in again
  further on. The swell and the wind's waves have their own shelter each (they come from different ways).
- **Shallow water:** a wave can't be higher than the water under it lets it be, so the waves give way as the water
  gets shallow. But not at once: a wave gives way only as fast as it runs (of the depth it needs, a third per wave
  length at most), so over a flat beach it is low when it gets to the waterline, and before a shore that rises
  steeply it arrives nearly whole. Long waves carry on further than short ones: a swell reaches a steep shore, the
  wind's short chop gives way within a few meters.
- **The waves run on over the land:** the waterline is no fixed line. What is left of the waves at the shore runs
  on over the land, less of it the further, and the drawn surface simply goes on with it: where a crest is higher
  than the ground there is water on the ground, white as it tumbles up and back, and in the trough before it the
  sea floor lies open. A swell of 2 m reaches about 1.4 m up a shore of 1 in 4; a low sandbank or a quay lower than
  the crests is washed over; before a cliff the waves stand whole right up to the rock. They stop at land higher
  than their crests, so nothing comes up again behind a ridge. `run_up` scales how far they carry on.
- **Surf:** where the waves give way they break: white water that runs in to the land in lines, as much as the
  shelter leaves of the sea there. From far away it is the white band around an island's weather side.
- **The waves turn towards the shore:** over shallow ground a wave runs slower, so a crest that comes in askew swings
  round until it lies along the beach, its waves closer together, and past an island the crests bend in around it
  and come round its ends. Long waves feel the ground sooner than short ones (a swell of 70 m from about 30 m of
  water, the wind's short waves only close in).
- **Land throws waves back:** a quay, a mole or a cliff (land that stands steeply in the water) throws the sea's
  waves back: in front of it the water stands higher and the crests cross. A beach throws none back, the waves break
  on it. It reaches 40 m out from the wall and fades.
- **The breakers break on the beach:** the trains of breaking waves (`breaking`, `breaker_height`) break by their
  groups in deep water as before. Where the water gets too shallow for them the ground takes over: every crest of a
  train steepens as it comes in, throws its lip where the water is about 1.3 times as deep as the wave is high and
  runs out as white water. The higher waves of a group break further out.
- **Everything agrees:** the drawn surface, `water::sample`, core's `GLT::render::water_height` (so what floats, a
  boat's propeller, particles on the water) and the stirred water's wash against walls all read the same map; and
  what the renderer colours as under water is what the drawn surface covers (Forward+ takes it from the surface's
  own depth), so there is no water's light on sand the sea has drawn back from. A boat
  in the harbour lies calmer than one outside.
- **Baked, not simulated:** the map is the land's alone. It is made when what stands in the ocean changes (half a
  second after the last change, so a terrain that is still being made or something dragged in the editor does not
  bake every pass) and never while a game runs with a terrain that stays. It is always baked on the engine's workers
  (`water: bake shore` in a trace, about 0.6 s for 1024 cells a side), and the ocean keeps the shore it has until the new
  one is there. The plugin keeps the last three shores (`known_shore`): a play session, a copy of the edited world, has
  the same things in its sea and starts with that shore; an ocean without any shows the newest of its square until its
  own is ready. The first of all is waited for by the loading screen when what stands there comes during a load. The time
  that has to pass is real time, so the edited world's shore follows its terrain too. The sea's part changes freely: when the
  wind or the swell turns or grows, only what the map means for the new sea is worked out (some milliseconds).
- The map has cells of 2 m for an ocean up to 2048 m across (1024 cells a side at most: a bigger ocean has bigger
  cells). What is thinner than a cell is still found if it is a box, a hull or another solid; a wall made of
  triangles thinner than a cell can be missed.
- The log says at debug level when a shore is baked, from how many standing bodies and how long it took.
- **Not yet:** the swell itself throws no lip (it gives way and leaves surf; only the breakers' trains break), a wave
  thrown back is not thrown back a second time between two walls, and a breaker's lip only shows close to the camera
  (it needs cells a quarter of a meter across in the shallows). The water on the land is the wave's own surface at
  that moment: it has no momentum (no bore that runs on after the crest has passed, no backwash that meets the next
  wave), and the sand does not stay dark where it was wet.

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

**Rain** (`environment.rain`, mm/h; the sky plugin's weather sets it): `rain_rings()` in the material draws the drops' rings near
the camera, three grids of cells with one drop after another in each, and the ripples get lower the harder it rains. Further off the
rings are only roughness. A roof over the water doesn't keep them off yet, and `water::sample` leaves them out.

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

**The stirred water** (`src/stir`, `stirred_at()` in the material): grids of heights (`water::stir::layer`:
`columns` × `rows` of them `cell` apart; 256 × 256, 25 cm apart, unless an area says otherwise), each placed by its
entity (or around the point the view looks at). A grid has a frame (`lies`: the world turned about y) and lies on
whole cells counted from the world's origin in that frame: `center_on` moves what is in a grid by whole cells, so the
water stays where it is in the world; `turn_to` lays it anew in another frame, its heights, speeds and foam read over
between the old cells (a Catmull-Rom spline, which keeps short waves' heights). Everything a grid is given is as it
is in the world (bodies, what stands, the propellers) and counted into its frame where the function starts; what it
gives back (splashes, `height_at`) is in the world again. The plugin keeps the grids finest first
(`water::stirred`): that is the order the material's places, a floating body (`height_over`) and the renderer's
caustics (`water_volume::stirred`) read them in. An area with levels is that many grids (`cell_of`: each level's
cells twice as large). Each pass the grids go from the coarsest to the finest (steps 1 to 6 for each, then `follow`
when a coarser grid lies the same way on the same cells: `cells_in_one`), then the finer ones hand down
(`hand_down`), then each is drawn (7):

1. The plugin makes the bodies (`water::stir::solid`) from the session's colliders: a shape per collider, made once
   and kept until the collider changes (a compound's convex hulls with their faces, `water::stir::faces_of`), placed
   where the entity is now, with its speed (from where it was a pass ago) and the sea's own surface under it
   (`water::sample`; under a body of many pieces every two meters). What stands still is kept apart, with a key of
   what stands where.
2. The walls. What stands is rastered for 8 to 16 cells more than the grid on every side (on the cells every 8, so
   the grid moves 8 cells at least before it leaves that raster), only when the grid left it or that key is another;
   while the grid moves inside it, `wall_up` alone puts the walls up again from it. Rastering: everything that
   stands is added (`stand_solids` for pieces, as `press` takes them; `stand_ground` for a height field, solid all the way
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
   sea). At the body's rim (a cell whose middle is under it while a neighbour's is not, or the other way round) the
   cell counts by the share of it the body is over, looked up at ten points in the cell (each in a column, a row and
   two diagonals of its own, so a straight edge passes them one at a time). Counted whole, a cell is under a
   moving hull from one pass to the next all at once: the hull's water came in pulses (none in one pass, a column of
   cells in the next; from 17 % to 94 % uneven, by its heading) and its waves jittered as they left it. By parts it
   comes evenly (3 % to 11 %), as much as before, and the wake as the hull sees it changes two to three times less
   from pass to pass. Where a body went further under since the last pass, the water it took the place of is added to the grid;
   where it came out, the water is taken away. That is all a wave needs: the heap runs off to all sides. Where a body
   met the water faster than the ocean's `splash_from` (1.8 m/s; all of its speed up and down, a quarter of its speed along the water: a bow
   cuts, an underside slams) the water turns white and some of it is thrown up (`splashes`: each starts at the
   nearest cell around that place which no body holds down, up to 24 cells away, and flies away from the body; where
   there is none, nothing is thrown), and the water a body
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
   35 % of their speed per second, foam 22 %, and the last cells before the edge (`layer.edge_cells`: an eighth of
   the grid's narrower side, 4 to 16) take waves away instead of throwing them back, unless the grid follows a
   coarser one (`calm_edge`). A wall takes no water and counts as being as high as the water before it, so nothing
   flows into it and the wave turns back. A grid in which nothing moves is skipped altogether (looked at every
   eighth pass). A height, a speed or a share of foam under 10^-12 is set to 0: left alone, calming water becomes
   numbers too small for the processor's fast arithmetic, and a pass over those took five times as long.
   `follow` and `hand_down` (grids that are one water): over a finer grid's last cells its heights, speeds and
   foam become the coarser grid's there, read between that one's four cells around, all of it at the very edge and
   none where the edge ends (the square of the way there); then each cell of the coarser grid that lies wholly
   inside the finer one's edge becomes the mean of the finer cells in it. The coarser grid is moved on before the
   finer one, so the finer one's edge has this pass's water to follow.
7. `picture`: the grid as a texture (height, slope along the grid's x and z, foam), written with the material library's
   `write_texture` (a live texture: the same GPU image gets new pixels). The material moves the mesh by the height
   where the cells are small enough, tilts the surface per pixel by the slopes and draws the foam with the wake's.
   The heap under a body itself is not drawn, so the water does not come up through a hull. For each place the
   material gets where the rectangle is (`stirred_area`: its middle and its side along its x), how it lies
   (`stirred_turn`: its x in the world, its side along its z, the share of that side over which it gives way) and
   its texture; it looks a point up in the rectangle's own frame and turns the slopes it reads back into the world.
   Forward+ gets the same for the light under water (`GLT::render::stirred_square`: `center`, `size`, `along`,
   `edge`; `water_stirred` and `water_stirred_turn` in its frame data).

The splashes become particles of the spray entity. The drawn wake of `water::wake` (above) gives way inside the grid
when its boat is one of the bodies.

**The shore map** (`src/shore`, `shore_at()` in the material): baked from a raster of what stands in the ocean's
square (`water::stir::make_raster` and the `stand_...` functions the stirred water's walls use, here over the whole
square).

1. `bake`: per cell the depth of the still water over the ground (0 on land), the distance to the nearest land, and
   for each of eight ways (every 45°) how much of a sea that runs that way arrives. For a way the square is gone
   through line by line as the sea runs; five ways of the sea's spread (30° to each side) are followed separately,
   each casting a straight shadow behind land, and what arrives is their sum: deep shelter close behind an island
   that fills in as the shadows part. A bank under less than 0.6 m of water lets less through the shallower it is.
2. `calm_of`, when the sea is another: the swell's and the wind's ways (`water::towards`, from the waves themselves)
   pick their shares between the map's two nearest ways; a little is always left (0.04 of the swell, 0.12 of the
   wind's waves); and the depth takes its part: the share depth / (2.6 × `water::sea::usual`), since a wave breaks
   when it is 0.78 of the depth high. The result is a `GLT::render::water_calm`, which the sea and the renderer's
   volume carry: `water::sample` and core's `water_at` look the two shares up over the point asked for and scale
   each wave by its group's.
3. `picture`: the same as a texture for the material (the shelter of both groups, the depth, the distance), a live
   texture of its own per ocean. The material scales the waves while it loads them (`load_waves`), in `vertex()` and
   in `surface()`, the ripples with the wind's share, and draws the surf from the depth, the distance and the shelter.
4. **The waves' lag** (what turns them). `bake` also follows a sea's crests in from the square's edges, over a grid
   of every other cell: a cell is reached from its neighbours as late as the water over it makes a wave slow (its
   speed goes with tanh((k depth)^0.75)^(2/3), at most 2.5 times slower than in the open), land is not crossed, and
   of the ways round land the quickest counts. What a cell is later than the open sea's crests is its lag (in
   meters). The map keeps it for the eight ways and for a wave of 12 m and one of 72 m. `calm_of` reads the swell's
   and the other waves' lag between those (by their ways and by how long they are together, `water::length_of`) and
   takes its slope. A wave's phase there is its own plus its wave number times the lag, and its wave vector its own
   plus its wave number times the slope: it turns towards the shallows and gets shorter. In the open the lag is
   exactly 0, so nothing changes there.
5. **Walls.** `bake` finds for every cell the nearest land and how steeply the ground falls off in front of it (the
   depth a cell out): from 0.3 m of depth a meter out land throws waves back, at 1.2 m and more 0.7 of a wave. Less
   further out (none beyond 40 m), and none where two walls' halves meet. A wave thrown back is the wave of that
   place seen in the wall's mirror: its phase the place's plus twice its wave vector along the way to the wall. It
   lifts the surface only; waves under 8 m are not thrown back, those over 16 m fully.
6. **The breakers.** `GLT::render::breaker_at` (core) and the material's `breaker_at` take the land: the depth a
   train breaks in is 2.56 times its height there; from 4 times that depth inwards the ground's part grows, under
   2.5 times it is all the ground's: the place in a crest's life is then the depth's (steep from 2.2 times the
   breaking depth, the lip over at it, crashed and gone at 0.3 of it), every crest breaks and along all of it.
7. **Running on.** `calm_of` does not take a cell's waves down by the water's own depth but by the depth the waves
   feel there (`felt_depth`): the water's own, or what the cells around feel less what a wave gives up on its way
   from them, whichever is more. A wave gives up 0.36 of the depth it needs (2.6 times its usual height) per wave
   length it runs, three times as fast over land, so the number is followed from cell to cell over the square
   (forwards and backwards, twice) for the swell's length and for the other waves' length. Land higher than the
   highest crests reach with what is left keeps its number (so the waves are whole right up to a cliff) but passes
   nothing on. Land within 96 m of water has the shelter of the nearest water that is at least 0.6 m deep, and the
   lag of the nearest water, so the waves' numbers go on over the land. And the water on the land moves with the
   sea at its waterline: a cell of land has, where a cell of water has the way to the nearest land, the way to the
   nearest water (`water:wall`'s first two bytes are the way to the shoreline from either side), and a wave's phase
   over land is taken at that waterline (`GLT::render::wave_over`, the material's `land.steady`). Without that the
   waves travelled on over the land as waves: stripes of water on a beach with dry sand between them and the sea.
   So the water on a beach is one sheet that comes up from the sea and goes back into it. The cells' depth in `water:shore` is the
   depth the swell feels (the water's own where that is more), the fourth byte of `water:wall` the depth the other
   waves feel: the material and the CPU take the waves down by those. Ground that only just reaches the surface
   (up to 5 cm over it) counts as land in the map; it used to count as 32 m of water, which put the open sea's
   waves at full height into single cells along a waterline. The material draws white water where the sea is on
   or close to land, as much as there is left of the waves there.
8. One struct carries all of it to the CPU's surfaces: `GLT::render::water_calm` holds the shares and, as the very
   bytes of the material's textures, the depth, the lag (two bytes a number, `water:lag`: the material reads the
   four cells around a place and puts the numbers together itself, since a byte read between cells comes back
   rounded to a byte on some GPUs), its slope (`water:turn`) and the walls (`water:wall`). `GLT::render::water_over(calm, x, z)` reads them for a point as the material's
   `land_at` does, `GLT::render::wave_over` turns one wave by it. `water::sample`, core's `water_at` and the
   breakers' lean use those, so what floats lies on the turned, thrown-back, breaking sea that is drawn.
9. Forward+ does not work the surface out a second time for what it draws from above the water: the water's
   surface is drawn into a depth image first, and what lies behind it is in the water (its README: **water surface
   depth**). So the sand a wave runs over is coloured as under water exactly where the drawn water covers it, and
   the sea floor a trough lays open is dry. The caustics on what is under the water come from the sea's own small
   waves (`water::sea::lenses`, 64 of them from 24 m down to 8 cm, every way around the wind, in
   `GLT::render::water_volume::ripples`) and from the stirred water's texture (`water_volume::stirred`), so they
   change with the wind and a hull's wake shows in them.

Cost on the cloud's core: the bake of 1024 × 1024 cells takes about 0.6 s once (most of it the lag of sixteen seas);
what the land means for a sea and its textures some milliseconds when the sea changes; a pass costs seven texture
reads per vertex and per pixel (the shore, four for the lag, its slope, the walls), a second sine and cosine per
wave within 40 m of a wall, and one lookup per `water::sample`. What stands in the ocean is looked for every
fifteenth pass.

**The surface** (`shader/water.material`): the normal per pixel from the waves and ripples (what is too small to see
roughens the surface instead). The waves the mesh has bring their slopes with it (`vertex()` puts them into its colour and
tangent), a pixel adds only the shorter ones, and as the wind's waves come the longest first, it stops at the first that are
too small to see (rays, which meet no such mesh, add up all); the wind's gusts roughen the water in patches that drift with it, with calmer, glossier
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
12 m down is deep blue, and the waves' caustics play on it: the light the sea's own small waves and a hull's wake
focus at that moment, a fine quick net just under the surface, wider and softer the deeper it is, fading out below
about 30 m (small ripples focus in shallow water, long waves far down), calm and regular under a breeze, restless
under a strong wind. Where the view goes down into the water and meets nothing,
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
the waves beyond stay `sky_horizon` and `sky_zenith`, and the sun's glint the material's own. Under a sky material (the
realistic_sky plugin's) the water mirrors that sky instead, and its own colour and its foam are as bright as the light over it.

**Not yet** (forward_plus): refraction (the renderer can't hand a material the scene behind it), reflections of a background
material (a sky material is mirrored) and of what stands around without the traced reflections (no reflection probes), the waterline across the lens when the camera is half under, god rays,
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
| `src/shore.edh/.ed` | The ocean's shore: the map of what the land does to the sea (`bake`: depth, distance to land, shelter from eight ways, the waves' lag for eight ways and two lengths, the land that throws waves back), what that means for a sea (`calm_of`: the shares, the lag and its slope, the depth, the walls), the material's shore texture (`picture`) |
| `src/places.edh/.ed` | `water::sea_area`: other seas in places (which waves they have there, the material's values, their outlines' texture) |
| `src/spindrift.edh/.ed`, `shader/spindrift.glsl` | The spray a gale takes off the crests; its material is put together with `water.material`'s waves |
| `src/clipmap.edh/.ed` | The rings' mesh, and the shader's choice of cells on the CPU (for the test) |
| `shader/water.material` | The material: `vertex()` places the rings and moves them (waves, breakers, wake, stirred water), `surface()` shades |
| `test/water_test.ed` | Without a window: the waves a wind makes (the same lengths for every wind), the swell, depth, the CPU surface, one ring over every point of the square, the material's values, presets and edits on the material, the renderer's surface, the breakers (trains, which lobes break, the lean), a wake's trail and wash, the stirred water (where a line goes through each shape, a hull's faces, a crate dropped in, plates as a hull, a driven hull's bow wave, trough and white water, a propeller's churn, the texture; areas: several grids and the material's places, a hull that pushes evenly, a graph that places a grid, rectangles and grids that lie turned, a grid laid anew, levels as one water, three levels with a turning boat for two minutes, and what a pass costs), floating (a body's columns, how deep it lies, slamming in, a tipped raft, a hull's drag along and across, a dropped cube with and without the stirred water under it), the shore map (an island's shelter from every way and how it fills in, a beach's depth, the shares for a swell and a wind from different ways, the surface behind the island on the plugin's and on core's side, the texture), walls (a quay: calm behind it, the wave piled up before it; a beach as a height field, turned too; a block of triangles, the same as a bridge and on its side; an open sheet of ground; the sea washing against a wall), and that the material's code compiles |

In the engine: `core/src/render/water.edh` (the volumes, `water_height`, and the breakers' life: `breaker_at`,
`breaker_lean`), and in forward_plus `shader/common.glsl`
(`water_path`, `through_water`), `forward.frag` (the water surface's depth, `water_caustics`) and `sky.frag`.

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
`GLT_WATER_DEMO_EYE="5 16 2" GLT_WATER_DEMO_TARGET="4 0 -14"`. `GLT_WATER_DEMO_AREAS="size cell behind ..."` gives
it areas of stirred water of its own in place of the one around the view: for every three numbers an entity with a
Stirred water area of that size and cell size (m), kept that many meters behind the hull and turned as it heads
(`"24 0.125 0 96 0.5 12"`: a fine square at the hull in a coarse one behind it).
`GLT_WATER_DEMO_AREA_SHAPE="width levels"` gives each of them that width and that many levels (`"12 3"` with
`GLT_WATER_DEMO_AREAS="24 0.25 6"`: a rectangle of 24 m by 12 m behind the hull, and two more levels out to 96 m by
48 m; from above with `GLT_WATER_DEMO_EYE="2 40 -17.8" GLT_WATER_DEMO_TARGET="2 0 -18"`). `GLT_WATER_DEMO_SLOW=<share>` lets the session's time
run that much slower (0.04: a second takes 25), so a machine that needs half a second for a frame still takes small
steps: the crate's splash frame by frame with `GLT_WATER_DEMO_STIR=7 GLT_WATER_DEMO_SLOW=0.04
GLT_WATER_DEMO_EYE="11 2.6 -3.5" GLT_WATER_DEMO_TARGET="5 0.9 -9"`. `GLT_WATER_DEMO_SHORE=1` puts an island with a flat
beach (a height field, 180 m across at the waterline, on a shelf that falls off to deep water 380 m out) 260 m along
-z and a mole across the sea's way 220 m before it, for the shore map: from high above with
`GLT_WATER_DEMO_EYE="-260 330 -700" GLT_WATER_DEMO_TARGET="0 0 -240"` (the crests bending in around the island), the
beach from close by with `GLT_WATER_DEMO_EYE="-30 14 -420" GLT_WATER_DEMO_TARGET="-10 0 -365"`, the mole with
`GLT_WATER_DEMO_EYE="-150 60 -600" GLT_WATER_DEMO_TARGET="-40 0 -500"`. `GLT_WATER_DEMO_WIND="speed direction turn"` gives the
world a wind with its arrows drawn, which blows `turn` degrees further after ten seconds, to watch the sea follow it. `GLT_WATER_DEMO_SEA_AREA="x z radius"` puts a storm's sea there (a fourth number: with
an outline).

## Floating things on it

The plugin floats every dynamic body itself ("Bodies float by themselves" above). For code that needs the surface:
each pass the plugin puts every ocean into `GLT::render::water_volumes` with its waves as they are now, and
`GLT::render::water_height` gives the surface over any point (the one that is drawn).

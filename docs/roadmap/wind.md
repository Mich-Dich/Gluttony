# Wind roadmap

> **For:** everything that feels or shows wind: the weather and its clouds and rain, the ocean, bodies the wind pushes, particles and spray, sound, and later plugins (ballistics, hovering).
>
> **Place:** core (`core/src/wind/`, namespace `GLT::wind`) for the contract and a default; a plugin target `wind` for a simulation.
>
> **State (2026-12-23):** W0 and W1 are done. A world with wind settings (or a wind that weather or a script sets) has one wind: it pushes the bodies, makes the ocean's waves, carries particles, is heard at the camera and bends what materials bend with `wind_at`. Storm Keeper's storm is that wind. Next: W2.

## Goal

One wind that every system reads through the same question, whatever works it out. A game picks how real its wind is by picking a plugin, and no reader changes.

## State of the engine today

One wind, answered by core's default (`wind::wind`): a prevailing wind that grows with height, with gusts that travel. Before 2026-12-23 there were three that did not know each other: the ocean's own, Storm Keeper's `storm_wind` script, and the audio's wind synth, which nothing played.

## Design in short

### Contract in core, simulation in a plugin

- **Core** has the wind resource of a session's world, the questions (`prevailing`, `at`), a default answer, and the same answer in GLSL.
- **A plugin** may fill the target `wind` (one per project, as for the renderer or the physics) and answer the questions with a simulation.
- **Writers** set the large wind: the sky's weather when it is there, else a `GLT::wind::settings` component on the World entity. Without either, the ocean keeps its own numbers.

### Wind in layers

A single 3D field is too coarse for a house or too big for a world. Wind has four scales, and only one needs stored data.

| Layer | Size | Source | Stored |
|---|---|---|---|
| Prevailing wind | km | the writer; faster with height | a few numbers |
| Shelter and funnelling | 10 to 500 m | terrain and buildings | a baked grid: a strength and a turn per cell, a few heights |
| Gusts | 4 m to the gust size | a few waves that travel with the wind and change | nothing: a function of place, time and seed |
| Local sources | any | fans, blasts, a rotor | a list of shapes |

`at(point, time)` adds them up.

### Readers choose their scale

- `GLT::wind::prevailing(world, height)`: slow and smooth. For the ocean and the clouds, which must not follow gusts (the sea and what the land leaves of it are worked out again when its wind turns).
- `GLT::wind::at(world, point, time)`: everything at a point. For bodies, rain, particles and sound. A form for many points at once, on lanes.
- GLSL: `vec3 wind_at(vec3 world_position)` in the material contract, filled by the renderers from the frame's wind and, from W3 on, the baked grid's texture around the camera. A test checks that the CPU and the GLSL answer agree.

### Conventions

The ocean's: a direction in degrees says where the wind blows to, from +x towards +z; speed in m/s, 10 m above the ground. The default and the baked layers are a function of seed and time, so every machine has the same wind.

## Decisions to confirm

| | Decision | Recommended |
|---|---|---|
| V1 | The wind's push on bodies in core, or in the physics plugin | Core, as a step hook: it is the same for every physics plugin. **Built this way**; say so if it should move |
| V2 | Wind grows with height (a log profile), or is the same at every height | Grows with height: clouds drift faster than the flag on the quay moves. **Built this way** |
| V3 | Every dynamic body feels wind, or only bodies with a component | Every body, with a component to tune or switch it off (Storm Keeper does it this way). **Built this way** |
| V4 | The baked grid per region tile, or one grid around the camera | Per tile, cached: game code far from the camera gets the same answer |

## Milestones

| Milestone | Size | State |
|---|---|---|
| W0 Contract and default | M | done |
| W1 Wind on bodies | S | done |
| W2 Local sources | S | planned |
| W3 Baked shelter | L | planned |
| W4 Live grid | XL | optional |
| W5 Later | - | ideas |

### W0 Contract and default

**Done (2026-12-23), in `core/src/wind/wind.edh/.ed`, test `core/test/wind_test.ed`:**

- `GLT::wind::settings`, the component for the World entity (persisted as `glt.wind`): direction, speed, gustiness, veer, gust size, seed, the ground's height and roughness.
- `GLT::wind::state`, the world's wind as a resource; `make_state`, `advance`, `state_of`, and `update(world, seconds)`, which makes the state from the first settings found and moves it on.
- The two questions, for a state and for a world: `prevailing(w, height)` and `at(w, point)`; `at_points` for many points (a plain loop so far, not on lanes).
- The height profile: logarithmic over the roughness, 1 at 10 m, at most 2, never less than at 0.5 m over the ground.
- Gusts: two sets of six waves, one for the strength and one for the turning. A wave has a whole number of crests per world tile, travels with the wind and changes slowly. The waves depend on the seed and the gust size only, so a wind that turns or changes its speed keeps its gusts.
- The module is in the engine's list (`entry_point.ed`) and its test in `core/build.ed`.
- A session registers the component (`prepare_world`) and moves the wind on at the start of every pass, with the seconds its clock ran (`session::begin_pass`); the Inspector offers the component on the world's entity (`services`).
- `GLT::wind::forced`, a resource: a wind set in place of the settings, for weather that changes it without writing the saved component.

- `wind_at(world_position)` in the material contract. The math is the contract's (`wind_over`), the numbers come from `GLT::wind::shader_field_of(world, eye)`, 14 vec4 in both renderers' frame data. The background tests of forward_plus and the path tracer check that it gives what `GLT::wind::at` gives (to 0.02 m/s, at four points up to 1.7 km from a camera 30 km from the origin).
- The ocean takes the world's wind (`follow_wind`, on by default) and turns with it wave by wave: `plugin/water/src/follow.edh`.
- Particles: an emitter's `wind` (1 by default) is the share of the wind its drag carries them with. One question per emitter, at the emitter.
- Sound: the audio plugin plays std's wind synth with the wind at the camera; `settings.sound` is its loudness.
- Scripts: `GLT::wind::at_entity`, `settings_now` and `forced` in Edax, `glt_wind`, `glt_set_wind` and `glt_release_wind` in C and C++, the nodes Get wind, Set wind and Release wind in script graphs.
- `settings.show` draws the wind as arrows around what the camera looks at (`wind::view`), in the editor and in the game.
- The gusts go on in the editor outside Play, in the editor's time.

**Left, small:**

- `at_points` on lanes (a plain loop so far; it matters when rain asks for thousands of points).
- A particle far from its emitter is carried by the wind at the emitter.

### W1 Wind on bodies

**Done (2026-12-23), in `core/src/wind/force.edh/.ed`, test `core/test/wind_force_test.ed`:**

- A step hook of the engine (`"engine wind"`, added to every session's world): before each physics step every dynamic body is pushed by the drag of the air rushing past it (the wind at the body less the body's own speed) on the area its collider shows that air. The numbers are Storm Keeper's `storm_wind`: air of 1.225 kg/m³, a drag of 1.05. The push is level.
- What a collider shows the wind: box, sphere, capsule and cylinder as they are; a compound collider as the box around its pieces (Storm Keeper's script gave a compound nothing, so its boats were not pushed). Colliders made of the entity's geometry and height fields are not pushed.
- A long body is pushed at one point for every 3 m of its longest side (at most five), each with the wind there. Gusts that differ along a hull turn it, a turning hull is slowed by the air, and a hull whose weight is not in its middle swings its far end downwind.
- Water: of a body in one of the world's `water_volumes` only what is above the still level is pushed, a body under it not at all. This takes the place of Storm Keeper's fixed `exposed` share.
- Rest: a body on land that neither moves nor turns is left alone while the push could not move it, so it may sleep: up to half of what its friction holds, or half of what would tip it over where that is less; a body on a joint only up to a hundredth of its weight. What floats is always pushed. (The first rule was a hundredth of the weight for all: with Jolt it kept a crate awake that friction held.)
- `GLT::wind::response` on a body (not pushed, another drag, a share of its side) and `GLT::wind::settings.push` for the whole world (0: off).

- With the real physics plugin (`physics_test`): a crate sleeps in 10 m/s, slides in 45 m/s and sleeps again after it; a tall one topples in 11 m/s; a hull with its weight at one end swings round and drifts.
- Storm Keeper: its `storm_wind` script sets `GLT::wind::forced` (rising over the level) and pushes nothing itself.

**Left, small:**

- The water's level is the still one: waves do not count for what is above the water.

### W2 Local sources

- **There since 2026-12-25:** areas with another speed and gustiness than the world's (`GLT::wind::by_place`, set by the sky for its weather areas): `at` and `prevailing_at` know them, `prevailing` stays the world's. They blow the world's way. Shaders have the wind of the place the camera is at.

- `GLT::wind::zone`: a shape (sphere, box, cone), a kind (one direction, outwards, a whirl), strength, falloff, and a pulse for blasts. Zones move with their entity.
- **Done when:** a fan pushes a crate and bends the rain in front of it; a blast throws spray outwards once.

### W3 Baked shelter

- A grid per tile of the world: what terrain and still colliders leave of the wind and how they turn it, at a few heights, for eight wind directions (read between them, as the ocean's shore map does).
- First method, cheap and not a flow simulation: a march upwind over the heights (lee behind what is tall, fading over some of its heights), then a few steps that push the wind round obstacles and through gaps. Prototyped outside the engine first, as the breakers were.
- Built on workers, kept in `cache/`. When something still is placed, moved or removed (a player builds a wall), only the tiles around it are built again.
- The grid's part around the camera goes to the GPU as a texture, published through a render feature (`docs/roadmap/render_features.md`, RF2).
- **Done when:** behind Storm Keeper's breakwater a crate feels a set share of the open wind or less; rain falls straighter in the lee of a house; a wall placed while the game runs changes the wind behind it within a second, with no stutter.

### W4 Live grid (optional)

- A plugin for the target `wind`: a flow simulation on a small 3D grid around the player (about a meter a cell), with bodies and walls as its borders, blended into W3's answer at its edge.
- For games where chaotic wind is the fun. It differs between machines, so it is for looks unless the server owns it.
- **Done when:** a moving truck drags leaves behind it and wind pours through an opened door, inside the frame budget set for it.

### W5 Later

Plants and cloth bending in `vertex()`, sails and lift, wind in the sound's occlusion, wind for ballistics and hovering.

## Order

W0 and W1 are done; the realistic sky's RS0 can start. W2 is small and can follow at once. W3 waits for RF2 of the render features (for its texture) and for a game that needs shelter. W4 only on request.

## Rules for every milestone

- Tests, core's README and `CHANGES.md` belong to the milestone.
- Every reader works with the default: a simulation plugin changes the answer, never the question.
- The CPU and the GLSL answers have a test that they agree.

## Risks

- **Shelter without a flow simulation is a guess.** W3's method has to be judged in pictures and numbers before it is built in; if it does not convince, the choice is a coarser real simulation run once per tile.
- **Rebaking while a game runs** must stay off the main thread, or building a house stutters.
- **The ocean and a wind that turns.** Each turn costs some work beside the frame (what the land leaves of the new sea, 10 to 30 ms on a worker for a large ocean) and lowers the waves a little while they turn. Weather should let the prevailing wind change over minutes.

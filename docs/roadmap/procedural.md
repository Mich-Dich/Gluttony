# Procedural generation and Storm Keeper

Two plans that depend on each other: a procedural framework for the whole engine, modelled on Unreal's PCG, and
**Storm Keeper**, the first game that uses it. Storm Keeper drives the order of the work: each engine step is done
when the game can use it.

## 1. Storm Keeper in short

A small physics game. A storm is wrecking a harbour, and the player in a small boat tries to keep it in order: fetching
crates and barrels the wind and the waves throw into the water, pushing drifting boats back to their berths, towing
what broke loose, and keeping the entrance clear. Between levels the player buys upgrades for the boat; every level's
harbour is generated, larger and messier than the last.

**The loop of a level**

1. The harbour is generated from the level's seed and number: shore, breakwater, quays, piers, yard, moored boats,
   loose cargo.
2. The storm rises in phases (wind, then waves, then rain and gusts). Each phase breaks things loose: cargo slides off
   quays, moorings snap, stacks topple.
3. The player brings things back to drop zones (a quay's cargo area, a berth) by pushing, carrying on deck or towing on
   a rope. Things that sink, drift out of the harbour or smash count against the player.
4. The level ends when the storm has passed (a timer) or the harbour is lost (too much gone). Money comes from what
   was saved.
5. The shop: upgrades, then the next harbour.

**Upgrades (first set)**

| Upgrade | What it changes |
|---|---|
| Engine | Thrust and top speed |
| Hull | Mass and stability: waves push the boat around less, it can shove heavier things |
| Bumper | A soft bow fender: pushing without damage, more push force |
| Tow rope | Length and strength of the rope (a distance joint); later two ropes |
| Deck | How many crates fit on deck (they are real bodies and can slide off) |
| Winch / crane arm | Lifts a crate out of the water onto the deck or a quay |
| Pump | Water that comes over the side is pumped out faster (the boat gets heavy and slow) |
| Searchlight | Sees further in rain and at night (later levels get dark) |

**What already exists for it** (from water_racer): the water plugin (waves, presets up to `storm`, `water::sample` for
buoyancy, underwater fog), the buoy script (floating bodies), the boat prefab with wakes, the terrain plugin (sea
floor), Jolt physics with joints (`GLT::physics::joint`, distance = rope), the audio synths (`wind`, `engine`),
particles, the sky (now a background material).

**What the game needs that the engine doesn't have yet**

- The harbour generator: the procedural framework below.
- Wind as a force on bodies (a `wind_field` resource the physics applies by each body's area), and a storm that changes
  the water's preset values over time (blending between presets).
- Breakable things: moorings (joints with a break force), stacks that topple (just physics), damage on hard hits.
- Rain (particles that end at the water, a wet look on surfaces), spray off the bow.
- Game UI: a HUD (storm phase, cargo saved, money) and the shop, drawn in the game window (not the editor's UI).
- Level flow and progression: level N → generate → play → results → shop → N + 1, and a save file with money and
  upgrades.

## 2. What Unreal's PCG does, and what we take from it

Unreal's framework turned production-ready in UE 5.7, with a PCG editor mode for drawing splines, painting points and
making volumes, and faster GPU compute with parameter overrides for GPU nodes. Its main ideas:

- **A graph of nodes** (a PCG graph asset) that turns inputs (the landscape, splines, volumes, existing actors) into
  **points**: transforms with bounds, density, a seed and any number of named attributes. Samplers make points, filters
  and transforms change them, spawners turn them into meshes and actors.
- **A PCG component** on an actor runs a graph inside the actor's bounds, with the graph's parameters overridable per
  component.
- **Generation modes.** By default everything a component generates stays inside its domain; partitioned generation
  spreads the result over a user-defined grid. Hierarchical generation works at several scales: a Grid Size node sets the
  grid for everything generated downstream of it. Runtime generation creates cells around generation sources, using a
  radius for each grid size.
- **Landscapes** are just another input (heights, layers, slopes), and the landscape itself can be shaped by the same
  tools.

What we take: points with attributes as the common currency, a graph asset plus a component with overrides, samplers,
filters and spawners, hierarchical grids, runtime generation around observers, landscapes as input and output.

What we do differently:

- **Determinism first.** The same graph, seed and parameters give the same result on every machine and thread count.
  Saves store seeds and overrides, not the generated entities.
- **One graph runtime in core**, not a plugin: games call it at run time (Storm Keeper generates every level when it
  starts), and plugins add nodes (terrain nodes in the terrain plugin, water nodes in the water plugin).
- **Overrides like prefabs.** What a designer changes on a generated entity is kept as an override keyed by the point's
  stable id (the prefab system's override machinery), so regenerating keeps hand fixes.
- **Layout nodes for built things.** A harbour is architecture, not foliage: besides scattering we need shape grammars
  (quays and piers along splines), grid layouts with constraints (container yards) and validation (the boat can reach
  every berth).

## 3. The framework

### 3.1 Data that flows through a graph

Every pin carries a list of data items; each item has a type and tags (strings, for routing and filtering).

| Type | What it is |
|---|---|
| `points` | Rows of points stored as columns: position (f64, world), rotation, scale, bounds (min, max), density (0–1), seed (u32), stable id (u64), plus named attribute columns (f32, i32, bool, vec2/3/4, string id, entity, asset name) |
| `params` | One row of attributes: settings passed along a graph (the level number, the storm strength) |
| `spline` | A curve (Catmull-Rom or Bézier) with per-point attributes, closed or open |
| `area` | 2-D polygons with holes, in a plane (the shore's land side, the basin, a quay's top) |
| `volume` | A box or a convex shape in 3-D |
| `heightfield` | Heights on a grid with named layers (weights: sand, rock, grass); the terrain's data |
| `surface` | Something points can be projected onto: a heightfield, a mesh's triangles, the physics world (ray casts), the water surface |
| `entities` | Existing entities from the world (found by tag or component), as inputs |

Points are the common type: most nodes read and write points, and the other types are sampled into points or used to
filter and project them.

### 3.2 Graphs, parameters and the component

- **Graph asset** (`.gproc`, binary in the registry like every asset, plus a text form like `.material` so the engine,
  asset packs and tests can carry graphs as text). It holds nodes with their settings, the edges between pins, graph
  parameters (typed, with defaults, groups and descriptions, like material parameters) and subgraph references.
- **Subgraphs**: a graph used as a node, with its parameters as inputs. The harbour is one graph made of subgraphs
  (shore, breakwater, quay, yard, cargo, moorings).
- **Component** `GLT::procedural::generator` on an entity: the graph, a seed, parameter overrides, the domain (the
  entity's box, a spline on the entity, or unbounded), the trigger (in the editor, when the world loads, at run time
  around observers, or only when code asks) and the stage (below).
- **Stages**: generators run in order of their stage, so one graph can read what another made: terrain (shapes the
  heightfield), water, structures, props, dressing. The harbour's terrain graph flattens the land behind the quays and
  digs the basin before the structure graph places quay walls on it.
- **From code**: `GLT::procedural::generate(world, entity)` and `generate(world, graph, seed, overrides, domain)`
  return a handle that finishes on the workers. Storm Keeper's level start calls it with the level's parameters.

### 3.3 Nodes (first set)

| Group | Nodes |
|---|---|
| Inputs | domain, spline of entity, entities by tag, heightfield of terrain, water level, graph parameters |
| Samplers | grid, random (density per m²), Poisson disk (minimum spacing), along spline (spacing or count, offsets), inside area, on surface (by slope and height), in volume |
| Points | filter (by attribute, density, bounds, random share), transform (offset, rotation, scale, random ranges by seed), project onto surface, difference and intersection (remove points inside other points' bounds or areas), self-prune (overlaps, by priority), distance to (spline, area edge, entities) as attribute, copy points (points onto points: a stack at each yard slot), merge, partition by attribute |
| Attributes | set, math (an expression language: `height * 0.5 + noise(position * 0.1)`), noise (value, fbm, ridged, Voronoi, by position and seed), weighted pick from a table (choose a mesh, colour or prefab by weight), remap curve |
| Splines and areas | spline from points, offset spline, split / intersect splines, area from spline, offset and boolean areas, sample area edges |
| Layout | shape grammar along a spline (split into modules: wall, gap, stairs; repeat to fit; corners), grid layout with rules (aisles every N slots, keep-out zones), wave function collapse on a grid (tile sets with adjacency), simple graph layout (connect points into a road/path network) |
| Flow | subgraph, branch by parameter, loop over data items, grid size (hierarchical cell size for what follows), seed (re-seed a branch) |
| Outputs | spawn mesh instances (decoration, no entity each), spawn prefab, spawn entity (components set from attributes: mass, material, tags), write heightfield (stamp, flatten, carve, paint layers), write water (volumes, depth), debug draw (points coloured by an attribute) |
| Checks | reachable (flood fill on a navigation grid from a start: every berth reachable by a boat of width W), count in range, no overlap; a failed check retries with the next seed or reports |

Custom nodes are written in Edax: a struct of settings (reflected: the editor draws it like an inspector) and a
function from inputs to outputs, registered by a plugin the way plugins register components today. The same
interface is open to game code.

### 3.4 Running a graph

- **Compile, then run.** A graph compiles into a list of tasks in dependency order; independent branches run in
  parallel on the engine's workers, and per-point nodes split their rows into chunks.
- **Determinism rules.** A node's seed is a hash of the component's seed and the node's id; a point's seed is set when
  it is made and carried along. Nodes never depend on thread scheduling (chunks write their own ranges, merges keep
  input order). Stable ids hash the parent point's id and the node that made the point, so the same point keeps its id
  when unrelated parts of the graph change.
- **Caching.** Each task's output is cached by the hash of its settings, its inputs and its seed. Changing one node
  reruns only what depends on it: the editor regenerates while a slider moves.
- **Partitioned and hierarchical.** The domain is cut into cells on the world's grid; a grid size node sets the cell
  size for what follows (large cells for the breakwater and cranes, small ones for cargo and dressing). Cells line up with
  the world plugin's regions, so generated content streams with its region.
- **Runtime generation.** Generators with the runtime trigger make cells within a radius per grid size around the
  observers (`GLT::world::observer`) and drop cells that fall out of range. Storm Keeper doesn't need this (a harbour is
  small); open worlds do.
- **GPU later.** Samplers over large areas, noise and heightfield writes are the first nodes worth moving to compute
  shaders; the data layout (columns) is chosen so that a column uploads as a buffer.

### 3.5 What a generator makes, and what is saved

- Every entity a generator makes gets `GLT::procedural::generated { owner, cell, id }`. Like a prefab's parts, it isn't
  saved with its region: loading the world runs the generator again from the saved seed and overrides.
- **Overrides**: a designer moves a crate, deletes a bollard or changes a material on a generated entity; the change is
  kept on the generator, keyed by the entity's stable id, and applied again after every regeneration (the prefab
  override machinery: changed, added and removed components).
- **Bake**: turns a generator's output into ordinary entities and removes the generator (for hand finishing).
- **Decoration** (bollards, rocks, ropes, lamps that nothing touches) is spawned as mesh instances on a few entities,
  not one entity each; the renderer already culls instances on the GPU.
- **Game state is separate**: during a storm the cargo moves, and a save in the middle of a level would store the
  moved bodies as gameplay state, not as overrides.

### 3.6 Landscapes

The terrain plugin turns into data the framework reads and writes:

- `terrain::field` keeps its layered noise, but as the first step of a heightfield, not the whole of it.
- Graphs read the heightfield (height, slope, layer weights at a point, a surface to project onto) and write it
  (stamps, flatten under a footprint, carve along a spline with a falloff, paint layers). Writes happen in the terrain
  stage, so later stages see the final ground.
- Large terrains are tiled on the world's regions (one heightfield per region tile with shared edges) so they stream.
- The terrain's mesh and its height field collider are rebuilt per tile when its heights change, as they are now for
  the whole field.

### 3.7 The editor

- **Graph window** (the editor already has a node editor library: `std::ui::nodes`): nodes with their settings, pins
  coloured by type, subgraphs opened in place, graph parameters in a side panel.
- **Live preview**: changes regenerate the selected generator (cached tasks make it quick); a node can be inspected,
  which shows its output in the Scene (points as dots coloured by an attribute, splines, areas) and as a table.
- **Per-node timing** in the graph (and in the Profiler).
- **On a generator entity**: Generate, Clear, Bake, the parameters with their overrides, the seed with a dice button.
- Later: spline drawing and point painting in the Scene, as tools linked to graphs (the way Unreal's PCG editor mode does it).

## 4. The harbour generator

One graph (`storm_keeper:harbour`, in the game's content) with these parameters: `level` (int), `seed`, and derived
values computed in the graph from the level: harbour radius, berth count, pier count, crate count, moored boats,
breakwater gap width.

| Stage | Subgraph | What it does |
|---|---|---|
| Terrain | shore | A shoreline spline: an arc around the basin, displaced by noise. Land behind it raised above the water, the basin dug to a depth, the sea floor sloping away outside |
| Terrain | flatten | Flattens the land under the quay band and the yard (from the structure footprints) |
| Structures | breakwater | A spline across the basin's mouth with a gap (the entrance). Rocks and tetrapods along it by Poisson disk, sizes by noise, a light at each end |
| Structures | quays | The shore spline offset into the water by the quay depth; a shape grammar cuts it into wall modules, stairs, slipways and corners; bollards every 8 m and fenders every 4 m along the edge |
| Structures | piers | Points along the quay at even gaps (count from the level); each pier is a grammar along its own short spline (deck, piles, end), berths on both sides as points |
| Structures | yard | A grid layout on the land behind the quays: container stacks with aisles every few slots, a warehouse footprint, cranes at the quay edge facing the water |
| Props | moored boats | A boat prefab at a share of the berths (more at higher levels), tied with distance joints to the nearest bollards (break force from the level) |
| Props | cargo | Crates, barrels and pallets on quays and pier decks by weighted table, some stacked (copy points), each a physics body with a mass by type; drop zones as tagged areas on the quays |
| Dressing | dressing | Lamps, ropes, nets, puddles as mesh instances |
| Checks | checks | Every berth and drop zone reachable from the entrance by a boat 4 m wide; no structure overlaps; counts in range. A failure retries the next seed (and reports it in the editor) |

| Level | Radius | Piers | Berths filled | Loose cargo | Storm |
|---|---|---|---|---|---|
| 1 | 80 m | 1 | 2 | 15 | wind only |
| 3 | 120 m | 2 | 5 | 35 | wind, waves |
| 5 | 160 m | 3 | 8 | 60 | wind, waves, gusts |
| 8 | 220 m | 4 | 12 | 100 | everything, at night |

## 5. Roadmap

Engine work (P) and game work (SK) interleave. The game is playable early with a harbour built by plain code, so the
fun is tested before the framework is finished.

| Step | Contents | Done when |
|---|---|---|
| **SK0** Prototype ✅ | A new project with water (storm preset), terrain, a boat with the buoyancy script and simple controls, a handful of crates and one drop zone placed by hand; wind as a force on bodies; a tow rope (distance joint) on a key; a score in the log | Fetching a crate in a rising storm is fun or clearly not, and we know which forces need tuning |
| **P0** Data and runtime | `GLT::procedural` in core: data types (points as columns with attributes, params, splines, areas), the task graph, seeds and stable ids, caching, a graph built in code; tests that check determinism (same output with 1 and 16 workers) | A graph made in code scatters points in an area and the result is identical across runs and thread counts |
| **P1** First nodes and outputs | Samplers (grid, random, Poisson, along spline, inside area), filter, transform, project, difference, self-prune, attribute set / math / noise / weighted pick, copy points; spawn prefab, spawn entity, mesh instances; `generated` ownership; `generate(...)` from code | A test scene generates crates on a quay with no overlaps; regenerating replaces them cleanly |
| **SK1** First generated harbour | The harbour graph built in code from P1 nodes: shore, quays, cargo, drop zones (no piers, no yard yet); level number → size; level start generates it | Each level is a different harbour, bigger as the number goes up |
| **P2** Graph assets and the editor | The `.gproc` asset and its text form, parameters and overrides, subgraphs, the generator component with triggers and stages; the graph window with live preview, node inspection and timing | The harbour graph is edited in the editor, and a slider change shows in the Scene within a frame or two |
| **P3** Layout | Shape grammar along splines, grid layout with rules, splines and areas (offset, boolean, intersect, split), the reachability check with retries | Piers, breakwater and the container yard are generated; every harbour passes the checks |
| **SK2** The storm and the shop | Storm phases (wind, waves by blending water presets, gusts, rain particles), moorings with break forces, toppling stacks, losing cargo, the HUD, results, the shop and the first upgrades, a save file | A run of five levels with upgrades bought in between |
| **P4** Landscapes | Heightfield data with layers, terrain read/write nodes (stamp, flatten, carve, paint), the terrain stage, tiled heightfields on regions, rebuilt meshes and colliders per tile | The harbour's shore and basin are shaped by the graph and the quays sit flat on the ground |
| **P5** Overrides and baking | Overrides on generated entities by stable id (prefab machinery), bake, keeping overrides across regeneration; the Inspector shows what is generated and what is overridden | A hand-moved crate stays where it was put after the graph changes |
| **SK3** Polish | Night levels and the searchlight, spray and wet surfaces, sound (storm wind, rope creak, hits), more upgrades (winch, pump), balancing the level table | A playable vertical slice of eight levels |
| **P6** Large worlds | Partitioned and hierarchical generation on the region grid, runtime generation around observers, cells streamed with their regions | A 4 km island with forests and rocks generates around the camera as it flies |
| **P7** Speed | GPU nodes (samplers, noise, heightfield writes), more SIMD in point nodes, measuring with the Profiler | Scattering 1 million points on a terrain tile takes under 50 ms |
| **P8** Editor tools | Spline drawing and point painting in the Scene, linked to graphs; asset packs carrying graphs (a "harbour kit" pack) | A designer draws a pier's spline and the graph builds it as they draw |

## 6. Progress

**SK0 (2026-12-12), with a first step of SK1.** The project is `game_idea/storm_keeper` (its README says how to play).
The harbour isn't placed by hand: the level script `harbour_level` plans it in plain code from a seed and the level
number (`plan_harbour`: quay, piers on posts, a breakwater with a mouth, a drop zone, crates in the basin and on the
decks, the boat's place, the storm) and makes it when Play starts (`spawn_harbour`). The plan is what a graph's points
will be and spawn_harbour what its spawners will do, so P0 and P1 replace both without changing the game.

- The water and terrain plugins moved into the engine (`plugin/water`, `plugin/terrain`) and export their modules
  (`water::...`, `terrain::...`), so game code makes oceans and fields directly.
- The chase camera is the engine's `camera_boom` with `user_orbit`: the mouse turns it around the boat, the wheel zooms
  between `min_length` and `max_length`, the pitch stays between `min_pitch` and `max_pitch`, and after `return_delay`
  seconds without input it swings back behind the boat (the camera actions of `input::runtime`, `GLT::game::steer_booms`,
  `GLT::render::orbit_boom`; tested in core's `chase_test`).
- The wind is a step hook (`storm_wind`) with the air's drag on the area each body shows the wind, gusting, veering and
  rising per minute. The rope is a distance joint from the stern to the crate's top. The drop zone takes a crate that
  rests in it off the rope; cargo blown out of the harbour is lost; the score, a time bonus and stars go to the log.
- The sky is a background material of the game (`game:storm_sky`), the World's environment points at it.
- Tests: `edaxc test` in `storm_keeper/code` (plan, wind, the level on the script host with a hot reload); core's
  `chase_test`. Seen running in the editor's Play (`GLT_EDITOR_PLAY=<frame>` starts Play for pictures).

**The sea (2026-12-12).** The water plugin's waves break now: two trains of waves travel in groups, and at a group's
top the crest leans, throws a lip over and crashes into white water (`breaking`, `breaker_height` on the ocean; the
level sets them, 1.4 m at level 1 and higher every level). A wave seen from the side is solid water. The boat has a
wake (`water::wake`: the bow wave, the V, the propeller's wash, which the `boat_controller` drives from the throttle)
and spray at the bow and behind the stern. See `plugin/water/README.md`.

Still to learn from playing it: how strong the wind should be against the boat's thrust, how heavy a towed crate feels,
and whether the drop zone's 1.5 s settle is right.

## 7. Decisions

- **Where the game lives**: a new project, `game_idea/storm_keeper`; the water and terrain plugins are in the engine's
  plugins so both games share them.
- **Generated at level start**: every harbour is made when the level starts.
- **Camera and controls**: a third-person chase camera on a camera boom that the player orbits with the mouse.

## 8. Open decisions

- **The expression language** for attribute math: a small one of our own, or Edax expressions compiled at run time
  (edaxc isn't in a shipped game, so likely our own).

# Roadmap: procedural meshes

Meshes made by a recipe instead of by hand, the way Houdini makes them, cut down to what a game needs: fast enough to
run while a level loads (or while the game runs), deterministic, and with outputs a game uses directly (a mesh with its
LODs, a collider, attachment points). A recipe is written in one of two ways that share one engine underneath:

- **an Edax script** (`.gpmesh` + a module in `code/`): plain code, the fastest, anything the language can do;
- **a node graph** (`.gpgraph`): the same operations as nodes, edited visually, no build needed.

A recipe placed in a level can look at where it stands: the terrain under it, what other meshes and bodies are near,
the water, how bright a spot is (section 2.10). A jetty reaches down to the sea floor, a shack sits flat on a slope,
moss grows where it is dark.

Both open in a new editor window, the **Procedural mesh editor**, with a live preview, the parameters, and a table of
the geometry. The first real user is Storm Keeper's boat: a hull, a deck and a cabin made from a few numbers, with the
upgrades the player bought (a bigger engine, a winch, fenders, a cargo deck, a searchlight) as parameters.

Related: `procedural.md` (placing things in a level: points, splines, a harbour) shares the graph runtime with this one;
`mesh_detail.md` (LODs, clusters, building on worker threads) is what the outputs go through.

## 0. How the work is cut

Milestones PM0 to PM9, sizes S (days), M (a week or two), L (more). Each ends with tests that run without a window and,
where it has a face, pictures from the editor. The order puts the Edax path first: it needs no graph runtime and no
graph editor, so the geometry library gets real use (the boat) early, and the graph is built on top of something that
already works.

## 1. What Houdini does, and what we take from it

| Houdini | Here |
|---|---|
| Geometry of points, vertices, primitives and detail, each with any number of attributes (`P`, `N`, `uv`, `Cd`, custom) | The same four levels, attributes as columns (one array per attribute), no per-element objects |
| Groups (named sets of points or primitives) | Groups as bit sets, by name; most operations take a group to work on |
| SOP nodes chained in a network, cooked on demand, each cached | Operations as Edax functions; the graph's nodes are those functions; each node's output cached by the hash of its inputs and settings |
| Display and template flags, the geometry spreadsheet, per-node cook time | The node shown in the preview, a ghost of another, the attribute table, timing per node |
| Parameters promoted to the asset's interface (HDAs) | Parameters declared once, shown in the Inspector and the editor, set per instance and by the game |
| VEX / wrangles for per-point code | Edax: in a script all of it is code; in a graph, a code node runs an Edax function over the points or primitives |
| Very general: arbitrary polygons, NURBS, volumes, VDB, simulation | Not taken: polygons only (triangles and quads, n-gons until triangulated), signed distance fields later (PM9), no simulation |

What changes for games: the result must be a mesh the renderer draws (triangles, tangents, UVs, material slots) and a
collider the physics takes; it is built in milliseconds, not seconds; the same seed and parameters give the same
bytes on every machine; and it can run in a shipped game, where neither the editor nor `edaxc` is.

## 2. The parts

### 2.1 Geometry (`GLT::procmesh::geometry`, core)

- **Points** (positions and their attributes), **vertices** (a corner of a primitive pointing at a point; UVs and
  normals that differ across a seam live here), **primitives** (polygons: a run of vertices; open polylines for curves),
  **detail** (one value for the whole thing: its name, its seed).
- Attributes are typed columns (`f32`, `vec2`, `vec3`, `vec4`, `i32`, `u32`, `string` by index into a table) found by
  name once and then used by handle, so a loop over points is a loop over arrays.
- Primitives as offsets into one vertex array (no per-primitive allocation); n-gons allowed while modelling.
- Topology for edge operations (half-edges) built on demand and thrown away when the geometry changes, not kept up to
  date by every operation.
- Groups: bit sets on points or primitives, by name.
- Standard attributes the outputs understand: `P`, `N`, `uv`, `uv2`, `Cd` (colour), `material` (a slot name),
  `part` (which part of the mesh), `crease`, `socket` (a named point to attach things to), `collision`.

### 2.2 Operations (`GLT::procmesh`, core)

Plain functions on geometry, the same for both ways of writing a recipe. A first set, chosen for boats, buildings and
props rather than for completeness:

| Kind | Operations |
|---|---|
| Make | box, grid, tube, sphere, circle and line curves, a polygon from points, curve from a spline |
| Curves | resample, sweep (a profile along a curve), loft (through a row of curves: a hull from its frames), revolve |
| Change | transform, extrude (per primitive or as a region, with inset), inset, bevel (edges), subdivide (Catmull-Clark, a level or two), mirror, fuse points, reverse, triangulate |
| Cut and join | merge, delete by group, split by group, clip by a plane, boolean union of closed shapes (later, PM9) |
| Copy | copy to points (instances of a piece at points, turned by their normal and up, scaled by an attribute), array along a curve |
| Attributes | set or add an attribute (a value, from position, from noise, a ramp along an axis), normals (by angle, weighted), UVs (box, cylinder, planar, by arc length along a sweep), colour by group |
| Groups | by bounding box, by normal direction, by expression (an Edax lambda), every n-th, by attribute |
| Out | to a mesh part (with material slots), to a convex hull or a set of boxes for collision, sockets from points |

Each operation is checked on its own (counts, bounds, closedness, no degenerate triangles: `std::geometry::check_triangles`)
and timed in a benchmark.

### 2.3 Recipes and parameters

A recipe has **parameters**: numbers with a range, whole numbers, switches, choices (an enum), colours, curves and ramps,
another mesh, another recipe, a seed. They are declared once (in Edax as a struct with the UI attributes the Inspector
already reads: `@std::ui::range`, `@std::ui::tooltip`; in a graph as the graph's inputs) and appear in the editor, in the
Inspector on an entity that uses the recipe, and to game code, which sets them (Storm Keeper sets the boat's from the
upgrades the player bought).

### 2.4 The two kinds of recipe

**Edax script.** Content › New › *Procedural mesh (Edax)* makes two files: the asset `boat.gpmesh` in `content/`
(which generator, the parameters' values, the output settings) and the module `code/src/mesh/boat.ed` with a skeleton:

```
@GLT::procmesh::generator{ .name = "boat" }
struct boat_settings {
    @std::ui::range{ .min = 6.0, .max = 20.0 } f32 length = 9.0;
    bool winch = false;
    ...
}

GLT::procmesh::geometry build(game::boat_settings& s, mut GLT::procmesh::context& ctx);
```

It is built with the rest of the game code (`code/`), so it is reloaded while the editor runs, can use anything of the
game's, and runs at full speed in a shipped game. Its parameters are its settings struct, read by reflection.

**Node graph.** Content › New › *Procedural mesh (graph)* makes `boat.gpgraph`: nodes, their settings, the links, the
graph's parameters and outputs, in a text form (like `.material`: diffable, mergeable). No build: the graph runtime
evaluates it. Every operation of 2.2 is a node; nodes are found by attribute, so an Edax function marked
`@GLT::procmesh::node` in the game code shows up in the graph's add menu too (with its parameters as the node's
settings). That is how a graph gets what it lacks: write the node in Edax.

**Loops in a graph.** A graph has loops, in two forms:

- *For each*: a block of nodes between a begin and an end node runs once per piece (per primitive, per connected part,
  per point, per group, or a count), its results merged at the end; the body's input is the piece and the iteration's
  number, so a body can build on the iteration before (feedback mode: each run gets the last one's result, the way
  Houdini's for-each does it). Pieces that don't depend on each other run on worker threads.
- *While*: a block that runs again as long as a condition node says so (grow a branch until it hits something, subdivide
  until edges are short enough).

A graph is still a DAG between its blocks, so caching works as before: a loop block is one cached step, and inside it
each iteration is cached by its own inputs. To keep a mistake from hanging the editor or the game, every run of a
recipe counts the nodes it executes (inside loops too, Unreal style) and stops with an error at the node and iteration
where it went over: 4,000,000 by default, set per recipe. The time budget of 2.6 stops it as well. An Edax recipe has
its loops as plain code; the context's `ctx.check()` (called in its loops) counts in the same way and
cancels.

### 2.5 Converting between them

- **Graph to Edax: yes (PM7).** Every node is a call of an Edax function, so a graph turns into straight code: one call
  per node in dependency order, the graph's parameters as the settings struct. The result is ordinary code the user then
  edits; it isn't kept in sync.
- **Edax to graph: only in part.** Code with loops, conditions and its own functions has no graph form. What converts
  is code in the shape the other direction writes (calls of node functions in a row); anything else becomes one
  *code node* wrapping the function. Not worth a milestone until it is missed.

### 2.6 Running a recipe

- The graph runtime: a DAG of nodes, each output cached by the hash of its inputs, settings and seed; a change re-runs
  only what depends on it; independent branches run on worker threads (the engine's task system). The same runtime
  serves `procedural.md`'s generators (P0): one evaluator, two sets of data types.
- An Edax recipe runs as one call; the context gives it the seed, a scratch allocator, timing marks (shown like a
  graph's per-node times) and cancellation (a newer change in the editor stops an old run).
- Determinism: one random stream per recipe split by name (`std::math::random::split`), no reliance on hash-map order,
  no time; checked by building the same thing twice on two threads and comparing bytes.
- Limits: a recipe has a time and memory budget; going over is an error with the place it happened, not a hang.

### 2.7 What a recipe gives the engine

- **A mesh**: parts by `part`, material slots by `material`, normals and tangents (generated if missing), UVs,
  vertex colours; then `mesh_optimizer`'s vertex cache order, LODs or clusters (`mesh_detail.md` M10:
  `GLT::render::shared_processor` on a worker), all without a `.gmesh` file unless it is baked.
- **A collider**: convex hulls or boxes made by the recipe's collision output (or one hull of the whole), for
  `GLT::physics::collider`.
- **Sockets**: named points with a frame (the winch's mount, the searchlight's, the tow rope's bollard, the propeller
  for the wake): entities attached to them follow the mesh when it changes.
- **Extra data**: anything else the recipe writes as detail or point attributes, for the game to read (the hull's
  buoyancy sensor rows for `hull_buoyancy`, the beam and the bow for `water::wake`).

### 2.8 On entities, baked or live

- Component `GLT::procmesh::procedural_mesh` ("Procedural mesh" in the Inspector): the recipe, the parameters' overrides,
  and **when** it builds: *in the editor and baked* (a `.gmesh` written next to the asset per set of parameters that is
  used; the game loads it like any mesh), or *when the level loads* / *live* (built in the game on a worker, the old mesh
  shown until the new one is ready).
- A variant cache keyed by the parameters' hash: ten boats with the same upgrades share one mesh.
- What it builds becomes the entity's `GLT::render::mesh`, its collider, and child entities at its sockets.

### 2.9 The editor window

Opened by a double-click on a `.gpmesh` or `.gpgraph`, as tabs, laid out like the Mesh editor (its own dockspace):

- **Graph** (graph recipes; `std::ui::nodes`): nodes coloured by kind, pins by data type, the add menu with search,
  errors on the node that failed, its time on its corner, a display flag (what the preview shows) and a ghost flag (a
  second node drawn faintly over it), subgraphs opened in place.
- **Code** (Edax recipes): the module's text with its errors from the last build (edits go to the file; the editor's
  game-code build picks them up), Open in the system editor.
- **Preview**: the result lit, wireframe, normals, UV checker, an attribute as colours, groups, sockets as gizmos, the
  collider; the LOD it would draw at a distance; triangle and vertex counts against a budget.
- **Parameters**: the recipe's parameters, with Randomize for the seed and presets (named sets of values: "starter
  boat", "fully upgraded").
- **Spreadsheet**: the geometry as tables (points, vertices, primitives, detail) with every attribute, for the node
  shown or a picked one.
- **Output**: what will be written (parts, materials, LODs, collider, sockets) and Bake.
- Undo and redo for the graph and the parameters; Save writes the asset.

### 2.10 Looking at the world

A recipe that is only a function of its parameters can't fit its place. One placed in a level (on an entity with the
`procedural_mesh` component, or run by a level generator of `procedural.md`) gets a **world view** in its context: a
set of queries about the world around it, in world space.

| Query | Answers | Comes from |
|---|---|---|
| Terrain | height, normal, slope, and the terrain's own attributes (material layer, wetness) at a point or over a grid | a terrain provider: the terrain plugin registers one (`terrain::field`'s `height_at` today, the landscapes of `procedural.md` P4 later) |
| Water | the level and the surface (waves left out or in), depth to the floor | `GLT::render::water_height`, the water volumes |
| Rays and shapes | the first hit along a ray (what, where, its normal), everything a sphere or a box overlaps | the physics (`cast_ray`, `cast_ray_all`, `overlap_sphere`), so anything with a collider counts |
| Nearby things | entities within a radius with a given component or tag (another procedural mesh, a mesh, a light, a socket), their bounds and transforms | the world's entities, through a spatial index kept for it |
| Meshes near | the distance from a point to the nearest surface of the meshes within a radius, and which | the meshes' bounds first, their triangles for the close ones (built once per mesh and cached) |
| Light | how bright a spot is: the sun's light reaching it (a shadow ray), the sky it sees (rays over the hemisphere), the nearest lights' share by distance and range; one number and a colour | the environment and the lights, with rays through the physics; on the CPU, so it works without a window and gives the same answer every run |
| Area data | the level's own painted or generated data at a point (a density map, a "no building here" mask) | `procedural.md`'s areas and attributes |

How it fits with the rest:

- **Reading, never writing.** The view is a snapshot taken before the recipe runs (the terrain's heights, a copy of the
  physics broad phase, the lights), so a recipe on a worker thread reads it while the game goes on.
- **Rebuilds follow what was read.** Every query records the region it looked at (a box per query kind). When something
  changes inside a recorded region (the terrain is edited, a body moves there, a light is turned on), the recipe is
  marked stale; in the editor it rebuilds, in a baked level it says it needs baking again. A recipe that read nothing
  never goes stale from the world.
- **Recipes reading each other.** This is about one recipe's world queries seeing another recipe's result, not about loops
  inside a recipe (those are in 2.4). A recipe doesn't see what it made itself. Two recipes that look at each other's
  results run in an order (the lower `build_order` first, then by the entity's id) and the second sees the first. When
  they really depend on each other in a circle (A's fence avoids B's hut, B's hut avoids A's fence), the default is to
  run them in that order once and say so; a level can instead let them **settle**: run the circle again, each seeing
  the others' last results, until nothing changes or a pass limit (8 by default) is reached, then report which ones
  didn't settle. That keeps every build finite and the same on every machine, which a free loop between recipes can't
  promise.
- **The same answer every time.** Queries read the snapshot only, not the frame being drawn: the light is computed, not
  read back from the GPU (an estimate from the renderer's probes or a light map would come later as a second, coarser
  source, marked as such). With the same world and the same parameters a recipe gives the same bytes.
- **Cost.** Queries are batched (a grid of terrain heights in one call, many rays at once on workers) and counted in the
  recipe's time; the editor's timing shows how much of a build went into looking around.
- **Baked or live.** Baked, the world is the level's in the editor when it was baked. Live (built when a level loads or
  while it runs), it is the world then: a fence built live follows a terrain the game changed.
- **In the editor.** The preview shows the recipe in its place with the rest of the level faded, and can draw what it
  asked (rays, the terrain grid it read, the light samples); without a place (opened from Content), the world view is
  empty or a test scene picked in the editor (a slope, a shore, a dark corner), so every recipe can be tried alone.

In Edax: `ctx.world.terrain_height(x, z)`, `ctx.world.cast_ray(...)`, `ctx.world.near(p, radius, filter)`,
`ctx.world.light_at(p)` and their batched forms; in a graph, nodes of the same names that turn points into attributes
(each point gets `terrain_height`, `light`, `nearest_distance`), which the next nodes use to place, cut or colour.

## 3. Dependencies

| Need | Where | Status |
|---|---|---|
| Node editor UI | `std::ui::nodes` | there |
| New asset templates in Content | `GLT::asset::asset_template` | there; two templates added |
| Game code build and hot reload | editor `app/game_code` | there; generators are found like scripts |
| Reflection for settings structs | Edax `std::meta`, the Inspector | there |
| Worker threads, a task graph | `std::thread`, engine tasks | there; a DAG scheduler is new (shared with `procedural.md` P0) |
| LODs, clusters on a worker | `mesh_optimizer`, `shared_processor` | there |
| Meshes without a file | `GLT::render::mesh` from a geometry | to check: may need a path for a mesh made in memory to reach the renderer by handle |
| Convex hulls | `std::geometry` or the physics plugin (Jolt has one) | to add |
| Attached entities following sockets | the transform's local place | there; socket lookup is new |
| Terrain heights on the CPU | `terrain::field`'s `height_at` | there; a provider interface in core so recipes don't depend on the terrain plugin is new |
| Rays and overlaps | `GLT::physics` simulation (`cast_ray`, `cast_ray_all`, `overlap_sphere`) | there; a box overlap and a read-only snapshot for workers are new |
| Water surface | `GLT::render::water_height` | there |
| A spatial index of entities | core | new |
| Light at a point | environment, lights, rays | new (CPU estimate); probes or light maps later |

## 4. Milestones

### PM0: Geometry and the first operations (M)

`GLT::procmesh::geometry` with attributes, groups and on-demand half-edges; make (box, grid, tube, circle, line), transform,
merge, extrude, inset, mirror, fuse, triangulate, normals, box and planar UVs; to a mesh part. Tests for each; a benchmark
(a 50,000-triangle result under 10 ms on one core is the bar).

### PM1: Edax recipes and the asset (M)

`.gpmesh` asset (text), the `@GLT::procmesh::generator` attribute and its registry (filled when the game code loads,
emptied when it unloads, like scripts), the context (seed, scratch memory, timing marks, cancel). Content › New ›
*Procedural mesh (Edax)* writes the asset and the module skeleton. Test: a generator in a test plugin builds, its
parameters are read by reflection, rebuilding gives the same bytes.

### PM2: The editor window, first face (M)

The Procedural mesh editor with Code, Preview, Parameters and Spreadsheet for Edax recipes: a parameter change rebuilds
(on a worker, cancelled by the next change), a code change rebuilds after the game-code build. Pictures from the editor.

### PM3: Into the game (M)

The `procedural_mesh` component, a mesh made in memory drawn by the renderers, collider output (convex hull, boxes),
sockets with attached entities, LODs through `mesh_optimizer`, Bake to `.gmesh`, the variant cache. Test: an entity
with a recipe gets its mesh, collider and attached children; baked and live give the same mesh.

### PM3b: Looking at the world (M)

The world view of 2.10: the terrain provider (the terrain plugin's field first), water, rays and overlaps through a
physics snapshot, nearby entities through a spatial index, distance to nearby meshes, the light estimate; the regions
each query read and stale marking when something changes there; build order between recipes; the editor's test scenes
and the query overlay. Test recipes: a jetty whose posts reach the sea floor, a hut that levels its foundation on a
slope, a fence that stops at a rock (a collider in the way), a crate whose colour follows how lit it is. Checks: the
same world gives the same bytes; editing the terrain under the jetty marks it stale and the rebuild follows; editing
the terrain elsewhere doesn't. It comes right after PM3 because it needs recipes on entities, and before the boat so
the terrain work can try it early.

### PM4: Curves and the boat's operations (M)

Curves (line, circle, from a spline, resample), sweep, loft, revolve, bevel, subdivide, copy to points, array along a
curve, attribute ramps and noise, groups by box, normal and expression, cylinder and arc-length UVs.

### PM5: Storm Keeper's boat (M)

`code/src/mesh/boat.ed`: the hull lofted through frames from length, beam, depth and sheer; deck, cabin, rails,
bollards; upgrades as settings (engine size, winch, fenders, cargo deck, searchlight, hull colour); sockets for the
camera boom, the tow rope, the propeller and the searchlight; the collider; the buoyancy sensor rows and the wake's
bow and beam as extra data, which `spawn_harbour` hands to `hull_buoyancy` and `water::wake`. The harbour's box boat
goes. A picture per upgrade set.

### PM6: The graph (L)

`.gpgraph` text format, the graph runtime (DAG, cache by hash, worker threads, per-node timing, errors per node;
shared with `procedural.md` P0), every PM0/PM4 operation as a node, `@GLT::procmesh::node` for game-code nodes, a code
node over points or primitives. The editor's Graph panel on `std::ui::nodes` with display and ghost flags, the add menu,
subgraphs, undo. Content › New › *Procedural mesh (graph)*. Test: the same recipe as a graph and as Edax gives the same
geometry.

Loops: for-each blocks (per primitive, part, point, group, count; with feedback) and while blocks, the node count
limit (4,000,000 by default, per recipe) and where it stopped.

### PM7: Graph to Edax (S-M)

Convert a graph into an Edax module and a `.gpmesh` pointing at it, readable code with the nodes' names as variable
names. Test: the converted recipe gives the same bytes as the graph.

### PM8: Live in the game (M)

Building when a level loads and while the game runs, on workers, within a time budget per frame; the old mesh until the
new one is there; the shipped game without the editor (Edax recipes are in the game plugin; graphs need the runtime
in core, which is why it lives there). Storm Keeper's shop rebuilds the boat when an upgrade is bought.

### PM9: Further (each optional)

Booleans of closed meshes, signed distance fields and their meshing (for rocks and cliffs, with `procedural.md` P4),
automatic UV unwrapping, remeshing, decals of geometry, GPU operations for the heavy per-point work, Edax to graph for
straight-line code.

## 5. Decisions taken in this plan (to confirm)

- **Edax recipes live in `code/`** with the rest of the game code (a `.gpmesh` in `content/` points at them), not as
  `.ed` files in `content/`: they then need no second build, reload with the game code and ship in the game plugin.
- **One graph runtime** for procedural meshes and for `procedural.md`'s level generators.
- **Polygons only**, no NURBS, volumes or simulation; signed distance fields later.
- **Baked by default** in the editor, live when the entity asks for it (the boat: live, from the upgrades).
- **Graph to Edax only**; the other way when it is missed.
- **World queries read a snapshot** and record what they read; the light is a CPU estimate, the same every run.
- **Loops inside a recipe are allowed** (for-each and while blocks), stopped by a count of executed nodes; recipes that
  depend on each other in a circle run once in order, or settle over a limited number of passes.

## Progress

### PM0 and PM1 (done, 2026-12-13)

- `core/src/procmesh/` (`core/src/procmesh/README.md` says how to write a recipe): `geometry` (points, vertices,
  primitives, detail; attributes as columns, numbers 1 to 4 wide, integers, texts; groups as bit sets; half-edges by
  `edges_of`; one rebuild step, `rebuild_primitives`, that every change of primitives goes through so attributes and
  groups follow), `ops` (box, grid, tube, circle, line, transform with normals and mirrored winding, merge, extrude as a
  region or separate with inset, inset, reverse, mirror with a weld, fuse, triangulate by ear clipping, delete, normals
  by cusp angle, box and planar UVs, materials, groups by box and by normal), `output` (`to_mesh`: a mesh asset with a
  part per material, deduplicated vertices, tangents), `recipe` (`@GLT::procmesh::generator` and `@parameter`,
  `generator_registry` in `GLT::game::services.generators`, forgotten when the game code unloads, the context with
  seed, named random streams, step and time limits, cancel, fail and timing marks; `.gpmesh` text assets:
  `parse_recipe`, `write_recipe`, `values_of`, `run`).
- Content › New › *Procedural mesh (Edax)* writes the asset and `code/src/mesh/<name>.edh/.ed` with a generator to
  start from. The editor's game-code skeleton and Storm Keeper's plugin register generators.
- Tested by `procmesh_test` (core) and once end to end in a copy of Storm Keeper: an asset made by the template, its
  module built with the game code, registered, run, turned into a mesh.
- Speed: 60,000 triangles (a 100 by 100 grid, half of it extruded and inset, normals, uv, triangulated) in about 14 ms
  in a release build on the cloud machine, a little over the 10 ms for 50,000 aimed at.
- Not as planned: operations don't take the context (a recipe counts its own loops with `ctx.check`; the graph will
  count nodes); `inset` with `extrude` works on separate faces only, not on a region; `.gpmesh` is read as text by
  whoever needs it, not yet an asset kind of the registry (PM3, when entities use it).

### PM2 (done, 2026-12-13)

- The Procedural mesh editor (`plugin/editor/src/panel/procmesh`): a window per open `.gpmesh` (Content's double-click),
  its own dockspace with Parameters (left), View above Spreadsheet (middle) and Code (right).
- Parameters: the seed with another-seed, a field per parameter by kind with its range and tooltip, the ones set marked;
  a change goes into the recipe and builds on a worker. One build at a time per recipe: one that runs past 0.25 s is
  cancelled by the next change, a quicker one finishes, so dragging a slider keeps showing results. Save, Defaults,
  Close; the timing marks of the last build and why one failed (the last good result stays shown).
- View: a preview session like the Mesh view's, the result drawn from the mesh `to_mesh` made on the worker, with the
  edges as lines (lifted off the surface along the points' normals), ground, bounds, orbit, the renderer's views.
- Spreadsheet: points, vertices, primitives, detail; every attribute component and the groups; only visible rows drawn.
- Code: the module's header or body, read again when the file changes, with the problems of the last game-code build
  (parsed from edaxc's output) listed and tinted on their lines; Build game code; Open (xdg-open or `GLT_CODE_EDITOR`).
- A rebuilt game plugin changes the registry's generation and the recipe builds again. New in core:
  `generator_registry::begin_build` / `end_build` and `context.watch`, so unloading game code stops and waits for the
  builds running its generators (`procmesh_test` checks it with a recipe that never ends on another thread).
- Pictures: the editor on a small project (`tower` recipe: stacked floors and a spire), the primitives sheet with groups,
  a game code build error shown on its line, and a recipe stopped at the step limit.
- Not yet: wireframe-only, normals and attribute views in the preview (the renderer's views cover some), presets,
  undo for parameter changes, more than one material in the preview (the geometry draws with one), horizontal
  scrolling in the Spreadsheet and the Code panel, editing the code in the editor.

### PM3 (done, 2026-12-13)

- `core/src/procmesh/component`: `procedural_mesh` (recipe, when: baked / on load / live, overrides, seed, levels,
  collision: none / box / convex hull / mesh), `mesh_socket` (a child hanging at a socket), `update_procedural_meshes`
  in every session's pass, the variant cache in `GLT::game::services.mesh_variants`.
- The mesh made in memory: a resident asset `procmesh:<key>` provided to the registry, so the renderers draw it like
  any mesh (parts and slots included) and a rebuild reaches every entity through `reloaded`. Built on worker threads
  with the registry's build watch (unloading the game code stops them first).
- Variant cache: the key hashes the generator, the seed, the merged values and `levels`; equal keys share one mesh and
  one build. Rebuilt when the game code is reloaded or the recipe file changes on disk (looked at every second), so a
  Save in the editor reaches the entities.
- Colliders: box around the mesh, convex hull and triangle mesh through `GLT::physics::collider` (the physics plugin
  already builds hulls and meshes from the entity's geometry).
- Sockets: `add_socket` / `sockets_of` in `output` (unused points with a `socket` name and two axes); children with
  `mesh_socket` get their transform's local place set to the frame and move with the mesh.
- LODs through the services' mesh processor (`levels`, built on the worker after the recipe).
- Bake: `write_baked` and `bake_variants`, *Bake* in the Procedural mesh editor (the recipe's own mesh and every variant
  in use, refused while the recipe has unsaved changes); baked entities load `<recipe>_<key>.gmesh` and its `.sockets`
  file and build nothing. A world saved with a procedural mesh names its resident mesh; it is made again when the
  recipe has built (no warning meanwhile).
- Test (`procmesh_test`): posts with a socket on three entities (two share a variant: two builds for three entities),
  their box colliders, a lamp at the socket, a live change that rebuilds and moves the lamp, baking every variant, a
  baked entity that builds nothing, takes its sockets from the file and shows the same mesh, byte for byte, as the live
  build. In the editor: a small world with three towers (live, baked without a file yet, live with more floors) and a
  flag at the tallest one's socket, in the edited world and in Play, and again after the world was saved and opened.
- Not as planned: colliders are one shape for the whole mesh (no collision output of the recipe, no boxes per part
  yet); *on load* and *live* differ only while the game runs; baked files aren't marked stale when the code changes;
  the extra data of 2.7 (detail attributes for the game) waits for the boat (PM5).

### PM3b (done, 2026-12-13)

- `core/src/procmesh/world`: the snapshot (`take_snapshot`: height fields, colliders, things, lights, water, ambient;
  without the entity and its children) and `world_access` as `ctx.world` for generators with `.looks_around = true`:
  terrain height, normal and batched heights; water level and surface; rays against colliders (box, sphere, capsule,
  cylinder, hull and mesh triangles) and height fields; things near by kind; the nearest mesh surface; the light (sun
  shadow rays, a 16-ray sky, point and spot lights with shadow rays). Queries in the entity's space; each records the
  world box it read; traces for the editor.
- The system: world-reading variants are the entity's own (key: recipe key, session, entity, place, world epoch; one
  resident path per entity, replaced in place); their builds run one at a time per session in `build_order`, each with a
  snapshot that includes the earlier results. Change tracking per world (`world_watch`): boxes of meshes, colliders,
  lights and height fields that changed, came or went, a height field by the samples that changed. An overlap with
  what an entity read builds it again; content hashes stop rebuilds that change nothing; rebuilds caused only by other
  procedural meshes give up after 8 in a row (settling); baked entities ask to be baked again.
- Test scenes (`test_scene`): slope, shore, dark corner; `scene_lines` draws them. In the Procedural mesh editor: a
  *Test world* choice for recipes that look around, the world as lines in the View and a *Queries* switch for what the
  recipe asked (terrain ticks, rays, near, light samples), the count of queries under the timing.
- Tests (`procmesh_test`): each query on a small world (slope, rock, sun); a jetty whose posts reach the ground, a hut
  that levels its foundation, a fence that stops at the rock, a crate lit in the sun, darker under a roof and in the dark
  corner; the same world gives the same bytes; on an entity: a quiet world builds nothing, the ground edited far away
  builds nothing, the ground edited under the posts builds it again once. In the editor: huts and fences on terrain
  plugin ground (the fences built after the huts, stopping at what is in their way), and the recipes in the test worlds.
- Not as planned: no spatial index yet (near and the rays look at every thing of the snapshot); area data waits for
  `procedural.md`; the editor's preview shows a test world, not the recipe in its place in the level; a snapshot reads
  meshes' bounds from their vertices (fine for a few hundred meshes). Found on the way: forward_plus draws a long line
  that passes behind the camera as a large triangle, so `scene_lines` keeps segments short (a renderer fix to do).

### PM4 (done, 2026-12-13)

- `core/src/procmesh/curves`: the `curve` type (points, closed), makers (`polyline`, `circle_curve`, `arc`,
  `rectangle` with cut corners, `spline` through points by Catmull-Rom), `resample` by count and by length, lengths and
  points along, `transformed`, `frames_along` (parallel transport; a closed path shares its mismatch out), `curve_of` a
  primitive and `curve_geometry`; shapes: `polygon`, `sweep` (caps, taper, twist, arc-length v), `loft` (sections
  resampled to the same count, caps, loop), `revolve` (points on the axis shared, part turns with caps), `sphere`.
  Closed results are turned to face out.
- `core/src/procmesh/edits`: `bevel` (every chosen polygon shrinks in its plane, strips across the edges, corner
  polygons around the points: a chamfer of closed shapes), `subdivide` (Catmull-Clark with border rules, primitive
  attributes and groups kept, vertex and point attributes blended), `copy_to_points` (N, up, pscale; "copy" on the
  primitives), `array_along`, `ramp` and `ramp_color`, `noise_attribute` and `displace_by_noise` (std::math::noise fbm),
  `color_group`, `group_by` (an Edax lambda), `group_every`, `group_by_attribute`, `uv_cylinder` (seam kept whole).
- `ops`: `face`, `primitives_in`, `points_in` and `inset_corner` are public for the other modules.
- Test (`procmesh_test`): splines through their points, even resampling, square frames on a closed path; a capped rod
  and a ring by sweep with their exact volumes, a taper; a hull lofted through three frames; a washer, a sphere and half
  a washer by revolve; a chamfered cube (26 polygons, 24 points, closed); subdivided cubes (24 and 96 quads, smaller each
  time), an open grid keeping its border, uv blended; copies at grid points (one twice the size), posts along a line;
  ramp ends, the same noise for the same seed, displacement, colour; groups by lambda, every third, by attribute;
  cylinder uv without seams across quads. Speed: a 32,706-quad sweep in about 16 ms, the speed test as before.
- Picture: a showcase recipe (a lofted and subdivided hull, a rail swept along a spline with posts along it, a revolved
  buoy, a rope ring, a chamfered crate, crates copied to grid points) in the Procedural mesh editor.
- Not as planned: bevel chamfers whole polygons' borders (no angle threshold, no rounded segments); clip by plane and
  split by group wait for a recipe that needs them; colour attributes (`Cd`) aren't drawn on the mesh yet.

### PM5 (done, 2026-12-13)

- Storm Keeper's `code/src/mesh/boat.ed`: `boat_design` (`@GLT::procmesh::generator{ .name = "boat" }`, the recipe
  `content/boat/boat.gpmesh`): length, beam, depth and sheer shape 18 frames (keel rising to the bow, a flared bow, a
  round bilge, sheer up to the bow) lofted as the hull; a cambered deck, the transom, rails swept along the deck edges, a
  cabin with inset windows and a bevelled roof. Upgrades: `engine` 0 to 2 (the outboard's size and thrust 9,000 /
  11,000 / 14,500 N), `winch` (in place of the bollard), `fenders` (three a side), `cargo_deck` (a raised platform with a
  rim), `searchlight` (on the cabin roof), `hull_color` (red, blue, green, white, black).
- Sockets: camera, propeller, tow, bow, searchlight. Detail attributes: beam, bow, propeller.
- `boat_design.layout()`: the buoyancy sensor row (4, 5 over 6.5 m) with each sensor's area and depth, the wake's bow
  and beam, the propeller, tow and searchlight points, the camera pivot, the collider box, mass and centre of mass, the
  thrust. `spawn_harbour` builds the boat as a live `procedural_mesh` with the upgrades as overrides and hands the
  layout to `boat_controller`, `hull_buoyancy`, `tow_rope`, `water::wake`, the sprays and the camera boom; a spot light
  hangs on the searchlight socket. The box boat (hull, cabin and bollard parts) is gone. The upgrades are fields of
  `harbour_level`.
- The boat's materials are instances of `engine:standard` the game plugin adds when it starts
  (`storm_keeper:boat_hull_red` ...). Engine: a `material` text naming a material fills the entity's
  `GLT::render::material` slot (`names_material`), on built and baked meshes; the editor's View draws it the same way.
- Tests: `procmesh_test` checks a slot named like a material on an entity; `harbour_test` builds the boat as the asset
  says and with every upgrade (size, slots naming the game's materials, 4 then 5 sockets, the overrides read back) and
  checks the layout (sensors under the waterline inside the hull, the propeller under water at the stern, more thrust).
  831 primitives as the asset says, 1,263 with every upgrade, built in about 4 to 7 ms.
- Pictures: four upgrade sets in the Procedural mesh editor.

### PM6 (done, 2026-12-13)

- `core/src/graph` (the runtime shared with `procedural.md` P0): `expression` (settings as plain values or expressions:
  `$parameters`, `$iteration`, `$count`, `$piece`, `@detail` of the first input, vectors part by part, comparisons,
  `if`, `min`, `max`, `clamp`, `lerp`, trigonometry in degrees, texts joined), `runtime` (waves of independent nodes,
  keys, `result_cache<V>`, the node `budget`, `node_report`).
- `procmesh::recipe`: nodes as node tables (`@GLT::procmesh::node` structs: `@GLT::procmesh::input` fields are inputs, a
  darray of geometries takes any number; `@GLT::procmesh::code` structs are code nodes run per point or primitive in a
  group); the registry keeps them, `register_all` finds them, unloading the game code drops them; `recipe_program`
  lets a generator table build through a graph.
- `procmesh::nodes`: every PM0/PM4 operation as a node (52 with the flow nodes), curves as open polylines.
- `procmesh::graph`: the `.gpgraph` format (written back the same), `evaluate_graph` (only what the target needs,
  waves on worker threads, results cached by key between runs, per-node time, runs and problems), subgraphs, `for_each`
  (primitives, parts, points, groups, count; feedback; pieces on workers, each cached by its content), `while` (a detail
  attribute decides, a limit), the node limit (4,000,000 by default, per graph) with the node and iteration it stopped
  at, a target inside a container (a loop's first iteration), `graph_table` and the Content template *Procedural mesh
  (graph)*. Entities take a `.gpgraph` like a `.gpmesh`; the variant cache runs graphs on threads of its own.
- Editor: the Graph panel (nodes coloured by group, time or problem on each, the add menu with search, links, delete,
  duplicate, Display and Ghost flags, subgraphs and loops opened in place with a path back, undo and redo) and the
  graph's parameters and node settings in Parameters (expressions, a setting made a parameter); `GLT_EDITOR_PROCMESH_PICK`.
- Decided on the way: a loop's body is the inside of its node, opened like a subgraph, instead of a begin and an end
  node on one canvas (the same runs, no pair to keep matched); game nodes are structs like generators (their fields are
  the settings) rather than functions; the code node runs game code (`@GLT::procmesh::code`), since a shipped game has
  no compiler for code typed into a graph.
- Tests (`procmesh_graph_test`): expressions, waves, cache, budget; a graph that makes exactly what the same Edax recipe
  makes (also with a parameter set); for_each like the code, the same on one thread and on four; feedback; while;
  the limit; a subgraph, a target inside it, a code node and a game node; a second run runs nothing, a changed setting
  runs only what follows; a problem at its node; a graph on entities with an override. A loop over 1024 quads (3075 node
  runs): about 60 ms on one thread, 40 on two cores (debug build).
- Pictures: a city-blocks graph (a grid's lots raised in a for_each loop) in the editor, at the top and inside the loop.

### PM7 (done, 2026-12-13)

- `procmesh::convert`: `graph_to_edax` writes a graph as a generator (its parameters as fields: numbers f64, whole
  numbers i64, switches, vectors, texts, with their ranges and tooltips) whose build has one statement per node in the
  graph's order, named after the nodes (`run_node(<node struct>{ inputs, settings }, mut ctx)`, `run_code` for code
  nodes, the last read of a result moves it); expressions as f64 arithmetic turned into each setting's type as the
  runtime does it; subgraphs as blocks, for_each and while as loops; only what the result needs. Header, body, the
  struct with its build inline, and the `.gpmesh`; `write_edax_recipe` puts them in the project (never over a file).
- Runtime helpers the code calls: `run_node`, `run_code` (recipe), `loop_pieces`, `loop_piece_names`, `graph_div`,
  `graph_mod`, `detail_number`, `detail_truth`, `text_join` (graph); node tables know their struct's type and their
  settings' types. A graph's parameter defaults are read as their kinds (as an entity's values are), so a graph and its
  code start from the same numbers.
- Editor: *To Edax* in the Graph panel writes the files (the modules of game nodes found and imported) and opens the new
  recipe; `GLT_EDITOR_PROCMESH_CONVERT`.
- Test (`procmesh_convert_test`): a castle graph with every kind of node, parameter and expression; the converter's text
  is the code compiled into the test (golden, printed for pasting when it changes), and it makes the graph's geometry
  to the byte with its defaults and with every parameter set (183 and 308 primitives). In a game project the converted
  city-blocks graph builds with the game code and shows the same mesh.

### PM8 (done, 2026-12-13)

- Builds run on the variant cache's worker threads (a pool shared with the graphs' nodes) instead of a thread each,
  at most as many at once as there are workers (`max_running`); the others start in a later pass.
- A budget per pass on the session's thread (`pass_budget`, 2 ms): taking finished builds and showing them on entities
  stops when it is spent (one of each always happens) and goes on next pass; `deferred` counts what waited.
- The old mesh until the new one is there; *live* builds again while the game runs, *on load* keeps its mesh;
  `waiting_meshes` and `pending_builds` for a loading screen; running builds end before the plugins shut down. The same
  pass runs in every session of a game without the editor (Edax recipes are in the game plugin, graphs need only core).
- Storm Keeper: `shop.edh/.ed`, the `boat_shop` script (the level adds it next to `harbour_level`): the score earns money,
  the number keys buy the next engine, the winch, fenders, the cargo deck, the searchlight, another colour
  (`shop_actions`). A bought upgrade is written to `harbour_level` (the next level starts with it) and put on the boat at
  once (`refit_boat`): the procedural mesh's overrides (built again in the background), the collider and mass (the
  physics rebuilds the body keeping its speed), the wake, `boat_controller`'s thrust, `hull_buoyancy`'s sensors,
  `tow_rope`'s stern, the camera pivot, the searchlight hung or taken down.
- Tests: `procmesh_graph_test` (twelve variants, two at a time, one shown per pass, each built once; live and on load
  while the game runs); `harbour_test` (the score is money, an engine and a searchlight bought: paid, written to the
  level, the boat's overrides, thrust and searchlight follow; a purchase without the money changes nothing). Not tried:
  the shop in real play (Storm Keeper runs at about a frame a minute in the cloud).

### PM9, part one: booleans and distance fields (done, 2026-12-13)

- `procmesh::solid`: `boolean` (union, difference, intersection of closed meshes; BSP trees following csg.js by Evan
  Wallace, MIT, written anew: the license in `core/src/procmesh/licenses/`, a Credits table in the main README).
  Positions, uv, materials and colours are kept; faces only passed by come out whole (a rock with a shaft: 19460
  primitives instead of 90992 with every BSP piece kept); the trees are built and walked with work lists, not recursion
  (a convex shape makes a chain thousands deep). `volume_of`.
- `procmesh::sdf`: distance fields as small postfix programs (sphere, rounded box, capsule, torus, cylinder; smooth
  union, difference, intersection; move, turn, scale; fbm noise) and `mesh_sdf` (surface nets: closed quads, normals
  from the field's gradient). A sphere at 5 cm cells meshes in about 20 ms.
- Graph nodes in a new *Solids* group: `boolean`, the six field makers, `sdf_combine`, `sdf_transform`, `sdf_noise`,
  `sdf_mesh`. A field flows between nodes as the detail text `sdf`.
- Test: `procmesh_solid_test`. Pictures: a noisy rock (a smooth union of a dome and a spur, cut flat, a shaft drilled
  through) and a block with windows both ways and a dish in the top.
- Still open in PM9: UV unwrapping, remeshing, decals of geometry, GPU operations, Edax to graph.

### Graph editor review (done, 2026-12-13)

- Values in graphs: nodes say what they give (`gives`: geometry, curve, points, field, number, integer, truth, vector,
  text). A value node's result holds its value in the detail attribute `value`; `link a -> b.setting;` gives it to a
  setting in place of what is written. New groups: Values (`number`, `integer`, `vector`, `split`, `math`,
  `vector_math`, `vector_measure`, `compare`, `choose`, `random`, `random_vector`) and Points (`random_points`,
  `scatter`, `points_on_curve`, `jitter`, `curve_through`). *To Edax* converts linked settings (`value_part`,
  `value_text`) and gives its locals free names.
- The Graph panel: each setting a pin, pins and links coloured by type (`GLT::graph::type_color`), typed links (values
  into settings, geometry into inputs); the add menu a fixed size with a folding section per group, groups from the
  registry (plugins' nodes show up, a node may have its own `color`), a search across all groups.
- *Settings › Graphs* (`core/src/graph/look`): subway links by default (or curves, straight), corners, link width,
  snapping (a shadow while dragging), the grid in levels of 5 with origin lines (green across, blue down), theme,
  minimap, setting pins. std::ui::nodes got `snap`, `grid_kind::levels` and `origin_lines`; std::ui::immediate got
  `submenu` and `menu_item_marked`.
- Content: one *New asset ›* submenu (a search, the kinds by category with a bar of their colour: templates carry
  `category` and `color`) in the New button and in a folder's right-click menu; the keys work after a click on a cell
  (the arrows, Enter into a folder, Backspace up with the folder left selected).

### Graph editor review two (done, 2026-12-13)

- Window: the panels' tabs say *Graph*, *View*, *Parameters*, *Spreadsheet* (`dock::set_title`); the default layout
  puts the View, Parameters and Spreadsheet in the left quarter and the graph in the rest.
- Add menu: wider, compact rows, names with spaces and their help in a second column (`menu_item_columns`), opened
  right of the cursor. A link dropped on the canvas opens it filtered to the nodes that fit, and the one picked is
  linked. Links connect over a pin's label too (`pin_place.reach`).
- Canvas: pins drawn with their node (a node on top hides those under it); a node cut off by the view keeps its
  buttons in place (`region_within`).
- Parameters: aligned columns (`form_columns`) and a row that adds a parameter (name, kind, Add).
- Everywhere: the wheel passes to the outer area when an inner one can't move (settings and inspector scroll all the
  way); a comma is a decimal point in number fields and graph settings; *Settings › Appearance › Text cursor* (blink,
  fade, steady: `std::ui::caret_style`).
- Solids: `boolean` seals its result (welded corners, no T-junctions, cut faces joined), so a bevel after two boxes and
  a boolean no longer opens a hole.

### Assets in assets: include, ramp_curve (done, 2026-12-13)

- `include` (Flow): another `.gpgraph` or `.gpmesh` as a node, its parameters as the node's settings (values and
  expressions, linkable), geometry linked in going to the included graph's `input` nodes. Read with `program_in` /
  `graph_table_in` from the content folder; keyed by the file's text; open graphs and entities rebuild when an included
  asset changes. Not converted by *To Edax*.
- `ramp_curve` (Attributes): an attribute shaped by a profile curve along a direction. `copy_to_points` also sizes by
  `scale_x`, `scale_y`, `scale_z`.
- Booleans cut concave flat faces into triangles before cutting (a loft's caps left stray slivers); text settings
  read without quotes; new loops and subgraphs start with an input linked to an output.
- The tutorial "Building a ship from curves in the graph editor" builds a hull, ribs, decks and included stairs with
  these (`ship.gpgraph`, `stairs.gpgraph`).

### Graphs compiled in the game (done, 2026-12-20)

- The game build writes every graph that converts as a generator of the game code (`write_graph_meshes`,
  `code/src/graph/mesh/`), marked with the graph's path and `graph_key`; the world builds a graph from that code
  while the graph is unchanged (`generator_registry::find_graph`), and interprets it otherwise. The proc-mesh window
  always interprets. See *Compiled graphs* in `visual_scripting.md`.
- The converter: a line written more than once (a branch both of whose arms go on into the same nodes) counts its
  reads again each time it is written (it moved a result on every read of the second copy); the key is the graph's as
  its file holds it, with its reroutes; the code imports the modules of the engine's enums a setting names
  (`boolean_op`, `piece_kind`); a read of a name map no longer frees the map's text (`read_of`, now that the compiler
  catches such copies).

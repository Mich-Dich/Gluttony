# Gluttony changes (2026-12-22)

Written straight into `~/workspace/Gluttony`. Needs the Edax changes of the same day: build and install edaxc first, then
the engine, the launcher and every project's game code. Nothing was committed.

- **Fits the stricter borrow checker of Edax 2026-12-22** (it needs that edaxc):
  `procmesh/component.ed` decides whether a variant is applied before it holds a reference to it; the editor's prefab save
  (`plugin/editor/src/plugin.ed`) checks the root before it takes the prefab asset.
- **The core is a shared library, `libcore.so`** (`core/build.ed`, target `core`, root `src/core.ed`: a module is in it when
  that file imports it). The program `engine` is `core/src/entry_point.ed` and only starts it (a program's root may
  stand in the folder of the library it links: Edax change of the same day). **Delete `core/src/game/chase.ed/.edh`**
  (not used any more). Every plugin links the core:
  `graph.link(plugin, graph.target_of(core, "core"));`. A project's game code needs that line too (the editor's template
  has it).
- **`GLT::application` starts and stops the engine and keeps its systems** (`core/src/application.edh`), a namespace
  instead of an object that only the program had: `start`, `run`, `stop`, and the systems by name (`services()`,
  `sessions()`, `events()`, `windows()`, `renderer()`, `workers()`, `project()`). The systems do their own work; the
  application has no pass any more (869 lines before, 531 now). Any plugin calls it by name. Inside a hook a plugin uses
  its context, which holds that state meanwhile; the compiler and the loader check it.
- **The game loop is a plugin like any other and owns the pass** (`plugin/game_loop/`, target `game_loop`): active from
  its phase on, released at the end. `application::run` asks the plugin manager for the active plugin that is a
  `GLT::api::game_loop` and runs it. The loop calls the systems itself: window events, the router's delivery,
  `handle_requests`, the plugin manager (`change_sessions`, `update_plugins`, `update_sessions`), the sessions
  (`begin_pass`, `update`, `end_pass`), the renderer (`frame`), then `finish_pass(seconds, total)`. The pass limit, the
  delta time, the "Main" timing lane and the trace's frame marks are the plugin's. The application's seven step
  functions, `loop_pass` and `begin_step`/`end_step` are gone.
  - `GLT::loop_settings` moved into the plugin as `game_loop::loop_settings` (the same page and field; the key in
    settings.cfg is new, so a changed pass limit is 60 again once).
  - The sessions' pass runs in three rounds over all sessions (all begin, the plugins update all, all run their
    systems) instead of session by session. Sessions don't see each other, so nothing else changes.
- **A session does its own pass** (`core/src/game/session.edh`, now a class): `begin_pass` (clock, input, events,
  spectators), `update` (animation, scripts, prefabs, procedural meshes, hierarchy, poses, particles, meshes),
  `end_pass`. The session manager has the same three for all sessions. `GLT::game::session_clock` moved to
  `core/src/game/clock.edh` (`import engine::game::clock;` where it is named): the script graphs need the clock, and
  the session now needs the script graphs.
- **The systems handle their own requests:** the render system claims renderer switches and views
  (`render_system::handle_requests`, `switch_to`), the plugin manager claims plugin reloads
  (`plugin_manager::handle_requests`), the application keeps quit. `GLT::application::handle_requests()` calls them.
  `GLT::application::switch_renderer` is gone (post `renderer_switch_requested`).
- **Contexts come from the application:** `GLT::application::update_context(timing)` and `lifecycle_context()`. Needs
  the Edax change of the same day (a function's result may refer to several parts of a singleton).
- **Renderers are plugins like any other:** the entry class implements `GLT::api::renderer_plugin` and makes renderers
  (`make_renderer`), one for the window and one per view. The render system acquires the plugin and releases it.
  `GLT::api::renderer` isn't a `module` any more. forward_plus and path_tracer are converted.
- **The plugin manager lends a plugin's object out while its code runs** (`lend`, `get<I>()`): the plugin may use the
  manager meanwhile, and a plugin whose code runs can't be unloaded or reloaded.
- **What a plugin hands out keeps its library loaded** (`GLT::plugin_use`, `lifecycle_context::library`):
  `services.mesh_processing` is a `GLT::render::shared_processor`, whose clones hold it. A bug found this way:
  assimp_factory destroyed mesh_optimizer's processor after that plugin was unloaded. It never crashed only because g++'s
  symbols kept the library in memory (Edax changes of the same day).
- **Cost, measured on a 2-core machine without a GPU:** an empty pass with seven plugins takes about 8.7 µs in release
  and 17.5 µs in debug. Before the core was shared: 9.4 and 17. With the shared core and the application's step
  functions in between: 10.2 and 19. Start and stop take 0.15 s (0.16 before).
- **`plugin_info.hot_reload`** (default true): false for a plugin that can't be replaced while the engine runs (game_loop,
  forward_plus, path_tracer). A reload of it, or of something it depends on, is refused with a message.
- **The core knows nothing of the editor; the editor hooks in** (`GLT::api::plugin_hold_requested`). The application
  asked for a plugin called "editor" at the start, to keep a project plugin built for another engine build from loading
  until the editor built it again. That is the editor's business now: while it is activated it posts
  `plugin_hold_requested` for each such plugin. The plugin manager takes the holds between two activations
  (`enter_phase`), forgets a plugin that isn't active yet, and a later `plugin_reload_requested` (the editor's finished
  build) adds it again. Any plugin can hold another back this way. Without the editor nothing is held: a stale project
  plugin loads, and the plugin manager warns where it opens it. `session_role::editor` is `session_role::edited` (a
  world a tool edits); the editor sets it on the primary session itself, as before.
- **Review of the application's code:**
  - No functions that only hide two lines: `enter_plugin_phase`, `next_quit` (application) and `next_reload` (plugin
    manager) are gone. A context is passed straight from the call that makes it
    (`enter_phase(phase, mut GLT::application::lifecycle_context())`), which Edax allows for views now.
  - Real names instead of single letters in `application.ed`, `plugin_manager.ed`, `session_manager.ed`,
    `render_system.ed` and the game loop plugin (`index`, `session`, `lent`, `dependency`, `view`, ...). The hooks'
    parameter is still called `ctx` everywhere (every plugin implements them).
  - Bodies of one statement stand without braces where this round touched the code.
  - `start()` writes the four messages about a wrong project path straight to the console, and says why in a comment:
    the log starts later (its file is in the project's folder), and `std::log` keeps what is logged before that until
    then, so on those returns nothing would ever be written. (A missing space in one of the messages is fixed.)
- The launcher must be built again (the plugin descriptions changed).
- **`update_hierarchy` only places what changed.** A tree is placed again when one of its entities changed since the
  last pass (`world.changed_entities`), holds a child seen for the first time or has a boom; every tree when a quarter
  of the world changed. 4000 entities standing still: 0.56 ms a pass before, 0.0025 ms now. A transform written with
  `get_mut_unmarked` is not seen (nothing does that today).
- **`core/tool/pass_bench.ed`** (`edaxc run pass_bench -- 4000 200` in core): every step a session runs each pass,
  timed on a world that stands still.
- **`core/test/hierarchy_test.ed`**: children follow, quiet passes write nothing, a new parent places, a boom lags.

## Generic code moved into the Edax standard library (evening)
Needs the Edax changes of the same evening (rebuild and install edaxc first). **Delete by hand:** `core/engine/`,
`core/src/util/dedicated_thread.ed/.edh`, `core/src/util/timing.ed/.edh`, `core/src/edit/` (history),
`core/src/settings/` (registry), `core/test/edit_test.ed`; and of the second step: `core/src/graph/` (the whole
folder), `plugin/editor/src/graph/canvas.ed/.edh`, `core/src/procmesh/{geometry,ops,curves,solid,sdf}.ed/.edh`,
`core/src/procmesh/licenses/`, `core/test/graph_flow_test.ed`.

- **Text readers on `std::text::scan`:** `render/material.ed`, the world plugin's `world_file.ed` (its scanner was a copy
  of the material's), `input/definition.ed`, `graph/document.ed`, `procmesh/recipe.ed`. Their problem types
  (`GLT::input::input_problem`, `GLT::graph::problem`, `GLT::procmesh::recipe_problem`, `world_plugin::file_problem`) are
  `std::text::problem` now.
- **`key = value` files on `std::config`:** the launcher (`data/config`: `key_values`, `read_fields`, `write_fields`,
  `split_list` are gone; saving a project keeps the lines the editor wrote into `project.edp`), the catalog
  (`project_value`, `split_names`), the editor's `config/files` (`project_value`, `set_project_value`).
- **`GLT::settings` is `std::settings`**; a page's window is a name: `.window = "game"` or `"editor"`.
- **`GLT::edit` is `std::ecs::edit`**; `GLT::world::register_naming` gives it the entities' names.
- **`GLT::timing` is `std::timing`**, **`GLT::dedicated_thread` is `std::thread::worker`**, `GLT::job` is `std::thread::job`.
- **Hashes:** the hand-written FNV steps (colliders, proc-mesh components, materials, shader variants, physics shapes,
  the wiki's cache names) use `std::stable_hash`; colours as text use `std::math::color::to_text` / `from_text`.
- **`GLT::graph` is `std::graph`** (documents, expressions, libraries, runtime, flow), and the editor's graph canvas
  with the "Graphs" settings page is `std::graph::editor` (`GLT::editor::graph_canvas_panel` is
  `std::graph::editor::canvas_panel`, `GLT::graph::graph_look` is `std::graph::editor::look`, ...). The editor keeps
  `graph/editor.ed` (the documents, the kinds of graphs) and the script and proc-mesh specifics.
- **The asset picker is `std::ui::files`:** `GLT::inspect::content_view` is `std::ui::files::folder_view`, `pick_asset`
  is `pick`, `asset_choice` is `choice`, `file_choices` is `choices`. `GLT::inspect::asset_field` and `@asset` stay.
- **The modelling kernel is `std::modeling`:** `GLT::procmesh::geometry`, the operations, curves, booleans and distance
  fields (`procmesh/geometry`, `ops`, `curves`, `solid`, `sdf`). The collider group and attribute names and
  `is_collider` went with it. Recipes, nodes, graphs, components, outputs and colliders stay `GLT::procmesh`.
- **Code the engine writes for games** (a new recipe, *To Edax*, script graphs as Edax) no longer imports the moved
  modules. The editor writes `code/src/graph/` again before the next build; hand-written game code drops
  `import engine::procmesh::geometry;` and the like and names `std::modeling::` / `std::graph::`.
- **`core/engine/entry_point.ed` was missing on the PC** (`core/build.ed` names it as the program's root): written now,
  the same as `core/src/entry_point.ed`.

# Gluttony changes (2026-12-21)

Written straight into `~/workspace/Gluttony`. Needs the Edax changes of the same day (`@std::optimize` as a file
annotation): build and install edaxc first. Nothing was committed.

- **Hot code optimized in debug builds.** 24 core files start with `@std::optimize{ .level = speed };`:
  `animation/` (animator, clip, graph, ik, pose, skeleton), `procmesh/` (geometry, ops, curves, edits, nodes, solid,
  sdf, collider, output, graph), `graph/` (runtime, expression, flow), `render/` (particles, shapes, follow, mesh) and
  `script/graph.ed`. The editor-facing code (procmesh component, convert, recipe, library, the material system, the
  application) stays unoptimized and steppable.
- **Whole plugins at speed** (`g.optimize_files(t, "src/**/*.ed", speed)` in their build.ed): forward_plus,
  path_tracer, water, terrain, mesh_optimizer, physics, audio, space_sky, assimp_factory. Not: editor, world,
  engine_factory. A file of them can still say `@std::optimize{ .level = none };` to be stepped through.
- **`core/tool/mode_bench.ed`** (`sh tool/mode_bench.sh` in core): animation, particles and a procedural graph timed in
  the debug build and in release.

# Gluttony changes (2026-12-20)

Written straight into `~/workspace/Gluttony`. Needs the Edax changes of the same day. Nothing was committed.

- **Class access labels:** `public:` / `private:` removed in 78 files; what the header declares is public, what only
  the `.ed` adds is private. `protected:` sections stay.
- **Raw addresses:** every `&x` / `mut &x` became `std::raw::address_of(x)` / `std::raw::address_of(mut x)`.
- **`std::log::assert` → `std::log::ensure`.**
- **Redundant `_ =`** (W4151): 1076 removed. Redundant `unsafe std::sendable`/`shareable` promises removed (W4232).
- **Type-erased registries use `std::any_ref` / `std::any_mut`** instead of raw pointers plus a type id:
  `core/src/inspect/registry`, `core/src/settings/registry`, `core/src/input/action`, `core/src/game/services.ed`,
  `plugin/editor/src/panel/inspector.ed`. The `unsafe` blocks there are gone.
- **`std::plain_bits`:** `hash_items` in `plugin/path_tracer` (`tracer.ed`, `scene/materials.ed`) is constrained with it.
  `GLT::script::plain` stays: it also allows bools, enums and padding, a different rule.
- **forward_plus GPU structs** (`plugin/forward_plus/src/frame/state.edh`): `@std::layout{ .no_implicit_padding = true }`
  and `@std::graphics::layout::block{ .rules = std430 }`; padding written as `std::padding<N>`.
  **Bug found:** `frame_globals` was 872 bytes, not a multiple of 16 under `buffer_reference_align 16`. It now ends with
  `std::padding<12>` and is 880 bytes (the comment said 848).
- **`type x = ...;`** aliases in `core/src/util/dedicated_thread.edh` (and `rvec3` in edax's jolt package).

Every Gluttony and jolt target root, test and build.ed checks with 0 errors and 0 warnings.

## SIMD (later the same day)
Release build, one thread, in the cloud; every result is the same as before, bit for bit, unless it says otherwise.
- **Distance fields** (`core/src/procmesh/sdf.ed`): the field is evaluated for 8 points at once (`distances`, f32x8),
  the grid and the normals in `sample_grid` / `field_normals` (`@std::simd::multiversion`: AVX2 where the CPU has it),
  with no allocation per sample; the surface's cells and edges are found 16 at a time from a sign row.
  A noisy rock at 2 cm: 1064 ms → 204 ms; at 5 cm: 162 ms → 39 ms. Same geometry bytes.
- **Terrain** (`plugin/terrain/src/field.ed`): `heights_of` fills rows 8 samples at a time (`heights_at`), `vertices_of`
  takes the weed noise from a row pass. 1024 × 1024 with an island: heights 218 ms → 55 ms, vertices 97 ms → 47 ms.
  `terrain_test` checks every height against `height_at` and prints the timing.
- **Texture mips** (`core/src/render/material.ed`): sRGB to linear from a 256-entry table made at compile time, a texel's
  four channels as one f32x4, linear to sRGB with the vector `pow`. Same bytes; a 2048² colour texture's chain
  about 200 ms → about 160 ms (the table did most; the rest is copying).
- **Water** (`core/src/render/water.ed`): `water_at` works on four waves at a time in f64x4 (wave data prepared once per
  sample), multiversioned. 100 000 samples of 32 waves: 233 ms → 95 ms, with two breaking trains 541 ms → 253 ms (the
  breakers stay scalar). Sums agree to 1e-15.

## Shores, rocks and quays stand in the stirred water (2026-12-23, morning)
What the physics takes as standing still is a wall to the stirred water. Changed: `core/src/render/mesh.edh`,
`mesh.ed` (one new function), the water plugin's `src/plugin.ed`, `src/stir.ed`, `src/stir.edh`, `test/water_test.ed`,
`README.md`. Nothing committed, no Edax change (rebuild the engine; the game code needs no change).

- **Walls** (`water::stir`): a collider without a rigid body, or with a still one, no longer presses on the water. Where
  it goes through the water level the grid has a wall: no water in it, and `advance` takes a wall as being as high as
  the water before it, so a wake or a splash's ring turns back from a quay and the water behind it stays calm (test:
  0 m behind a quay where open water has 0.008 m; 0.032 m before it where open water has 0.017 m).
- **Every kind of collider stands:** the pieces the water already knew (`stand_solids`), height fields (`stand_ground`:
  the terrain, turned and scaled with its entity) and triangles (`stand_triangles`: a mesh collider's geometry, a
  compound's mesh pieces). Triangles are counted over each cell (those over the water level that look up less those
  that look down), so a closed rock stands, open ground stands where it is over the water, and a bridge does not. A
  cell's middle on an edge two triangles share counts for exactly one of them.
- **The sea against the shore** (`wash`): the cells of water next to a wall are the shore. The plugin looks at the sea
  at 64 of them a pass; where a crest runs at the wall (its speed towards it times the height it stands at) the water
  before the wall whitens and piles up, and a hard hit throws spray up the wall. A wake whitens a quay too. A calm
  lagoon leaves its shore alone (measured: at most 0.11 against the 0.2 it takes; open ocean up to 0.89, where
  spray starts at 0.7).
- **When the walls are made:** when the grid moves on (every 2 m of the point it lies around) and when what stands in
  it is another (an entity placed, moved, its collider, its pieces, its geometry or its heights changed), never
  otherwise. Cost on the cloud's core, optimized as the plugin is built: 0.6 ms for ground under all of the grid,
  1.8 ms for 100,000 triangles in it, 0.2 ms for the shore.
- **A hull around an entity's geometry** (`shape = convex_hull`) is a piece now, like a compound's hulls: such a body
  stirs the water, and a dynamic one floats by itself. It did neither before.
- **A collider that code moves must have a rigid body with `motion = kinematic`** to make waves. Without one it
  stands (it is what the physics takes as still), and its walls are put up again whenever it moves. The demo's crate
  and hull are kinematic now.
- **`GLT::render::positions_of(geometry_data)`** (core, `render/mesh`): a geometry's "position" field, element by
  element. `bounds_of` uses it; the water plugin reads a mesh collider's triangles with it.
- **The demo** (`GLT_WATER_DEMO_STIR`) has a quay (a box), a rock (a mesh collider) and a sandbank (a height field).
- **Checked:** the water test (new: a quay, a beach as a height field, turned ground, a block of triangles, a bridge,
  the block on its side, an open sheet, the wash); core 20 of 20, physics, terrain, mesh optimizer 1 of 1; the engine
  and Storm Keeper's game code build without errors or warnings; the demo with the physics plugin and buoys, and the
  editor, run without errors; in pictures from the software renderer the foam lies along the quay, the rock and the
  sandbank where the wake and the crests arrive, and spray rises at the rock. **Not checked:** anything at 60 passes
  a second, and Storm Keeper's own islands and harbour.
- **Left** (`docs/todos.md`): the sea's own waves still go through a wall (only stirred water is turned back and
  sheltered); a wall stands at the still water level; triangles on a moving body do not take part.

## Bodies float by themselves (2026-12-23, morning)
The water plugin floats every dynamic body in an ocean from its collider's shape and its mass. Changed: the water
plugin's `src/plugin.ed`, `src/ocean.edh`, `src/stir.ed`, `src/stir.edh`, `test/water_test.ed`, `README.md`; new:
`src/buoyancy.edh`, `src/buoyancy.ed`. Storm Keeper's ship and its code no longer float anything themselves (last
point). Nothing committed, no Edax change (rebuild the engine and the game).

- **`water::buoyancy`** (new): a body's shape as columns along its own y (`profile_of`, from the same pieces the stirred
  water presses with: a boat is filled from its lowest piece to its highest) and the water's push on it (`push_of`):
  - up, with the weight of the water each column takes the place of: the body lies as deep as its mass says, rights
    itself and follows the waves under each part of it;
  - held against moving through the surface, gently while it bobs (0.18 of what would stop it at once) and hard when
    it slams in (with the square of its speed): a landing dives under its depth and settles in a few swings;
  - held against moving along the water, little along its longer side and much across it (from what the water meets
    of it and how slender it is).
- **The plugin's physics step hook** (`float_hook` in `src/plugin.ed`) runs it for every dynamic body before every
  step: the sea under a body is looked at once a pass at 4 or 9 points of its footprint, the stirred water at every
  column, so a boat rides wakes and is lifted by the water it piles up itself.
- **`water::buoyancy::floating`** ("Floating"): `enabled`, `lift`, `damping`, `drag`, `side_drag`, for a body that
  should not float or should differ.
- **One shape per body for both uses** (`body_shape`, the `carried` resource): the stirred water and floating share
  it; it is made again when the collider, its scale or its pieces change.
- **The demo's buoys** (`GLT_WATER_DEMO_BUOYS=n`) float by themselves now and need no game script.
- **Still in core and now without a use:** the script graphs' *Float on water* node (`float_on_water` in
  `core/src/script/graph.ed`). A graph that uses it on a body the plugin floats lifts that body twice. It is not
  removed yet: my copy of the core lags behind yours since the code moved into Edax's std, so I could not build that
  change. `docs/todos.md`.
- **Storm Keeper** (`~/workspace/game_idea/storm_keeper`):
  - `content/player/player.gscript`: the *Float on water* node is gone; the ship gets a Floating component
    (`drag = 0.49`, `side_drag = 1.1`: what holds it at 5 m/s is what its ten sensors held it with, so its top speed
    and its grip stay) and its center of mass is 0.05 of its length aft, where its hull's lift is (with the center of
    mass at the origin the real hull trims 2.4° by the bow). With its 8400 kg it now lies with the water 0.64 m over
    its origin: the line its antifouling paint ends at (0.36 of the hull's height). On its sensors it lay 0.3 m
    higher. The code in `code/src/graph/player_player_graph.ed` is written again by the editor when it starts.
  - `code/src/harbour.ed`, `shop.ed`, `shop.edh`, `boat.edh`, `mesh/boat.ed`, `mesh/boat.edh`: the cargo and the
    harbour's boat no longer get the `hull_buoyancy` script, the boat's layout no longer has its sensors.
  - **Delete `code/src/hull.ed` and `code/src/hull.edh`** (the script, not used any more; the editor writes
    `scripts.edh` again without it).
- **Checked:** `water_test` (a cube lies as deep as Archimedes says, slamming in is held, a tipped raft is turned
  back, a hull is held 11.6 times harder across than along, a light board is not shot out, a dropped cube dives and
  comes to rest, also with the stirred water under it). In the engine with the physics plugin and the pass time fixed
  at 1/60 s: two 350 kg buoys dropped from a meter dive half a meter under their depth, come back and lie with
  0.34 m³ under water (350 kg of sea water) after about four seconds, without jitter. The editor ran 41 passes.
  The ship's real collider (built from its graph without a window): where it lies, its trim for three places of the
  center of mass, what holds it along and across. Storm Keeper's code builds without the script's uses (against my
  copy of the engine; `mesh/boat.ed` and `.edh` got the same change as yours, which I can't build here).
  **Not seen in real time, and not in your world.**

## The stirred water was around the wrong camera (2026-12-23, morning)
Why the ocean looked as before in Storm Keeper after the night's changes: `plugin/water/src/plugin.ed` took the first
active camera it found, not the one the view shows. A world with a camera of its own and a boat whose camera is
activated when it is steered (order -100) has two active cameras; the square of stirred water lay around the world's
camera, wherever the editor had left it, and the boat drove outside it. Changed: the water plugin's `src/plugin.ed`,
`src/stir.ed`, `src/stir.edh`, `test/water_test.ed` and `README.md`, and `docs/todos.md`. Nothing to delete, nothing
committed, no Edax change (rebuild the engine only).

- **The camera the view shows** (`GLT::render::view_camera`) decides where the stirred water is, and it lies around
  the water that camera looks at (at most 20 m before it) instead of around the camera itself: a camera that follows a
  boat from 15 m behind has the boat in the middle of the square and not near its edge.
- **Hulls of many corners** are no longer taken as the box around them: `water::stir::faces_of` gives them the planes
  that touch them from 128 sides. Storm Keeper's boat (`boat/boat_exterior.gpgraph`: 7 boxes and 13 convex hulls of
  15 to 323 corners) was a row of 3 m boxes before; now its footprint in the water is a hull's, pointed at both ends.
- **A body that moves along the water piles more of it up** than its depth alone, up to twice as much at 7 m/s and
  faster. The boat above at 8 m/s: a wave of 0.22 m beside the bow and a trough of 0.29 m behind (0.11 and 0.14 m
  without it, which was little to see).
- **The log says where the stirred water is and what is in it** (debug level: `water: the stirred water around (x, z)
  has [n] bodies in it ([m] pieces)`), when that number changes, every 200 passes at most.
- **Checked:** the fault was reproduced in the demo with a second active camera far away (the old wake only, no
  splash) and is gone with the fix. The boat's real collider was built from its graph without a window and put
  through the stirred water in a test run: its footprint, and driven at 8 m/s its bow waves, trough and white water
  behind it. `water_test` passes (a hull of 200 corners added). Still not seen at 60 passes a second.

## The ocean reacts to what is in it (night)
The water plugin, the material library (a texture that code writes every pass) and both renderers' texture uploads.
**Needs the Edax fix of the same night** (`g.optimize_files` reaches functions declared in headers): build and install
edaxc first, then the engine. No file to delete. Nothing was committed.

- **The stirred water** (`plugin/water/src/stir.edh/.ed`, new): a square of 64 m where the view looks whose water
  really carries waves (a grid of 25 cm cells, the wave equation on the CPU, drawn into a texture the ocean's material
  reads). Every body with a collider takes part, nothing to set up: what falls in or slams down throws a wave out,
  whitens the water and throws spray up; a driven hull has a wave beside its bow, a trough and churned white water
  behind its stern and its wake running out to the sides; a wave rising against something that stands still is thrown
  back. The spray is particles on one entity the plugin makes ("Ocean spray", never saved).
- **Colliders:** boxes, spheres, capsules, cylinders, and compounds with their boxes and convex hulls, exact (a hull's
  faces are worked out once). A boat made of collider plates is filled from its lowest plate to its highest, so it is
  a hull. Not: triangle meshes, a single hull around the geometry, height fields, sensors.
- **`water::stir::stirring`** ("Stirring" in the Inspector) for a body that should not take part, or more or less than
  its shape says: `enabled`, `waves`, `spray`.
- **The propeller:** `water::wake`'s `propeller` and `wash` churn the stirred water behind a boat (that is the one
  thing a collider cannot show). The drawn wake of `water::wake` stays as the far view: inside the stirred water it
  gives way when its boat is one of the bodies, so there are not two wakes.
- **Live textures** (`GLT::render::material_library::write_texture(name, image)`, `texture_data::revision()`): a
  texture that code writes every pass. It has its full size only (no mips are worked out), keeps its serial and counts
  its revisions; Forward+ and the path tracer write the new pixels into the image they already have for it
  (`texture_index` in `material/variants.ed` and `scene/materials.ed`, `gpu_texture.revision`).
- **`GLT_WATER_DEMO_STIR=<speed>`**: a crate dropped into the sea every six seconds and a hull driven in a circle, to
  look at it without a game (`GLT_WATER_DEMO=1 GLT_WATER_DEMO_VIEW=6 GLT_WATER_DEMO_STIR=7`).
- **Not in it:** the stirred water does not push bodies (a boat's landing is still the buoyancy script's), and it ends
  32 m from the point it lies around. `docs/todos.md` has the list.
- **Checked:** `water_test` (shapes, a hull's faces, a dropped crate, plates as a hull, a driven hull, the propeller,
  the texture). On a software GPU with the pass time fixed at 1/20 s: the crate's splash, rings and spray, the hull's
  bow wave, trough, wash and wake from the water and from above. **Not seen in real time** (the cloud draws one pass a
  second), so how it moves at 60 passes a second is yours to judge. Cost: about 1.7 ms a pass in a debug build on the
  cloud's slow core while something moves in the water (bodies 0.1 ms with a hull of 400 plates, waves 0.9 ms, the
  texture's pixels 0.7 ms), nothing when nothing does.

## The ocean: further reach, rings that follow the camera's height, a less artificial look (evening)
The water plugin (`plugin/water`) and Forward+'s two shader files with the caustics. No file to delete.

- **The mesh shows the waves twice as far out:** `resolution` (Area, cells across a ring) is 128 by default, it was 64. A
  wave starts to rise a sixteenth of that many of its lengths from the camera (a 10 m wave from 80 m, it was 40 m). 256
  doubles it again for four times the triangles. An ocean saved with `resolution = 64` keeps 64: set it in the Inspector.
- **The rings grow with the camera's height** (`water::clipmap::placement_for`, `ring_placement()` in the material): all
  of them by the same power of 2, from 16 m up with the defaults. 80 m up the cells under the camera are 1 m, not
  0.25 m, and the triangles it would have spent there are not drawn. Before the rings double the innermost ring slides
  onto the grid of twice its cells, so nothing jumps. Which waves the mesh shows goes by the distance to the camera
  with its height counted in. `rings_over` takes the height; `material_values` takes the mesh's layout.
- **Two waves a band** (`waves_between` in `src/ocean.ed`): the wind's 13 waves were 13 lengths, each running one way:
  ruled lines from above. Now seven bands with a main wave nearly along the wind and a lower one crossing it. The
  sea is as high as before (significant height 2.46 m, it was 2.48 m with the defaults); the pattern is new, so is the
  place of every crest for a given seed.
- **The small waves and the ripples are read on a bent sheet** (`bend_of()`): two sine waves that cross make a lattice;
  on a sheet that is gently bent and creeps, their crests bend, crowd and part. Waves under 5 m only; `water::sample`
  leaves it out.
- **Gusts:** the wind roughens the water in patches that drift with it, calmer and glossier water between them.
- **What the water mirrors** goes by its roughness (Bruneton and Neyret's mean Fresnel): rough water seen low mirrors
  far less than a flat sheet, so the far sea is no longer a bright mirror of the horizon. It mirrors the sky from higher
  up, and a reflection that runs downwards meets the sea.
- **Foam** thins out to a film at its edge (no outline) and is not one flat white.
- **Caustics** (Forward+, `water_caustics(p, time, depth)`): a fine sharp net just under the surface, wider and softer
  the deeper it is, fading faster with depth. They were the same 1.8 m cells at every depth.
- Checked on a software GPU: the demo from the water, from a boat's height and from 29, 33 and 80 m up, the storm
  preset, one frame in the path tracer. `water_test` passes (the rings for six camera heights), Forward+'s three tests
  pass. Not seen on a real GPU: the cost of `resolution` 128 (3.6 times the vertices of 64).

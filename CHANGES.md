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

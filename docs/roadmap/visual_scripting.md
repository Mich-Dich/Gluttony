# Visual scripting: one graph system for every kind of graph

Three kinds of graph exist now: procedural meshes (`.gpgraph`), terrains (`.gterrain`) and script graphs (`.gscript`,
game logic on entities). Animation graphs (`.ganimgraph`) are a fourth candidate later. They share one general system;
each kind only brings its nodes and a few rules.

## The general system (core/src/graph)

| Module | What it is | Knows about |
|---|---|---|
| `graph::expression` | the small expressions settings are written in; `value` (numbers, vectors, texts, lists, maps, and `handle` for things a kind names, like entities) | nothing of any kind |
| `graph::runtime` | waves, keys, result caches, node budgets | nothing of any kind |
| `graph::document` | the file: nodes, settings, steps, links, comments, parameters, variables, and blocks only one kind reads (`script { }`, `tiles { }`); read and written the same | nothing of any kind (types are kept as texts) |
| `graph::library` | what a kind of graph may hold: node kinds (step input and outputs, data pins with types, settings with defaults, choices and asset pickers, entry and unique nodes, open settings), types (colours, which link into which) and rules (step line, parameters, variables, add-menu groups); `check(doc, lib)` | nothing of any kind |
| `graph::flow` | the interpreter: a run starts at an entry node and follows the white step line; data nodes are worked out when pulled; the flow nodes every graph has (value, formula, get/set variable, branch, sequence, for, while); a kind's own nodes run through its host's `run_node(call)` | nothing of any kind |

A new kind of graph needs a library (its node kinds), a host (what its nodes do) and, when it has them, its own blocks.
No file code and no editor code (the general graph editor draws it from the library).

## The kinds

- **Script graphs** (`core/src/script/graph`): the library `script_library()` (events on_start and on_update; self,
  find_child, get/set_position; set_procedural_mesh; print; the flow nodes); the `script_graph` component (the graph and
  the entity's values for its parameters), run every simulated pass after the code scripts (`run_script_graphs`).
- **Procedural meshes and terrains** (`core/src/procmesh/graph`): still their own document, runtime and editor; they
  move onto the general system in phase 3. Their runner stays theirs (special rules: results cached by key, waves on
  worker threads, loops over pieces, tiles): it is a kind's runner, not the general interpreter.

## Interpreted while editing, compiled in the game

- In the editor (the graph's own preview, a proc-mesh or terrain being edited, Play right after a change) graphs are
  interpreted: a change shows at once, without a build.
- In the game (and in the editor's world once the game code is built) a graph runs compiled: the game code's build
  turns each graph into Edax (a script class per script graph, a generator per proc-mesh graph), so it runs as fast as
  hand-written code. A graph newer than the last build is interpreted until the next build.

## Phases

1. **Core and script graphs: done (2026-12-20).** `graph::document`, `graph::library`, `graph::flow`;
   `script::graph` (library, component, runner, Content template "Script graph", Inspector); tests
   `graph_flow_test` and `script_graph_test`.
2. **The general graph editor: done (2026-12-20).** `plugin/editor/src/graph/canvas` draws any graph from a document
   and a library on `std::ui::nodes`: nodes with pins in their types' colours, the white step line, links (refused with
   a reason when the types don't fit), comments (C around the selection), the add menu by the library's categories with
   search (a link let go on the canvas lists only the nodes that fit and links the new one), Delete, Ctrl+D, copy, cut,
   paste, undo and redo, and check()'s problems on the nodes. Details sets the picked node (bools as checkboxes,
   choices as combos, assets with the asset picker, the rest as written); Members edits parameters and variables.
   `graph/editor` gives each open graph a window (Graph, Details, Members) and picks the library by extension
   (`graph_library_for`): script graphs open there (double-click a `.gscript`). set_procedural_mesh lists the recipe's
   parameters (a graph recipe's, or an Edax recipe's generator fields: `script::recipe_parameters`) with their
   defaults; the ones set or linked get a pin on the node. Hooks for pictures: `GLT_EDITOR_GRAPH`,
   `GLT_EDITOR_GRAPH_PICK`, `GLT_EDITOR_GRAPH_MENU`.
   The proc-mesh panel still has its own canvas: it moves onto this one in phase 3.
3. **Proc-mesh and terrain on the general system: done (2026-12-20).**
   - *Files: done (2026-12-20).* `.gpgraph` and `.gterrain` read and write through `graph::document`
     (`procmesh::parse_graph` is `read_document` + `asset_of`, `write_graph` is `document_of` + `write_document`; their
     blocks `procedural_graph` and `tiles` are the kind's). Checked on every graph of Storm Keeper (51 files): read and
     written byte for byte as before. The old reader and writer are gone.
   - *Library: done (2026-12-20).* `procmesh::library`: `graph_library(generators, extension)` makes every node of the
     registry a node kind (step pins and outputs from `shape_of`, geometry inputs, settings with their types and
     defaults), the procedural mesh types with their colours, procmesh's own link rule, and the pins of nodes whose
     pins follow their settings (variable nodes, vectors). Include and math nodes take further settings, an include
     gives further outputs, a reroute passes on anything; what math, operation and list nodes give is worked out by
     the runner (any here). `graph::library` got the two hooks for it, `fits` and `shape`, and `open_outputs`;
     `check()` now types links into settings too. Every Storm Keeper graph checks clean (the terrain plugin's own node
     aside, which the plugin registers). Test: `procmesh_library_test`.
   - *What the panel needs, in the general canvas: done (2026-12-20).* Reroute dots (a kind with `dot`; the library
     names it in `rules.reroute`: a double click on a link or the step line puts one there, deleting one joins its
     links; `graph::flow` passes values and the step line through them), split pins (a pin's parts from
     `library::parts_of`: vecN<T> by default, a kind's own through `parts`, such as a spline point's fields; links from
     an output's part and into a setting's part, which `graph::flow` fills in), compact data nodes and an operation's
     mark (`node_kind.compact`, `mark`), a field per part for vector values, the node menu (split or join the pin under
     the click, duplicate, delete, and the entries the kind's editor adds), comments that fit around the nodes they
     hold (nodes let go inside one join it), the node the cursor rests on, and what the kind's editor adds per node (a
     note after the title, lines in the body, an icon). Script graphs have a reroute too.
   - *The panel: done (2026-12-20).* The proc-mesh window's Graph panel draws with the general canvas. Each frame
     it makes the graph's document (`document_of`) and, for every node, its kind as the window works it out
     (`procmesh::kind_of_shape` from its table and shape: types that follow links, a switch's items, an include's
     parameters and outputs), which the window's library gives through its `shape`; what the canvas changed goes back
     into the graph (`asset_of`; a build only when `graph_key` changed). One undo stack (the canvas's steps are the
     graph's texts). Timings, problems, the display and ghost icons are the canvas's notes; Display, Ghost and
     "Take out of the comment" are entries of its node menu; the hover card of a run shows on `hovered`. Operations and
     list steps are add-menu presets (`library.presets`). The panel's old canvas, about 1,500 lines, is gone.
     Its View, Spreadsheet, Node details, spline tool and runner stay the window's own.
4. **Compiled graphs.**
   - *Script graphs: done (2026-12-20).* `script::compile` writes a script graph as Edax: a struct with
     `@GLT::script::compiled_graph{ .path, .key }` (the key of its file's text) and `run(frame, event)`, the lines of
     its on_start (0) and on_update (1) nodes, each node a statement in the white line's order, each data node a
     function, inputs and settings worked out in place (expressions as code through `graph::apply_part`: nothing read
     while it runs), every node run by the same code the interpreter runs (`script::run_node`: `graph::run_flow_node`
     and the script graphs' own), so both do the same. The editor writes them into the game code
     (`code/src/graph/<name>.edh/.ed`, files it wrote and nothing else: their first line says so) before every build
     and when a graph is saved; the game code builds again, `register_all` registers them (no change to plugin.ed),
     and `run_script_graphs` runs a graph's compiled code while its file is the text it was written from, interpreted
     otherwise (right after a change, or without game code). Checked: the boat graph of `script_graph_test` and a
     graph with every flow node give the same compiled and interpreted; 3,000 passes of the boat take 14 ms compiled,
     35 ms interpreted (debug build). Test: `script_compile_test`.
   - *Procedural meshes and terrains: done (2026-12-20).* Before every game build (and when a proc-mesh graph is saved)
     the editor writes each `.gpgraph`/`.gterrain` of `content/` that converts as a generator
     (`procmesh::write_graph_meshes`, the converter of *To Edax*) into `code/src/graph/mesh/<name>.edh/.ed`
     (`boat/deck/winch.gpgraph` gives `game::graphs::boat_deck_winch_mesh`), its annotation carrying the graph's path
     and `graph_key`: `@GLT::procmesh::generator{ ..., .graph = "boat/deck/winch.gpgraph", .graph_key = 0x... }`.
     Files are only rewritten when they change; those of graphs that are gone (or no longer convert) are removed, and
     only files whose first line is the editor's mark. `register_all` registers them as any generator;
     `generator_registry::find_graph(path, key)` finds one, and the world's builds (`procmesh::component`) use it
     while the graph is unchanged, and interpret the graph otherwise. The proc-mesh window always interprets.
     A graph that doesn't convert stays interpreted; the build log says why. Of Storm Keeper's 51 graphs, 30 convert,
     and all 30 give the same geometry to the byte compiled and interpreted (checked in a scratch project with the
     generated code; debug build: 91 ms for all 30 compiled, 110 ms interpreted: the nodes' own work dominates).
     What keeps the other 21 interpreted, by count: list nodes and list literals of points (10), a parameter's node
     (4), operation nodes (2), an include node, a split-pin link, a list variable, a plugin's node (terrain), and the
     tile parameters of a `.gterrain`. Test: `procmesh_convert_test` (the path and key, the folder written, unchanged
     files kept, stale ones removed).
5. **Input in script graphs: done (2026-12-20).** Input actions and mapping contexts as Unreal's enhanced input has
   them (`input::definition`, `input::runtime`; the `@GLT::input::bind` action structs are gone, the engine's camera
   and Storm Keeper's boat and shop moved to them). Script graph nodes (category Input): Possess, Add mapping
   context, Remove mapping context, Get input action, and the event On input action with five ways on (triggered,
   started, ongoing, canceled, completed) and the action's value, elapsed and triggered seconds. Interpreted they run
   through `graph::run_from_step`; compiled, each way on with a line is an event of the graph's `run`
   (`script::input_event`). Checked: the same counts, values and events compiled and interpreted (a player graph held
   through a hold trigger). Tests: `input_test`, `script_input_test`, `session_test`, `chase_test`.
6. **Physics, camera, sound and mesh nodes: done (2026-12-20).** The event On physics step runs before every fixed
   step of the physics (a step hook the runner adds while the game runs; compiled, it is the graph's event
   `script::physics_event`). Nodes: Get axes; Set rigid body, Add force (at a point, in the world's or the entity's
   axes), Add torque, Get velocity, Water depth, Float on water (sensors under a box carry it, damp its bobbing and
   drag it); Orbit camera; Play sound (posted on the session's router by `post_graph_sounds`); Get procedural mesh.
   Inside On physics step the physics nodes read the bodies as they were before the step and their pushes are given
   to the simulation after the lines ran. Storm Keeper's player ship is a graph made of them (`player/player.gscript`):
   checked with the physics plugin on flat water, an 8 x 3 m ship of 8.4 t floats 0.34 m deep, makes 5.5 m/s after
   five seconds at full throttle and turns to starboard on D. Test: `script_graph_test`.
7. **Typed settings: done (2026-12-20).** A node kind's settings can come from an annotated struct
   (`graph::settings_of<T>()`): each field's type (numbers, bool, string, vec2/vec3, an enum's alternatives as
   choices), its value in `T{}` as the default, and `std::ui::tooltip`, `std::ui::range`, `std::ui::step`,
   `std::ui::unit`, `graph::assets` and `graph::optional`. The script graphs' own nodes are made this way; proc-mesh
   nodes carry their `@parameter` bounds into `setting_spec` too. Details gives each setting its control: a slider
   between bounds, a number to drag without (whole numbers stay whole), a number per part for vectors, a checkbox, a
   combo of choices, the asset picker, a text field; the `</>` switch types an expression in its place. Details names
   the node's type (title, name, category) under its label, and node titles too long for their node end in "..."
   (`std::ui::nodes`).

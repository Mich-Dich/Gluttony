# Procedural meshes (`GLT::procmesh`)

Meshes made by a recipe. The plan and its progress: `docs/roadmap/procedural_mesh.md`.

The modelling kernel (`geometry`, `ops`, `curves`, `solid`, `sdf` below) is part of the Edax standard library since
2026-12-22: `std::modeling` (edax `docs/design/stdlib/geometry/modeling.md`), no import needed. The engine's modules
are the recipes, nodes, graphs, components, outputs and colliders on top of it.

| Module | What it has |
|---|---|
| `geometry` | `std::modeling::geometry`: points, vertices, primitives (polygons, open polylines) and the detail, attributes on any of them (numbers 1 to 4 wide, integers, texts) and groups of points or primitives; edges found on demand (`edges_of`) |
| `ops` | The operations: `box`, `grid`, `tube`, `circle`, `line`; `transform`, `merge`, `extrude`, `inset`, `reverse`, `mirror`, `fuse`, `triangulate`, `delete_primitives`; `normals`, `uv_box`, `uv_planar`, `set_material`; `group_by_box`, `group_by_normal`; `parts_of` (the connected part of each primitive), `merge_flat` (flat neighbours joined), `ray_hit` |
| `collider` | Collider pieces in a recipe (`mark_collider`, `colliders_of`, `without_colliders`, `collider_parts_of`): see *Colliders* under *On entities* |
<<<<<<< Updated upstream
| `output` | `to_mesh`: geometry to a `GLT::render::mesh_asset` (triangles, a vertex per different point, normal and uv, tangents, a part per `material`) |
=======
| `output` | `to_mesh`: geometry to a `GLT::render::mesh_asset` (triangles, a vertex per different point, normal, uv and colour, tangents, a part per `material`; with `Cd` or `Alpha` the mesh gets a stream of colours, the materials' `i.color`) |
>>>>>>> Stashed changes
| `recipe` | Generators (`@GLT::procmesh::generator`), nodes (`@GLT::procmesh::node`, `@GLT::procmesh::code`) and their registry (`GLT::game::services.generators`), the context (seed, random streams, step and time budget, cancel, timing marks), `.gpmesh` assets and the Content browser's template |
| `nodes` | Every operation as a node of graph recipes (`register_builtin_nodes`), each setting and input with a tooltip that says what it is for (`@GLT::procmesh::parameter{ .tooltip }`, `@GLT::procmesh::input{ .tooltip }`), value nodes (Values: `number`, `integer`, `vector`, `math`, `compare`, `choose`, `random`, `random_vector`; Operations: `operation`, one step of arithmetic: add, subtract, multiply, divide, min, max, dot, cross, distance, normalize, length, abs), a `vector` node of any vec2, vec3 or vec4 of a number (its `type` setting, worked out by `vector_of`), list nodes (Lists: `list` with its step as `operation`: make, push, insert, get, set, remove, clear, length, contains, find, worked out by `list_value`; its `type` names what the list holds, so a make gives a new empty list of it that pushes after it add to, `list_holds`), curve nodes (Curves: `spline` is a Bezier curve through its `points`, a `darray<spline_point>` written on it or linked in, edited as rows in Node details and with x, y and z arrows in the View; `spline_point` makes one point to push onto such a list (its handles not set, (0, 0, 0), flow on their own through the points around it: `flowing`); `network_surface` is a surface through two lists of curves crossing each other, its *stringers* and *ribs* (the outer ones closing the network: each stringer meets every rib, and each cell between two neighbouring stringers and two neighbouring ribs is a Coons patch of the four pieces of curve around it, `along` and `across` points per cell); `smooth_curve` is a Catmull-Rom curve through an input curve's points; `extend` makes curves longer in a straight line at their start and end (on the way they run there, or along `start_toward` / `end_toward`); `transform` moves curves too and they stay curves; `section` cuts a surface with a plane into curves that carry the surface's normals; `h_beam` is the profile of an H beam), point nodes (Points: `random_points`, `scatter`, `points_on_curve`, `jitter`, `curve_through`), the flow nodes of the white line (`start`, `output`, `for`, `for_each`, `while`, `branch`, `sequence`, `input` for included graphs, and `reroute`, a dot a link or the step line passes through, joined past before a run by `without_reroutes`), and the local variable nodes (Variables: `set_variable`, `get_variable`) |
| `types` | The types of a graph's values (`data_type`: bool, u8 to i64, f32, f64, string, `spline_point` (a struct, written as a map of its fields; split into its fields like a vector into its parts: `part_names`, `part_type`, `part_index`), vec2 to vec4 of a number, in an `array`, `darray`, `hash_map` or `tree_map`, and the kinds of geometry): their names, their colours, what links into what, values made to fit them |
| `convert` | Graph recipes written as Edax recipes (`graph_to_edax`, `write_edax_recipe`): the editor's *To Edax* |
| `solid` | Booleans (`boolean`: intersect, union, difference of closed meshes, surfaces cutting like knives; `boolean_hulls` with the convex hulls of what meets; BSP trees after csg.js), `convex_hull` and `volume_of` |
| `sdf` | Signed distance fields (spheres, boxes, capsules, tori, cylinders; smooth union, difference and intersection; moved, turned, scaled; noise) and their meshing (`mesh_sdf`: surface nets) |
| `graph` | Graph recipes: `.gpgraph` files (`parse_graph`, `write_graph`), running them (`evaluate_graph`: only what the result needs, a cache between runs, worker threads, loops, the node limit), `graph_table` (a graph as a generator), the Content template |

The parts of a graph runtime that don't care what flows through it are in `core/src/graph` (shared with the level
generators of `procedural.md`): `expression` (the settings' expressions), `runtime` (waves, keys, the result cache,
the node budget, per-node reports) and `look` (*Settings › Graphs*: how every graph editor looks, and the colour of
each type on pins and links).

## Writing a recipe in Edax

Content › New › *Procedural mesh (Edax)* in a folder of `content/` makes the asset (`Procedural mesh (Edax).gpmesh`,
rename it as you like) and a module in the game code, `code/src/mesh/<name>.edh` and `.ed`, with a generator to start
from. The project needs game code first (make a script once). The game plugin registers generators in `on_activate`:

```
GLT::script::register_all(mut ctx.services.scripts);
GLT::procmesh::register_all(mut ctx.services.generators);
```

(the editor's game-code skeleton does it; older game plugins need the second line and `import engine::procmesh::recipe;`).

A generator is a struct: its fields are the parameters, `build` makes the geometry.

```
@GLT::procmesh::generator{ .name = "crate", .description = "A wooden crate" }
struct crate {
    @GLT::procmesh::parameter{ .min = 0.2, .max = 3.0, .tooltip = "Its edge (m)" }
    f32 size = 1.0;
    bool lid = true;

    std::modeling::geometry build(mut GLT::procmesh::context& ctx) {
        mut std::modeling::geometry g = std::modeling::box(std::math::vec3::make(size, size, size));
        if (!lid) {
            _ = std::modeling::group_by_normal(mut g, "top", std::math::vec3::unit_y(), 10.0);
            std::modeling::delete_primitives(mut g, "top");
        }
        std::modeling::normals(mut g, 30.0);
        std::modeling::uv_box(mut g, 1.0);
        return g;
    }
}
```

- Parameters can be numbers, integers, bools, `vec2` to `vec4` and texts; `@GLT::procmesh::parameter` gives a range,
  a step and a tooltip.
- Random numbers come from `ctx.random("name")`: a stream of its own per name, the same for the same seed, so a recipe
  gives the same geometry every time.
- Long loops call `ctx.check(1)` and return when it says false: the run went over its steps (4,000,000 by default),
  its time (10 s), or was cancelled.
- `ctx.fail("why")` gives up with a reason; `ctx.mark("hull")` notes how long a part took.

The asset:

```
// A crate for the harbour
procedural_mesh {
    generator = "crate";
    seed = 7;
}
parameters {
    size = 1.5;
    lid = false;
}
```

Parameters it doesn't name keep the struct's defaults. In code: `parse_recipe`, `values_of` (the asset's texts as the
parameters' kinds, with what didn't fit), `run` (the geometry, or why not), `to_mesh`.

## In the editor

A double-click on the `.gpmesh` in Content opens it in the Procedural mesh editor (`plugin/editor/README.md`): its
parameters to change (written to the asset by Save, in the View's bar), the result lit, its points, vertices, primitives and detail as
tables, and the module with what the last build of the game code found in it. Builds run on a worker thread; code that
runs builds elsewhere does the same as the editor:

```
std::shared_ptr<GLT::procmesh::build_watch> watch = services.generators.begin_build();
// on the worker: ctx.watch = std::some(watch.clone()); run(...); GLT::procmesh::end_build(watch);
```

so unloading the game code (`generator_registry::forget_code`) stops the builds running with it (`ctx.check` says
false) and waits for them before the code goes.

## Graph recipes

Content › New › *Procedural mesh (graph)* makes a `.gpgraph`: nodes, links and the graph's parameters in a text file,
run without building anything. A double-click opens it in the Procedural mesh editor, where the Graph panel takes the
Code panel's place (nodes on a canvas, the add menu on a right click or Space, the white step line and the data links,
a node's menu on a right click on it with Display, Ghost, Duplicate, Copy, Comment around it and Delete, comments, copy
and paste, undo), Parameters shows the graph's parameters and its local variables (each with its type), and Node details
the picked node's settings.

```
// A post with a cap
procedural_graph {
    seed = 1;
    display = 3;
}
parameter height {
    type = f32;
    value = 1.2;
    min = 0.5;
    max = 3;
}
node 4 start at (-300, 0) {
}
node 1 box at (0, 0) {
    size = (0.1, $height, 0.1);
    center = (0, $height / 2, 0);
}
node 2 bevel at (300, 0) called "chamfer" {
    width = 0.01;
}
node 3 output at (600, 0) {
}
step 4 -> 1;
step 1 -> 2;
step 2 -> 3;
link 1 -> 2.0;
link 2 -> 3.0;
comment 5 at (-40, -60) size (620, 220) color #00000080 holds (1, 2) "The post";
```

- **The white line** (`step a -> b;`, `step a.1 -> b;` for a node's second step output) is the order things happen,
  as in Unreal's Blueprints: a run starts at the `start` node and runs each step node in turn (operations, includes,
  `set_variable`, the flow nodes); a step node pulls what its inputs and settings need along the data links
  (`link a.2 -> b.i;`: output 2 of `a`). Data nodes (values, `input`) have no step pins and are worked out when pulled,
  once per run for the same values. The run ends at the first `output` node it reaches.
- **Loops and branches** stay on the canvas. A loop only repeats its body and carries no data of its own: `for` runs
  its *loop body* `count` times and then *completed*, giving *index* and *count*; `for_each` runs it once per piece of
  its input (`over`: its primitives, its connected parts, its points or its groups), giving the *element* too. `while`
  runs its body again while `condition` holds, at most `limit` times, giving *index*; it works out its settings and its
  source again before each pass, so a body that changes a local variable the source reads ends it.
  `branch` takes *true* or *false* by `condition`; `sequence` runs *then 0*, *then 1*, … in turn, each to its end before the next starts (its `steps`, 2 to 5; never fewer than its last linked step, `sequence_count`). In a loop body
  `$index` (also `$iteration`), `$count` and `$piece` are variables of the settings.
- **Types.** A parameter and a local variable have a type as the language has them (`procmesh::types`): `bool`, `u8`
  to `u64`, `i8` to `i64`, `f32`, `f64`, `string`, a `vec2`, `vec3` or `vec4` of a number (`vec3<f32>`), each alone or
  in an `array<T, N>`, a `darray<T>`, a `hash_map<K, T>` or a `tree_map<K, T>` (keys: `string` or a whole number); the
  language has no set. A value is made to fit its type wherever it is set: a `u8` stays within 0 and 255, an `i32` is
  whole, a `vec3<f32>` has three parts, an array its size, a `tree_map` its keys in order. A list is written
  `[1, 2, 3]`, a map `{"oak": 2, "pine": 1.5}`; expressions read `$heights[2]` and `$prices["oak"]` and have
  `count`, `sum`, `contains`, `append`, `set`, `remove`, `keys` and `values` (each gives a new list or map). Every type
  has a colour of its own (`type_color`) on its pins and links; a link goes into a pin of its type, a number into any
  number, a list into a list and a map into a map whose items link (`links_into`). On entities a list or a map keeps the
  default the graph sets (the Inspector doesn't edit them yet).
- **Local variables** (`variable <name> { type = geometry; value = ...; }`) are the graph's own buffers: not
  parameters, nothing outside sets them, and every run starts them from their start value (empty geometry, or the
  value written). `set_variable` is a step that sets one: to the geometry linked into it, or to its `value` (a value of
  the variable's type, written, worked out or linked). `get_variable` is a data node that gives what it holds when
  pulled. A value variable also reads as `$name` in expressions. What a loop collects goes this way: the body merges
  the variable with its piece and sets it (a number: `value = $total + 1`, a list: `value = append($heights, 2.5)`), and
  the step after *completed* reads it. A set node gives what it set on its output too. The variable nodes can name a
  parameter of the graph as well (`variable = "size";` for `parameter size`): the get node gives the parameter's value,
  the set node changes what `$size` reads for the rest of the run (*To Edax* doesn't write those yet).
- **Split pins**: a link can take one part of a vector output (`link 5.0.y -> 7.a;`, `graph_link.part`), and a link into
  `size.x` sets that part of the setting (its other parts as written or by default). The node's line lists the pins the
  editor shows as parts (`node 3 box at (0, 0) split (o0, size) {`: output 0 and the setting size). The split node is
  gone; `tools/graph_to_typed.py` turns old ones into split pins (a length into a math node).
- **Operation nodes** (`operation`, Operations): one step of arithmetic on `a` and `b` (`operation = multiply;`), worked out
  as the formula `operation_formula` gives (`operation_value`); what isn't linked is written (b of a multiply or divide
  is 1 when nothing gives it). Any number or vector goes in; the editor types the pins by what links in. *To Edax*
  doesn't write operation nodes or split pins yet. `tools/graph_wire.py <files>` turns the `$expressions` of a graph's
  settings into parameter and operation nodes wired into split pins.
- **Traces**: a run keeps, per node, what it read and gave (`graph_result.traces`): per run of it (a node in a loop runs
  once a pass, `where` says which) its settings as worked out, what was linked in (geometry in short: "8 points,
  6 primitives"), a math node's names and the `$names` its formula reads, then what it gave; the first
  `trace_passes` (16) runs and how often it ran. The editor shows them when the cursor rests on a node.
- **Comments** (`comment <id> at (x, y) size (w, h) color #RRGGBBAA holds (3, 4) "text";`) are boxes over nodes: they
  change nothing in a run. `holds` lists the nodes a comment is around; the editor fits it around them. Old graphs with nodes inside nodes (`in <id>`) no longer read; `python3 tools/graph_to_steps.py <files>` (in
  the repository root) turns them into the white-line form and old math operations into formulas, and
  `python3 tools/graph_to_typed.py <files>` turns a white-line graph into the typed form (types for kinds, a merge in
  front of a set_variable that appended, a `for` for a for_each over a count, formulas for vector_math nodes).

- **Nodes** are node tables of the registry: every operation (`procmesh::nodes`: make, curves, change, join, solids,
  copy, attributes, groups, out; curves are open polylines in a graph) and the game's own. A struct of the game code with
  `@GLT::procmesh::node` is a node (fields with `@GLT::procmesh::input` are its inputs, a `std::darray` of geometries
  for any number of links; the other fields its settings; `build` its result). A struct with `@GLT::procmesh::code` is a
  code node: its `run(g, index, ctx)` is called for every point (or primitive) of its input in its `group`. Both are
  registered by `register_all`, like generators.
- **Settings** are plain values or expressions (`graph::expression`): `$height * 0.5`, `(0, $height, 0)`,
  `@primitives < 500` (a detail attribute of the first input), `if($winch, 0.4, 0.2)`, `"row_" + $iteration`. A comma
  before a digit (outside brackets and texts) is a decimal point: `0,5` and `,5` are 0.5 (`graph::decimal_commas`).
  A setting that chooses among a few things is an enum field of its node (a boolean's `operation`: `intersect`, `union`,
  `difference`; an attribute's `owner`; a for_each's `over`): written as the alternative's name, listed by the editor
  (`field_info.choices`). A text setting is a name: of something the node makes, or with `@GLT::procmesh::names` of a
  group or an attribute its input holds, which the editor lists from what the graph's nodes make.
- **Values** flow too. A node says what it gives (`@GLT::procmesh::node{ .gives = ... }`): geometry (shown apart as
  `curve`, `points` and `field`, all geometry) or a value (`number`, `integer`, `truth`, `vector`, `text`). A value
  node's result is geometry holding its value in the detail attribute `value`, so it is cached and threaded like any
  result; `link 6 -> 7.y;` gives node 6's value to node 7's setting `y` in place of what is written there (converted as
  an expression's would be: a number spreads over a vector, a number rounds into an integer). Values link into settings
  only, geometry into inputs only. A `math` node works out a `formula` (`((x / f) + 0,5) / b`, `max(a, $size)`,
  `length(v)`, `dot(a, b)`, `cross(a, b)`, `normalize(v)`, `distance(a, b)`, `rotate_y(v, degrees)`, `append(list, x)`):
  each name it reads is a setting of its own (linked or written), an f64 unless `types` gives it another type
  (`"v: vec3<f32>, n: u32, heights: darray<f32>"`), and it gives what the formula does (`$size.y` reads a part of a vector
  parameter); `check_formula` tells when the names' types don't fit together and which to change, `math_value`
  works it out. The Values group makes and combines them (`math`, `compare`, `choose`, `random`, ...); their settings
  take values too, so they chain. Points without primitives are a list of
  places: `random_points`, `scatter` (on surfaces, with `N`), `points_on_curve` (with `N` along it, for copies that
  follow it), `jitter`, and `curve_through` (a curve through them in order). `props/path.gpgraph` in the tests: a line's
  places jittered into a spline, posts copied along it, their height one random number linked through a vector and
  a `math` node.
- **What it gives** is what its `output` node took. A run (`evaluate_graph`) keeps every step node's and data node's
  result in a `graph_cache` by a key of its kind, settings as worked out and inputs: the next run runs only what
  changed. Asked for another node's result, it gives that node's last result on the line.
- **Include nodes** use another procedural mesh asset as a node: `recipe` names a `.gpgraph` or `.gpmesh` in the
  content, and the asset's parameters are the node's settings (written by name like any setting, values or expressions;
  values link into them; those not written keep what the `.gpmesh` sets, else the asset's own default). Geometry linked
  into the node goes to the included graph's top-level `input` nodes by index. `program_in` (and `graph_table_in`)
  read the included assets from the content folder when the program is made; `program_of` doesn't, and its include
  nodes fail. An asset that can't be read, includes itself or goes deeper than 8 makes its node fail with why, not the
  program. The node's key mixes in its file's text, so a changed asset runs again; the editor builds open graphs that
  include a saved asset again, and entities rebuild when an included file changes (`variant_cache` stamps a graph with
  its includes' times). *To Edax* stops at an include node.
- **Enums** are assets (`.genum`, *Enum* in Content's new menu): a list of items, one per line (`item diesel "Diesel engines, each turning a propeller";`, the text after the name is its meaning; `#` lines are comments). Item names are words (letters, digits, `_`), each once. `parse_enum` reads one, `enum_text` writes it. A string parameter with `enum = "boat/propulsion.genum";` takes only that enum's items (Parameters shows a list of them).
- **switch** (Flow) is the visual `match`: one step in, its *value* (an item's name, linked or picked on the node) and a step out per item of its *asset* enum, in the enum's order (at most `switch_most`, 8). A value that isn't an item fails the node with why. The program reads every switch node's enum when it is built (`graph_program.enums`).
- **Output variables**: a local variable with `output = true;` is a result of the graph besides its geometry (`graph_result.results`, unset ones zero or empty). An include node of that graph gives each one as an output after its geometry, in the order the variables are written (`included_recipe.outputs`), cached with it: a diesel engine gives where its shaft starts.
- **ray_hit** (Values) is where a ray from `origin` along `direction` meets its input geometry (the `nth` place, no farther than `reach`; with `normal`: the normal of the polygon met), a vec3 for other nodes' settings; it fails when the ray meets nothing. `ray_hit(geometry, origin, direction, reach, nth)` in `procmesh::ops` does the same for Edax recipes.
- **Sequences** have 2 to 30 steps (`sequence_most`): a sequence in a step of another one gives more.
- **The default material** of a graph: `material = "game:boat_machinery";` in the `procedural_graph` block (`graph_asset.material`). Materials are the renderer's (`GLT::render::material_library`), not the graph's: a part only names one (the `material` node), and the default says what the editor's View draws the parts with that name none, or one the library doesn't have. An entity's own material component decides in a world.
- **Ghosts** the editor draws over the result: `ghost = (…)` in the `procedural_graph` block, `ghost_on_top = true;` to draw them through the geometry.
- **Texts** in settings may be written with or without quotes (`operation = intersection`).
- **for_each** pieces (`over`: primitives, parts, points, groups, count) are cached by their content: a piece that
  didn't change doesn't run again.
- **The node limit**: every node run counts, loops too; over `node_limit` (4,000,000 by default) the run stops with an
  error naming the node and the iteration it got to.
- **On entities** a `.gpgraph` is a recipe like a `.gpmesh` (`graph_table` makes it a generator table with its
  parameters as overrides); the variant cache runs graphs on threads of its own (`variant_cache.workers`).

## Terrain graphs

A terrain graph (`.gterrain`, "Terrain (graph)" in Content's Worlds) is a graph recipe like a `.gpgraph`: the same
file, runtime, nodes and parameters, opened in the **Terrain editor** (the Procedural mesh editor's window named
"Terrain …"). Nothing in it is for one kind of game: no sea, no sky. What a game wants to see while shaping its ground
(a water line, a space station's floor) is a node of its own graph shown as a ghost. A terrain is a `tile` (or a
`grid`) shaped by `brush` nodes (raise a hill, level a plateau, dig a basin or a channel only down, fill only up,
roughen with noise: smooth, ridged, billow or cells, warped; a radius of 0 covers all of it; a curve linked to its
`path` makes it follow the curve: a river, a road, a fairway; `wander` makes its edge wander in and out: coasts with
bays), with `falloff` nodes added up (`combine` add, `strength` above 1 for more) into a mask that makes a world-wide
noise brush stronger in some places than in others; coloured by an `attribute` formula from the height and the slope
(`@P.y`, `@N.y`), with what stands on it scattered as `instance`s (a `scatter`, a `group_attribute` keeping the places
that fit, an `attribute` giving each a `pscale`). Include nodes take `.gterrain` files too. The template is 4 x 4 tiles
of 256 m, 128 quads across each, a hill raised by a brush and roughened all over by a warped noise brush, the border
taken off after normals, coloured by height.

### Tiles

A big terrain is built in tiles (any graph can be; a `.gterrain` usually is). Its `tiles` block says how big a tile is
and which there are:

```
tiles {
    size = 512;
    first = (-6, -6);           // the lowest tile along x and z
    last = (5, 5);              // the highest: 12 x 12 tiles, 6 km
    gap = 24;                   // the editor: metres between the tiles shown
    preview = 8;                // the editor: an eighth of the cells across
}
```

- Tile (x, z) covers x · size to (x + 1) · size. Every run builds one tile (`context.tile`, a `tile_place`).
- The **tile** node (Make) is the grid of the tile being built, `cells` quads across, in the graph's world. Every tile's
  points lie on one grid through the whole world, so neighbours meet exactly. It has `border` quads more on every side
  in the group `border`: take them off with a `delete` after `normals`, and the normals match across the seam as well
  (the test checks heights and normals of shared points).
- Everything else works in the graph's world as it is: a brush at (1200, 0, -800) shapes whichever tiles it reaches.
- Settings read `$tile_x`, `$tile_z`, `$tile_size`, `$tile_seed` (whole, another per tile: a scatter's seed),
  `$tile_corner`, `$tile_center` and `$tile_detail` (1 in the game, the preview's in the editor: `count = $boulders /
  $tile_detail` keeps the preview light).
- Only the tile node's results are kept per tile; what comes after it has the tile in its key through its input, and
  what doesn't depend on the tile (an included boulder) is made once for all the tiles.
- A tiled graph's recipe has three more parameters, `tile_x`, `tile_z` and `tile_detail` (`tile_values`): an entity
  with those as overrides gets that tile, moved so the tile's middle is at the entity (`graph_program.build`).
- **The editor** shows every tile at once, `gap` metres apart and `preview` times coarser (View settings › Tiles; saved
  in the file); the nodes' traces are the first tile's. `graph_time --tiles` builds them the same way.
- **In the game** a `terrain_tiles` component ("Terrain tiles" in the Inspector) on an entity at the graph's world
  origin (usually a global one) makes the tiles around the observers (entities with `GLT::world::observer`, else the
  active camera), each as detailed as the nearest observer is near its square. The bands are in the Inspector:
  *Full detail within* (`near`, 1000 m: in full, colliding as the terrain says, with levels of detail when `levels`),
  *Middle detail within* (`middle`, 2200 m, `middle_detail` times coarser, 4) and *Far detail within* (`far`, 5000 m,
  `far_detail` times coarser, 16; 0: none). A tile keeps its detail until the observer is a tenth of the band (at least
  32 m) past its edge, so it doesn't flip on a border.
- Each tile is a global entity of its own (made_at_run_time: never saved) with a `terrain_tile` (its detail too) and a
  procedural mesh of the graph with the tile as overrides, filed in the World panel's folder *World panel folder*
  (`folder`, "Terrain"; empty: none). A tile changing detail stays the same entity and shows what it has until the new
  detail is built: the ground never goes away under the player.
- **World regions:** while *World regions from the tiles* (`fit_regions`) is on, the terrain puts a
  `GLT::world::region_grid` on its entity (a cell per tile, called after the graph's file, `archipelago_3_0_m2`, four
  tiles high) and the world plugin keeps the world file's grids in step with these components, for the entities placed
  on the land. Another graph (other tiles, another name) remakes them: the old regions go, the new ones come, and every
  entity of the world goes to the region it is in then (global when none holds it); save the world to keep it. The
  world file has the grid as an `automatic` block, so a game opens with the regions there:

  ```
  grid archipelago {
      origin = (0, 0, 0);         // the grid's middle: 12 cells of 512 m from -3072 to 3072
      cell = (512, 2048, 512);
      count = (12, 1, 12);
      first = (-6, 0, -6);
      automatic = true;
  }
  ```
- **Seams:** tiles built at different details don't meet exactly at their edges. A `skirt` node (Join) after the
  border is taken off hangs a wall below every open edge (`depth` metres, with the edge's normals, colours and
  material), which hides the cracks: `depth = 6 + 2 * $tile_detail;` in the archipelago.

### Areas

An `area_sequence` node (Flow) divides the work of a big terrain into areas: islands, or clusters of them. Each area is
a step line of its own (`area 0`, `area 1`, … named by `names`, a list split by commas), and a box (`from[k]` to
`to[k]`, x and z). A tile runs only the areas whose box reaches it (and a tenth of the tile around it, its border), so a
tile of open sea skips every island and builds in a few milliseconds; without a tile everything runs. The ground goes
through a geometry variable (`variable`, "ground" by default, declared in Variables): the node sets it to what is
linked into `source`, each area reads it (`get_variable`), shapes it and sets it again (`set_variable`), and the node's
output is what it holds after the last area, for the `completed` line (the rest: world-wide noise, normals, the border
off, colour, scatter). Make an area's box hold everything its brushes reach (radius, wander). To Edax writes each area
as an `if (GLT::procmesh::area_reaches(ctx.tile, from, to))` block.

```
start → tile → area_sequence (source: the tile) ─ completed → noise → normals → delete border → colour → output
                                                 ├ Home island:   get ground → brushes … → set ground
                                                 ├ Lighthouse:    get ground → brush → set ground
                                                 └ …
```

## Graph to Edax

*To Edax* in the Graph panel (or `graph_to_edax` and `write_edax_recipe`) writes a graph as an Edax recipe:
`code/src/mesh/<name>.edh/.ed` (a generator whose fields are the graph's parameters) and `<name>.gpmesh` next to the
graph, which the editor opens; the game code builds it. The code is ordinary code to read and change from then on, not
kept in step with the graph:

```
// raise: extrude
f32 raise_distance = cast::round<f32>((0.1f64 + (GLT::procmesh::graph_div(GLT::procmesh::graph_mod((each_lot_iteration * 7.0f64), 5.0f64), 4.0f64) * this.height)));
std::modeling::geometry raise = GLT::procmesh::run_node(GLT::procmesh::extrude_node{
    .source = move input_3,
    .distance = raise_distance,
    .inset = 0.05,
    .separate = true,
}, mut ctx);
```

- One statement per node in the order the graph runs them, its variable named after the node (its label, else its kind
  and id); a result read once more is copied, its last read moves it. Code nodes go through `run_code`.
- Expressions become f64 arithmetic (parameters as `this.name`, loop variables as locals; `graph_div` and `graph_mod`
  divide like the expressions, by 0 giving 0) and are turned into the setting's type the way the runtime turns them,
  so the recipe makes the same geometry to the byte.
- The white line is the order of the statements: for_each and while are loops (`loop_pieces`, `detail_truth`), a
  branch an if/else, an `output` a return, a local variable a local (`set_variable` an assignment), a `for` a loop
  over its count; data nodes are written where a step first needs
  them. A math node is its names as locals, then its formula as f64 arithmetic.
- A value linked to a setting is read from its node's result (`value_part`, `value_text`) and turned into the setting's
  type the same way (`props/path.gpgraph` converted gives the same 300 points and 272 primitives).
- What doesn't convert is told: an input's index written as an expression, a detail read with nothing linked, a
  vector joined to a text, a step node's result read outside the block it was made in, a math node whose names'
  kinds don't fit together.

## On entities

An entity with the component `GLT::procmesh::procedural_mesh` ("Procedural mesh" in the Inspector) shows what its
recipe makes:

| Field | What it does |
|---|---|
| `recipe` | the content's `.gpmesh` |
| `when` | *baked*: the `.gmesh` baked for its values (`<recipe>_<key>.gmesh` next to the recipe), built like *on load* while there is none; *on load*: built when the entity appears (and when it changes outside a running game); *live*: built again whenever it changes, also while the game runs |
| `overrides` | parameters set on this entity in place of the recipe's (name and text, as in the `.gpmesh`) |
| `seed` | 0 takes the recipe's |
| `levels` | levels of detail made by the mesh processor (the mesh_optimizer plugin) |
| `collision` | *none* leaves the collider alone; *box* (around the mesh), *convex hull*, *mesh* (its triangles, still bodies) set the entity's `GLT::physics::collider` shape; *recipe* takes the recipe's own collider pieces (a compound, below; without any its hull) |

- The mesh is a resident asset `procmesh:<key>` built on a worker thread; the key is the hash of the generator, the
  seed, the values set and `levels`, so entities whose values come out the same share one mesh. It is built again when
  the game code is built again or the recipe file changes (looked at every second). Until it is ready the entity keeps
  what it showed.
- **Sockets**: `GLT::procmesh::add_socket(mut g, "lamp", at, facing, up)` in a recipe (last: fuse and delete take
  unused points with them) names a frame on the mesh. A child entity with `GLT::procmesh::mesh_socket{ .name = "lamp" }`
  hangs there: its transform's local place is set to the socket, and follows the mesh when it changes.
- **Hanging pieces**: `GLT::procmesh::mark_hanging(mut g, "tyre", at, away)` (the *hang* node, Out) makes a part
  swing on the entity instead of being part of its mesh: a tyre on its rope over a boat's side. The piece's primitives
  get the text `hang`, its points where it hangs from (`hang_at`) and which way it may swing away from what it lies
  against (`hang_away`); `transform` and `mirror` move both with the points, so the piece is placed, copied in a loop
  and mirrored like any geometry. A build takes the pieces out of the mesh (`take_hanging`: one per name and place it
  hangs from) and gives each a mesh of its own (`procmesh:<key>~<n>`); the entity gets a child per piece
  (`hanging_piece`, `made_at_run_time`: never saved, made again when the world is loaded) that swings like a pendulum
  from where it hangs: pulled by gravity less how fast that place speeds up (it lags when the boat speeds up, swings
  out when it rolls), drawn back to where the recipe put it, damped, never into what it lies against and never more
  than 60° from where it rests (`swing_hanging`, every pass). Baking writes each piece's mesh beside the baked one
  (`<name>_hang<n>.gmesh`) and where they hang in a `.hanging` file. The Procedural mesh editor's preview shows them
  still, where the recipe put them.
- **Instances**: `GLT::procmesh::instance_copies(piece, points, group, "world/boulder.gpgraph")` (the *instance* node,
  Out: link the asset's include in as the piece) makes copies that become entities of their own: boulders on a
  terrain, crates on a quay. The copies' primitives get the text `instance` (the asset) and their points the copy's
  frame (`instance_at`, `instance_x`, `instance_y`, `instance_z`), which `transform` and `mirror` move along, so the
  graph and its preview show them. A build takes them out (`take_instances`: one per asset and place, a mirrored frame
  turned back into a turn) and the entity gets a child per instance (`instance_child`, `made_at_run_time`) with a
  `procedural_mesh` of the asset, seeded by its place (each boulder its own shape), built as the entity is (baked, on
  load, live) and colliding as its recipe says when the entity collides at all. They share variants like any entities:
  200 boulders of a few seeds are a few builds. Baking writes where they are in a `.instances` file.
- **Baking**: *Bake* in the Procedural mesh editor writes the recipe's own mesh and every variant the entities use as
  `.gmesh` files next to the recipe, the sockets beside each in a `.sockets` text file (`bake_variants`,
  `write_baked`). Entities that build *baked* load those and build nothing. Bake again after the code changed: a baked
  file isn't rebuilt by itself.
- **Colliders**: `GLT::procmesh::mark_collider(mut g, kind, cell)` in a recipe (the *collider* node, Out) makes polygons
  collider pieces: they stay in the geometry through merges, transforms, includes and booleans (a boolean keeps the
  marks, and what b adds to a marked part is marked too), are not drawn (`to_mesh` leaves them out) and become the
  entity's compound collider when its `collision` is *recipe* (`GLT::physics::collider_parts`, shape *compound*). Each
  connected part (as it was when marked; it keeps its own id, `collider_part`) is one piece of `kind`: the box around it
  (as it ends up), its convex hull (for moving bodies, a boat) or its triangles (a body with one is still). With `cell`
  > 0 its polygons are cut along a grid that size first and every cell is a piece: a curved plate becomes nearly flat
  hulls. A hull fills every hole and opening of what it is made of, so for what people walk in and through (decks,
  floors with stair holes, walls with doors, a skin) give `thickness` instead: every polygon becomes plates of its own,
  cut into convex pieces and pushed that far behind it (< 0: the way it faces); holes, doors and openings stay open. Cut
  holes before marking (a hull is made of a whole marked part). A mirrored or copied part keeps its marks and is a piece
  of its own. Make them from simpler copies: the *simplify* node (Edit, `merge_flat`) joins neighbouring polygons
  (normals within `angle` degrees, points off the plane no more than that angle bends, the same attributes) into one
  and drops the points where an outline goes straight; a few degrees joins a gently curved skin into few plates. The
  editor's View draws the pieces in orange (*Colliders*). Code gives an entity a collider from any geometry with
  `collider_parts_of(g, kind)` (its marked pieces, or every part as `kind`). Baking writes them beside the mesh
  (`<mesh>.colliders`: `box` centre and half extent, `hull` points, `mesh` points `|` indices; `read_colliders`).
- **Materials**: a `material` text that names a material (with a `:`, as `storm_keeper:boat_deck`, or a `.gmat` or
  `.gminst` path) fills that slot of the entity's `GLT::render::material` (add the component; slots with other names
  stay as they are), so a recipe can paint its parts with materials the game adds by `material_library.add_instance`.
  The editor's View draws them the same way.
- **In the game**: builds run on the variant cache's worker threads (`variant_cache.workers`), at most as many at once
  as there are workers (`max_running`); the rest start in a later pass. Taking finished builds and showing them on
  entities keeps to `pass_budget` (2 ms of the session's thread per pass; one of each always), the rest waits for the
  next pass (`deferred` counts it). An entity shows its old mesh until the new one is there. *live* entities build
  again while the game runs, *on load* ones keep their mesh. `waiting_meshes(world)` and `pending_builds(cache)` say
  what a loading screen waits for. The same code runs in a shipped game without the editor: Edax recipes come with the
  game plugin, graph recipes need only core.
- `update_procedural_meshes` runs in every session's pass (after the scripts, before the hierarchy places the
  children); `GLT::game::services.mesh_variants` is the cache the sessions share.

## Looking around

A generator with `.looks_around = true` in its `@GLT::procmesh::generator` gets the world around its entity in
`ctx.world` (`core/src/procmesh/world.edh`), in the entity's own space:

```
std::option<f32> floor = ctx.world.terrain_height(x, z);                  // the height fields' ground
std::darray<f32> grid = ctx.world.terrain_heights(points, 0.0);           // many at once
std::option<f32> sea = ctx.world.water_level(x, z);                       // calm level (water_surface: with waves)
std::option<GLT::procmesh::world_hit> hit = ctx.world.cast_ray(from, direction, reach);
std::darray<GLT::procmesh::world_thing> around = ctx.world.near(at, radius, GLT::procmesh::near_filter::colliders);
std::option<GLT::procmesh::surface_point> wall = ctx.world.nearest_surface(at, radius);
GLT::procmesh::light_sample light = ctx.world.light_at(at, normal);       // colour, brightness, sun, sky
```

- The world is a snapshot taken when the build starts: height fields, colliders (boxes, spheres, capsules, cylinders,
  hulls and meshes by their triangles), entities with meshes, lights or colliders, water volumes, the environment's
  ambient light. The entity and its children aren't in it.
- Light is worked out on the CPU: a shadow ray per directional light, 16 sky rays, point and spot lights by distance
  and range with a shadow ray each. The same world gives the same answer every run (the water's surface with waves
  is the exception: it is the waves of that moment).
- Its variant is the entity's own. In a session such recipes build one after the other, lower `build_order` first (then
  by entity), so later ones see what earlier ones made.
- Every query records the world box it read. When a collider, a mesh, a light or a height field changes inside one
  (a height field reports only the samples that changed), the entity builds again; a result that comes out the same
  stops it. Rebuilds caused only by other procedural meshes stop after `settle_passes` (8) in a row, with a note.
  A baked entity says "bake it again" instead.
- In the Procedural mesh editor a recipe that looks around builds in a *Test world*: a slope, a shore (water at 0), a
  dark corner (two walls and a weak lamp) or none; the View draws the test world and what the queries did.

## Geometry in short

```
mut std::modeling::geometry g = std::modeling::geometry{};
u32 a = g.add_point(std::math::vec3::make(0.0, 0.0, 0.0));
...
u32 face = g.add_polygon([a, b, c, d]);          // counter-clockwise seen from the side it faces
std::modeling::handle cd = g.add_attribute(std::modeling::owner::primitive, "Cd", 3, [1.0, 1.0, 1.0]);
g.set_vec3(cd, face, std::math::vec3::make(0.8, 0.2, 0.1));
u32 top = g.add_group(std::modeling::owner::primitive, "top");
g.set_in_group(top, face, true);
```

Operations that take a group name work on its elements (`""`: all). Attributes and groups follow every change. The
outputs read `N` (normals), `uv`, the colour `Cd` (3) and `Alpha` (1) of a vertex, point or primitive, and the
primitive text `material` (the mesh's slots).

## The operations

| Module | What |
|---|---|
| `std::modeling` (ops) | makers (box, grid, tube, circle, line), transform, merge, extrude (and in `procmesh::edits`: `solidify`, a surface made a shell, `thickness`, `offset` -1 to 1 for where it lies, `even` thickness; `extend_border`, a surface's open borders on a plane carried straight on past it along the surface, so a half hull's keel and stem go past the middle and a solidify cut at the plane mirrors without a seam), inset, reverse, mirror, fuse, triangulate, delete, normals, box and planar UVs, materials, groups by box and by normal |
| `std::modeling` (curves) | curves (`polyline`, `circle_curve`, `arc`, `rectangle`, `spline` through points, `bezier` through points with in and out handles, `spline_through` spline points: `spline_point` with its handles, `collinear` and `equal_magnitude`, held together by `held_together`, handles not set flowing naturally by `flowing`), `resample`, `resample_by_length`, `extend` (made longer in a straight line at its ends, on the way it runs or a direction given), `transformed`, `frames_along` (no twisting), `curve_of` a primitive, `section` (a surface cut by a plane: curves with the surface's normals as `N`), `leans_toward` (how far a sweep leans its profile at each point so it lies on a surface); shapes: `polygon`, `h_beam` (an H beam's profile, flat on the surface or `turned` to stand on it; its node takes the depth and width as one `size`), `sweep` (a profile along a path: caps, taper, twist, `lean`), `loft` (through sections: a hull through its frames), `network_surface` (through stringers and ribs crossing each other: Coons patches between them), `revolve` (around y: buoys, bollards, masts), `sphere` |
| `procmesh::edits` | `bevel` (chamfered edges), `subdivide` (Catmull-Clark), `copy_to_points` (turned by `N` and `up`, sized by `pscale` and per axis by `scale_x`, `scale_y`, `scale_z`), `array_along` a curve, `ramp` / `ramp_color` along a direction, `ramp_curve` (an attribute shaped by a profile curve), `noise_attribute`, `displace_by_noise`, `color_group`, `curvature_attribute` (how sharp an edge each point is on: convex towards 1, concave towards -1), `distance_attribute` (how far each point is from another geometry, at most a reach; a uniform grid of its triangles), `formula_attribute` (an attribute of points, vertices or primitives from a formula: `@P`, `@N`, `@index`, `@name` of any number attribute, `$a` to `$d`), `falloff_attribute` (a strength near a place, fading to 0 at a radius, measured square to an axis, set, added, maxed, mined or multiplied into what the attribute holds), `brush` (points near a place, near a curve's segments (`segments_of`) or all of them, moved along a direction: `raise` by an amount, `level` to a height, `dig` only down to it, `fill` only up to it, `noise` of a `noise_kind`, warped; weighted by a falloff whose edge may wander and an optional mask attribute; split over the workers), `noise_at` (smooth, ridged, billow or cells noise at a point), `instance_copies` (copies that become entities, see On entities), groups `group_by` (any lambda), `group_every`, `group_by_attribute`, `uv_cylinder` |
| `procmesh::output` | `to_mesh`, sockets, hanging pieces, instances |

Profiles for sweep and revolve lie in the XY plane (x to the side or out from the axis, y up). Sweep, loft and revolve
give their shapes texture coordinates (u around the profile, v along the path in metres times `uv_scale`; revolve's v
goes round from 0 to 1) and turn closed shapes to face out; call `normals` after.

```
std::modeling::curve keel = std::modeling::spline([bow, mid, stern], 8, false);
std::modeling::geometry rail = std::modeling::sweep(std::modeling::circle_curve(0.04, 8), keel,
    std::modeling::sweep_settings{ .caps = true });
std::modeling::geometry posts = GLT::procmesh::array_along(post, keel, 0.8, std::math::vec3::unit_y());
std::modeling::geometry hull = GLT::procmesh::subdivide(std::modeling::loft(frames.as_span(), true, false, 1.0), 2);
```

A rib that follows a hull: `section` cuts the hull at a plane and gives each piece as a curve whose points carry the
hull's normal there as `N`, turned so the profile's x points away from the side the hull faces (inward for a hull
facing out). `leans_toward` works out, from those normals and the sweep's frames, how far to lean the profile at each
point (its x moves by `lean` times its y) so the profile's line x = 0 lies on the hull, and `sweep_settings.lean`
takes that list; the `sweep` node's `follow_surface` does the same with the path's `N`. Seen along the cut's normal the
beam stays square to it, while across it the beam follows the hull as it curves. Everything the nodes use is public,
so a script can build its own beam the same way, or change the lean list or the profile first:

```
std::modeling::geometry cut = std::modeling::section(hull, std::math::vec3::make(7.0, 0.0, 0.0), std::math::vec3::unit_x());
std::modeling::curve path = std::modeling::curve_of(cut, 0);
std::modeling::handle n = cut.find(std::modeling::owner::point, std::modeling::normal_name);
mut std::darray<std::math::vec3> normals = default;
for (u32 p : 0..cut.point_count()) { normals.push(cut.get_vec3(n, p)); }
std::modeling::geometry rib = std::modeling::sweep(std::modeling::h_beam(0.18, 0.12, 0.02, 0.015, false), path,
    std::modeling::sweep_settings{ .up = std::math::vec3::unit_x(), .caps = true,
        .lean = std::modeling::leans_toward(path, std::math::vec3::unit_x(), normals.as_span()) });
```

The sweep's `up` should be the cut's normal, so the beam's web lies in the cut plane. `h_beam(height, width, flange,
web, turned)` reaches from x = 0 to `height`: not turned, one flange lies flat on the surface at x = 0 and the web
stands up from it; turned, the H is turned by 90 degrees, both flanges stand on the surface with their ends and the web
runs across between them, so from inside the hull you look into the H. A script can make any other profile
(a T, an L, a channel) as a closed `curve` in the XY plane and sweep it the same way.

## Solids and distance fields

`boolean(a, b, op)` cuts two shapes against each other: `union_of`, `difference` (a without b) and `intersection`.
Closed meshes facing out are solids. For a union each input is one shape: two boxes merged into one geometry overlap
and aren't one, so join them with a union first. For a difference or an intersection both inputs may be many shapes
merged, even overlapping: each connected part (primitives sharing points) of the first is cut on its own, and the
second's parts cut it one after another (a difference) or each keep what is inside them (an intersection). An open part
of the first (a surface such as a floor) is only trimmed. An open part of the second (a hull's skin, a floor, a plane)
cuts like a knife: a difference throws away what lies behind it (the side its faces face away from, as the inside of a
solid lies behind its faces) and an intersection keeps only that; beyond where it ends it is as if it went on, the
nearest of its faces deciding the side. So ribs poking through a floor are cut off by an intersection with the floor
(facing up: below is behind), beams poking out of a hull by an intersection with its skin (facing out), and a half hull
is cut at the middle by a plane facing +z. A solid a knife cut isn't closed again there. `boolean_hulls(a, b, op,
margin)` cuts with convex hulls instead (`hull_cutters`): for each part of the first, of each part of the second only
the bit inside the part's bounds (grown by `margin`), as its convex hull. A floor beam crossing a rib loses just where
they meet, a pipe through a beam leaves a hole, a U channel around it takes what it holds, and two ribs can cut each
other (each the other's second). `convex_hull(points)` is the closed convex mesh around points (the `convex_hull` node
of a geometry's points); the `boolean` node's `hulls` and `margin` choose `boolean_hulls`. A face that
can't be in the result where it lies (one of the second outside the first's bounds; for an intersection also one of the
first outside the second's) is dropped, a sliver the cutting tree got wrong between faces that are nearly in one plane. Kept are positions, texture coordinates, materials and colours; faces the other
shape only passes by come out whole; flat faces that bend inwards (a loft's cap through a curve with a dent) are cut
into triangles first, since the cutting tree needs convex faces. The cut faces are sealed afterwards: corners closer than a millionth of the size
are welded, a corner is put into every edge that a neighbour has one on (no T-junctions), and the pieces of one
face are joined again where their outline is one loop. So every edge has two faces and bevel, inset and the edge
tools work on the result.
Normals after. `volume_of` measures a closed mesh.

A distance field (`sdf`) is a small program of shapes and how they meet, measured anywhere with `sdf_distance` and
made into a mesh by `mesh_sdf(field, cell)` (surface nets on a grid of `cell` metres around `sdf_bounds`: quads, closed,
smooth normals from the field, at most 192 cells a side). Shapes: `sdf_sphere`, `sdf_box` (rounded corners),
`sdf_capsule`, `sdf_torus`, `sdf_cylinder`; `sdf_combine` joins two with a union, difference or intersection, `smooth`
metres round where they meet; `sdf_moved` moves, turns and scales one; `sdf_noisy` pushes the surface in and out by
noise (the same seed, the same rock).

```
std::modeling::sdf dome = std::modeling::sdf_sphere(std::math::vec3::make(0.0, 0.9, 0.0), 1.0);
std::modeling::sdf spur = std::modeling::sdf_capsule(std::math::vec3::make(0.4, 0.5, 0.2), std::math::vec3::make(1.3, 0.3, 0.6), 0.35);
std::modeling::sdf rock = std::modeling::sdf_noisy(std::modeling::sdf_combine(dome, spur, std::modeling::boolean_op::union_of, 0.35),
    0.18, 0.55, 4, 3);
std::modeling::geometry g = std::modeling::boolean(std::modeling::mesh_sdf(rock, 0.05), std::modeling::tube(0.22, 0.22, 4.0, 24, 1, true),
    std::modeling::boolean_op::difference);
```

In a graph the *Solids* nodes do the same: `boolean`; `sdf_sphere`, `sdf_box`, `sdf_capsule`, `sdf_torus`,
`sdf_cylinder`, `sdf_combine`, `sdf_transform`, `sdf_noise`, which pass a field along (as the detail text `sdf`), and
`sdf_mesh`, which makes it a mesh.

## Test

`edaxc test procmesh_solid_test` in `core/`: booleans of two unit cubes overlapping by half (union 1.5, difference and
intersection 0.5), two cubes apart keeping their twelve faces whole, a slab with a tube drilled through it (the volume, materials and uv kept); fields: a sphere's volume
within 2 % and its points on the surface, a smooth union bigger than a sharp one, a box without a sphere, moved and
scaled fields, noise the same every run, the text form read back; and a graph of Solids nodes making what the code
makes; sealing: a difference and a union of two boxes and a corner cut out of a cube have no open edge, the right
number of faces and volume, and stay closed after a bevel; an L-shaped prism (concave caps) cut by a slab keeps
nothing outside the L. A sphere of radius 1 at 5 cm cells (7502 quads) meshes in about 20 ms in a debug build.

`procmesh_graph_test` covers include nodes (a parameter written, linked and left to its default, geometry handed to
the included graph's input, a missing file told at its node, a changed file run again, an asset that includes itself,
*To Edax* refusing) and `ramp_curve` with copies sized per axis.

`edaxc test procmesh_graph_test` in `core/` (also the game's side: twelve variants with two building at once and one
shown per pass, all built once; while the game runs a live entity builds again and shows the old mesh meanwhile, an on
load one keeps its mesh): expressions, waves, keys, the cache and the budget; the nodes' tables; a
graph read and written back the same that makes exactly what the same recipe in Edax makes (with a parameter set too);
for_each (the same geometry as the code doing it, on one thread and on four), while, the node limit with the
place it stopped; a flat line in place of a subgraph, a node in a loop body as the target, a code node and a game node; the cache (a second run runs
nothing, a changed setting runs only what follows it); a problem at its node; a graph on entities with an override.
A loop over 1024 quads (3075 node runs) takes about 60 ms on one thread in a debug build.
Values and points: five values linked to settings read and written back the same, a random height the same every run,
posts that tall at every place along a jittered spline, a number spread over a box's size, a chain of math and a
comparison, and geometry linked into a setting refused. Formulas: their names in order with their kinds, a decimal comma,
a type added and taken away, what they give, a name of the wrong kind found, and `((x/f)+0,5)/b` and a vector formula
worked out in a graph.

`edaxc test procmesh_convert_test` in `core/`: a graph with every kind of node, parameter and expression (loops on
the white line, a branch with two outputs, a math formula, a code node, a game node, details) converted: the text is the code compiled into the test (between its
markers: when the converter changes, the test prints the new code to paste there), and that code makes the graph's
geometry to the byte with its defaults and with every parameter set.

`edaxc test procmesh_test` in `core/`: the geometry's bookkeeping, every maker and operation on closed shapes (still
closed, facing out, the volume and counts right), the mesh output, generators (parameters by reflection, assets read
and written, the same seed giving the same geometry, the step limit, cancelling, failing), the Content template, and a
timing: a 100 by 100 grid with every other square extruded and inset, normals, uv and triangulated (60,000 triangles)
takes about 14 ms in a release build.

## Timing a graph

`graph_time` (`core/tool/graph_time.ed`; `edaxc build graph_time --mode=release` in `core/`, then
`build/graph_time/release/graph_time`) builds a `.gpgraph` without a window, as the editor does, and prints where the
time went:

    graph_time <content folder> <graph's path in it> [--runs N] [--threads N] [--node ID] [--top N] [--obj FILE]
               [--tile X Z] [--tiles] [--detail N]

Per run: the total, the node runs, the points and primitives and the bounds; after the first run the hanging pieces
(name, where they hang, which way they swing away) and how many instances of which asset; after the last the slowest
nodes (time, how often they ran, id and title) and how much of the total the nodes took (the rest is running the
graph: pulling, settings, variables).
`--runs` builds it again (the first run also reads the included graphs), `--threads` sets the workers the nodes may
use (default: all; 1 none), `--node` builds up to that node only, `--top` lists that many nodes (0: all) and `--obj`
writes what the last run made as an OBJ file to look at elsewhere. A tiled graph builds its first tile, or `--tile X Z`;
`--tiles` builds every tile once with one cache, as the editor does, and prints each tile's time, points, instances
and heights (`--obj` writes them all where they are); `--detail` makes them coarser as the editor's preview. For
Storm Keeper's tug: `graph_time ../../game_idea/storm_keeper/content boat/boat_exterior.gpgraph --runs 3`.

## Wear masks

Materials that wear (Storm Keeper's `game:worn_paint`) read where to wear from the mesh's colour. A graph bakes it at the
end: `uv_box` (texture coordinates in metres, for the material's chips and scratches), `curvature` (edges and folds),
`distance_to` the deck (how high above it a wall is), then `attribute` writing `Cd` from them, for instance
`(1 - clamp((@curvature - 0.35) * 2.5, 0, 1), 1 - (1 - clamp(@deck / 0.7, 0, 1)) * (1 - abs(@N.y)), 1 - clamp(-@curvature * 1.5, 0, 1))`.
Masks live on the points, so a big flat face needs points near its edges: an `inset` gives it a band of its own.

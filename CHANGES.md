# Gluttony changes (2026-12-26)

## Frame spikes, animation files that open, cones and limbs, graphs in order (morning)
Nothing was committed. **Build and install edaxc first** (its standard library changed), then the engine. The first build takes longer than usual.

- **Opening animation files:** graph, clips, skeleton, blend space and bone map looked the same in Content, and a double click on clips (`.ganim`) or a skeleton (`.gskel`) did nothing without a word. Each has a picture of its own now, the tooltip names the
  type, clips and skeletons open in a window to look at, and what nothing can open says so. A file picker shows an icon that opens what is picked.
- **Cone:** node *Cone* (with a top radius: a frustum). For soft shapes *Cone (SDF)*, *Ellipsoid (SDF)*, *Limb (SDF)* (a line of oval cross sections, one skin: bodies, legs, fins) and *Mirror (SDF)*. *Combine (SDF)* takes any number of shapes. Formulas have `noise` and `smoothstep`.
- **Graphs in order:** *Tidy up* in every graph with steps, by the layout of Storm Keeper's boat: a line for each part, its steps from left to right, values under the step that uses them. `graph_tidy <content folder> [--skip <folder>]` (new tool in core)
  does it for a project and writes only graphs that make the same as before.
- **Preview of a dense mesh:** its edges stay off until asked for; they covered it.

### Speed, from the trace of 03:04
- **Turning boats:** turning the stirred water took 37 to 44 ms in single frames. Eight times as fast now (41.6 before, 5.4 ms now, for 65,536 cells on the machine here).
- **Debug builds:** the engine's core and the plugins editor, realistic_sky, world and screens are optimized in debug builds too, as most plugins already were. To step through a file in a debugger, give it `@std::optimize{ .level = std::build::optimization::none };`.
- **The first picture and Play** waited up to a second for pipelines made one after another. All that a frame misses are made at once on several threads.
- **Play** made the collision shapes of all rocks and boats again (524 ms). Sessions share them now (`physics_plugin::made_shapes`).
- **Shadows of the sun:** what is smaller than a texel of a cascade isn't drawn into it, meshes are as coarse there as its texels allow, and the farthest cascade is drawn every third frame.
- **Trace:** *events* is split up, for the rest of its spikes.

**Checked** on a software GPU: opening each kind of animation file, *Tidy up* and the previews by hand, all animals in pictures, the Vulkan validation layer with the new shadows (one message, older than these changes), Storm Keeper's code built with the new graphs, all tests. **Not checked:** the laptop, so none of its frame times.

## Animation graphs, and the search for the GPU's hang (night)
Nothing was committed. **Build and install edaxc first** (its standard library changed), then the engine. Delete `core/test/graph_test.ed` (its tests are in `animation_graph_test.ed`, for the new graph).

- **Animation graphs** (`.ganimgraph`): nodes that hand a pose on, state machines in them, conditions and changes of a transition as graphs of their own, blend spaces in one, two and three dimensions, inputs (animations too), outputs, triggers and events. The first
  graph format and its runtime are gone. Why it is built like this, and how to make one: `docs/roadmap/animation.md`; the windows: `plugin/editor/README.md`.
- **One graph for many animals:** the script gives the graph its values, the animations among them: nodes *Animate*, *Fire animation trigger*, *Get animation outputs*, *On animation event*.
- **Animations of one skeleton on another:** bone maps (`.gbonemap`) with an editor of their own.
- **Bones in mesh graphs:** *Bone*, *Bones along*, *Bind to bone*. The mesh is skinned by itself; *Export* writes the skeleton beside it.
- **Clips from a graph:** *Bake* in the preview, or the tool `animation_bake` for a list.
- **Fixed on the way:** the animator let go of a clip's file and read it again whenever nothing else held it.
- **Memory races between passes** that a validation run found are fixed (in Edax's render graph and UI). Two of the renderer's compute shaders now have an upper bound for loops whose length they read from memory. Either can hang a GPU; that one of them was
  the laptop's hang is not proven.
- **The next lost GPU says where:** `forward+: the GPU was lost in the pass ...` in the log.
- **Fixed: the eye was sometimes another camera's.** What the renderers work out relative to the eye (whether it is under water, the sea's waves and rings, distances) took the world's active camera, also where the picture was another's: the editor's flying camera. So
  in the Scene, under water looked like above it, and the sea was drawn for a place far away (`world::view_space::of_camera` asks `render::view_camera` now).
- **Fixed: a white line at the horizon under water.**
- **A quick Ctrl+C in a graph** in a slow pass put a comment around the nodes too.

### Speed on the laptop, at the same look
The trace of yesterday says that without rays the water's surface took 8 of about 13 ms of the GPU. Its driver's compiler (Mesa's for Intel) now runs here on a pretended Meteor Lake GPU, so its shaders can be looked at without the laptop.

- **The sea's surface:** the long waves come with the mesh, a pixel only adds the ones too short for it (it added all 22). Waves and ripples too small to see from there end the sum. Counted, not measured: about a third less work for a pixel at 30 m.
- **Everything seen through water:** nothing is worked out for a surface behind so much water that less than a thousandth of its light gets through (the deep sea floor), nor for the sky there. The way through the water comes from the surface as it is drawn, not from the waves once more.
- **Opaque surfaces:** the shader is about 40 % shorter for that GPU and no longer runs out of registers (the shadows' filter was in it ten times).
- On the software GPU here, looking over the sea: the opaque pass 65 before, 50 now, the water about the same (it can't skip a part of a shader, a real GPU does). Pictures before and after with the waves stopped: the same but for the foam, which moves.
- If that isn't enough: *GPU budget* in the Game settings window (Renderer, Resolution) lowers the resolution by itself while a frame takes longer than that.

**Checked** on a software GPU: the editors by hand (graph, states, transitions, blend spaces, bone map, baking, saving, copy and paste, a new graph from *New*), all nine fish in the game from one graph, the Vulkan validation layer while the camera dives through the surface and while
things splash (nothing but a message known to be wrong), all tests. **Not checked:** a real GPU, so neither the hang nor the laptop's frame times.

# Gluttony changes (2026-12-25)

## The freeze on the laptop (night)
Nothing was committed. **Build and install edaxc first** (its standard library changed), then the engine.

- **What happened:** on the laptop's built-in GPU (Intel Arc Graphics) the ray traced lighting took 50 to 200 ms a frame, everything else together about 15 ms. While the world loaded one frame took so long that the driver gave the GPU up
  (`-4`, device lost). The engine didn't notice and went on waiting for it, up to a minute at a time: the freeze.
- **Traced lighting stays off on GPUs built into a processor,** whatever the settings say (they come from the PC through the repository, and stay as they are). The settings window says why. `GLT_TRACE_ON_INTEGRATED=1` in the environment
  switches it on anyway. One check: `path_tracer::live_tracing_problem`. The path tracer as a renderer of its own can still be chosen there.
- **A lost GPU ends the engine at once:** an error in the log says so, the edited world is saved, the engine closes. Before, it froze. Nothing can be drawn after such a loss without making everything on the GPU again.
- **Loading no longer blocks the main thread:** a graph with all it includes was read and put together again for every single tile and variant, 600 to 700 ms in each pass on the laptop. Now it is read once per graph and shared by all its builds, until one of
  its files changes (files further down count too now, and enums).
- **Fixed:** after a change to an included graph only as many entities were built again as there are threads; the others kept the old mesh.
- **Checked** on a software GPU: the loss of the GPU played through (closed cleanly within a second, world saved); samples of the main thread while loading: reading graphs in 1 of 45 instead of nearly all; all tests. **Not checked:** the Intel GPU itself.

## The sea's cost, static meshes with levels of detail, billboards, and a crash while loading (evening)
Nothing was committed. **Build and install edaxc first** (its standard library changed, one fix of it is the crash's), then the engine.

- **What the two traces said:** the 128 ms of rays were mostly the **sea's**, not the plants'. Where plants filled the view the rays took 8 ms, where water did 40 to 128 ms;
  drawing the water itself took 10 to 20 ms. The plants cost the rest: 13 ms a frame on the render thread and up to 22 ms on the GPU.
- **Water shader:** it copied its waves, ripples and the storms' waves into arrays, more numbers than a GPU has registers for, so they went to slow memory for every pixel and every vertex. Now each wave is read
  when it is needed (`parameter_at` in the material contract). Its breakers cost a fraction of before. Compiled for a real GPU (AMD's compiler, offline): 22 KB of slow memory for each group of pixels before, none now.
- **Rays and water:** a ray asked every wave it passed whether it had a hole there, with the whole shader each time; it doesn't any more. The shader for rays leaves out foam, breakers and wakes (`LIGHTING_RAY`: 7,900 instructions before,
  1,200 now). What the sea mirrors is looked for without the sea in the way, and no shadows are traced on a sea floor too deep to be seen.
- **Each mesh once:** both renderers kept a mesh (and the rays' structures) per entity. A wood of a thousand trees of four kinds is four meshes now (`GLT::render::shared_meshes`). The rays use levels of detail too.
- **Procedural meshes export as normal static meshes:** *Export* in the graph's and recipe's window, with variants (a seed each), levels of detail with their triangles and distances (worked out, or the graph's, or typed in), collider pieces, billboards.
  Exporting again keeps the asset. `mesh_export` (new tool in core) does it for a whole list. Instances take `.gmesh` files, `oak_#.gmesh` with a number of variants for several.
- **New nodes** (group Levels): `lod` (this is level n, from so many meters on), `lod_only`, `reduce` (fewer triangles), `billboard` (a picture from an angle; gives the direction too), `atlas` (billboards stitched together: a card that shows the right one from
  every side). The View of the graph window shows each level.
- **`engine:impostor`:** the material of such a card: normals, so it is lit like the tree, and mip levels.
- **Textures** (`.gtex`) are kept as PNG inside; old files are read as they are.
- **A crash while loading, fixed in Edax:** the graphics memory of something let go of could be handed out again while a frame that used it was still being recorded. It is most likely also the crash of last time, whose cause wasn't known.
- **Checked** on a software GPU: 18 starts without a crash (about 8 of 10 crashed before, with traced lighting); old and new pictures of the sea at the same moment and of the islands side by side; the export window by hand; all tests.
  The same view of the islands: render thread 11.8 ms before, 4.2 ms now; drawing 671 ms before, 150 ms now; the rays' structures 268 ms before, none in a still view now. Rays low over the sea: about 40 % less, where slow memory costs nothing.
  **Not checked:** a real GPU, so no frame times.

## Graphs as YAML, and life for Storm Keeper's islands (day)
Nothing was committed. **Build and install edaxc first** (its standard library changed), then the engine.

- **YAML instead of a format of our own:** procedural meshes and terrains (`.gpgraph`, `.gterrain`, `.gpmesh`), enums (`.genum`), script graphs
  (`.gscript`, they share the document) and the text files beside a baked mesh (sockets, colliders, hanging pieces, instances), all with
  `std::serialize::yaml`. They were no binary files before, but nothing else could read them. Files of before are read as they are and become YAML when saved;
  `graph_yaml <content folder>` (new tool, `edaxc build graph_yaml` in core) rewrites all of a project at once. Still binary: a baked mesh's vertices and a world's entities.
- **New node `drop`:** points put onto a surface along a direction, the same places on a coarse and a fine tile.
- **`instance` has `variants`:** so many different ones share their meshes. Before, every copy had a mesh of its own: 400 boulders were 400 meshes.
- **Graphs in graphs are cheaper:** what only shows how copies look is left out when the game builds (`context.for_entity`), assets included deeper down are made once
  for all tiles, and the ground isn't hashed again for each include. A tile with 25 scatters takes 0.37 s in the game; 1.2 s with the hashing.
- **A world that stands still costs nothing:** the pass over procedural meshes took 1.4 ms with 2,100 of them every frame, now 0.02 ms (debug build).
- **Meshes appear together, not one by one:** the 2 ms a pass may spend on new meshes counted the search through all entities too. With 4,500 of them nothing was left
  and one mesh appeared per pass; now the work alone counts: all 4,500 within about 60 passes.
- **Copies always have levels of detail** (with the mesh optimizer plugin), whatever the terrain's own switch says. A mesh that can't get any stays as it is.
- **`attribute`** can read the old value of what it sets, as its description says.
- **`graph_time --entity`** measures a build as the game does it.
- Fixed in Edax: merged parts that turned black.
- **Checked:** all graphs of Storm Keeper that were at hand say the same after the change (compared setting by setting); all tests of core and the plugins, the game's build, the editor with the islands
  on a software GPU (a frame there takes about 1.7 times as long as without the life). **Not checked:** a real GPU, so no frame times.
  The editor crashed once while loading, in one of about 100 starts; it never came back, with or without a debugger, and the cause isn't known.

## Weather and seas in places, lightning, wet ground (night to 25 December)
Nothing was committed. Build the engine again (edaxc is unchanged). Storm Keeper's files were not touched.

- **Weather area** (new component of the sky plugin, for any entity): another weather inside a circle or an outline, with a transition in meters
  and one in seconds. A storm over an island is seen from tens of kilometers away: its towers, the rain under them, its lightning. A small area's storm is lower than a large one's. An outline goes
  through *Outline points*, child entities that you move in the Scene (it gets six to begin with). Lines in the Scene show the edge and the transition.
- **Sea area** (new component of the water plugin): the same for the sea. The two plugins know nothing of each other: a stormy sky doesn't raise the sea.
  Put both components on one entity for a storm with its sea. The waves run through an area's edge without a seam, and what floats feels them.
- **Several areas:** those that differ by less than a tenth are one and never add up; of others the one changed or switched on last counts, and
  comes slowly over it. Moving an area is no change. The order is saved. Shared by both plugins: `core/src/world/area` (`GLT::area`).
- **The wind** can differ by place (`GLT::wind::by_place`): a weather area has its own.
- **Lightning:** as often as the weather says (*Lightning*, flashes a minute; the storm preset has four). Bolts and flashes inside the clouds light clouds,
  rain, haze and the world. *Game settings, Sky, Lightning* makes it fainter or switches it off.
- **Rain on the sea:** rings and crowns of the drops close by, specks further off, in sheets that sweep with the wind.
- **Spray off the crests** from 12 m/s on, all of it at 24 m/s.
- **Wet ground:** what the rain reaches gets dark and glossy, puddles fill and mirror the sky, drops ring in them, water drips from the
  edges of roofs; under them it stays dry. It dries over minutes. In both renderers, for every opaque material, with nothing to set up.
- **High clouds:** *High clouds* in the Weather: veils and feathers of ice nine kilometers up. **Every world with a sky has some now** (a quarter on a clear day; 0 takes them away).
- **Beams of light** in the haze between clouds (Forward+).
- **Path tracer, additive materials** only add their light now, as in Forward+. They took light before: with opacity 1 one hid what was behind it and threw a shadow.
- **In the core:** `GLT::area`; `wind::by_place`, `prevailing_at`, `speed_at`; `water_places` in the water's volume; `frame_builder::wet_surfaces` and the contract's `make_wet`; `sun_shade`'s
  `beams`.
- **What it costs when it isn't there:** without an area the clouds take the same steps as before; a dry pixel makes one comparison; the
  spray's and the drips' meshes are hidden; the beams are left out where they couldn't be seen. Against yesterday's state on a software GPU (1280 x 720,
  whole frames, only the ratio says something): rain 253 to 256 ms, a clear noon 174 to 208 ms (its high clouds), fair weather 914 to about 1000 ms. A storm
  in view over a clear world: 260 to 310 ms.
- **Checked** on a software GPU: pictures of storms at 5, 20 and 50 km, from their edge and inside, by day, at sunset and at night; wet ground in both renderers by numbers; the
  editor with an outlined storm over Storm Keeper's island; new tests for areas, seas, lightning and wetness; all tests of core and the plugins.
  **Not checked:** a real GPU, so no times, and how it all looks in motion at full speed.

# 2026-12-24

## The clouds' edges hold still (night)
Written straight into `~/workspace/Gluttony`. Nothing was committed. Only `plugin/realistic_sky` changed.

- **Flickering edges, two causes:** with a GPU budget Forward+ changes its resolution in small steps, and every step that gave the
  clouds' picture another size threw away what the last frames had collected: raw noise for a moment, again and again. Now the
  last picture is read at the size it was drawn with. And what the last frames had seen was cut at once to what this frame's few samples
  saw, which miss a thin edge now and then: now it fades out over some frames, and the mean is taken over more samples.
- What appears from behind a wall or a hill still starts anew, so nothing trails behind it.
- **Measured** on a software GPU, still camera: the changes from frame to frame are 3 (wind) to 6 times (no wind) smaller at a fixed resolution, 5 times
  with one that changes every 8 frames. No ghosts at 1.5 degrees of turn a frame. The picture test checks it (it fails with the old version).
  Not checked on a real GPU.

## Clouds, and no hitch at the first change of the weather (evening)
Written straight into `~/workspace/Gluttony`. Nothing was committed. Build the engine again (edaxc is unchanged).

- **The hitch at the first preset with rain or snow (2.5 and 2.8 s in the trace):** a material that a world shows for the first
  time joins the ray tracing pipeline, and the driver then builds the whole pipeline again, on the frame's thread. Now only the
  first pipeline is made there. Every later one is made on a thread of its own while the rays go on with the old one; what has the
  new material stays out of the rays until then (it still casts its shadow if it is opaque). Rain and snow also no longer wait for
  the first drop: their entities exist as long as the world has a Weather, so their shaders are compiled while the world loads.
- **Volumetric clouds** (`plugin/realistic_sky`: `src/clouds`, `shader/cloud*`): a layer between the weather's cloud base and top, shaped
  by its cover and kind (flat, heaps, towers), drifting with the wind at its height. The sun, the moon and the sky light them, the
  camera can fly through and over them, mountains stand in them, and they shade the world: sea, land and everything on it.
  Water and other smooth surfaces mirror them, and a covered sky's light is grey by itself.
- **What they cost:** every frame a quarter of the texels of a picture of half the image's width and height is marched, only after
  the scene's depth is known (a view that ends at a wall costs nothing), and put together with what the frames before saw.
  *Game settings, Sky, Clouds*: off, low, medium, high (high is the default; low for the laptop).
- **The interface between plugins and renderers grew for it** (`core/src/render/feature.edh`), without a renderer knowing about clouds: a
  pass that runs after the scene's depth (`after_depth`), a picture laid over the scene by its distance (`lay_over`), a shade on
  the first directional light (`shade_sun`). A sky material is told whether clouds come on top by themselves (`sky_input`'s
  `laid_over`). This replaces the general march through "media" the roadmap had planned: a march that knows it
  draws clouds is several times cheaper (`docs/roadmap/render_features.md`, F2 and RF6).
- **In the path tracer** the clouds are part of the sky (from their table, 512 x 256), with the same light and the same
  shade: right from the ground, but nothing can stand in them and the camera can't be over them.
- **The sky's table is no longer drawn every frame**, only when the sun, the haze or the height changed enough to see. Views share
  the compiled shaders of render features too.
- **Checked** on a software GPU: pictures of ten weathers and hours, turning the camera two degrees a frame (no ghosts), both
  renderers against each other by numbers in fair and in covered weather, a copy of Storm Keeper's world, all tests of core and the plugins.
  **Not checked:** a real GPU. The budget for the clouds is 1.5 ms on the RTX 4070 Ti; the GPU lane in the profiler shows
  "feature: sky: the clouds in view" and the passes around it.

## Stirred water: rectangles along the boat, less detail further out, a pass several times as fast (evening)
Written straight into `~/workspace/Gluttony`. Nothing was committed. Build the engine again (edaxc is unchanged).
Storm Keeper's files were not touched.

- **Three new values on "Stirred water area"** (`water::stir::area`): `width` (m along the entity's z; 0, the
  default, is a square as before), `levels` (1 to 4; 1 by default) and `turns` (on by default).
- **Rectangles.** `size` is the length along the entity's x, `width` the one along its z: a wake is long and narrow,
  and 48 m by 16 m has a third of the cells of 48 m by 48 m.
- **The grid lies along its entity, in steps.** It keeps the way it lies while the entity turns a little and is laid
  anew along it when that is more than 20 degrees off: the water is read over into the new grid once and stays where
  it is in the world (about 2 % of a wave's height is lost at each such step), the bodies in it push no water for
  it. `turns` off: along the world's x and z, as every grid was until now. **An area that is already in a prefab has
  `turns` on now**: its square lies along the entity. For a square that changes little; switch it off for the old
  behaviour.
- **Less detail further out: `levels`.** Each further level is a grid with as many cells whose cells are twice as
  large, so it reaches twice as far each way. The levels are one water: a wake that leaves the fine grid runs on in
  the coarser one, a wave from outside comes into the fine one, and next to nothing comes back from the fine grid's
  edge (a ring that was 7.3 cm high in the fine grid leaves 0.06 cm there once it has gone). Three levels of 32 m by
  16 m reach 128 m by 64 m with 24,576 cells; one grid of that reach with the fine cells has 131,072. Every level
  is one of the four grids that can be simulated at once. Grids of different areas are one water too when they lie
  the same way and the larger cells are a whole number of the smaller ones.
- **A pass is several times as fast, with or without levels.** Measured in a release build on the cloud's core
  (`edaxc test --mode=release` in `plugin/water` says it for the machine it runs on), a pass and the texture's pixels:
  the default square of 64 m took 1.58 ms and 0.91 ms and takes 0.20 ms and 0.33 ms; three levels that reach twice
  as far along take 0.21 ms and 0.12 ms. Most of that was one thing: water that calms down halves again and again,
  and its numbers became too small for the processor's fast arithmetic, on which a pass takes several times as
  long. A height under 10^-12 m is none now. The rest: the loops go row by row over spans (the compiler then works
  on several cells at once), moving a grid copies rows, and whether a grid has become still is looked at every
  eighth pass. The water itself is the same to the eighth digit (the tests' numbers).
- **For code:** `water::stir::make(cell, columns, rows)` (was `make(cell, side)`), `make_raster(corner, cell, columns,
  rows, level)`, `layer.columns` and `layer.rows` (were `side`), `layer.lies` and `raster.lies` (`water::stir::frame`:
  how it is turned; `into`, `out_of`, `turned_into`, `turned_out_of`), `turn_to`, `middle_of`, `cells_in_one`,
  `calm_edge`, `follow`, `hand_down`, `cell_of(area, level)`, `columns_of`, `rows_of`; `edge_share` gives a share for
  each side. Everything given to a grid is as it is in the world. `GLT::render::stirred_square` has `size` and
  `edge` for both sides and `along` (the rectangle's x in the world); the water material has `stirred_turn`,
  `stirred_turn_b`, `_c`, `_d` (a material of your own that reads the stirred water needs them: copy
  `stirred_cover` and `stirred_texel` from `plugin/water/shader/water.material`); Forward+'s frame data has
  `water_stirred_turn` (2272 bytes now).
- Put together with the afternoon's work on Play and Stop, which changed `plugin/water/src/plugin.ed` and Forward+'s
  `plugin.ed` and `frame/state.edh` too: a grid's walls are put up again when what stands in it changes, as that work
  has it, and also when the grid is laid another way.
- Files: `plugin/water/src/stir.edh`, `stir.ed`, `plugin.ed`, `shore.ed`, `shader/water.material`, `README.md`,
  `test/water_test.ed`; `core/src/render/water.edh`; `plugin/forward_plus/src/plugin.ed`, `src/frame/state.edh`,
  `shader/common.glsl`, `shader/forward.frag`; `docs/todos.md`.
- Checked in the cloud (software Vulkan): the water plugin's tests in debug and release (new: a rectangle's cells,
  cover and picture; a hull askew in a grid turned its way leaves the water of one along x in a grid that is not
  turned, to 2 mm of 20 cm and more; walls stand where the body stands in a turned grid; a grid laid anew keeps its
  ring to 2.3 % and pushes nothing; two levels pass a ring out and in; three levels with a boat in a circle for two
  minutes stay bounded and calm down), the engine's debug build with that afternoon's work in it (0 errors, 0
  warnings), Forward+'s three tests, the
  water demo from above with a rectangle and three levels behind the turning hull (the wake lies on the hull's arc,
  no seam between the levels shows), Play of a copy of Storm Keeper in the editor with the player prefab from the
  PC (no errors; the cloud's copy cannot build the game code, so its ship has no colliders and stirs nothing there).
  **Not checked:** a real GPU, the path tracer with turned rectangles, a release build of the engine, the time on
  the tower. One run of the demo showed every object black for its whole length right after another run had been
  killed; five more runs, one of three minutes, did not show it again and its cause was not found.
## Play and Stop without the long frames, a loading screen that keeps moving, faster text (afternoon)
Written straight into `~/workspace/Gluttony` and `~/workspace/edax`. Nothing was committed. **Build edaxc first** (the
standard library changed), then the engine.

From 803 frames the new *Catch spikes* kept while Storm Keeper was played on an RTX 4070 Ti:

- **Play, Stop, closing a graph (800 to 920 ms each):** both renderers keep their GPU meshes per entity and made all 1033
  again whenever another world was shown. A play session is a copy with the same geometries: the meshes are kept for ten
  seconds and handed to whoever shows the same geometry (new: `core/src/render/mesh_keeper.*`). In a test 145 of 146 were
  taken over and three made.
- **A second after Play (660 to 740 ms):** the ocean's first shore was baked on the main thread. Every shore is baked on
  the workers now, and Play starts with the edited world's. The edited world's shore follows its terrain (it waited
  for the game's clock, which stands still there). The shore's textures belong to a session and an ocean: Play's no
  longer overwrite the edited world's.
- **Terrain that streams in (54 to 62 ms):** many small meshes were read for the rays in one frame. A frame reads 8192
  vertices itself, three threads the rest, and uploads take 3 ms at most. A square of stirred water has its walls put
  up again only for changes in the square, no longer for every tile in the ocean.
- **Near the shore (15 to 24 ms in every frame):** the spray's drops ask the physics where they hit, up to 12 000 a frame,
  one after the other. More than 256 points are spread over six threads.
- **A graph window open (58 to 70 ms a frame), and all of the editor's text:** for every letter drawn or measured the font
  file's tables were searched again. `std::ui::fonts` reads ASCII's widths and kerning once: a line of 43 letters is
  measured in 0.2 instead of 5.9 us, to the same width.
- **Opening a graph's preview (3 x about 1 s):** each view's renderer compiled every shader again. A renderer plugin
  keeps what it has compiled for all its views (new: `core/src/render/compiled_shaders.*`; *compile a shader* in a trace).
- **The loading screen in the editor keeps moving** while the main thread is busy: a thread draws the editor's last frame
  with the screen moving in it when a pass is more than 40 ms late (new: `core/src/render/loading_painter.*`). With a
  renderer that was made to stall, it drew 25 frames in the 1.1 s in which the main thread drew none.
- **Checked** on a software GPU with a copy of Storm Keeper's world: Play, the shore, the loading screen (filmed), the tests of
  core and all plugins. New tests: `mesh_keeper` in `core/test/meshes_test.ed`, 5000 points at once in the physics test.
  **Not checked:** a real GPU, and so none of the times above after the change.

## Stirred water that goes with a boat, several squares at once, a hull that pushes its water evenly (afternoon)
Written straight into `~/workspace/Gluttony` and `~/workspace/game_idea/storm_keeper`. Nothing was committed. Build the
engine again (edaxc is unchanged).

- **Why the wake jittered.** It was not the grid following the camera: that already moved by whole cells, and a
  test now shows that a grid which follows a hull has, to the last digit, the water of one that stays. It was how a
  body is put into the grid: a cell counted as under the hull, or not, by its middle alone. A moving hull came over
  whole cells from one pass to the next, so the water it pushed came in pulses (none in one pass, a column of cells
  in the next: 17 % to 94 % uneven from pass to pass, by its heading), and its waves left it ragged. **Now a cell at
  a body's rim counts by the share of it the body is over** (looked up at ten points in the cell). The water comes
  evenly (3 % to 11 %), exactly as much as before, and the wake as the hull sees it changes two to three times less
  from pass to pass (`plugin/water/src/stir.ed`, `press` and `rim_cover`). Foam and spray are as much as they were.
- **A square of stirred water where an entity is: `water::stir::area`** ("Stirred water area" in the Inspector) on any
  entity, with `size` (the square's side, m) and `cell` (a cell's size, m). A child of a boat goes with the boat, so
  the wake no longer depends on where the camera looks. While no entity has one, the ocean still lays one around
  the view, as before.
- **A grid is on the world's cells, wherever it is put** (its entity's place is rounded to the cell; cells are counted
  from the world's origin), and it can have any size (32 to 1024 cells along a side).
- **Several squares, also over each other** (up to four): every body stirs each one it is in; where they overlap, the
  one with the smallest cells is the water, and it gives way to the next at its edge. Squares whose cell sizes are
  multiples of each other lie cell on cell. A floating body, the spray and the light under water follow the same rule.
- **Storm Keeper's player graph moves its square** (`content/player/player.gscript`, the box at the bottom): every
  pass the child with a Stirred water area is put where the ship is, in whole steps of its cells. Two new parameters
  of the script: `water_step` (cells of a step, 8) and `water_behind` (how far behind the ship's middle the square's
  middle is, 0: more behind means more wake in the square). **The child itself is not there yet** (the prefab is a
  binary file): in the player prefab add a child entity, give it *Stirred water area* and *Ignore parent* with
  Location on. Until then the graph finds no such child and does nothing, and the ocean's own square is used.
- **For code:** `water::stir::make(cell, side)` (was `make(cell)`), `layer.side` (the constant `water::stir::side` is
  only the default now), `center_on` places to the cell, `wall_up` takes a raster larger than the grid, `add_values`
  takes the material's place, `height_over` / `rising_over` / `shown_by` read several grids as one water.
  `GLT::render::water_volume::stirred` is a list of `stirred_square` (was one texture, center and size). Forward+'s
  frame data has four squares (`water_stirred[4]`, `water_stirred_images[4]`, `water_stirred_count`), and a
  compile-time check that it still fits its slot. The ocean's material has `stirred_b`, `stirred_c`, `stirred_d`
  with their `_area` and `_tile`.
- **Smaller things:** what stands in a square is rastered for a few cells more than the square, so a square that moves
  cell by cell puts its walls up again cheaply; a grid's spare buffer no longer keeps what a body left two passes ago;
  the water thrown up is as much from a square meter with any cell size. New test hook
  `GLT_WATER_DEMO_AREAS="size cell behind ..."`.

Checked on a software GPU: `edaxc test` in `plugin/water` (new: squares of any size on the world's cells, a following
grid against a staying one, walls from a larger raster, overlapping squares, a moving hull's even push, and the
player graph's nodes moving a child in whole steps and behind the ship); the engine's debug build, 0 errors and
0 warnings; pictures of the stir demo with the ocean's own square and with two squares of its own; the editor's Play
with the new player graph. **Not checked:** Storm Keeper with the child in its prefab, a real GPU and a real frame
rate (whether the jitter you saw is gone is yours to judge), the path tracer with several squares, the release build.
**One more thing that can still make the wake's shape unsteady** (not changed): the mesh is lifted by the stirred
water as it is in its texture, also where the mesh's cells are much larger than the texture's (from about 15 m from
the camera on); the sea's own waves are left out there when they are too short for the mesh, the stirred water's are
not. If the wake still wobbles at a distance, that is the next thing to do (`docs/todos.md`).

## Screens in a running game: a HUD and menus (noon)
Written straight into `~/workspace/Gluttony` and `~/workspace/game_idea/storm_keeper`. Nothing was committed. Build the
engine and the editor again (edaxc is unchanged). New plugin: `plugin/screens` (the engine's build finds it).

- **The `screens` plugin** (`plugin/screens`, its `README.md` says how to use it). A game's screens are made of widget
  files and shown by a component, **Screen**, on any entity: the widget file, its design, shown or not, its order, how
  it shares input with the game (None: a HUD; Shared; Exclusive: a menu), whether it pauses the game, and an input
  action that shows and hides it. A HUD and a pause menu need no code. Add `screens` to a project's plugins.
  (It is not called "interface": that is a word of the language.)
- **Values:** `screens::set_number(mut world, "ship.cargo", 12.0)` and `set_text` set what `{ship.cargo}` shows on
  every screen of the world. The plugin sets `game.time`, `game.fps`, `game.paused`, `player.speed`, `player.knots`,
  `player.heading`, `player.height`, `wind.speed` and `wind.heading` itself.
- **Actions:** `screens::happened(world, "start_fishing")` is true in the pass after a button with that action was
  clicked. `screen.hide` and `game.quit` the plugin carries out itself.
- **Core: layers** (`core/src/ui/layer.*`, `services.layers`). A plugin registers what it draws over a world's picture;
  whoever draws a window lets the layers draw between the picture and the loading screen: the compositor in a game
  (`GLT::compositor::present` now gets the shown session's world), the editor's Scene while a game is played in it.
- **Core: a player limited to some actions** (`GLT::input::players::limit_to`, `unlimit`, `is_limited`): while a menu
  has the keys, player 1 has only the actions that hide it; the others end as if their keys were let go.
- **Core: a game asks to end** (`GLT::game::session_end_asked` on the engine's router): the application quits when it
  is the game itself, the editor stops Play.
- **Editor:** the played game's screens show in the Scene. A menu gets the pointer the editor holds for the game, and
  Escape then belongs to the game (it closes the menu). Without a menu open Escape still gives the keys back to the
  editor and the game doesn't get it: in the editor's Play a pause menu opens by its other key (P in Storm Keeper).
  `st.interface_images` is core's `GLT::ui::image_store` now.
- **Storm Keeper:** `screens` added to its plugins; `content/ui/hud.gwidget` (speed, heading, wind, frame rate) and
  `content/ui/pause.gwidget` (Resume, Quit); the input action `player/input/pause.gaction`, on Escape and P in
  `ship_movement.gmapping`. **Its world has no Screen components yet:** worlds and prefabs are binary files, so the
  two components are added in the editor (the plugin's README has the fields). To look first, without adding
  anything: `GLT_SCREENS_DEMO=ui/hud.gwidget,ui/pause.gwidget`.

**A bug found on the way, fixed:** a component whose asset field has a label did not compile (`@GLT::inspect::asset`
together with `@std::ui::label`: E6001 in `core/src/inspect/registry.ed`, two kinds of text out of one
`if compile_time`). The label is a `std::string` on both sides now. (The crash when the editor is closed while
playing showed here too; it is the one the entry below already fixed, in the same line.)

Checked on a software GPU with a simulated pointer and keyboard: the plugin's test (`edaxc test` in `plugin/screens`:
values, a HUD, a menu shown by its input action, the keys taken, the pause, what buttons say, a game that asks to
end), `loading_test` (layers in their order, a limited player), the core tests; a standalone game with a HUD and a
pause menu (P shows it, the pointer lights its buttons, Resume resumes); the same in the editor's Play, where Quit
stops Play. **Not checked:** Storm Keeper itself (it has no Screen
components yet, and its game code doesn't build here), a real GPU and a real frame rate (one to two frames a second
here, where a key has to be held for seconds), the other plugins' tests, the release build.

## The Profiler catches spikes, a planet of your own, weather in the editor (midday)
Written straight into `~/workspace/Gluttony` and `~/workspace/edax`. Nothing was committed. **Build edaxc first** (two
functions in `std::trace::capture`), then the engine.

**Catching spikes** (`plugin/editor/src/app/spikes.*`, `panel/profiler.*`; Shift+F9)
- Records as before, but only frames over a time you set are kept, with 3 frames before and 3 after (both can be set). They
  are in the window side by side, with a button for each.
- They are in `log/traces/spikes-<date>-<time>.json` at once, without Export: a thread of its own writes them, also while the
  main thread hangs, and a crash waits until the last zones are written. The last zones without an end say where it was.
- Test: `edaxc test` in `plugin/editor` (`test/spikes_test.ed`, the editor's first).

**A planet of your own** (`plugin/realistic_sky`): the Sky has the axis tilt, the days in a year, the orbit's near and far end
and the day it is nearest, the star's size and colour, whether distance dims it, and the moon's size and month. The defaults
are the Earth's. With a long orbit the star grows and shrinks over the year. **Changed:** the size of the sun's disc follows
from the star now, no longer from the Environment's *Sun size*, and the sunlight changes by 3 % over the Earth's year.

**Weather in the editor:** it was there, but its clock was the game's, which stands still while editing: a weather that was
picked never arrived and nothing fell. It has the editor's own time now. In the Weather: *Show while editing* (on) and
*Paused* (rain and snow hang still, in the game too). `GLT::prefab::backdrop` marks what is only drawn around the camera:
clicks in the Scene go through the rain, and the World panel doesn't list it.

**Checked** on a software GPU: the tests of core and all plugins; the spike catcher in the editor, in an engine that
crashed while playing, and in a small program that panicked and was killed while it hung; the sky in both renderers near and far from a star; snow and rain in
the edited Scene. **Not checked:** a real GPU.

## No long frames when the player moves on to the next area, the Profiler says that it exported (morning)
Written straight into `~/workspace/Gluttony`. Nothing was committed. Build the engine again (edaxc
needs building only for the next section).

From a trace of Storm Keeper: one frame of 678 ms at each change of area, then ten of 75 to 8 ms, and one of 50 ms on
the render thread. It wasn't the loading of the terrain itself but what three plugins made of it, all in one frame.

- **Water:** the ocean's shore map was baked again in the pass (about 620 ms) whenever other bodies stood in the sea.
  Only an ocean's first is now; every later one is baked on the engine's workers, together with what it does to the
  waves and its textures, and the ocean keeps its old shore for that second. Left for the session's thread: copying
  what stands there (1 to 5 ms for a region with boulders on the slow test machine) and taking over the result (under 0.5 ms).
- **Physics:** each boulder's hull (about 1 ms) was made in the pass, however many came. Once a pass has made shapes of
  512 points, the rest goes to the shape thread, as big ones always did.
- **Traced shadows and reflections:** a terrain tile's mesh was decoded for the rays on the render thread. From 8192
  vertices on that is done on a thread of its own; until it is ready the rays don't meet the new tile.
- **The Profiler shows its export:** the button says *Exporting…*, then *Exported* with a tick, and a green row under
  the toolbar names the file and its size, with *Open folder* and a close button. A failed export says why, in red. New
  test variable `GLT_EDITOR_EXPORT_TRACE=<frame>`.
- **Fixed: a crash when the editor is closed while playing.** The Play session was marked to end, but the application
  had no further pass that would end it, and plugins were unloaded without `on_session_end` for it: the physics then
  let go of the water's step hook after the water's code was gone (`plugin_manager.ed`, `run_session_hooks`).
- **Checked** on a software GPU with a copy of Storm Keeper's world, a camera that jumps from area to area while the
  game plays: the shore was baked 20 times and more on the workers, no pass waited for one; traced shadows on: 12
  tiles decoded on their thread; the export seen in the editor. **Not checked:** a real GPU, how long the frames are
  there now. **Still there:** pressing Play takes about a second (every mesh is made again for the rays).

## A load that ends when it has settled, the widget editor, the design editor (morning)
Written straight into `~/workspace/Gluttony` and `~/workspace/edax`. Nothing was committed. **Build edaxc first**
(the standard library changed), then the engine and the editor.

**The hitch after the loading screen**
- The loading screen went away when the played copy had been drawn twice. But a material named by a file is read one
  pass after it is first asked for (until then the boat is drawn with the standard material: the wrong colours), and
  its shaders are compiled when it is first drawn. Both happened after the screen was gone.
- A load now ends when it has **settled**: five passes in a row without late work and without a long pass.
  `GLT::loading::pending(what)` says that something still comes (the material library for every material and texture
  file it reads, the render system for a world's first frame), the game loop tells every pass
  (`GLT::loading::pass(seconds)`), and `GLT::loading::is_settled()` is what the application's start and the editor's
  Play wait for. A long pass is one that takes more than three times a usual one (the third longest of the last
  eight) and more than 0.05 s. A load that never settles ends after 30 s.
- **Stop** shows the loading screen the same way while the Scene goes back to the edited world.
- **Not fixed:** the hitch itself. Forward+ keeps its GPU meshes per entity and makes all of them again whenever the
  shown session changes (Play and Stop). The screen covers it; `docs/todos.md` has what would remove it.
- **A rule of the language met on the way:** a renderer cannot report from the render thread (Edax E4235: plugin code
  on another thread may not touch the program's shared state). So renderers do not say "compiling the shaders of X";
  the long pass rule notices that work without a name. `docs/todos.md` has the way to name it.

**Widget files in widget files**
- A widget names a file (`file = "ui/health_bar.gwidget";`) and that file's widgets become its children, named
  `<widget>/<their name>`. Files are placed up to eight deep; a file that places itself ends there.
  `GLT::ui::read_widget_file(named, content)` reads a file with everything placed in it,
  `GLT::ui::place_widget_files` fills a tree, `GLT::ui::read_image` reads an image by the name widgets call it. The
  loading screen reads its widget file this way, so a project's loading screen can be made of pieces.

**The widget editor** (a double click on a `.gwidget` file; `plugin/editor/src/panel/widget_editor.*`)
- Three columns. **Left:** the Hierarchy (a click picks, dragging a row puts it before, after or into another, the
  buttons move the picked widget up and down, copy it and take it out; Ctrl+D, Delete) over the Elements (a click
  adds a panel, text, image, button, progress bar, spinner, row, column or grid to the picked widget, or places
  another widget file of the project). **Middle:** the Preview, at Full HD, HD, QHD, 4K, ultrawide, handheld, phone
  upright, a small size for a piece, or a size of one's own; the wheel zooms, the middle button moves. "Pick": a
  click picks the widget under the pointer. "Try": the widgets follow the pointer and the keyboard as in the game and
  what they say is listed. **Right:** the Details of the picked widget: every field, in groups, and its animations
  (each can be played); with nothing picked, the design the preview wears and the values it is tried with.
- Save (Ctrl+S, or closing the window) writes the file; Ctrl+Z and Ctrl+Y take changes back and forth.

**The design editor** (a double click on a `.gdesign` file; `plugin/editor/src/panel/design_editor.*`)
- **Left:** the palette (dark or light, every colour with a picker, or all of them from one accent), the numbers
  (density, corners, text scale), the looks (the list, a copy of the picked one under a new name), and the picked
  look with its box in each state (normal, hovered, pressed, focused, disabled).
- **Right:** the preview, wearing the design as it is edited. What it shows is chosen: buttons held in every state
  side by side and a row to try, panels, rows columns and grids, the text roles, bars and spinners, an image in every
  fit and tint, a small menu with all standard looks, or any widget file of the project; also the look its parts
  wear, their text, how many there are, the image, the screen size and what is behind it.

**Not there:** code for a widget (a graph, later a script) and screens in a running game: `docs/roadmap/ui.md` has
the order (U2, then U3). Background blur: the draw list cannot do it yet (roadmap U5, U6). Moving and resizing on the
preview. A file's comments are lost when the editor writes it.

**New and changed files**
- New: `plugin/editor/src/panel/interface_view.*` (what both windows share: the preview, its settings, the images,
  the editors of a size, a colour by role, the room at four sides), `widget_editor.*`, `design_editor.*`.
- Changed: `core/src/loading/report.*`, `core/src/ui/assets.*`, `core/src/ui/loading_screen.ed`,
  `core/src/render/material.ed`, `render_system.ed`, `core/src/application.ed`, `core/test/loading_test.ed`,
  `plugin/game_loop/src/plugin.ed`, and in the editor `plugin.ed`, `app/state.edh`, `window/layouts.*`,
  `window/scene_link.*`, `panel/content.ed`, `README.md`.
- Edax: `library/std/ui/retained.*`, `library/std/ui.*`, the test `std_ui_retained` (see Edax's `CHANGES.md`).

Checked on a software GPU, with a simulated pointer and keyboard: `loading_test` (a load settles, a file places
files, a file that places itself ends), the core tests, the engine's debug build; in the widget editor adding an
element, picking in the preview, trying the buttons (their events are listed), dragging a row into another, the
toolbar's move, copy and remove, undo by key and by button, renaming, saving (the file reads again), zooming; in the
design editor the panels, the states of a look, the samples. **Not checked:** the Delete key (the virtual screen has
none; the trash button runs the same code), the release build, the plugin tests, a real GPU, and whether the hitch
at Play is now hidden on the tower (the rule was only run on the software renderer).

## The logo in the theme's colour, interface files in the Content browser (early morning)
Written straight into `~/workspace/Gluttony`. Nothing was committed. Build the engine and the editor again (edaxc is
unchanged). **One file to delete by hand:** `core/asset/ui/loading.widget` (it is `loading.gwidget` now).

- **The engine's loading screen has the colour of the tools.** Its logo was drawn white with a blue glow whatever the
  look. Now the engine's design is made in the look chosen for Gluttony (`GLT::ui::engine_theme()`: `style.cfg` in
  the user's config folder, which the launcher and the editor write; Gluttony's green without one), and the logo is
  tinted with its accent (`tint = primary;` in the widget file). The editor draws the Scene's loading screen in its
  own look and makes it again when the look changes. A project's own design never depends on any of this.
- **Widget and design files are assets:** `.gwidget` and `.gdesign` (`GLT::ui::widget_extension`,
  `design_extension`; new module `core/src/ui/assets.*`, listed in `entry_point.ed`). **Content, New, Interface** has
  **Widget** (a small screen to start from), **Loading screen** (the engine's, to change) and **Design** (a palette
  and a look to start from); the templates are `core/asset/ui/new_screen.gwidget`, `loading.gwidget` and
  `new_design.gdesign`. The game settings' pickers list these extensions. A project.edp that names a file with
  another extension still works.
- **They are text, and open in the text editor** on a double click (`GLT_CODE_EDITOR`, else `xdg-open`). The widget
  editor is not built yet (`docs/roadmap/ui.md`, U4).
- **Looking at a loading screen without starting anything:** the Scene shows the project's loading screen for six
  seconds, with a made-up load, whenever its widget file or its design is saved, and on **Show in the Scene** in the
  game settings. So: change the file, save, look.
- `GLT::ui::loading_screen::make` takes the theme the engine's design is made in as its third argument.
- Checked on a software GPU: `loading_test` (the look given to the engine's design, the three templates write files
  that read), the game's start in the default look and with a blue accent in `style.cfg`, the editor's Scene showing
  a project's screen after its file was saved. **Not checked:** the New menu and the double click by hand (no pointer
  here), a real GPU.

# Gluttony changes (2026-12-23)

## The engine is one program again: no `libcore.so`
Needs Edax of 2026-12-23 (`g.add_plugin_host`): build and install edaxc first, then the engine, then every project's
game code. Nothing was committed.

- **`core/build.ed`:** the shared library `core` is gone. `engine` is the program, made with `graph.add_plugin_host`,
  root `src/entry_point.ed`; it exports its modules as `engine::...` as the library did.
- **`core/src/entry_point.ed`** has `main` and, above it, the list of the engine's modules that `core.ed` had (a module
  is in the engine when this file imports it). **Delete `core/src/core.ed`** and the old
  `build/engine/<mode>/libcore.so` (nothing loads it any more).
- **Every plugin links the program:** `graph.link(plugin, graph.target_of(core, "engine"));` in the 13 plugins'
  `build.ed` and in the editor's game code template (`plugin/editor/asset/game_code/build.ed`). **A project's game
  code needs the same change in its `code/build.ed`** (`"core"` becomes `"engine"`); Storm Keeper's has it.
- A plugin calls the engine's code and state as before; nothing in the source of the engine or of a plugin changed
  for it. `GLT::catalog::engine_stamp` no longer looks for `libcore.so` (the program is the engine now, so a plugin
  built for another engine build is still noticed).
- Building a plugin or a project's game code no longer rebuilds anything of the engine (it used to rebuild
  `libcore.so` when it was out of date, also under a running editor). Build the engine itself after changing it.
- A plugin now only loads into `engine`. The tests are not affected (they compile the modules they import in and load no
  plugin of the engine's). The launcher was: it opened the plugins to list them (fixed the same night, "The launcher
  asks the engine for its plugins").
- **Checked:** the engine builds and runs with its plugins (the water demo with physics; the editor), Storm Keeper's
  game code builds, loads into the engine and its test passes, the core's tests pass (20 of 20).

## The sea knows the land: an ocean's shore map
The ocean's own waves are sheltered by land, give way to shallow water and break as surf, everywhere in its square.
Baked from the land, not simulated. New: the water plugin's `src/shore.edh`, `src/shore.ed`. Changed: its
`src/plugin.ed`, `src/ocean.edh`, `src/ocean.ed`, `src/stir.edh`, `src/stir.ed`, `shader/water.material`,
`test/water_test.ed`, `README.md`; core's `src/render/water.edh`, `water.ed`; Forward+'s `shader/common.glsl`,
`shader/forward.frag`, `src/plugin.ed`, `src/frame/state.edh`. Nothing committed.

- **`water::shore`** (new): `bake` makes the map of an ocean's square from what stands still in it: the depth, the
  distance to land, and how much of a sea arrives from each of eight ways (shelter behind land that fills in again,
  less over a shallow bank). `calm_of` works out what that leaves of a given sea (the swell and the wind's waves each
  from their own way, and the depth's limit: a wave breaks at 0.78 of the depth). `picture` is the material's texture.
- **One answer everywhere:** core has `GLT::render::water_calm` (the shares over a square), `water_shares` and a
  `calm` on `water_volume`; `water_at`/`water_height` and the plugin's `water::sample` scale every wave by its
  group's share. So the drawn surface, what floats, the stirred water's wash and the game's own questions agree.
- **The material** scales the waves as it loads them and draws the surf: white water where the waves give way,
  running in to the land in lines, as much as the shelter leaves of the sea. Visible from far away.
- **When it is made:** what stands in the ocean is looked for every fifteenth pass; a change is baked half a second
  after the last one (0.1 s for 1024 x 1024 cells on the cloud's core). The shares follow the sea when its ways or
  heights change. Nothing of this happens in a pass in which nothing changed.
- **The stirred water's wall functions work on a raster of any size** (`water::stir::raster`, `make_raster`,
  `stand_solids`, `stand_ground`, `stand_triangles`, `stands_at`, `wall_up(grid, raster)`): the shore map is made
  with the same code over the whole square. Solids are looked at at several points of a coarse cell, so a mole
  thinner than a cell stands in the map.
- **Forward+** drew what is under the water under the open sea's waves, which showed as teeth of deep water running
  up a beach. `water_volume::room` (the depth the waves need) goes to its frame; over a pixel that faces up it takes
  the waves down by the pixel's own depth, and its frame's waves carry the shelter at the camera.
- `water::sea` has `usual` (how high its higher waves stand), `swell_waves` and `calm`; `water::towards` gives the way
  a group of waves runs.
- **The demo:** `GLT_WATER_DEMO_SHORE=1` (an island with a beach and a mole).
- **Checked:** the water test (new: an island's shelter from every way, 0 at 10 m behind it, 0.22 at 40 m, 0.76 at
  220 m; a beach; the shares for a swell and a wind from different ways; the surface behind the island 0.59 m high
  against 1.72 m in the open, the same on core's side; the texture), core 20 of 20, Forward+ 3 of 3, physics,
  terrain, Storm Keeper's build and test; the demo, the editor and the game run without errors; in pictures from the
  software renderer the island's waterline is clean and its weather side has a white surf line from 300 m away.
  **Not checked:** on a real GPU, at 60 passes a second, and Storm Keeper's own islands and harbour.
- **Left** then: no refraction, no reflection of the sea's own waves, the breakers' trains did not know the shore
  (all three done later the same day, below), Forward+ has the shelter at the camera only.

## Renderers check the hardware before they use ray tracing (later the same day)
A project whose settings were made on a machine with ray tracing hung the GPU on one without. Needs Edax of
2026-12-23 with the two std additions of that day (`gpu_info.ray_tracing_emulated`, `set_unavailable`): rebuild edaxc
first. Changed: the path tracer's `src/tracer.edh`, `tracer.ed`; Forward+'s `src/plugin.ed`; the editor's
`src/settings_page/page.ed`; core's `src/render/render_system.edh`, `render_system.ed`. Nothing committed.

- **What went wrong (as far as it can be told without the machine):** a GPU without ray tracing was already refused.
  But a driver can offer ray tracing with no hardware for it (a software device; NVIDIA's cards without RTX trace in
  ordinary shaders). The renderers took that as ray tracing and traced the scene every frame, each frame took
  seconds, and the driver lost the device. The log of the machine that hung would say for sure (`engine.log`, the
  line with the GPU's name).
- **One check:** `path_tracer::ray_tracing_problem(info)` says why a device can't trace (no ray tracing, emulated
  ray tracing, missing device features) or nothing. The path tracer and Forward+'s traced lighting both ask it.
  `GLT_EMULATED_RAY_TRACING=1` lets emulated ray tracing through (the tests on lavapipe need it now).
- **Forward+** leaves its traced lighting off on such a machine whatever the settings say, logs why once, and marks
  its four ray tracing settings unavailable. The values in `settings.cfg` are not touched: the machine that can trace
  still does.
- **A watchdog for what the check misses:** rays that take over 250 ms a frame (the scene's structures not counted)
  two frames in a row are switched off the same way, with a warning, instead of running into the driver's timeout.
- **The editor's settings page** draws a setting that is unavailable switched off, veiled and inert, with the reason
  under it (`Not on this machine: ...`). Any plugin can mark a setting so (`ctx.services.settings.set_unavailable<T>`).
- **The path tracer as the project's renderer** on a machine that can't trace: `GLT::render_system::use` now tries
  the engine's other renderer plugins (highest priority first, found in the engine's plugin folder) instead of
  leaving the engine without one, and warns (`the renderer [path_tracer] can't draw on this machine: [forward_plus]
  draws instead`).
- **Checked** on the software renderer, which emulates ray tracing: Forward+ with the traced settings on runs with
  the warning and without tracing; the path tracer asked for gives way to Forward+; with emulated rays allowed the
  watchdog switches them off after two frames of 130 s and the engine goes on; the path tracer's tests 2 of 2 and
  Forward+'s 3 of 3 with `GLT_EMULATED_RAY_TRACING=1`; on the editor's Game settings page the four traced settings
  are veiled, show Off and say why, with `traced_shadows = true` in the file. **Not checked:** on the machine that
  hung, and on an NVIDIA card without RTX (the list of names is from what that driver is known to do).

## The land turns the waves, throws them back and breaks them (later the same day)
The three things the shore map left open. Baked from the land as the rest of it; a sea's wind, swell and wave lengths
may change at any time. Changed: the water plugin's `src/shore.edh`, `shore.ed`, `ocean.edh`, `ocean.ed`,
`plugin.ed`, `shader/water.material`, `test/water_test.ed`, `README.md`; core's `src/render/water.edh`, `water.ed`;
Forward+'s `src/plugin.ed`. Nothing committed.

- **Waves turn towards the shore.** The map now has, for each of its eight ways and for a short and a long wave, how
  far behind the open sea's such a wave runs over every part of the square (its lag): the crests are followed in
  from the square's edges, slowed by the depth under them, round the land by the quickest way. A sea's swell and its
  other waves read their lag between those; its slope turns each wave and shortens it. So a crest that comes in
  askew swings round to lie along the beach, and past an island the crests bend in and come round its ends. In the
  open the lag is exactly 0: nothing changes there.
- **Land throws the sea's waves back** where it stands steeply in the water (a quay, a mole, a cliff; a beach does
  not): in front of it the same waves come back as from a mirror, up to 0.7 of them, fading out to 40 m. The water
  before a wall stands higher and its crests cross.
- **The breakers' trains break on the beach.** In deep water they break by their groups as before. From four times
  the depth a train can stand in the ground takes over: every crest steepens as it comes in, throws its lip where
  the water is 2.56 times its height deep and runs out as white water; the higher waves of a group break further
  out.
- **One answer everywhere, as before:** `GLT::render::water_calm` carries the lag, its slope, the depth and the walls
  as the bytes of the material's textures (`water:lag`, `water:turn`, `water:wall`); `GLT::render::water_over` reads
  them for a point, `wave_over` turns a wave. Core's `water_at`/`water_height`, the plugin's `water::sample` and the
  breakers' lean use them, so what floats lies on the sea that is drawn. `breaker_at` and `breaker_lean` take the
  land (`GLT::render::water_land{}` is the open sea).
- **`water::shore::calm_of` takes the two groups' lengths** (`water::length_of`, new); `water::shore::map` has `lag`,
  `lag_side` and `wall`.
- **Forward+**'s own surface (what it draws under the water) uses the waves as the land has them at the camera:
  what is left of them, turned and behind. Not the waves thrown back.
- **A breaker's sharp crest** was moved sideways at full size by the material also where the shore had taken the
  wave away (the CPU scaled it): now both scale it.
- **The demo's island** (`GLT_WATER_DEMO_SHORE=1`) stands on a shelf that falls off to deep water, its mole across
  the sea's way.
- **Cost:** the bake of 1024 x 1024 cells takes 0.6 s on the cloud's slow core (0.1 s before), once when what
  stands in the ocean changes; a pass has seven texture reads per vertex and pixel where it had one (four of them
  for the lag, which is two bytes a number: a live texture with 16 bits a channel would make it one), and a second
  sine and cosine per wave within 40 m of a wall.
- **Checked:** the water test (new `shore_turns_waves`: over a beach a swell that comes in at 45 degrees is 64 m
  behind and runs at 16 degrees to the shore's way, its waves 2.5 times as close; short waves feel the ground later;
  a beach throws nothing back, a wall 0.7; the water before the wall stands 1.34 m high against 0.85 m in the open;
  behind an island the swell is 15 m late; core's surface and the plugin's agree before the wall and over the beach;
  the trains break by their groups in deep water and every crest by the depth in shallow water), core 20 of 20, Forward+ 3 of 3, the path tracer 2 of 2, physics, terrain, Storm Keeper's build and test; the demo, the editor and the game's code run without errors; in
  pictures from the software renderer the crests bend in around the island from above and lie along the beach from
  the beach, the surf zone is wide in a storm, and the water before the mole is crossed by what comes back.
  **Not checked:** on a real GPU, moving (the pictures are stills), at 60 passes a second, and Storm Keeper's own
  islands and harbour.
- **Left** (`docs/todos.md`): the swell has no lip of its own, no second reflection between walls, a lip only shows
  close to the camera, Forward+ has the land at the camera only, the bake is on the main thread.

## Traced lighting costs less, the sea runs up the beach, whiter spray (afternoon)
From the review of 2026-12-23 (the two traces in `storm_keeper/log/traces`). Changed: core's
`material/contract.glsl`, `src/game/session.ed`, `src/render/water.edh`, `water.ed`; the path tracer's
`src/scene/materials.ed`, `shader/trace.rgen`, `src/tracer.edh`, `tracer.ed`; Forward+'s `src/plugin.ed`,
`src/frame/state.edh`; the water plugin's `src/shore.edh`, `shore.ed`, `ocean.edh`, `ocean.ed`, `plugin.ed`,
`stir.edh`, `shader/water.material`, `test/water_test.ed`; the READMEs of the three plugins, `docs/todos.md`. Needs
no new Edax. Nothing committed.

**What the traces say.** With the ray tracing on a frame takes 46 ms (22 a second): the main thread waits 36 ms for
the render thread, which waits 38 ms for the GPU. The GPU's timed passes are 3.5 ms of that, the other 40 ms are
the traced lighting, which had no timer of its own. With it off the frame is at the 60 a second limit with 8 ms of
work on the main thread. So the frame is the GPU's, and the thread pool or SIMD on the CPU cannot give it back.

- **Where the GPU's time went:** a ray runs the material of what it meets. The water's `surface()` is the most
  costly material there is (waves, breakers, foam patterns, the shore's textures), and the traced lighting ran all of
  it for every water surface a shadow ray crossed (four rays per pixel under water), once per water pixel for its
  reflection, and once per caustics photon (a million a frame).
- **Shadow rays ask only for what a surface lets through.** The contract has a new define, `SHADOW_RAY`; the path
  tracer sets it for its shadow any-hit shaders, and the water's material answers there with its constants (clear
  water, its absorption) and nothing else. A material that does not know the define works as before.
- **The path-traced water** no longer works out the look the path tracer never uses (the reflection of the sky, the
  light through the crests, the foam's lighting).
- **The sun is sampled two to four times, not always four:** the two outer points of its disc first, the inner two
  only where those disagree (a shadow's edge). The result is the same picture there and half the rays everywhere
  else.
- **The caustics follow `traced_resolution`:** the map has that share of its photons along a side (at 0.5 a quarter
  of them), `path_tracer::lighting_request.caustics_detail`.
- **The traced lighting shows in a trace:** on the GPU's lane "traced: scene structures" and "traced: rays"; on the
  render thread "tracer: meshes", "tracer: instances", "tracer: moved meshes and scene", "tracer: frame data"; in the
  session's update "animation", "scripts and script graphs", "prefabs and procedural meshes", "hierarchy and poses",
  "particles" (3.9 ms of it had no name).
- **Measured on the software renderer only** (the cloud has no GPU; the demo's island from the beach, lighting traced
  at a quarter of the resolution, the GPU's time per frame): shadows 8.5 s before, 3.7 s with `SHADOW_RAY`, 2.5 s
  with the fewer sun samples too; reflections 1.9 s before and after; everything on about 9.6 s before, 3.5 s now.
  **How much of that an RTX 4070 Ti gives back is not known**: record a trace and read "traced: rays".
- **Not done:** the CPU's side of the tracer (4.8 ms and 3,600 allocations a frame in the debug build) and the
  unnamed 3.9 ms of the session's update only got their zones. `docs/todos.md` has what is left.

**The sea runs up the beach.**

- **The bulge at the coast was a mistake in the shore map:** ground that came up to the still water but no more than
  5 cm over it was neither land nor known depth and counted as 32 m of water. Such cells lie along every beach's
  waterline, and the open sea's waves stood in them at full height, in a storm meters of water in single cells at
  the coast. They are land now (`water::shore::bake`).
- **The waterline moves** (new, `run_up` on the ocean). The first way of doing it (a thin film of the long waves'
  surge lifted onto gentle land) left the waves themselves cut down at the waterline and did not show on a steep
  coast: **replaced the same evening, see the next entry.** What stayed of it: `nearest_cells` (the distance
  transform that also replaced the six passes that spread the lag onto land) and `calm_of`'s last argument.

**The spray** is two emitters now (`water::stir::spray.drops`): "Ocean spray", a mist of puffs, brighter and
denser than before (it started 0.7 opaque with very soft edges, which read as matt and see-through; now 0.95, lit
1.7 times as bright, with firmer edges), and "Ocean spray drops": small, fully opaque white drops that stay whole
until they fall back. A hard splash throws up to ten drops and five puffs where it threw one kind.

- **Checked:** the water test (new `sea_runs_up_land`: a place 0.6 m up a beach is under water in 103 of 400
  moments and dry in the others, 1.6 m up in 17; no step in the surface across the still waterline; core's surface
  and the plugin's agree; a run-up of 0 leaves the beach dry; nothing runs up a box; no cell at the waterline is deep
  water, which fails without the fix), also as a release build; core 20 of 20, Forward+ 3 of 3 and the path
  tracer 2 of 2 (with `GLT_EMULATED_RAY_TRACING=1`), physics, terrain, world, Storm Keeper's build and test; the
  engine runs with the editor, the demo under Forward+ with all of the traced lighting on, and as a release build the
  demo in a storm, without errors;
  pictures from the software renderer of the demo's beach in a storm at three moments (the tongues run up the sand
  and back, no bulges) and of the spray.
  **Not checked:** on a real GPU, moving, Storm Keeper's own coast (its map has cells of 6 m, the demo's 2 m), and
  the demo with the path tracer as the renderer (the software renderer did not get through two frames of it in ten
  minutes; its tests and Forward+'s traced lighting run the same shaders).

## One wind for the engine: `GLT::wind` (late afternoon)
The start of `docs/roadmap/wind.md` (W0): the engine has a wind of its own that everything can ask. New: core's
`src/wind/wind.edh`, `src/wind/wind.ed`, `test/wind_test.ed`. Changed: core's `build.ed` (the test),
`src/entry_point.ed` (the module), `src/game/session.ed`, `src/game/session_manager.ed`, `src/game/services.ed`,
`test/session_test.ed`. Nothing committed. No Edax change needed.

- **`GLT::wind::settings`** (a component for the world's own entity, in the Inspector, saved as `glt.wind`): where the
  wind blows to (degrees from +x towards +z, as the ocean's), its speed 10 m over the ground, how gusty it is, how
  far gusts turn it, the size of the largest gusts, a seed, and the ground it blows over (its height and roughness).
- **`GLT::wind::state`** (a resource): the world's wind now. A session makes it and moves it on at the start of every
  pass (`GLT::wind::update`, with the seconds its clock ran: the gusts stand still while the session does not run).
  A world without settings has no wind and every question is answered with 0.
- **Two questions:** `GLT::wind::prevailing(world, height)` is the large, slow wind (for a sea's waves, for clouds);
  `GLT::wind::at(world, point)` is the wind at a point with its gusts (for bodies, rain, particles, sound).
  `at_points` asks for many points. Both are level (y is 0).
- **Higher is faster:** a logarithmic profile over the ground's roughness, 1 at 10 m, at most 2, and never read
  nearer the ground than 0.5 m.
- **Gusts** are two sets of six waves (one makes the wind stronger and weaker, one turns it) with a whole number of
  crests per world tile, so they repeat every 4096 m and a shader can make the same ones. They travel with the wind
  and change slowly. They depend on the seed and the gust size only: a wind that turns or changes its speed keeps
  its gusts.
- **`GLT::wind::forced`** (a resource): a wind set in place of the settings, for weather that changes it over time
  without writing the saved component.
- What feels it: "The wind pushes what can move" and "Everything reads the one wind" below.
- **Checked** (in the cloud, the tower's sources of that hour): the engine builds without its plugins, core's tests
  pass (20 of 20; `wind_test` in a release build too), `session_test` checks that a session's passes make its
  world's wind and move the gusts with its clock. **Not checked:** with the plugins, and in the editor (the
  component's entry in the Inspector).

## Waves run on over the land, under water is what the drawn water covers, caustics from the sea itself (evening)
From the second review of 2026-12-23 (two screenshots of Storm Keeper's coast in a storm). Changed: core's
`src/render/water.edh`, `water.ed`; the water plugin's `src/shore.edh`, `shore.ed`, `ocean.edh`, `ocean.ed`,
`plugin.ed`, `stir.edh`, `stir.ed`, `shader/water.material`, `test/water_test.ed`, `README.md`; Forward+'s
`src/plugin.ed`, `src/frame/state.edh`, `src/frame/passes.ed`, `src/mesh/upload.ed`, `shader/common.glsl`,
`shader/forward.frag`, `test/traced_test.ed`, `README.md`; `docs/todos.md`. Needs no new Edax. Nothing committed.

**The wall of water at the coast.** The waves were taken down by the water's own depth, which is 0 at any waterline:
before a coast that rises steeply a storm's waves stood whole a few meters out and were pressed flat over the last
ones, a wall of water with a line it could not cross. And the film of the afternoon was a quarter of the waves'
surge: nothing on such a coast.

- **A wave gives way only as fast as it runs:** of the depth it needs (2.6 times its usual height) it gives up at
  most 0.36 per wave length. `water::shore::calm_of` works out the depth the waves feel (`felt_depth`: the water's
  own, or what the cells around feel less that loss on the way, followed over the map), for the swell's length and
  for the other waves' length. Over a flat beach that is still the water's own depth and the waves are low at the
  waterline; before a steep shore they arrive nearly whole (0.9 of a 70 m swell before a shore of 1 in 4). Short
  waves give way within meters, a long swell carries on.
- **And they run on over the land,** three times as fast losing what is left: the drawn surface simply goes on, so
  where a crest is higher than the ground there is water on it, and the trough before it lays the sea floor open.
  Land higher than the crests keeps its number (the waves are whole right up to a cliff) and passes nothing on
  (nothing comes up again behind a ridge). A low sandbank or quay is washed over.
- **The water on the land is one sheet:** over land a wave's phase is the one at the waterline before it (a cell of
  land has the way to the nearest water where a cell of water has the way to the nearest land; `water_calm` has
  `ashore`, `water_land` has `ashore`; `wave_over` and the material's `land.steady`). Without that the waves
  travelled on over the beach as stripes of water.
- **`run_up`** now scales how far the waves carry on (2: twice as far; 0: by the water's own depth, the fixed
  waterline). The film, its constants (`film_share`, `ground_lowest`, `ground_highest`), `water_calm`'s `room`,
  `run_up`, `surge_depth` and `water_land`'s `shelter`, `ground`, `runs_up` are gone again; `water_volume::room`
  too (the renderer does not need it any more).
- **In the textures:** `water:shore`'s depth is the depth the swell feels (the water's own where that is more),
  `water:wall`'s fourth byte the depth the other waves feel, its first two the way to the shoreline from either
  side. `water::shore::picture` takes the calm; `water::shore::map` has `ground`.
- **White water** where the sea is on or close to land, as much as is left of the waves there.
- **The stirred water's wash** (the pile, the foam, the spray where the sea hits a wall) is as strong as the land
  there is a wall: all of it at what stands on the ground and at ground steeper than 1.2 m a meter behind its
  edge, none under 0.3 (`water::stir::layer::shore_wall`).
- **Cost:** what the land means for a sea takes 30 ms on the cloud's slow core for 1024 x 1024 cells (it was a few),
  whenever the sea changes noticeably; the log says so at debug level.

**Caustics on dry sand.** Forward+ worked the water's surface out a second time for what it drew under it, from the
waves as the land has them at the camera. Where that differed from the drawn surface (always, near a shore), sand
above the drawn water was lit as under water.

- **What is under water is what the drawn water covers:** the water's surface (any blended material that writes
  depth) is drawn into a depth image of its own before anything is shaded (new pass **water surface depth**, new
  pipeline `mesh_pipelines::front`, binding 3 of the lighting set); a fragment behind that depth is in the water.
  From it the fragment has how far the view crosses the water and how deep it is. The second working out of the
  waves per pixel is gone from above the water (it stays for a camera under water and for particles).
- **A water's surface has to write depth** (`depth_write = true` in its material) for that. The plugin's does.

**The caustics** were a pattern of moving cells in two sizes that knew nothing of the sea.

- **They come from the water now:** the frame has the small waves that focus the light (64 of them from 24 m down
  to 8 cm, every way around the wind: `water::sea::lenses`, `GLT::render::water_volume::ripples`) and the stirred
  water's texture (`water_volume::stirred`, `stirred_center`, `stirred_size`). A fragment under water takes the
  surface's curvature over it from them (where the sun's light came through) and is as bright as that curvature
  squeezes or spreads the light on the way down. So the net changes with the wind, a hull's wake crosses it, it is
  fine in shallow water and wide and soft further down with no steps between sizes, and its bright lines have
  coloured edges. What is finer than a pixel is left out (no flicker far away).
- The frame's data grew by 1 KiB (`frame_globals`, `shadow_globals_stride` 2048).

- **Checked:** the water test (the rewritten `sea_runs_up_land`: 0.91 of a 2 m swell at the waterline of a shore of
  1 in 4 and 0.82 of it 5 m in; a place 0.5 m up that land under water in 73 of 400 moments, 1.5 m up in 1; the
  water reaches 1.4 m up for crests of 1.9 m; no step at the still waterline; core's surface and the plugin's
  agree on the land; a run up of 0 leaves it dry; over a beach of 3 in 100, 0.26 of the swell and 0.01 of the short
  waves a meter before the waterline; 0.99 before a wall higher than the crests and nothing inside it; a block
  0.3 m high washed over), also as a release build; core 20 of 20, Forward+ 3 of 3 (its traced test's sea writes
  depth and names its small waves now) and the path tracer 2 of 2 (with `GLT_EMULATED_RAY_TRACING=1`), physics,
  terrain, world, Storm Keeper's build and test; the engine builds in debug and release; it runs with the editor,
  the demo and Storm Keeper's own world without errors (the release build to its end: it logs nothing). **Storm
  Keeper's `dev_world` with its saved storm, drawn by the software renderer from the game's camera:** over four
  moments three seconds apart the sea covers the beach and draws back from it, no wall of water at the shore; the
  white lines along that beach are the terrain's own. Pictures of the demo: a steep island in a storm at a crest
  and at a trough, the caustics from above, from the beach and from under water, a hull driving through them.
  **Not checked:** on a real GPU, moving, the beach of the two screenshots itself, the boat's wake in the caustics
  in the game (in the demo only), what the new pass and the caustics cost on the GPU.
- **Left** (`docs/todos.md`): the water on land has no momentum (no bore, no backwash); the constants were tried on
  few coasts; from under water and for particles Forward+ still works the surface out itself; the caustics take
  the light of one patch of surface, not of all that reach a place.

## The wind pushes what can move (evening)
`docs/roadmap/wind.md`, W1. New: core's `src/wind/force.edh`, `src/wind/force.ed`, `test/wind_force_test.ed`. Changed:
core's `src/wind/wind.edh`, `wind.ed` (the wind's `push`), `build.ed`, `src/entry_point.ed`,
`src/game/session_manager.ed`, `src/game/services.ed`. Nothing committed. No Edax change needed.

- **A step hook of the engine** (`"engine wind"`, added to every session's world) pushes every dynamic body before
  each physics step with the drag of the air rushing past it: the wind at the body less the body's own speed, on the
  area its collider shows that air. A body moving with the wind is left alone; the push is level.
- **What a collider shows the wind:** a box, a sphere, a capsule and a cylinder as they are, a compound collider as
  the box around its pieces (`GLT::wind::outline_of`, `area_across`). Colliders made of the entity's geometry
  (convex hull, mesh) and height fields are not pushed.
- **A long body is pushed at several points** along its longest side (one for every 3 m, at most five), each with
  the wind there: gusts that differ along a hull turn it, a hull that turns is slowed by the air, and one whose
  weight is not in its middle swings its far end downwind.
- **Water takes its share:** of a body in one of the world's `water_volumes` only what is above the still level is
  pushed, a body under it not at all.
- **Resting bodies may sleep:** a body on land that neither moves nor turns is left alone while the push could not move
  it: up to half of what its friction holds or of what would tip it over, whichever is less; a body on a joint up to a
  hundredth of its weight. What floats is always pushed. (First it was a hundredth of the weight for every body; with
  Jolt that kept a crate awake that friction held.)
- **`GLT::wind::response`** (a component, in the Inspector, saved as `glt.wind_response`) for a body that should
  differ: not pushed, another drag, a share of its side. **`GLT::wind::settings.push`** (group Bodies) scales the
  push for the whole world; 0 switches it off.
- A world without wind settings is not touched.
- **Checked** (in the cloud): the engine builds without its plugins, core's tests pass (21 of 21).
  `wind_force_test` runs the hook through `GLT::physics::run_pass` on a stand-in simulation: a 50 kg meter cube in
  10 m/s drifts at 8.85 m/s after a minute, as the drag's numbers say. With Jolt (`physics_test`, `wind_on_bodies`): a
  crate sleeps in 10 m/s, slides in 45 m/s and sleeps again, a tall one topples in 11 m/s, a hull with its weight at
  one end swings round and drifts.

## Everything reads the one wind (evening)
`docs/roadmap/wind.md`, the rest of W0 and W1. New: core's `src/wind/view.edh`, `view.ed`; the water plugin's
`src/follow.edh`, `follow.ed`. Changed: core's `src/wind/*`, `src/render/particles.edh`, `particles.ed`,
`src/render/material.edh`, `material.ed`, `material/contract.glsl`, `background_bake.glsl`, `material/README.md`,
`src/game/session.ed`, `src/script/graph.edh`, `graph.ed`, `c_api.edh`, `c_api.ed`, `include/gluttony/script.h`,
`script.hpp`, `src/entry_point.ed`, three tests; the water, audio, forward_plus, path_tracer and physics plugins; Storm
Keeper's `code/src/storm.*`, `harbour.*`, its test and READMEs. Needs no new Edax. Build the engine and every project's
game code. Nothing committed.

- **The ocean** (`water::ocean::follow_wind`, on by default): in a world with a wind its waves are that wind's, taken 10 m
  over the water without gusts; its own `wind_speed` and `wind_direction` wait. When the wind turns the sea follows
  wave by wave: a wave that runs the wrong way sinks, gets its new way while it is flat and rises again, a quarter of
  them at a time (after a jump of 90 degrees the sea has turned in about 15 s, and never jumps). The swell keeps its way.
- **What the land leaves of a changing sea is worked out on the engine's workers** (it took 30 ms and more of a pass),
  and the shore is no longer baked again because the sea got higher (`standing_in`'s key held the waves' height: a
  storm that rose baked it every 20 seconds, over half a second each time on the cloud's core).
- **Particles:** an emitter's `wind` (1 by default) is the share of the wind its `drag` carries them with. Without
  drag, or in a world without a wind, nothing changes.
- **Materials:** `vec3 wind_at(vec3 world_position)` in the contract, for `vertex()` and `surface()`, in both renderers
  (`GLT::wind::shader_field_of` gives them the numbers, `wind_over` in the contract has the math). Forward+'s
  `frame_globals` is 2144 bytes now, `shadow_globals_stride` 2304, and its own shaders get the contract too.
- **Sound:** the audio plugin plays std's wind synth with the wind at the camera while the session runs. New:
  `GLT::wind::settings.sound` (0: silent). None under water. Walls do not shelter from it yet.
- **Scripts:** `GLT::wind::at_entity`, `settings_now`; `glt_wind`, `glt_set_wind`, `glt_release_wind` for C and C++;
  the script graph nodes *Get wind*, *Set wind* and *Release wind*.
- **To look at:** `GLT::wind::settings.show` (*Show arrows*) draws the wind around what the camera looks at, in the
  editor and in the game. In the editor the gusts go on outside Play. `GLT_WATER_DEMO_WIND="speed direction turn"`
  gives the water demo a wind that turns.
- **Storm Keeper:** `storm_wind` sets the world's wind (`GLT::wind::forced`) and pushes nothing itself, so the boat (a
  compound collider) feels it too. Its fields `drag` and `exposed` are gone, `push` is new; the level's sea takes the
  storm's own wind (it was 1.4 times that) over twice the fetch, which gives waves of the same height.
- **Checked** (in the cloud): core 21 of 21, physics, water, audio, terrain, world, mesh_optimizer, engine_factory,
  Forward+ 3 of 3, the path tracer 2 of 2, Storm Keeper's test. The CPU's wind and the shaders' agree to 0.02 m/s in
  both renderers. The engine with all plugins but assimp_factory and the game's code build without a warning; the
  water demo and Storm Keeper's harbour ran under the software renderer, a whole level, and ended cleanly.
  **Not checked:** on a real GPU, at 60 passes a second, how the wind sounds, and the arrows and the new fields in the
  editor's Inspector by hand.

## The sun's shadow under water, spray that colliders stop, whiter spray (late evening)
Three fixes after the evening's water. Build the engine and every project's game code again (the physics contract has
a new query: `GLT::physics::simulation::cast_points`; a class of your own that implements the interface needs it too).
Nothing was committed.

- **A floating thing's shadow lies under its own pattern on the sea floor.** They were apart because the caustics came
  down the way the water bends the sun's light (steeper than the sun stands) while the shadow came down the straight
  line to the sun: at 5 m and a sun 40 degrees up, 3 m apart. The shadow was the one in the wrong place. Now it
  follows the bent light in both of Forward+'s shadow paths:
  - **Traced shadows** (`plugin/path_tracer/shader/trace.rgen`, `sun_transmitted`): from a surface under the nearest
    water's level the shadow ray goes up through the water as steep as the water bent the light, then on towards the
    sun (two rays; the water's surface is met once on the whole way, also when it lies right at the level). The path
    tracer's own image does the same. `frame_data.water_level` (in the place of `lighting_pad`) is the level; the
    shadow payload has `before`, `bent` and `crossed`. Dry ground under the level keeps the straight ray.
  - **Shadow maps** (`plugin/forward_plus/shader/forward.frag`): a fragment under water asks the cascades about the
    place where its light went into the water; two more lookups along the straight line keep the shadows of what
    stands in the water between the fragment and the surface (`view_shadow` and `light_shadow` take `moved`).
  - The sun's light is absorbed over the bent way now (it was the longer straight one).
  - `plugin/forward_plus/test/traced_test.ed` checks it: a slab floating on a pond 4 m deep under a sun 45 degrees up
    shades the sand 2.5 m from under it, not 4 m, with the shadow maps and with the traced shadows.
- **Particles are stopped by colliders** (`core/src/render/particles.edh`): `particle_emitter` has `collide`,
  `collide_layers`, `bounce` and `friction`. A particle that hits a surface comes back with `bounce` of its speed into
  it and loses `friction` of its speed along it, then slides on; a body that moves carries along what it meets; a
  body that moves over a particle, or lands on it, pushes it out by the shortest way. Off by default, and nothing
  without a physics plugin.
  - The physics contract has `cast_points` (`core/src/physics/body.edh`: `moving_point`, `point_met`), which the
    physics plugin answers with Jolt's rays (`plugin/physics/src/simulation.ed`); sensors don't stop a point.
  - What it costs: 0.2 millionths of a second for each live particle of an emitter with `collide` (the water demo on
    the cloud's core), so 0.14 ms for the 700 drops of a crate's splash and about a millisecond for an emitter of 6000.
  - `plugin/physics/test/physics_test.ed` checks it: rain onto a crate (none gets in; without `collide` it falls
    through) and a slab driven over 40 drops that hang in the air (none ends up in it, all are pushed aside).
- **The ocean's spray** (`plugin/water`):
  - Its two emitters have `collide` on: the drops glance off a hull or a quay and run down it, and a boat that falls
    onto its own spray pushes it out of its way.
  - **A splash leaves at the rim of what made it** (`src/stir.ed`): the water under a body can't come up through it,
    so what is thrown up starts at the nearest open water around each place the body hit and flies away from the body.
    A crate makes a crown around itself; before, the spray started under it and went up through it.
    `water::stir::solid::owner_center` is gone.
  - **Whiter:** the drops are white water now, not clear beads (the bead look, `particle_look::droplet`, stays in the
    engine for clear drops): more and smaller, covering what is behind them, short streaks along their flight. The
    mist is a haze among them that is gone in about a second instead of large soft discs that hang in the air.
  - `GLT_WATER_DEMO_SLOW=<share>` lets the demo's time run slower, for pictures of a splash on a slow machine.
- **Not done, on `docs/todos.md`:** the second shadow ray's cost on a real GPU is not measured; with traced shadows
  the floor under some ten meters of water is darker than without (the two paths take different numbers for what
  the water swallows); the physics plugin answers the points one by one; a particle is a point (its size doesn't
  count) and a triangle mesh has no inside to push it out of; Edax refuses a `compile_time` array of tuples at
  namespace scope (E6001 in the cloud's edaxc).
- **Checked in the cloud** with the evening's wind work merged in (`particles.ed`, `particles.edh`, the path tracer's
  `common.glsl`, `state.edh` and `tracer.ed`, the water plugin's `plugin.ed`, its test and README and the physics test
  were changed by both): water, physics, terrain, world and audio tests 1 of 1 each, core 20 of 20, Forward+ 3 of 3,
  path tracer 2 of 2, the editor and the water demo run, Storm Keeper's code builds and its world runs.
  `core/test/wind_force_test.ed` has its own simulation and got the new query. One gap: the cloud's Edax is older than
  the PC's and has no `std::graph`, so `core/src/script/graph.ed`, `c_api.ed` and `script_graph_test.ed` were built
  there as they were before that move; nothing in this change touches them. Not seen on a real GPU.

## The ocean's traced reflections at every angle, splash settings on the ocean (night)
Build the engine again (and the game code: `water::ocean` has new fields). Nothing was committed.

- **Why the ocean's traced reflections came and went with the angle.** The path tracer kept a vertex's colour as four
  numbers from 0 to 1 in eight bits. The ocean's rings keep their sizes in their colour (the cell's side, the ring's
  reach, the hole for the finer ring, which corner a vertex is), so since the rings came (2026-12-22) the path tracer
  moved another mesh than the one Forward+ draws: coarse rings that did not make room for the finer ones and lay over
  them. A water pixel takes its traced reflection only where the traced water is the pixel's own water, by distance,
  and at a low angle a few centimeters between the two are meters along the view: the reflection was there in some
  places and at some angles and gone in others. The same layers took light from the sun on its way down, which is why
  the sea floor was dark with traced shadows, and cost the rays that crossed them.
  - **The fix** (`plugin/path_tracer`): a vertex keeps its colour as four half floats, in the two numbers the vertex
    had spare (`shader/common.glsl`: `vertex_color`, `vertex_color_bits`; `hit.glsl`, `deform.comp`, `emission.comp`;
    `src/scene/meshes.ed` packs them). No more memory, nothing more to read, and fewer layers of water for a ray to
    cross.
  - **So it does not come back** (`plugin/forward_plus/shader/draw.glsl`, `traced_reflection_share`): the traced
    water counts as the pixel's own when the two lie within a hundredth of their distance of each other across the
    surface, not along the view. And `test/traced_test.ed` has water that its mesh's colour lifts by 2.5 m with a wall
    behind it, seen from low: 546 pixels show the wall's reflection, none with the colour cut to 0 to 1.
  - Seen on the software renderer: the rock, the crate and the quay mirrored in the demo's sea from 1.2 m up, and the
    sea floor lit again with traced shadows. Not seen on the RTX 4070 Ti.
- **Splashes on the ocean** (`water::ocean`, a new group in the Inspector): `stirred` (off: bodies leave this water
  alone), `splashing` (how much a hit throws up), `splash_from` (how fast a body has to meet the water, 1.8 m/s),
  `splash_force` (how hard it is thrown), `drop_size`, `wall_splashing` (the sea's own spray at walls and rocks),
  `body_waves` (a wake's and a splash ring's height) and `body_foam` (the white water bodies leave). All 1 as the
  water was; a body's `Stirring` component still scales its own waves and spray. `water::stir::layer` has `amounts`
  for them; `water_test` checks that an ocean can keep a hit from throwing water up.
- **Checked** on the tree as it was before the realistic sky came at 20:41: water, physics, terrain, world and audio
  tests 1 of 1 each, core 20 of 20, Forward+ 3 of 3, path tracer 2 of 2, the editor and the water demo run. The sky's
  delivery changed eleven of the same files (the path tracer's `common.glsl`, `hit.glsl`, `emission.comp`,
  `deform.comp` and `state.edh`, Forward+'s `draw.glsl`, three READMEs, the todos, this file): merged line by line,
  no line of either lost, but **not built together** in the cloud, which has neither the sky's files nor an Edax with
  `std::graph`.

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

## A plugin can add to the picture, and the first one: a realistic sky (night)
Steps RF0 to RF3 of `docs/roadmap/render_features.md` and RS0, RS1 of `docs/roadmap/realistic_sky.md`. No change to
Edax, no file to delete. Build the engine, then the game code. Nothing was committed.

- **Render features** (core: `src/render/feature.edh/.ed`, `feature_host.edh/.ed`, both new): a plugin adds a source to
  `ctx.services.features`; every renderer gets a feature object of it, which copies what it needs out of the world and
  declares textures and compute passes. What it publishes is a texture any material can name. No renderer knows the
  plugin, no plugin the renderer. **Other than planned:** the part that runs the passes is one class in core for all
  renderers, not one in each.
- **Material contract:** `sample_volume` and `sample_cube` for such textures, `sky_light(direction, roughness, light)`
  for the sky's light, and a new domain `sky`: `sky()` runs every frame and is the light around everything. The
  editor's Background picker lists sky materials.
- **Forward+** draws a sky material a pixel at a time and lights surfaces with its blurred light (`shader/sky_light.comp`);
  the **path tracer** draws it into its cube every frame.
- **Environment:** `fog_sky` (how much of the fog's colour is a sky material's light behind it; only with a sky
  material) and `GLT::render::forced_environment`, surroundings something sets in place of the world's own, as
  `GLT::wind::forced` is for the wind. Renderers ask `environment_now`.
- **New plugin `plugin/realistic_sky`:** Sky (`sky::day`: hour, day, latitude, day length) and Weather (`sky::weather`:
  ten presets, blending, haze, wind) on the World entity. See its README. A project has to name it in `plugins`. **No cloud
  shapes, no rain yet:** a closed cover is an even grey.
- **One light, not two:** the roadmap had a second directional light for the moon. The world's first one is the sun
  and, once the sun is down, the moon.
- **Water:** its own colour and its foam are as bright as the light over it, and it mirrors the sky, under a sky
  material only. Without one it looks as before.
- **Path tracer, fixed:** bounces taken over from other pixels were dimmed by the fog twice, so the ground in thick fog
  was far too dark. This changes foggy pictures without a sky as well.
- `plugin/forward_plus/build.ed` exports its modules, for the sky's picture test. The GPU tests touched here now fail on
  messages of the Vulkan validation layer.
- **Checked:** see the end of `docs/roadmap/realistic_sky.md`, RS1.

## The launcher asks the engine for its plugins, and every plugin is a card (night)
Build the engine **and** the launcher. No file to delete. Nothing was committed.

- **What was wrong:** the launcher said "none in this engine: it runs without one" for every target. It opened the plugin
  files itself to read what they say about themselves, and since the engine is one program that its plugins link, no
  other program can open them (`undefined symbol: edax_effects_6engine`). A rebuilt launcher had the same fault.
- **The engine lists them:** `engine --list-plugins <file>` writes the catalog and stops (about 10 ms). Core has
  `GLT::catalog::write_list` and `read_list` for the file, `core/test/catalog_test.ed` checks them.
- **The launcher** runs that for each engine. An engine that can't answer (one built before this) is told so in place of
  empty targets, and a plugin file the engine can't open is named under "left out". An engine that was built while the
  launcher is open is read again when a project's edit page or its plugins are opened.
- **One card for every plugin** (`launcher/src/pages/plugins.ed`): the extensions have the targets' card, with a check
  box in place of the radio dot, their category, and what they need or who needs them. The cards share the row's width.
- **Checked** in the cloud: the page by pictures and clicks (an extension switched on and saved, one that others need stays
  on), an old engine, a broken plugin file. `assimp_factory` was not in that copy.
- The traced reflections' round and the realistic sky, which had not been built together before: they are now, and all tests
  pass on the merged files (core 22 of 22, water, physics, terrain, world, audio, Forward+ 3 of 3, path tracer 2 of 2,
  the sky 2 of 2, Storm Keeper's code builds).

## Rain and snow that know what is covered; Sky and Weather on any entity (night)
The sky plugin, the render features in core, both renderers, a parameter of the water. New files: the sky's `src/fall.edh`, `fall.ed`,
`cover.edh`, `cover.ed`, `shader/state.glsl`, `cover.glsl`, `falling.material`, `splash.material`; Forward+'s
`shader/scene_view.comp`. No file to delete. Nothing was committed.

- **Sky and Weather can be added to any entity.** They were components already, but marked so that the Inspector offered them
  on the World entity only. One of each counts. A world with a Sky and no directional light says so in the log.
- **Rain and snow** fall while the weather has them: streaks, faint sheets further off, flakes, splashes where the rain lands. They lean
  with the wind and stop under anything opaque that is drawn. Water shows the drops' rings (`environment.rain`, set by
  the sky, or by hand in the Environment without one), and rain beats its small waves flat.
- **`sky::covered(world, point)`** for game code: whether something solid keeps the rain off a point (a physics ray). *Show
  cover* in the Weather draws it.
- **Scene views** (roadmap RF5): `frame_builder::view(scene_view)` gives a render feature the distance to everything opaque
  along a direction, as a texture. Forward+ draws it with its shadow views, the path tracer sends rays.
- **Path tracer:** blended materials with `translucency` are specks in the air: over the image, sharp, not in the history. Light
  reuse no longer mixes a surface behind a blended one with its neighbours: it was far too dark there. Still open: what is seen
  through a clear part of another blended surface comes out about half as bright as it should. The lighting it traces
  for Forward+ no longer stops at blended surfaces.
- **Found in Edax:** an `if` with text as its value inside a formatted string doesn't compile (E6001).
- **Checked:** on a software GPU: core 22 of 22, physics, water, audio, terrain, world, Forward+ 3 of 3, path tracer 2 of 2, the sky's two
  (new: a slab over a floor in upright and in slanted rain, in both renderers; what falls; components on entities of their
  own); the engine runs with rain, storm, blizzard and calm water, and Storm Keeper's harbour in the rain. **Not checked:** a real GPU's
  speed, how it moves at 60 frames a second, `sky::covered` by numbers, a searchlight in the rain, adding the components by hand in the editor.
- **Together with the loading screen and the compositor** (put together on 2026-12-24, with Edax of that night): core 23 of 23, all
  plugins' tests as above, Storm Keeper's code and the launcher build, its harbour runs in the rain through the compositor.

## A loading screen, the engine's compositor, widgets that are kept (late night)
Needs Edax of this night (`std::ui::retained`, fonts with versions of their own): build and install edaxc first, then
the engine and the editor, then every project's game code. Nothing was committed. Roadmap: `docs/roadmap/ui.md`.

- **What you see:** a game shows a loading screen from the moment its window opens until its first image is drawn:
  the logo with a soft glow behind it, what the engine is setting up right now, a bar, the steps that are done with
  their times. The editor shows it while it starts, and in the Scene while the renderer starts and while a play
  session starts.
- **A project's own loading screen:** `loading_screen = ui/loading.widget` and `design = ui/game.design` in
  project.edp (files of the content folder), or **Game settings, Loading screen** in the editor. A widget file is
  text; what it can show is listed in `core/src/ui/loading_screen.edh`. The engine's own is
  `core/asset/ui/loading.widget` and can be copied as a start.
- **`GLT::loading`** (`core/src/loading/report.*`, new): what the engine is setting up, said with one call from any
  thread (`GLT::loading::step("World", "reading dev_world.world")`, `detail`, `progress`). A step ends when the next
  begins. The engine reports the plugins it finds and starts (each by name), its services, workers, the window, the
  renderer, each plugin for each session that starts, and the renderer's first frame.
- **How far a start is:** what each step took is kept in `<project>/cache/loading.cfg`; the next start shows the share
  of that time that is behind it. A project's first start shows a running bar.
- **`GLT::ui::loading_screen`** (`core/src/ui/loading_screen.*`, new): the screen made from the project's settings,
  shown by whoever draws the window.
- **`GLT::compositor`** (`core/src/render/compositor.*`, new) **draws the main window of a game.** It owns the
  window's presenter; the project's renderer draws offscreen on that device, as it already does for the editor, and
  the compositor shows its image. While a load runs a thread of its own draws the loading screen, so it moves while
  the main thread is busy. **This changes how a standalone game shows its frames** (the main thread presents once a
  pass, one more copy of the image). `--renderer-window` starts the engine the old way, without a loading screen.
- **`GLT::application`:** `present_window(seconds)` (the game loop calls it once a pass: a new part "present the
  window" in the Main lane), `take_window()` (a plugin that draws the window gets the engine's presenter),
  `finish_start()` (the start's load is over; the engine says so itself while it draws the window).
- **The editor** takes the engine's presenter instead of making a second device (`start_ui`, `make_gpu` has a
  `given` presenter). `GLT::editor::upload` is declared in `window/presenters.edh` now.
- **`core/src/entry_point.ed`** lists the three new modules. **`core/build.ed`** has `loading_test`.
- Checked on a software GPU: core 23 of 23 tests (`loading_test` new), water, physics, terrain, world and audio 1 of 1
  each, Forward+ 3 of 3, path tracer 2 of 2; the water demo and Storm Keeper's world start through the loading
  screen into the game; the editor starts, shows the loading screen in the Scene at its start and at Play, and its
  game settings list the new section; a project with a widget file and a design of its own shows them.
- **Not checked:** a real GPU. Frame times and latency of a standalone game through the compositor are not measured.
- **Not in yet** (`docs/todos.md`): plugins and renderers reporting their own steps, a load held open until a world
  has streamed in, the loading screen moving in the editor while the main thread is busy, widgets in a running game
  (menus, HUD), graph nodes and the widget editor window.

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

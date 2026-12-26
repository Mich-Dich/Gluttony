
# Planned plugins
- realistic sky: begun 2026-12-23 (`plugin/realistic_sky`: time, weather, the atmosphere, rain and snow, clouds, weather and wetness by
  place, lightning); weather that moves by itself, snow on the ground and thunder are left
  (`docs/roadmap/realistic_sky.md`)
- Space background
- ballistics (bullet tragectory, penetration, receshe, ...)
- hovering
- mission design (objectives, descriptions, conditions, progress tracking, ...)

# Engine structure
- **The engine's files as YAML** (Edax has `std::serialize::yaml` and `std::serialize::binary` since 2026-12-24: one
  object saves and loads with the same calls, a struct's fields by reflection, `@std::serialize::skip` on what is not
  saved; `~/workspace/edax/docs/design/stdlib/io/serialize.md`). Done 2026-12-25: every graph (`.gpgraph`, `.gterrain`,
  `.gpmesh`, `.genum`, `.gscript`) and the text files beside baked meshes. Left: what is binary today and can't be read or merged
  by hand, prefabs (`.gprefab`) and a world's entities and regions (`std::ecs`'s save); and the text files in formats of their own:
  worlds (`.world`), materials (`.gmat`, `.gminst`), widgets, input, settings. Baked and large data (meshes, textures, shore maps) and
  `std::asset`'s container stay binary.
  Components would be written with `std::yaml::node_of` by their `@std::ecs::persist` name; decide per file kind,
  and keep reading the binary files that exist.
- The engine is one program that its plugins link (done 2026-12-23). Left of it: a tool or a second program that wants
  to load the engine's plugins (a player without the editor's parts, a headless server) cannot, since a plugin only
  loads into `engine`. If that is wanted, the shared library comes back for that case, or the tool is a mode of
  `engine`. Windows and macOS: Edax has plugin hosts on Linux only.
- Names: the hooks' parameter `ctx` (every plugin), and single-letter names in the files the 2026-12-22 review didn't
  reach.
- Names that still say "editor" in the core: the settings window `GLT::settings::window::editor` and the component
  `GLT::prefab::editor_only` (saved in prefab files as `glt.prefab.editor_only`: renaming it needs the files read both
  ways for a while).
- Edax: a later argument can invalidate an earlier reference argument of the same call
  (`first(list[0], growing(mut list))` compiles and reads freed memory). See Edax's CHANGES of 2026-12-22.

# Game interface
Roadmap: `docs/roadmap/ui.md`. Done 2026-12-23: widgets that are kept (Edax `std::ui::retained`), the loading screen
(`GLT::loading`, `GLT::ui::loading_screen`), the compositor that draws a game's window. Done 2026-12-24: a load that
ends when it has settled, the widget editor and the design editor (first versions), widget files placed in widget
files.
- **A renderer cannot say what it does on the render thread:** `GLT::loading::pending` and `step` touch the engine's
  shared state, which Edax does not allow from plugin code on another thread (E4235). The loading screen notices the
  work by its long passes, without a name. To name it, the frame's context has to carry a report the renderer writes
  into and the render system hands on.
- **The compositor on a real GPU:** a standalone game's frames now go through it (the renderer draws offscreen, the
  main thread presents once a pass). Frame times, pacing and latency against `--renderer-window` (the old way) are not
  measured. Once it is confirmed, the renderers' own window code and the option can go.
- **Plugins report their own steps** (`GLT::loading::step`, `progress`, `pending`): the terrain's and the shore's
  bakes, regions streamed, acceleration structures built. Today the screen says "the world's first frame" for all of
  it. The world plugin should say "still streaming" with `pending` and so keep the screen up.
- **Compiled shaders are kept while the engine runs** (`GLT::render::compiled_shaders`: a second view compiles nothing the
  first did, render features' passes included). Left: keeping them in a file, so that the engine's start and a new material
  variant cost nothing the second time.
- **Opening a graph's preview** makes a whole renderer on the main thread (its pipelines: about 100 ms on a real GPU).
- **The world runs behind the loading screen** during the renderer's first frames: sessions should stand still until
  the start's load is over.
- **A loading screen for a level the game loads itself:** `GLT::loading::begin` and `end` work from game code, and the
  compositor shows the screen; nothing reports a world's streaming as steps yet.
- **The widget editor, what is left** (roadmap U4): moving and resizing on the preview with anchors as handles,
  dragging an element onto the preview, several widgets picked, copy and paste between files, a tab for the widget's
  code. A file's comments are lost when the editor writes it. A preview's size, design and values are not remembered
  between runs. Changed image files are read again only when the editor starts anew.
- **The design editor, what is left** (roadmap U5): the faces and sizes of the text roles (only scaled together
  now), transitions played on their own.
- **Background blur** (a look that blurs what is behind its box): needs what the renderer drew as a texture the
  interface samples, and a blur of it; the draw list has neither. With the screens of a running game (the compositor
  has the image).
- **A widget file placed in another has no values of its own:** two health bars placed from one file show the same
  `{value}`. A placement should be able to rename the values its file uses ("health" is "player.health" here).
- **A project's own images in a widget file** are read from PNG files only.
- **Widget and design files have no tile picture of their own** in the Content browser (the plain file's), and no kind
  to filter by.
- **The engine's loading screen in a shipped game** takes its colours from `style.cfg` of whoever runs it (Gluttony's
  default green without one). A game that wants its own colours names a design.
- **Not checked in the cloud:** the Delete key in the widget editor (the virtual screen has no such key; the trash
  button runs the same code), everything on a real GPU, the screens at a real frame rate (one to two frames a second
  here), Storm Keeper itself with its screens.
- **Screens of a running game, what is left** (roadmap U2; the `screens` plugin is the first part): gamepad focus, a
  stack of menus with "back", a menu before the world is loaded, screens per player and in the editor's other player
  windows, text typed into a screen. A click that closes a menu can reach the game in the next pass while its button
  is still held. A screen's input action only works while a mapping context that maps it is on for the player.
- **Escape in the editor's Play** gives the keys back to the editor and the game doesn't get it, so a pause menu that
  is only on Escape opens in a standalone game but not in the editor (Storm Keeper's is on P as well). A key of the
  editor's own for letting go of the pointer (Unreal: Shift+F1), set in the editor settings, would leave Escape to
  the game.
- **Storm Keeper has no Screen components yet:** its world and prefabs are binary files, so they are added in the
  editor (two components: `plugin/screens/README.md` says which). The files they name are in its `content/ui`.
- **A standalone game never holds the pointer** (it is always free and seen); only the editor's Play holds it. A game
  that turns a camera with the mouse wants it held while no menu is open.
- Next steps of the roadmap: the rest of U2 above, or the code of a widget (a graph by default, a script later), then
  more widget kinds (text input, slider, toggle, scroll area, list).

# Rendering
- **Hardware checks** (done 2026-12-23 for ray tracing: Forward+'s traced lighting and the path tracer). Left: the
  list of GPUs whose driver only emulates ray tracing is by name (NVIDIA's GTX, TITAN X, Quadro P and M) and was not
  tried on such a card; a slow-rays watchdog catches what the list misses (two frames over 250 ms), which on a
  machine that is only slow for a moment switches the traced lighting off until the renderer is attached again.
  Other features that need hardware (none so far) would use the same `set_unavailable`.
- **The traced lighting's cost** (2026-12-23: shadow rays ask a material only for what it lets through, the sun is
  sampled two to four times, the caustics' photons follow `traced_resolution`). Measured on the software renderer
  only (shadows 3.4 times cheaper there, everything on 2.7 times); **measure it on the RTX 4070 Ti** with a new
  trace (GPU lane: "traced: scene structures", "traced: rays"). What is left if it is still too slow:
  - the "glass" pass runs the water's whole material a second time for every water pixel (its reflection), and the
    primary ray a third time where the view meets water first; one evaluation could serve both.
  - the caustics map is made anew every frame (1024 x 1024 photons at full detail); it could be made every other
    frame, or at half size when the sea is calm.
  - on the CPU the tracer's `prepare_instances` takes 4.8 ms and about 3,600 heap allocations a frame in a debug
    build (zones "tracer: meshes", "tracer: instances", "tracer: moved meshes and scene", "tracer: frame data" say
    where); it builds its lists anew every frame instead of keeping them.
  - `GLT::game::session::update` has 3.9 ms a pass that no zone named in the debug build (now: "animation",
    "scripts and script graphs", "prefabs and procedural meshes", "hierarchy and poses", "particles").
- **The sun under water with traced shadows** (2026-12-23: its shadow rays follow the bent light, two rays for a
  surface under the water's level). Left: what the second ray costs on the RTX 4070 Ti is not measured (the first is
  short; the overlay's "traced: rays" says). The dark floor under deep water with traced shadows was the ocean's mesh
  in the path tracer (its rings lay over each other and each took its share of the light): gone with the fix below.
- **A mesh the path tracer moves has to be the mesh Forward+ draws** (2026-12-23: a vertex's colour was cut to 0 to 1
  in eight bits, and the ocean's rings keep their sizes there; now four half floats). Left: nothing checks this for a
  new input of `vertex()`. `plugin/forward_plus/test/traced_test.ed` checks the colour; a material that reads something
  else in `vertex()` (a texture the path tracer binds differently, a new field of `vertex_data`) needs its own check.
- **Particles and colliders** (2026-12-23: `particle_emitter.collide`, the simulation's `cast_points`). Left: the
  physics plugin answers the points one by one from Edax (0.1 to 1 millionth of a second each on the cloud's core; an
  emitter of 6000 is about a millisecond). If that shows in a trace: one call into Jolt for all of them, on the
  thread pool. A particle is a point: its size does not count, and a triangle mesh or a height field stops it only
  from its front (a body made of triangles has no inside to push a particle out of). Particles don't push bodies.
- **Edax: a `compile_time` array of tuples at namespace scope** is refused by code generation (E6001, "does not
  support storing this compile_time constant in the program yet", the cloud's older edaxc; `plugin/water/src/stir.ed`
  keeps its sixteen directions as a local list instead). To try with the current edaxc.
- **`@std::optimize{ .level = speed }` on `core/src/render/water.ed` gives wrong numbers** (the cloud's older edaxc:
  the file has `surface_of` under `@std::simd::multiversion`). Seen twice: `water::sample` in the plugin returned NaN
  after a call of core's `water_height`, and with the annotation alone added the water test fails in
  `shore_turns_waves` ("core's surface and the plugin's agree before the wall": 0.69 m apart, 0 without it). Not in
  the code. To try again with the current edaxc, and an Edax bug to report if it is still there.

# Water
- **The stirred water's areas** (`water::stir::area`: rectangles, levels, grids that turn with their entity,
  2026-12-24), what is left:
  - **The mesh is lifted by the stirred water unfiltered:** the vertex stage reads a grid's texture as it is,
    also where the mesh's cells are four and more times the texture's (the rings from about 15 m from the camera on,
    all of them under a high camera, and every ring's last cells, where its vertices slide as the camera moves). The
    sea's own waves that are too short for the mesh are left to the normals there; the stirred water's are not, so a
    wake's shape can wobble at a distance. Wanted: the height read at the mesh's cell size (mip levels for a live
    texture: core's `texture_data::make_live` has one level; or a few taps in the vertex stage). Not seen on a real
    GPU yet: ask before doing it. With levels the coarser grids' textures are such a read already where the fine
    grid has given way.
  - **A grid that turns is laid anew every 20 degrees** (`turn_step`), and each time about 2 % of a wave's height is
    lost and waves shorter than three cells more. A boat that turns hard for a long time loses its fine ripples
    faster than one that goes straight. Not seen on a real GPU yet whether the step shows (the drawn water is read
    from the new grid from one frame to the next). If it does: lay the new grid a few degrees ahead of the turn, or
    keep both for some frames and fade.
  - **Waves the coarser level cannot carry end at the fine grid's edge** (shorter than about two of its cells). And
    a body is put into every level it is in, each on its own; the coarser one then takes the finer one's water
    where that lies over it, so only outside the finer grid its own counts.
  - **The costs are the cloud's** (`edaxc test --mode=release` in `plugin/water` prints them): measure on the tower,
    in a session, with the ship (the bodies' and the walls' part is not in those numbers). The passes of several
    grids run one after the other on the main thread; grids of different areas could run on the pool's threads.
  - The last grid ends at its edge: waves that leave it are gone.
  - The path tracer's own reading of the stirred water (through the material) is not looked at with several or
    turned grids; Forward+'s caustics are (four in its frame data, each with how it lies).
  - An area's settings changed while the game runs make new, still grids (the water in them is gone).
  - One speed carries all waves, in every grid (2.6 m/s): a coarse grid's waves are no longer ones.
  - Once, in the cloud, a run of the water demo drew every object black for its whole length (right after another
    run had been killed); five more runs did not. Cause not found: watch for it on a real GPU.
- **One reader for a geometry's positions:** `GLT::render::positions_of` (core, `render/mesh`) is new; the physics
  plugin (`positions_of` in `src/simulation.ed`), the mesh optimizer, the procedural meshes, the editor and Forward+
  still read the "position" field with their own pointer code. Move them over.
- **Remove the script graphs' *Float on water* node** (`float_on_water`, `core/src/script/graph.ed` and its test): the
  water plugin floats every dynamic body now (`plugin/water/src/buoyancy`), and a graph that still uses the node lifts
  its body twice. Storm Keeper's ship no longer uses it.
- Floating: a body that lies still is woken by the water's push every step, so it never sleeps; the sea under a body
  is looked at at 4 or 9 points, so waves shorter than a long hull are evened out under it.
- **Areas with another weather or sea** (2026-12-25: `core/src/world/area`, `sky::weather_area`, `water::sea_area`), what is left:
  - Nothing of it is measured on a real GPU: the clouds with areas ("sky: the clouds in view", the "sky: the weather by place"
    maps), wet ground, the beams in the haze, the spray and the rain on the sea.
  - New outline points made by the editor are not in its undo list.
  - A turning ocean wind: the waves that are nearly flat in the ocean but high in an area turn at once there.
  - The beams are Forward+'s only where its haze is thin; the noise of their nine reads shows a little towards a low sun.
- **The shore map** (the sea's waves know the land: shelter, shallow water, surf; `plugin/water/README.md`), what is
  left:
  - The waves run on over the land (done 2026-12-23, `run_up`: they give way only as fast as they run, so they
    reach a steep shore nearly whole and wash over what is lower than their crests). Left of that: the water on the
    land is the wave's own surface at that moment, with no momentum (no bore that runs on, no backwash); what a wave
    gives up per wave length, how much faster over land and how far inland the sea's shelter reaches are constants
    in `src/shore.ed` (`gives_way`, `faster_ashore`, `ashore_reach`), tried on the demo's islands only; the depth
    the waves feel is worked out again when the sea changes (four sweeps over the map for each of the two groups of
    waves, on the main thread); the stirred water and a boat's wake stop at the still waterline; sand does not
    stay dark where it was wet; the white water on land goes by the map's distance to land (cells of 2 m to 6 m),
    not by how thick the water really is there: a material can't read the depth of what is behind it (the contract
    has no such input), which would also let the water's edge fade out softly.
  - The waves turn towards the shore, steep land throws them back and the breakers' trains break on the beach (done
    2026-12-23). Left of that: the turning is known for two wave lengths (12 m and 72 m) and eight ways, a sea's is
    read between them; a wall throws back the waves of the place in front of it as its mirror (right before a
    straight wall, a guess around a corner and between two walls, where it fades out); a wave thrown back only lifts
    the surface (its crests do not lean) and is not sheltered or thrown back a second time; the swell itself has no
    breaker (it gives way and leaves surf, only the trains throw a lip); a breaker's lip needs cells a quarter of a
    meter across in the shallows, so from a camera high up only its white water shows.
  - The lag is kept in a texture of bytes, two a number, and the material reads four cells and puts them together
    (a lag read between cells in one go came out wrong on the software renderer, which rounds what it reads to a
    byte). A live texture with 16 bits a channel (`material_library::write_texture` only takes rgba8) would make it
    one read per vertex and pixel instead of four.
  - The surf is a simple picture: lines along the distance to land.
  - Forward+ takes what is under the water from the drawn surface's depth (done 2026-12-23). Left of that: from
    under the water it still works the surface out from the frame's waves (as the land has them at the camera),
    and so do particles (`water_path` in `particle.vert`); how deep a fragment is under the surface is taken from
    how far the view goes down through the water to it, which is the depth under the place the view enters, not
    under the fragment (a few decimeters off under steep waves: only how much light is absorbed and how wide the
    caustics are go by it).
  - The caustics (done 2026-12-23: from the sea's own small waves and the stirred water). Left of that: a fragment
    takes the light of the one patch of surface straight up the sun's way (no adding up of the several patches
    that send light to one place below the depth they focus at), so far down the pattern is a guess that looks
    right, not a count of the light; the land's shelter and the gusts do not change them from place to place (the
    frame has the waves as they are at the camera); breakers, foam and the drawn wake cast nothing; the path
    tracer's caustics map is still the path tracer's own.
  - What the land does to a sea is worked out on the main thread when the wind or the swell turns by some degrees or
    the waves' lengths change (some milliseconds for 1024 x 1024 cells); a wind that turns all the time would do that
    often. The bake itself (0.6 s on the cloud's slow core for 1024 x 1024 cells, most of it the waves' lag for
    sixteen seas) is on the main thread too, and at a session's start it can run twice (once at once, once when the
    physics has made its shapes): fine while the terrain stays, a job for a worker if terrain is ever made while a
    game runs or if dragging a rock in the editor stutters.
  - Triangles thinner than a cell of the map (2 m) can be missed; the numbers (how far the sea spreads, what a bank
    lets through, what is left in shelter) are constants in `src/shore.ed`, not settings.
- **The stirred water** (bodies make waves, foam and spray by themselves: `plugin/water/README.md`), what is left:
  - What stands still is a wall to it (shores, rocks, quays), with foam and spray where the sea hits. Left there:
    a wall stands where the still water level is (the sea's own waves run on over land, the stirred water does not
    follow them; its wash is as strong as the land is steep there); how hard the sea hits (speed towards the wall times the crest's
    height) is a simple measure with fixed numbers (`whitens_from`, `thrown_from`, `piles_up`, `throws` in
    `src/stir.ed`); only how much spray it throws is a setting (the ocean's `wall_splashing`); triangles on a body that moves (a kinematic mesh collider) do not take part.
  - A big mesh collider in the grid is gone through triangle by triangle whenever the walls are put up (1.8 ms for
    100,000 on the cloud's core). If that shows: sort its triangles into coarse cells once.
  - It ends 32 m from the point it lies around (the water the view looks at, at most 20 m before the camera). A
    second, coarser grid around it would carry a wake further out, and a camera more than about 45 m from its boat
    sees none of it.
  - The water is drawn inside an open hull (the heap under a body is hidden, the sea itself is not).
  - Spray off a breaker's lip (a breaker throws none).
  - How much is thrown up depends on the frame rate at very low rates: a body's sinking is measured per pass, and at
    two frames a second a crate dropped from five meters throws nearly nothing (seen on the cloud's software renderer;
    `GLT_WATER_DEMO_SLOW` is the way around it for pictures).
  - Its cost on a real machine is not measured (about 1.7 ms a pass in a debug build on the cloud's slow core while
    something moves in the water, nothing while nothing does). If it is too much: the waves and the picture only over
    the cells that move, or the grid on the GPU.
- Tessellation: `resolution` 128 costs 3.6 times the vertices of 64, and three quarters of them are outside the view.
  Skipping the waves for vertices outside the frustum needs the view in a material's `vertex()` (the contract has only
  the camera's place).
- The look: refraction is still missing in Forward+ (`plugin/water/README.md`, "Not yet"). The water mirrors a sky
  material (done 2026-12-23, realistic_sky's); without one the reflected sky is the ocean's own two colours.

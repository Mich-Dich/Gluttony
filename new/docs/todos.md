
# Planned plugins
- realistic sky: begun 2026-12-23 (`plugin/realistic_sky`: time, weather, the atmosphere); clouds, rain and snow are left
  (`docs/roadmap/realistic_sky.md`)
- Space background
- ballistics (bullet tragectory, penetration, receshe, ...)
- hovering
- mission design (objectives, descriptions, conditions, progress tracking, ...)

# Engine structure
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
(`GLT::loading`, `GLT::ui::loading_screen`), the compositor that draws a game's window.
- **The compositor on a real GPU:** a standalone game's frames now go through it (the renderer draws offscreen, the
  main thread presents once a pass). Frame times, pacing and latency against `--renderer-window` (the old way) are not
  measured. Once it is confirmed, the renderers' own window code and the option can go.
- **Plugins and renderers report their own steps** (`GLT::loading::step`, `progress`): meshes uploaded, pipelines
  compiled, acceleration structures built, the terrain's and the shore's bakes, regions streamed. Today the screen
  says "the world's first frame" for all of it.
- **A load a plugin can hold open:** at Play the Scene shows the copy once it is drawn twice, which can be before its
  regions are in. The world plugin should be able to say "still streaming" and keep the screen up.
- **The loading screen in the editor stands still while the main thread is busy** (it is drawn with the editor's
  frames; Play starts with two or three of them). In a game and before the editor's first frame it has a thread of
  its own. The editor could lend its presenter the same way, or be asked for a frame while the game loop waits for
  the render thread.
- **The world runs behind the loading screen** during the renderer's first frames: sessions should stand still until
  the start's load is over.
- **A loading screen for a level the game loads itself:** `GLT::loading::begin` and `end` work from game code, and the
  compositor shows the screen; nothing reports a world's streaming as steps yet.
- **The textures of a loading screen changed in the game settings** are freed; a project's own images are read from
  PNG files only.
- Next steps of the roadmap: screens of a running game (menus, HUD, input, gamepad focus), graph nodes, the widget
  editor window, the design editor, more widget kinds (text input, slider, toggle, scroll area, list).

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
- **One reader for a geometry's positions:** `GLT::render::positions_of` (core, `render/mesh`) is new; the physics
  plugin (`positions_of` in `src/simulation.ed`), the mesh optimizer, the procedural meshes, the editor and Forward+
  still read the "position" field with their own pointer code. Move them over.
- **Remove the script graphs' *Float on water* node** (`float_on_water`, `core/src/script/graph.ed` and its test): the
  water plugin floats every dynamic body now (`plugin/water/src/buoyancy`), and a graph that still uses the node lifts
  its body twice. Storm Keeper's ship no longer uses it.
- Floating: a body that lies still is woken by the water's push every step, so it never sleeps; the sea under a body
  is looked at at 4 or 9 points, so waves shorter than a long hull are evened out under it.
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

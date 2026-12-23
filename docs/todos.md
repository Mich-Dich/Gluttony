
# Planned plugins
- realistic sky
- Space background
- ballistics (bullet tragectory, penetration, receshe, ...)
- hovering
- mission design (objectives, descriptions, conditions, progress tracking, ...)

# Engine structure
- The core becomes the program again (no `libcore.so`). Needs Edax first: **plugins link the program** (a plugin
  resolves its symbols against the program that loads it, as `-rdynamic` does in the C++ engine). Today a plugin can
  only link a shared Edax library, which is why the core is `libcore.so` and the program a second, small target
  (`core/src/entry_point.ed`, back in `core/src` since Edax lets a program's root stand in the library's folder).
- Names: the hooks' parameter `ctx` (every plugin), and single-letter names in the files the 2026-12-22 review didn't
  reach.
- Names that still say "editor" in the core: the settings window `GLT::settings::window::editor` and the component
  `GLT::prefab::editor_only` (saved in prefab files as `glt.prefab.editor_only`: renaming it needs the files read both
  ways for a while).
- Edax: a later argument can invalidate an earlier reference argument of the same call
  (`first(list[0], growing(mut list))` compiles and reads freed memory). See Edax's CHANGES of 2026-12-22.

# Water
- **One reader for a geometry's positions:** `GLT::render::positions_of` (core, `render/mesh`) is new; the physics
  plugin (`positions_of` in `src/simulation.ed`), the mesh optimizer, the procedural meshes, the editor and Forward+
  still read the "position" field with their own pointer code. Move them over.
- **Remove the script graphs' *Float on water* node** (`float_on_water`, `core/src/script/graph.ed` and its test): the
  water plugin floats every dynamic body now (`plugin/water/src/buoyancy`), and a graph that still uses the node lifts
  its body twice. Storm Keeper's ship no longer uses it.
- Floating: a body that lies still is woken by the water's push every step, so it never sleeps; the sea under a body
  is looked at at 4 or 9 points, so waves shorter than a long hull are evened out under it.
- **The stirred water** (bodies make waves, foam and spray by themselves: `plugin/water/README.md`), what is left:
  - What stands still is a wall to it (shores, rocks, quays), with foam and spray where the sea hits. Left there:
    the sea's own waves (the ocean's) still go through a wall, so a harbour is only calm in its stirred water, and
    the breakers break anywhere, not on the shore; a wall stands where the still water level is, so a beach's
    waterline does not move with the waves in it; how hard the sea hits (speed towards the wall times the crest's
    height) is a simple measure with fixed numbers (`whitens_from`, `thrown_from`, `piles_up`, `throws` in
    `src/stir.ed`), not a setting; triangles on a body that moves (a kinematic mesh collider) do not take part.
  - A big mesh collider in the grid is gone through triangle by triangle whenever the walls are put up (1.8 ms for
    100,000 on the cloud's core). If that shows: sort its triangles into coarse cells once.
  - It ends 32 m from the point it lies around (the water the view looks at, at most 20 m before the camera). A
    second, coarser grid around it would carry a wake further out, and a camera more than about 45 m from its boat
    sees none of it.
  - The water is drawn inside an open hull (the heap under a body is hidden, the sea itself is not).
  - Spray off a breaker's lip (a breaker throws none).
  - Its cost on a real machine is not measured (about 1.7 ms a pass in a debug build on the cloud's slow core while
    something moves in the water, nothing while nothing does). If it is too much: the waves and the picture only over
    the cells that move, or the grid on the GPU.
- Tessellation: `resolution` 128 costs 3.6 times the vertices of 64, and three quarters of them are outside the view.
  Skipping the waves for vertices outside the frustum needs the view in a material's `vertex()` (the contract has only
  the camera's place).
- The look: refraction and reflections of the real sky are still missing in Forward+ (`plugin/water/README.md`, "Not
  yet"); the reflected sky is the ocean's own two colours.

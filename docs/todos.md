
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
- **Splashes made by the ocean itself.** The water plugin reads the physics colliders (all of them, or those with a
  tag) and makes what happens where they meet the water: a hull slapping down, something falling in, a wave breaking
  on rocks or on a ship. Spray, rings of waves from the hit, particles, foam left behind; made by the plugin, no
  script that fakes them. Thought through in the project doc `ocean_reach_height_look_and_splash_plan_2026-12-22`.
- Tessellation: `resolution` 128 costs 3.6 times the vertices of 64, and three quarters of them are outside the view.
  Skipping the waves for vertices outside the frustum needs the view in a material's `vertex()` (the contract has only
  the camera's place).
- The look: refraction and reflections of the real sky are still missing in Forward+ (`plugin/water/README.md`, "Not
  yet"); the reflected sky is the ocean's own two colours.

# Gluttony

Gluttony is a game engine written in [Edax](https://github.com/Mich-Dich/edax), a language close to C++. It is the successor of the C++ engine now kept as *Gluttony_cpp_old*.

The engine is a small core that runs plugins. The renderer, the editor and the world streaming are plugins like any other, so each can be swapped, rebuilt and reloaded on its own. Games are projects: a folder with a `project.edp` that the engine opens.

This page is the introduction. The full explanation of every part lives in the wiki.

## Highlights

- **Plugin core:** the engine is one program, `engine`, that every plugin links (Edax: `g.add_plugin_host`), so a plugin calls the engine's functions and uses its state (`GLT::application`) as the engine does itself. The engine runs the plugins the project chose, activates them in phases and hands them a shared set of services (the asset registry, materials, input actions, inspectors). Some plugins fill a *target*, a part of the engine exactly one plugin provides (renderer, world, physics, audio, game loop); the rest are extensions, any number of them.
- **Assets:** meshes, textures, materials and instances are binary files of the project's content, kept by the Edax standard library's asset registry: ids that survive moves, references that keep assets loaded, hot reload. Images, models of every format assimp reads and text materials are imported into them.
- **Sessions:** every playable instance has its own ECS world, events, clock and players. The editor edits one session and plays copies of it, several at once for multiplayer tests.
- **Forward+ renderer:** clustered light culling, metallic-roughness shading, shadows (sun cascades, spot and point lights in one atlas), backgrounds drawn by materials (a sky gradient, or the space_sky pack's stars), automatic exposure, bloom and AgX tonemapping, a material system with GLSL surface functions, textures, instances and hot reload. It draws into a window or offscreen into the editor.
- **Editor:** a docked UI with Scene, World, Inspector, Content, Console, Profiler, Material and Settings windows. Panels can leave the main window and live in windows of their own.
- **Large worlds:** worlds are split into regions with their own frames, streamed in and out around the camera and drawn relative to it.
- **Scripting:** game code in Edax, C or C++ as scripts attached to entities: hooks for start, update, contacts and messages, calls by name between scripts of any language, shared values, editable fields in the Inspector. The game code is the project's own plugin, built again and hot reloaded by the editor while it runs (`docs/scripting.md`).
- **Asset packs:** folders of materials, instances and images that come with the engine instead of a project (`asset_pack/`): copied into the engine's `asset_pack/` folder they are there for every project, named `<pack>:<path>` (`space_sky:starfield`).
- **Launcher:** picks the engine and the project, chooses the project's plugins and start world, and shows the wiki.

## Repository layout

| Folder | Content |
|---|---|
| `core/` | The engine, the program `engine` (`src/`, its entry point and the list of its modules in `src/entry_point.ed`): the application (starts and stops the systems), plugin system, sessions, input actions, render system, materials, world spaces |
| `plugin/game_loop/` | The loop: it owns the pass, calls the engine's systems in its order and decides how often a pass runs (the pass limit) |
| `plugin/editor/` | The editor, with the mesh editor (preview, checks, GPU statistics, optimizing) |
| `plugin/forward_plus/` | The Forward+ renderer |
| `plugin/world/` | Regions, world files and streaming |
| `plugin/engine_factory/` | The engine's own asset factories: images and text materials |
| `plugin/assimp_factory/` | Imports models of every format assimp reads as meshes |
| `plugin/mesh_optimizer/` | Mesh statistics, optimizing, simplification, meshlets and cluster hierarchies (meshoptimizer); the engine's mesh processing service |
| `plugin/water/` | Squares of ocean with wind waves, waves that curl over and crash, boat wakes, presets (a storm among them) and the surface on the CPU for what floats |
| `plugin/realistic_sky/` | Sun, moon and stars by date, hour and place, the light the air makes of them, and a weather that sets haze and wind |
| `plugin/terrain/` | Procedural terrain from layered noise (a sea floor for now), with a height field collider |
| `asset_pack/space_sky/` | Stars, a galactic band and nebulae as a background material (copy it into the engine's `asset_pack/` folder) |
| `launcher/` | The launcher |

Each plugin folder has a README with the details of that plugin.

## Getting started

The engine needs Linux with X11, a GPU with Vulkan 1.3, libshaderc and the Edax compiler `edaxc`.

```sh
cd core
edaxc build                                   # the engine and every plugin, into build/engine/debug
../build/engine/debug/engine /abs/path/to/my_game/project.edp   # the launcher passes it the same way
```

The engine must be given the absolute path to a project's `project.edp`; without it, it stops with an error. A project folder looks like this:

```
my_game/
  project.edp     name, version, plugins, start world, ... (the launcher writes it)
  content/        everything the project's people make: assets, materials, meshes, content/world/ (main.world and
                  its .region files), content/config/input.cfg. The editor's Content browser shows this folder
  log/            what the engine writes: engine.log, log/traces/ (Profiler › Export)
  cache/          what the engine can work out again (mesh analyses): safe to delete
  code/           the game code (scripts in Edax, C and C++): built into build/plugin/game.so, run with the plugins
                  project.edp names. The editor makes it with the first script (Content › New › Script)
  build/          what code/ is built into
  docs/, ...      anything else is the project's own and the engine leaves it alone
```

`project.edp` says which plugins run and which world opens first:

```
plugins = forward_plus, world, physics, editor   # one per target, any extensions
world = world/main.world                         # relative to content/; empty: the session starts without a world
```

Asset packs go next to the plugins: `build/engine/debug/asset_pack/<pack>/` (copied there by hand from this repository's `asset_pack/`, or any other pack). The engine reads their `.material`, `.minst` and image files when it starts and again when one changes, and adds them to the material library as `<pack>:<path without the extension>`; nothing is copied into the project. The world's background is a material: the World's Environment says which one (`engine:sky` by default, `space_sky:starfield` with that pack).

The engine reads the plugins in its `plugin` folder (`core/src/plugin_system/catalog`: the launcher's plugin screen asks the engine for the same list: `engine --list-plugins <file>`) and runs, for each target, the plugin the project names, else one it picks itself (the renderer with the highest priority, else the first by name), then every extension named and whatever they depend on. Plugins it doesn't run stay unloaded. A plugin says what it fills with `target` in its `GLT::api::plugin_info` (`""` for an extension). In the editor, a `.world` from Content dropped on the Scene (or double-clicked) opens in place of the open one.

The launcher is built the same way from `launcher/`. `edaxc test` in `core/`, `plugin/world/`, `plugin/engine_factory/`, `plugin/assimp_factory/`, `plugin/mesh_optimizer/`, `plugin/water/`, `plugin/realistic_sky/` and `plugin/terrain/` runs the tests that need no window.

## Documentation

The wiki explains the engine in depth: the plugin API, sessions, materials, the renderer, the editor and how to write a game. The READMEs in this repository stay short and describe their own folder. Scripting and the game code: `docs/scripting.md`. Plans and their progress are in `docs/roadmap/` (mesh editor, discrete LODs and virtual geometry: `docs/roadmap/mesh_detail.md`; lighting, shadows, sky and post-processing: `docs/roadmap/renderer.md`; procedural generation and the Storm Keeper game: `docs/roadmap/procedural.md`; animations, their graphs and bone maps: `docs/roadmap/animation.md`; procedural meshes, Edax scripts and node graphs: `docs/roadmap/procedural_mesh.md`).


## Credits

Code of others that Gluttony carries, written anew in Edax or ported. Each license is next to the code that uses it.

| What | Where | Author | License |
|---|---|---|---|
| csg.js: booleans of meshes with BSP trees | `core/src/procmesh/solid.ed` | Evan Wallace | MIT (`core/src/procmesh/licenses/LICENSE-csg-js.txt`) |



# TODO: 
- the tracing can currently only start recording once the UI is up and running, want to also trace the startup!

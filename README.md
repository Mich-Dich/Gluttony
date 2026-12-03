# Gluttony

Gluttony is a game engine written in [Edax](https://github.com/Mich-Dich/edax), a language close to C++. It is the successor of the C++ engine now kept as *Gluttony_cpp_old*.

The engine is a small core that runs plugins. The renderer, the editor and the world streaming are plugins like any other, so each can be swapped, rebuilt and reloaded on its own. Games are projects: a folder of assets, worlds and settings that the engine opens.

This page is the introduction. The full explanation of every part lives in the wiki.

## Highlights

- **Plugin core:** the engine finds the plugins next to it, activates them in phases and hands them a shared set of services (the asset registry, materials, input actions, inspectors).
- **Assets:** meshes, textures, materials and instances are binary files of the project's content, kept by the Edax standard library's asset registry: ids that survive moves, references that keep assets loaded, hot reload. Images, models of every format assimp reads and text materials are imported into them.
- **Sessions:** every playable instance has its own ECS world, events, clock and players. The editor edits one session and plays copies of it, several at once for multiplayer tests.
- **Forward+ renderer:** clustered light culling, metallic-roughness shading, a material system with GLSL surface functions, textures, instances and hot reload. It draws into a window or offscreen into the editor.
- **Editor:** a docked UI with Scene, World, Inspector, Content, Console, Profiler, Material and Settings windows. Panels can leave the main window and live in windows of their own.
- **Large worlds:** worlds are split into regions with their own frames, streamed in and out around the camera and drawn relative to it.
- **Launcher:** picks the engine and the project, and shows the wiki.

## Repository layout

| Folder | Content |
|---|---|
| `core/` | The engine: application loop, plugin system, sessions, input actions, render system, materials, world spaces |
| `plugin/editor/` | The editor |
| `plugin/forward_plus/` | The Forward+ renderer |
| `plugin/world/` | Regions, world files and streaming |
| `plugin/engine_factory/` | The engine's own asset factories: images and text materials |
| `plugin/assimp_factory/` | Imports models of every format assimp reads as meshes |
| `plugin/mesh_optimizer/` | Mesh statistics, simplification, meshlets and cluster hierarchies (meshoptimizer) |
| `launcher/` | The launcher |

Each plugin folder has a README with the details of that plugin.

## Getting started

The engine needs Linux with X11, a GPU with Vulkan 1.3, libshaderc and the Edax compiler `edaxc`.

```sh
cd core
edaxc build                                   # the engine and every plugin, into build/engine/debug
../build/engine/debug/engine path/to/project  # a project folder; an empty one gets a sample world
```

The launcher is built the same way from `launcher/`. `edaxc test` in `core/`, `plugin/world/`, `plugin/engine_factory/`, `plugin/assimp_factory/` and `plugin/mesh_optimizer/` runs the tests that need no window.

## Documentation

The wiki explains the engine in depth: the plugin API, sessions, materials, the renderer, the editor and how to write a game. The READMEs in this repository stay short and describe their own folder. Plans for work that hasn't started yet are in `docs/roadmap/` (mesh editor, discrete LODs and virtual geometry: `docs/roadmap/mesh_detail.md`).



# TODO: 
- the tracing can currently only start recording once the UI is up and running, want to also trace the startup!

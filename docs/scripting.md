# Scripting

Game code is written as scripts: classes attached to entities by name, in Edax, C or C++. The engine runs them while a
session simulates (a game, or Play in the editor); the editor's own world runs none.

## The game code

A project's game code lives in `<project>/code` and is built into one plugin, `game`, at
`<project>/build/plugin/game.so`. The engine runs the project's own plugins with the ones `project.edp` names (a
project plugin of the same name as an engine plugin replaces it).

```
code/
  build.ed        names the engine it was made with (its core folder), builds the plugin
  src/            Edax: plugin.ed (registers everything), scripts.edh (written by the editor), the scripts
  c/              C scripts (*.c)
  cpp/            C++ scripts (*.cpp)
```

The editor makes the folder from its templates (`plugin/editor/asset/game_code`) with the first script: Content › `+`
› Script, a name, then Edax, C or C++. While it runs it watches `code/` and builds it again (`edaxc build`, or
`$GLT_EDAXC`) shortly after a file changes; a build that made a new `game.so` is reloaded at once, also during Play. What
edaxc reports goes to the Console; the status bar shows `code building`, `built` or `failed`.

The project's own plugins carry the engine build they were made for: after each build the editor writes
`<plugin file>.engine` next to the plugin, a stamp of the engine's executable and its plugins (size and time,
`GLT::catalog::engine_stamp`). Code built against another engine build may read the engine's types with another
layout, which crashes instead of failing, so at the start the engine leaves a plugin whose stamp doesn't match alone
while the editor runs: the editor builds it (edaxc finds it up to date when nothing changed), stamps it and has it
loaded. Without the editor such a plugin runs with a warning in the log to build it again.

`src/scripts.edh` imports every module of `src/` so that `GLT::script::register_all` in `plugin.ed` sees their classes
(reflection sees the modules a file imports). The editor writes it before each build; building by hand after adding a
module, add its import there.

## Scripts

| Language | A script is                                                                    | Header                            |
|----------|--------------------------------------------------------------------------------|-----------------------------------|
| Edax     | a class with `@GLT::script::behaviour` implementing `GLT::script::script`       | `core/src/script/script.edh`      |
| C        | a struct, its hook functions and `GLT_SCRIPT_CLASS(type, fields, ...)`         | `core/include/gluttony/script.h`  |
| C++      | a class derived from `glt::script`, described with `GLT_SCRIPT(type) ... GLT_END` | `core/include/gluttony/script.hpp` |

Hooks (each optional): `on_start` (also after a reload: `ctx.reloaded`), `on_update(seconds)`, `on_contact` (began or
ended touching another body; sensors too), `on_message`, `on_stop` (detached, disabled, the session ends, or before a
reload). Edax methods marked `@GLT::script::callable` (C: `call`, C++: `on_call`) can be called by name from any
language.

Fields:

- editable (`@GLT::script::editable{ .min, .max, .step, .tooltip }`, `GLT_FLAG_EDITABLE`, `GLT_EDITABLE`): shown in
  the Inspector's Scripts section and saved with the entity. Numbers, integers, bools, vectors, texts and entities
  (`GLT::script::ref<T>` limits the choice to entities with script T; an entity dragged from the World panel onto the
  field sets it).
- persist (`@GLT::script::persist`, `GLT_FLAG_PERSIST`, `GLT_PERSIST`): kept when the game code is reloaded.
- every other field starts from the class's defaults after a reload.

## Between scripts

| What                          | Edax                                         | C                                  |
|-------------------------------|----------------------------------------------|------------------------------------|
| a message to an entity        | `ctx.send(e, value)`                         | `glt_send(ctx, e, "name", &v, size)` |
| a message to every script     | `ctx.broadcast(value)`                       | `glt_send` to `glt_none()`         |
| a call by name, with a reply  | `ctx.call(e, "script", "method", args)`      | `glt_call(...)`                    |
| typed access (Edax to Edax)   | `ctx.script<T>(e)`, `ref<T>::get(ctx)`       |                                    |
| a value on an entity's board  | `ctx.set_value<V>(e, "name", v)`, `get_value` | `glt_set_number`, `glt_number`     |

Messages are plain structs known by name in every language (`@GLT::script::message_type{ .name }` in Edax,
`GLT_MESSAGE(type, "name")` in C++), with the same fields in the same order. They arrive at the start of the next pass.

## Inside the engine

- `GLT::script::registry` (in the services) holds the classes as language-neutral `class_table`s: Edax classes get one
  by reflection (`table_of<T>`), C and C++ classes from `core/c/script_runtime.c`, where they register themselves as the
  library is loaded (the game's C and C++ libraries are linked whole: `c_target.whole`).
- `GLT::script::host` (a resource of each session's world) keeps the instances, made from the entities'
  `GLT::script::scripts` components and run after the plugins' session update.
- A reload: the plugin manager calls `release_code` (instances stop, their persist and editable values are kept), the
  registry and the worlds forget the plugin's code, the new build is activated and registers its classes, and the kept
  instances start again with their values and `reloaded` set.
- The application reloads a plugin when asked with `GLT::api::plugin_reload_requested{ name }` (a plugin that isn't
  known yet, built for the first time, is loaded from the project's `build/plugin`).

`edaxc test` in `core/` runs `test/script_test.ed`: classes found by reflection, instances, messages, the board, calls,
typed access, sleeping, destroying and a reload that keeps `@persist` fields.

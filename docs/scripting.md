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

## Script graphs

Script graphs (`.gscript`, visual scripting: `docs/roadmap/visual_scripting.md`) are scripts like the game code's
classes: an entry of the entity's Scripts component names the graph file (its content path) and carries its parameter
values, and an entity can run several graphs and classes, in the list's order. Older saves' separate script graph
component is taken into the Scripts list when they load. While a graph is edited it is interpreted; the editor also writes it as Edax into `code/src/graph/` (before
every build and when the graph is saved), and once the game code is built the engine runs that code for as long as the
graph's file is the text it was written from. Those files start with "// Written by the editor from the script graph"
and are written again every time: change the graph, not them.

The events: **On start** (once), **On update** (every pass, its seconds), **On physics step** (before every fixed step
of the physics, its seconds: forces pushed there act all through the step) and **On input action** (below). Besides the
flow nodes (a variable node is typed: its variable's name and type), the nodes work on entities (Self, Find child: a child by
name, deep, Find child with: the first child that has a component, deep, Find entity: the first of the world with a
name, Spawn prefab: an instance of a prefab where a marker entity is or at a position, Get axes: an entity's own x, y and
z in the world) and on where an entity is in the world whatever its parents are: Get and Set global transform (a
transform value: split it into location, rotation and scale, on the output and on the setting alike), Get and Set global
location, rotation (degrees around x, y and z) and scale. A child set somewhere in the world stays there on its parent:
its local place is set, so it moves on with the parent. An entity's own place on its parent is its Transform component
(Set component Transform, a transform value as well); Ignore parent leaves the parent's location, rotation or scale out
of a child's place. The nodes work on any component the Inspector shows (Get component: whether the entity has it
and each field; Set component, Add component, Remove component: each field a setting of its type, as the Inspector shows
it, left as it is when nothing is given; a component that holds parameter values, a Procedural mesh or a Script graph,
takes the parameters of its recipe or graph as further settings), meshes (Get procedural mesh: an entity's recipe,
whether its mesh is built, the value it sets for a parameter), physics (Add force at a point or the center of mass in
the world's or the entity's axes, Add torque, Get velocity, Water depth at a point, Float on water: the entity floats as
a box of sensors) and sound (Play sound). Inside On physics step the physics nodes read the bodies as they are before
the step; elsewhere they read them as the last pass left them and a force pushes during the next step only.

A camera boom (the Camera boom component) is an offset with a lag: its transform is the pivot and where the arm points,
its children hang from the end of the arm (`length` along its +z), so a camera under it with a zero transform looks back
at the pivot. A script finds it with Find child with (Camera boom), swings it with Set global rotation and changes its
arm with Set component (see Storm Keeper's player.gscript); selected in the editor it shows its arm and a cross at each
end.

## Input

What a player can do are input actions, as Unreal's enhanced input has them (`core/src/input/definition.edh` and
`runtime.edh`):

- An **input action** (`.gaction`, Content › New › Input action) is a value: digital (a button), axis1, axis2 or axis3.
  It says how its mappings combine (the highest on each axis, or their sum), whether it takes its keys from contexts
  of lower priority, and has modifiers and triggers of its own.
- A **mapping context** (`.gmapping`, Content › New › Mapping context) maps keys, mouse buttons, the mouse's movement
  and the wheel to actions. Each mapping has modifiers (negate, swizzle, scale, dead zone) that shape what its key
  gives, and triggers (down, pressed, released, hold, hold and release, tap, pulse, chord) that say when the action
  fires. A mapping with a name is the player's to rebind (Settings › Game input, saved to `config/input.cfg`).
- One action can take several keys, each pushing it its own way: a 2D *Move* action gets W (+Y), S (-Y), A (-X) and
  D (+X), and its value is the sum of the directions held. The direction is the mapping's leading modifiers (swizzle
  yxz puts a key on y, negate turns it around), which the editor sets for you.
- Double-click either file in Content to edit it in its docked window: a context shows each action as a card with its
  keys and their directions, and adds the W A S D or arrow keys to an action at once.
- A player has the contexts a script turned on, each with a priority. Every pass the engine works out each player's
  actions: their value, their state (none, ongoing, triggered) and what happened: started, ongoing, triggered,
  completed, canceled.

In a script graph (category Input): **Possess** makes a local player control the entity, **Add mapping context** /
**Remove mapping context** turn a context on or off for the player controlling an entity, **On input action** runs a
line for each of the five things that can happen to an action (its outputs: the value, the seconds since it started,
the seconds it has been triggered), and **Get input action** reads an action's value now. In Edax:

```edax
u32 who = GLT::input::player_of(ctx.world, ctx.self).value_or(0);
mut GLT::input::players& players = ctx.world.resource_mut<GLT::input::players>();
players.add_context(who, "input/boat.gmapping", 0);
std::math::vec3 drive = players.value(who, "input/boat/drive.gaction");
if (players.happened(who, "input/boat/tow.gaction", GLT::input::action_event::triggered)) { ... }
```

Every player also has the engine's camera context (`GLT::input::camera_context`, lowest priority): the spectator's and
the chase camera's actions.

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

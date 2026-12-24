# Game interface roadmap

> **For:** everything a game shows as an interface: loading screens, menus, a HUD, and the tools that design them.
>
> **Place:** the widgets themselves are in the Edax standard library (`std::ui::retained`). The engine adds what a game needs around them: `core/src/loading/` (what is being set up), `core/src/ui/` (screens made of widget files), `core/src/render/compositor.*` (who draws the main window), and later a widget editor in the editor plugin.
>
> **State (2026-12-24, noon):** U0, U1, U4 and U5 are done in a first version, and the first part of U2. A game shows a loading screen from the moment its window opens until its first image is drawn and nothing comes late any more. Widget files and design files are made in the Content browser and changed in windows of their own (widget editor, design editor), and a widget file can place other widget files in it. **A running game shows screens:** the `screens` plugin's Screen component puts a widget file over the game's picture (a HUD, a menu that takes the pointer and the keys and can pause the game), in a standalone game and in the editor's Play. Not there yet: gamepad focus, a stack of menus, a menu before the world is loaded (the rest of U2), and code for a widget (U3).

## Goal

An interface that is kept (retained), as in Unreal's UMG, with two things taken from Godot and one left behind:

- **Events carry the work.** A tree of widgets never calls into the game. What happened waits as events, each with the widget's name and its `action` (a word the game chooses), so game code and graphs react to "start_game", not to where a button sits.
- **Few kinds of widgets, each able to do a lot.** Every widget is a box that can have a look, a text, an image and children it lays out. A button with an icon and a label is one widget. Trees stay shallow.
- **No deep trees of helpers.** There are no margin, centre, size or overlay containers: padding, alignment, size and anchors are fields of every widget.

One design restyles everything, as Unreal's CommonUI adds later and this has from the start: widgets name a look ("button.primary") and colours by their role in a palette, never a value. A design file holds the palette and the looks with their states (normal, hovered, pressed, focused, disabled) and the time a change of state takes.

## State of the engine today

| Part | Where | State |
|---|---|---|
| Widgets: tree, layout, values in texts, events, animations, looks, files | Edax `std::ui::retained` | done (U0) |
| What the engine is setting up | `GLT::loading` | done (U1) |
| The loading screen (engine's, or a project's widget file and design) | `GLT::ui::loading_screen`, `core/asset/ui/loading.gwidget` | done (U1) |
| Widget files (`.gwidget`) and design files (`.gdesign`) as assets the Content browser makes | `GLT::ui` (`core/src/ui/assets.*`) | done (U1) |
| Who draws the main window in a game | `GLT::compositor` | done (U1) |
| Loading screen in the editor (start, Play) | editor: Scene view, game settings | done (U1) |
| Widget files placed in widget files (a piece made once, used in many screens) | Edax `tree::place`, `GLT::ui::read_widget_file` | done (U2, first part) |
| Widget editor window (hierarchy, elements, preview, details) | editor: `panel/widget_editor.*` | done (U4, first version) |
| Design editor window (palette, looks with their states, a preview to choose) | editor: `panel/design_editor.*` | done (U5, first version) |
| What plugins draw over a world's picture (layers), a player limited to some actions | `GLT::ui::layer_registry`, `layer_host` (`core/src/ui/layer.*`), `GLT::input::players::limit_to` | done (U2) |
| Screens of a running game: a HUD, menus, their input, pausing | plugin `screens` (`screens::screen`) | done (U2, first part) |
| Gamepad focus, a stack of menus, a menu before the world, screens per player | | open (U2) |
| Code of a widget: a graph by default, a script later | | open (U3) |
| More widget kinds, background blur, sounds | | open (U6) |

## Design in short

### Layers

1. **`std::ui::retained`** (Edax). A `tree` of `widget`s, a `design` (a `std::ui::theme` and looks by name), `event`s. It lays out, animates, follows the pointer and the keyboard, and draws into a `std::ui::draw_list`. It knows no engine. Files are text blocks: `widget name { in = parent; ... }`, `palette { }`, `theme { }`, `look "name" { }`.
2. **`GLT::loading`** (core). Any thread says what it is setting up with one call: `GLT::loading::step("World", "reading dev_world.world")`. A step ends when the next begins. Nothing here draws.
3. **`GLT::ui`** (core). Screens made of widget files with the values the engine fills in (today: the loading screen), widget files read with the files placed in them (`GLT::ui::read_widget_file`), and **layers**: what plugins draw over a world's picture.
4. **The `screens` plugin.** A game's own screens: the Screen component, the values screens show, what their widgets say. It registers a layer.
5. **Whoever draws the main window** puts it on screen: the compositor in a game, the editor in the editor. Each keeps a `GLT::ui::layer_host` and lets the registered layers draw between the world's picture and the loading screen.

### Who draws the main window

Before this, the renderer plugin owned the window. A loading screen could not show before the renderer was up, and every renderer would have needed code for widgets.

Now the engine's **compositor** owns the window's presenter. The project's renderer draws offscreen on that device, exactly as it already does for the editor, and the compositor shows its image with the interface over it. Renderers need to know nothing about widgets or loading.

- While a load runs, a **thread of its own** draws the loading screen. It moves while the main thread loads plugins or waits for the renderer's first frame.
- A plugin that draws the window itself (the editor) calls `GLT::application::take_window()` and goes on with the same presenter: one device, no gap.
- `--renderer-window` starts the engine the old way (the renderer draws the window, no loading screen). It is there until the compositor is confirmed on real hardware.

### How far a load is

A report has steps with names. When a start is over, what each name took is written to `<project>/cache/loading.cfg`. The next start reads it and says how far it is: the share of the expected time that is behind it. The first start of a project shows a running bar instead.

### A project's own loading screen

`project.edp`:

```
loading_screen = ui/loading.gwidget
design = ui/game.gdesign
```

Both are files of the content folder (`.gwidget`, `.gdesign`), made in the Content browser. The editor's game settings have a section for them. What a loading screen can show is listed in `core/src/ui/loading_screen.edh` (`{loading.title}`, `{loading.step}`, `{loading.detail}`, `loading.share`, `{loading.done}`, ...).

## Decisions to confirm

1. **The compositor draws the game's window** and renderers always draw offscreen. This is the base of everything below. It changes how a standalone game presents its frames (one more copy of the image, presented by the main thread once a pass). It runs on the software renderer here and is not measured on a GPU yet.
2. **The compositor is in core.** It could be a plugin target, as the game loop is. It is in core because the loading screen has to show before plugins start.
3. **Widgets are in the standard library**, the engine holds only what is about games (assets, screens, the compositor, the editor window).
4. **One widget file is one screen or one piece of a screen.** Reuse is by placing a file in another (`file = "ui/health_bar.gwidget";` on a widget), not by inheritance. What a file places is changed in that file only.
5. **A widget's code is a graph kept with its widget file, or a script, never both mixed in one file** (U3). The editors come first because code has nothing to act on before screens run in a game (U2).

## Milestones

| Step | What | State |
|---|---|---|
| U0 | Widgets in the standard library | done |
| U1 | Loading screen end to end | done |
| U4 | Widget editor | done (first version, 2026-12-24) |
| U5 | Design editor | done (first version, 2026-12-24) |
| U2 | Screens of a running game | first part done (2026-12-24): the screens plugin, a HUD, menus, pausing. Open: gamepad focus, menu stack, a menu before the world |
| U3 | Code of a widget: graph nodes, later scripts | open |
| U6 | More widgets, background blur, sounds | open |
| U7 | Later | open |

The numbers are the ones earlier notes use; the order worked in is the order of this table.

### U0 Widgets in the standard library (done)

`std::ui::retained`: `tree`, `widget`, `design`, `look`, `ink`, `animation`, `event`.

- Kinds: panel, button, progress, spinner. Every kind has a look, a text (with `{value}` holes), an image and children.
- Layout: a free parent places children by anchor, alignment, size and offset; row, column and grid place them one after the other. Sizes are pixels, fit, fill shares or percent.
- Animations of opacity, offset, scale and glow: once, in a loop, back and forth, with easing curves.
- Events: hovered, pressed, clicked, focused, shown, hidden, animation finished. Tab moves the keyboard between buttons, enter clicks.
- A tree is laid out in any area of the window, so a tool can show a game's screen in a view.
- Test: `tests/action/run/std_ui_retained.ed`.

### U1 Loading screen end to end (done)

- `GLT::loading`, `GLT::ui::loading_screen`, `GLT::compositor`, the engine's screen (`core/asset/ui/loading.gwidget`: the logo with a soft glow behind it, the step, its detail, the bar, the steps that are done with their times).
- The engine reports: plugins found, services, each plugin as it starts, workers, the window, the renderer, each plugin for each session that starts, the renderer's first frame.
- Shown at a game's start (the compositor), at the editor's start (the compositor, then the Scene until the renderer's first image) and at Play (the Scene, until the copy is drawn).
- Test: `core/test/loading_test.ed`.

- The engine's own design is made in the look chosen for Gluttony's tools (`GLT::ui::engine_theme()`: `style.cfg`, which the launcher and the editor write), so the logo and the bar have the colour the tools have. A project's own design never depends on it.
- The Content browser makes the files (New, Interface: Widget, Loading screen, Design). A double click opens them in their windows (U4, U5).
- The editor's Scene shows the project's loading screen again whenever its widget file or its design is saved, and on the game settings' button, with a made-up load: change the file, save, look.

**Since 2026-12-24:** a load ends when it has **settled**, not when the first image is there. `GLT::loading::pending(what)` says that something still comes late (the material library says it for every material and texture file it reads a pass after it was asked for, the render system for a world's first frame), `GLT::loading::pass(seconds)` is told every pass by the game loop, and `GLT::loading::is_settled()` is true after five passes in a row without late work and without a long pass (more than three times a usual one: a shader compiled, meshes uploaded). So the loading screen no longer goes away one frame before the hitch. Stop shows the loading screen the same way while the Scene goes back to the edited world.

**Open in U1** (also in `docs/todos.md`):

- **Changing the world a renderer shows costs a hitch at Play and at Stop.** Forward+ keeps its GPU meshes per entity and makes all of them again when the shown session changes. The loading screen now covers that hitch; keeping the GPU's meshes by mesh, across sessions, would remove most of it.
- **A renderer cannot report what it does on the render thread.** Edax does not let plugin code that runs on another thread touch the program's shared state (E4235), so `GLT::loading::pending` cannot be called from a renderer's `render()`. The long pass rule catches its work without a name. To name it ("compiling the shaders of boat.gmat"), the report has to travel in the frame's context instead.
- Plugins do not report their own steps yet (terrain and shore bakes, regions streamed, acceleration structures).
- In the editor the loading screen is drawn with the editor's frames, so it stands still while the main thread is busy. In a game and at the editor's start it has its own thread.
- A game's world runs behind the loading screen during the renderer's first frames.

### U4 Widget editor (done, first version)

A window per widget file, opened from the Content browser, docked like the graph and proc-mesh editors. Three columns:

- **Left, on top: the Hierarchy.** The file's widgets as a tree. A click picks one; dragging a row puts it before, after or into another; the buttons above move the picked one up and down, copy it (Ctrl+D) and take it out (Delete).
- **Left, below: the Elements.** What can be added with a click: panel, text, image, button, progress bar, spinner, row, column, grid, and every other widget file of the project, placed as a piece.
- **Middle: the Preview.** The widgets laid out at a screen size (Full HD, HD, QHD, 4K, ultrawide, handheld, phone upright, a small size for a piece, or a size of one's own) and drawn so they fit; the wheel zooms, the middle button moves. "Pick": a click picks the widget under the pointer. "Try": the widgets follow the pointer and the keyboard as in the game, and what they say (their events with their actions) is listed. Replay starts the animations again.
- **Right: the Details** of the picked widget: name and kind, where and how large it is in its parent, how its children are placed, its look and its own colours, text, image, when it is shown and what it says, the widget file it places, and its animations (each can be played). With nothing picked: the design the preview wears and the values it is tried with (every `{name}` the widgets show gets a field).

Save (Ctrl+S, or closing the window) writes the file; a loading screen in use shows in the Scene at once. Ctrl+Z and Ctrl+Y take changes back and forth.

**Open in U4:**

- Moving and resizing widgets on the preview itself, with anchors as handles; dragging an element from the Elements onto the preview or a row.
- Several widgets picked at once; copy and paste between files.
- A file's comments are not kept when the editor writes it (the writer knows blocks and entries only).
- What a preview is set to (size, design, values) is not remembered between runs of the editor.
- A changed image file is not read again until the editor starts anew.
- A tab for the widget's code (U3).

### U5 Design editor (done, first version)

A window per design file, two panels:

- **Left: the design.** The palette: dark or light, every colour by its role with a picker, or all of them made anew from one accent. The numbers: density, corners, text scale. The looks: the list, a copy of the picked look under a new name, and the picked look: its text role and size, padding, gap, least size, how long a change of state takes, and its box in each state (normal, hovered, pressed, focused, disabled; a state without a box of its own looks like the normal one): fill, lower end of a gradient, border and its width, corners, shadow, glow and its size, text colour, opacity, scale, offset. A standard look can be put back to what every design starts with; a look of one's own can be taken out.
- **Right: the preview**, which wears the design as it is edited. Both sides are chosen: what it shows (buttons in every state side by side and a row to try, panels, rows columns and grids, the text roles, bars and spinners, an image in every fit and tint, a small menu with all standard looks, or any widget file of the project), the look its parts wear (the picked one by default), their text, how many there are, the image, the screen size and what is behind it.

**Open in U5:**

- **Background blur** is not there, in the editor or in a game: a look cannot blur what is behind its box. It needs what the renderer drew as a texture the interface may sample, and a blur of it. That belongs to U2 (the compositor has the renderer's image) and is listed under U6.
- Text styles (the faces and sizes of each role) are not edited yet, only scaled together.
- Transitions are shown by trying the sample with the pointer, not played on their own.

### U2 Screens of a running game (first part done)

**Done:**

- **Layers in core** (`core/src/ui/layer.*`). A plugin registers a source in `services.layers`; whoever draws a window keeps a `layer_host` and calls the layers every frame with the world, where its picture is, the pointer and keys there, the list and fonts to draw with, the textures of the images they name, and the design a screen wears that names none. The compositor does it in a game, the editor's Scene while a game is played in it. So core knows no game widgets, and no renderer knows any.
- **The `screens` plugin** (`plugin/screens`, its README says how to use it). A screen is a component on any entity: the widget file, its design, shown or not, its order, how it shares input with the game (none: a HUD; shared; exclusive: a menu), whether it pauses the game, and an input action that shows and hides it. A HUD and a pause menu need no code.
- **Values** by name for a world (`screens::set_number`, `set_text`): every screen of the world shows them. The plugin sets some itself (game time, frame rate, the player's speed and heading, the wind).
- **Actions:** what a widget says when it is clicked reaches game code in the next pass (`screens::happened(world, "start_fishing")`). `screen.hide` and `game.quit` the plugin carries out itself.
- **Input:** while an exclusive screen is shown, player 1 has only the input actions that hide such screens (`GLT::input::players::limit_to`); the others end as if their keys were let go. The topmost exclusive screen has the keyboard (tab, enter) and nothing below it follows the pointer.
- **Ending a game:** `GLT::game::session_end_asked` on the engine's router. The application quits when it is the game itself; the editor stops Play.
- **In the editor:** the played game's screens show in the Scene; a menu gets the pointer the editor holds for the game, and Escape then belongs to the game.
- Screens are read again when their widget file or design changes on disk, also in a running game.
- A widget file placed in another (see U4).

**Open:**

- Gamepad focus: moving between buttons by direction (needs focus rules in `std::ui::retained`).
- A stack of menus (CommonUI's activatable widgets): what had the keyboard is remembered, "back" closes the top one.
- A menu before the world is loaded (a main menu whose button opens a world): needs opening a world from game code.
- Screens for each player of a split screen, and in the editor's other player windows (only the Scene draws them).
- Text typed into a screen (no widget takes any yet), and the mouse held by the game in a standalone game (the pointer is always free there).
- A click that closes a menu can still reach the game in the next pass when its button is held.
- Values of its own for a placed widget file, and changing a placed widget from the file that places it.
- The plugin's values are a first set; a game adds its own from code. Graphs have no node for them yet (U3).

### U3 Code of a widget

Every widget file can have code. **By default a graph**, made with the graph system the procedural meshes use (`std::graph`) and a library for widgets next to the shared math and variable nodes; **later a script** as the other choice (an Edax class named by the widget file, with a function per event).

- Event nodes: "On action", "On shown", "On hidden", "On animation finished", "On value changed".
- Nodes that set a widget's text, value, look and visibility, play and stop an animation, push and pop screens, and read and set the screen's values.
- Where it is kept: the graph in the widget file itself (graph documents allow blocks of their own), so a screen stays one file; a script is named by the file.
- In the widget window: a Graph tab beside the Preview, with the picked widget's events offered first.
- It runs where screens run (U2), which is why it comes after U2: before that only the loading screen exists, and it has nothing to decide.

### U6 More widgets, background blur, sounds

- Widget kinds: text input, slider, toggle, scroll area, list (a child repeated for the lines of a value), image with nine-slice borders.
- Background blur as a field of a look's box (see U5's open points).
- Sounds named by a look (hover, press), played through the audio plugin.

### U7 Later

- Text in several styles in one widget, right-to-left text, localisation keys in texts.
- Screens in the world (a widget tree drawn onto a mesh).
- Per-player screens for split screen.

## Order

The editors (U4, U5) were done first, as asked on 2026-12-24, then the first part of U2: a HUD and menus in a running game. Next: either the rest of U2 (gamepad focus, a stack of menus, a main menu before the world) or U3 (a widget's code as a graph, with its tab in the widget window), which now has something to act on. U6 when a game needs the kinds.

## Rules for every milestone

- The widgets stay free of the engine: what is not about games goes into the standard library.
- No plugin other than the one that draws the window needs to know about widgets.
- Every step has a test without a window and a picture on the software renderer.

## Risks

- **Presenting through the compositor** is new for standalone games. If frame pacing or latency is worse than before on a GPU, `--renderer-window` is the way back while it is fixed.
- **Two threads on one device** (the render thread and the loading thread) is what the editor already does (render thread and main thread); the loading thread only ever draws the loading screen's own textures.
- **The fonts of a window that changes hands:** a presenter keeps the glyph atlas it uploaded. `std::ui::fonts` now gives every fonts versions of its own, so the editor's glyphs replace the loading screen's.

# Game interface roadmap

> **For:** everything a game shows as an interface: loading screens, menus, a HUD, and the tools that design them.
>
> **Place:** the widgets themselves are in the Edax standard library (`std::ui::retained`). The engine adds what a game needs around them: `core/src/loading/` (what is being set up), `core/src/ui/` (screens made of widget files), `core/src/render/compositor.*` (who draws the main window), and later a widget editor in the editor plugin.
>
> **State (2026-12-23):** U0 and U1 are done. A game shows a loading screen from the moment its window opens until its first image is drawn: the engine's, or a widget file the project names. The editor shows it while it starts and in the Scene while a play session starts. U2 onwards is open.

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
| The loading screen (engine's, or a project's widget file and design) | `GLT::ui::loading_screen`, `core/asset/ui/loading.widget` | done (U1) |
| Who draws the main window in a game | `GLT::compositor` | done (U1) |
| Loading screen in the editor (start, Play) | editor: Scene view, game settings | done (U1) |
| Screens of a running game (menus, HUD), input to them | | open (U2) |
| Graph nodes for widgets | | open (U3) |
| Widget editor window | | open (U4) |
| Design editor, more widget kinds | | open (U5) |

## Design in short

### Layers

1. **`std::ui::retained`** (Edax). A `tree` of `widget`s, a `design` (a `std::ui::theme` and looks by name), `event`s. It lays out, animates, follows the pointer and the keyboard, and draws into a `std::ui::draw_list`. It knows no engine. Files are text blocks: `widget name { in = parent; ... }`, `palette { }`, `theme { }`, `look "name" { }`.
2. **`GLT::loading`** (core). Any thread says what it is setting up with one call: `GLT::loading::step("World", "reading dev_world.world")`. A step ends when the next begins. Nothing here draws.
3. **`GLT::ui`** (core). Screens made of widget files with the values the engine fills in. Today: the loading screen.
4. **Whoever draws the main window** puts it on screen: the compositor in a game, the editor in the editor.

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
loading_screen = ui/loading.widget
design = ui/game.design
```

Both are files of the content folder. The editor's game settings have a section for them. What a loading screen can show is listed in `core/src/ui/loading_screen.edh` (`{loading.title}`, `{loading.step}`, `{loading.detail}`, `loading.share`, `{loading.done}`, ...).

## Decisions to confirm

1. **The compositor draws the game's window** and renderers always draw offscreen. This is the base of everything below. It changes how a standalone game presents its frames (one more copy of the image, presented by the main thread once a pass). It runs on the software renderer here and is not measured on a GPU yet.
2. **The compositor is in core.** It could be a plugin target, as the game loop is. It is in core because the loading screen has to show before plugins start.
3. **Widgets are in the standard library**, the engine holds only what is about games (assets, screens, the compositor, the editor window).
4. **One widget file is one screen or one piece of a screen.** Reuse is by placing a file in another (U2), not by inheritance.

## Milestones

| Step | What | State |
|---|---|---|
| U0 | Widgets in the standard library | done |
| U1 | Loading screen end to end | done |
| U2 | Screens of a running game | open |
| U3 | Graph nodes | open |
| U4 | Widget editor | open |
| U5 | Design editor, more widgets | open |
| U6 | Later | open |

### U0 Widgets in the standard library (done)

`std::ui::retained`: `tree`, `widget`, `design`, `look`, `ink`, `animation`, `event`.

- Kinds: panel, button, progress, spinner. Every kind has a look, a text (with `{value}` holes), an image and children.
- Layout: a free parent places children by anchor, alignment, size and offset; row, column and grid place them one after the other. Sizes are pixels, fit, fill shares or percent.
- Animations of opacity, offset, scale and glow: once, in a loop, back and forth, with easing curves.
- Events: hovered, pressed, clicked, focused, shown, hidden, animation finished. Tab moves the keyboard between buttons, enter clicks.
- A tree is laid out in any area of the window, so a tool can show a game's screen in a view.
- Test: `tests/action/run/std_ui_retained.ed`.

### U1 Loading screen end to end (done)

- `GLT::loading`, `GLT::ui::loading_screen`, `GLT::compositor`, the engine's screen (`core/asset/ui/loading.widget`: the logo with a soft glow behind it, the step, its detail, the bar, the steps that are done with their times).
- The engine reports: plugins found, services, each plugin as it starts, workers, the window, the renderer, each plugin for each session that starts, the renderer's first frame.
- Shown at a game's start (the compositor), at the editor's start (the compositor, then the Scene until the renderer's first image) and at Play (the Scene, until the copy is drawn).
- Test: `core/test/loading_test.ed`.

**Open in U1** (also in `docs/todos.md`):

- Plugins and renderers do not report their own steps yet (meshes uploaded, pipelines, acceleration structures, terrain and shore bakes, regions streamed). The screen says "the world's first frame" for all of it.
- A load cannot be held open by a plugin. At Play the Scene shows the copy as soon as it is drawn twice, which can be before its regions are streamed in.
- In the editor the loading screen is drawn with the editor's frames, so it stands still while the main thread is busy. In a game and at the editor's start it has its own thread.
- A game's world runs behind the loading screen during the renderer's first frames.

### U2 Screens of a running game

- A session's screens: a stack the game pushes widget files onto ("add to viewport"), drawn over the renderer's image by whoever draws the window (compositor, editor's Scene).
- Input: the pointer and the keyboard go to the top screen first; `tree.has_pointer()` says whether a click belongs to the interface. Gamepad focus moves by direction.
- A screen that is activated and deactivated (CommonUI's activatable widgets): what had the keyboard is remembered, "back" closes the top screen.
- Components: a widget file placed in another, with values of its own.
- Events of a session's screens arrive as session events, so scripts and game code handle actions the same way.
- Widget and design files as asset kinds: templates in the Content window, reloading when a file changes.

### U3 Graph nodes

The graph system the procedural meshes use (`std::graph`), with a library for widgets next to the shared math and variable nodes:

- Event nodes: "On action", "On shown", "On animation finished".
- Nodes that set a widget's text, value, look, visibility, play an animation, push and pop screens.
- A widget file holds its graph in the same file (graph documents allow blocks of their own).

### U4 Widget editor

An editor window in the way of Unreal's widget designer:

- A canvas that shows the tree as the game draws it, at chosen sizes. Widgets are picked, moved and resized on it; anchors show as handles.
- A hierarchy panel (drag to reparent, `tree.place_under`), a palette of widget kinds to drag in, a details panel made from `widget`'s fields.
- A tab for the graph (U3).
- Values can be set by hand to preview states ("loading.share = 0.4").

### U5 Design editor, more widgets

- A window for a design file: the palette (from an accent or by role), each look with its states side by side, transitions played on hover.
- Widget kinds: text input, slider, toggle, scroll area, list (a child repeated for the lines of a value), image with nine-slice borders.
- Sounds named by a look (hover, press), played through the audio plugin.

### U6 Later

- Text in several styles in one widget, right-to-left text, localisation keys in texts.
- Screens in the world (a widget tree drawn onto a mesh).
- Per-player screens for split screen.

## Order

U2 first: it gives games menus and a HUD and settles how input reaches widgets. U3 and U4 depend on it and can then go side by side. U5 after U4.

## Rules for every milestone

- The widgets stay free of the engine: what is not about games goes into the standard library.
- No plugin other than the one that draws the window needs to know about widgets.
- Every step has a test without a window and a picture on the software renderer.

## Risks

- **Presenting through the compositor** is new for standalone games. If frame pacing or latency is worse than before on a GPU, `--renderer-window` is the way back while it is fixed.
- **Two threads on one device** (the render thread and the loading thread) is what the editor already does (render thread and main thread); the loading thread only ever draws the loading screen's own textures.
- **The fonts of a window that changes hands:** a presenter keeps the glyph atlas it uploaded. `std::ui::fonts` now gives every fonts versions of its own, so the editor's glyphs replace the loading screen's.

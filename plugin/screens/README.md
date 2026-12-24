# Screens

A game's interface over its picture: menus and a HUD made of widget files (`.gwidget`, made in the Content browser and
changed in the editor's widget window). Roadmap: `docs/roadmap/ui.md` (U2).

Add `screens` to the project's plugins.

## A screen is a component

**Screen** (`screens::screen`) on any entity. Several screens: several entities.

| Field | What it does |
|---|---|
| Widget | The widget file it shows |
| Design | The design it wears. Empty: the project's (game settings), else the engine's |
| Shown | Whether it is on screen now |
| Order | Screens with a higher number are drawn over those with a lower one |
| Input | **None**: a HUD. **Shared**: its buttons can be clicked, the game keeps its input. **Exclusive**: a menu; the game gets none of its input actions while it is shown |
| Pauses the game | The game stands still while it is shown |
| Shown by | An input action that shows and hides it (Escape for a pause menu). It must be mapped in a context the player has on |

Two examples, without code:

- **A HUD:** Screen with Widget `ui/hud.gwidget`. Nothing else.
- **A pause menu:** Screen with Widget `ui/pause.gwidget`, Shown off, Order 10, Input Exclusive, Pauses the game on,
  Shown by `player/input/pause.gaction`. In the widget file the Resume button has `action = "screen.hide";` and the
  Quit button `action = "game.quit";`.

Graphs change the fields with the component nodes (Shown, to show a screen from a graph).

## Values: what a screen shows from the game

A text shows `{name}`, a progress bar fills by a value, a widget is shown while a value is not 0 (Shown when). Values
belong to a world; every screen of that world shows them.

```edax
import screens::screen;

screens::set_number(mut world, "ship.cargo", 12.0);
screens::set_text(mut world, "harbour.name", "Port Tern");
```

The plugin sets these itself, every pass:

| Value | |
|---|---|
| `game.time`, `game.fps`, `game.paused` | Seconds the game has run, passes a second, 1 while it stands still |
| `player.speed`, `player.knots` | How fast what player 1 controls moves, in m/s and in knots |
| `player.heading`, `player.height` | Where it points (degrees: 0 north (-z), 90 east (+x)) and how high it is (m) |
| `wind.speed`, `wind.heading` | The world's wind in m/s and where it comes from (degrees) |

## Actions: what a screen says back

A button with `action = "start_fishing";` says so when it is clicked. Game code asks in the pass after:

```edax
if (screens::happened(world, "start_fishing")) { ... }
```

`screens::all_said(world)` lists everything said, with the widget's name and the screen's entity. `screens::show`,
`screens::hide` and `screens::is_shown` change and ask a screen by its entity.

The plugin carries these out itself:

| Action | |
|---|---|
| `screen.hide` | Hides the screen the widget is in (a game it paused runs again) |
| `game.quit` | Ends the game. The engine quits; in the editor Play stops |

## Trying widget files without a world that has screens

`GLT_SCREENS_DEMO=ui/hud.gwidget,ui/pause.gwidget` gives every played world that has no Screen yet a HUD (the first
file) and a menu (the second) that Escape or P shows and hides.

## In the editor

While a game is played in the Scene its screens show there. A menu that is exclusive gets the pointer: the editor
lets go of the pointer it holds for the game, and Escape then closes the menu instead of giving the keys back to the
editor. Without a menu open, Escape gives the keys back to the editor as before and the game doesn't get it: a pause
menu that is only on Escape can't be opened in the editor's Play. Give the pause action a second key (P). An edited
world shows no screens.

## How it is made

- `src/screen.*`: the component, the values and what was said (resources of a world), the calls, and `update`: once
  a pass for each world.
- `src/layer.*`: the layer whoever draws a window lets draw (`GLT::ui::window_layer`, core's `ui/layer`): the
  compositor in a game, the editor's Scene. It keeps the shown screens' widgets, reads their files (again when they
  change on disk), gives them the values, lets their buttons follow the pointer and hands what they say to the world.
- `src/plugin.ed`: registers both.
- `test/screens_test.ed`: `edaxc test` in this folder, without a window.

## Not there yet

Gamepad focus (moving between buttons with a stick), a stack of menus with "back", screens for each player of a split
screen and for the editor's other player windows, text typed into a screen, nodes of their own for graphs (events of
a screen as entry nodes). `docs/todos.md` has the list.

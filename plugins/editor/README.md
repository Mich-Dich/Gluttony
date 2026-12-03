# Editor plugin

The Gluttony editor is a plugin like any other. Its UI is drawn with `std::ui` in the launcher's look.

## How it is loaded

- **When the plugin is there:** `editor.so` in the engine's `plugin` folder makes the engine an editor.
- **When it isn't:** without the file the engine runs the game as usual. A packaged game doesn't ship plugins at all.
- **When it starts:** `load_phase = earliest_possible`, so it is active before the window, the renderer or any game plugin. That is how it takes over what it needs without the engine knowing about it:
  - In `on_activate` it posts `renderer_switch_requested{ .name = "" }`. The engine applies renderer requests made while it starts before it picks a default, so no renderer is attached to the main window.
  - The editor then draws the main window itself, in its first `on_update` that has a window: with Vulkan (`std::ui::vulkan::presenter`, its own device and swapchain on a surface of the main window), or with OpenGL in the window's context (`std::ui::display::presenter`). It uses the API of the project's renderer (`project_info.graphics`: the one `--renderer` names, else the renderer plugin with the highest priority; Vulkan when there is none) and falls back to OpenGL when Vulkan can't start. The status bar says which (`UI VULKAN`, `UI OPENGL`).
  - With Vulkan it then asks for the project's renderer (`project_info.renderer`) again, offscreen: `renderer_switch_requested{ .name, .offscreen }` with a `GLT::api::offscreen_target` made on its presenter's device (`windows/scene_link`). The renderer draws into images of its own on that device at the size the Scene window asks for, and the editor shows the newest one with `add_view`. After each frame it tells the target which image its frame used, so the renderer frees older ones only when the editor no longer shows them.

## What the engine gives every plugin

None of these hooks is editor-specific:

| Hook | What it is |
|---|---|
| `update_context.windows` | The engine's `GLT::platform::window_system`. A plugin can draw into a window, read its input and set its title. Main thread only. |
| `lifecycle_context.plugin_folder` | The folder the plugin's library was loaded from: its run-time files (copied there by `g.add_copy`) are next to it. |
| `window_system.set_decorated`, `begin_resize`, `set_cursor_shape` | A plugin that draws a window's title bar hides the system frame, resizes from its own edges and shows resize arrows over them. |
| `GLT::api::log_record` | Every record of the engine's log, posted on the router by `GLT::util::event_sink`. Used for consoles and in-game logs. |
| Start-up renderer requests | A `renderer_switch_requested` posted during the early phases decides the renderer. It wins over `--renderer` and the default. |
| `std::ecs::world::component_names(e)` | The type names of an entity's components (std). |
| `std::ui::dock` | Nested dockspaces (`ws.nest`), dock rules (`ws.restrict`), maximizing (`ws.toggle_maximized`) and windows that open floating (`ws.set_open_floating`) (std). |

## Look

The editor draws with std::ui::styled's theme (colours, corners, glow from style.cfg) and its own painters (`src/ui/skin.ed`): docked stacks are cards with gaps between them, tabs are raised when shown and underlined in the accent when their stack has the focus, fields and segmented controls are sunken, key bindings are drawn as key caps. Text is DM Sans (regular and semibold, std's own faces) with JetBrains Mono for values, times and keys.

## Screens
- **The title bar:** the main window has no system frame: the top bar is its title bar. The logo, white and tinted with the theme's accent, is drawn without a box over the top bar and the tab row under it; the editors' tabs (Viewport, Mesh editor, Settings) start right of it, without the outline the other tabs have. The bar holds the name, the project, the menus, how windows open, the settings and minimize, maximize and close. Dragging an empty part of it (or the logo) moves the window, a double-click maximizes or restores it, and the window's edges and corners resize it. The bars grow with the density.
- **The status bar:** a notice or "Ready", the frame time, the world, the plugins, what draws the UI, the renderer and its image's size, the maximize keys and the tool.
- **The main dockspace:** the window is one dockspace (`std::ui::dock`), named `editor`, holding the editors as tabs: *Viewport*, *Mesh editor* and *Settings*. The selected one fills the window below the top bar. These three dock only in the main dockspace.
- **The viewport's dockspace:** the *Viewport* holds the dockspace `viewport`: the *Scene* (the renderer's image) in the middle, *World* left, *Inspector* right, *Content* and *Console* below. They are part of the viewport, so they are hidden while another editor is selected. The scene stays in the viewport; World, Inspector, Content and Console may be docked in other editors' dockspaces too.
- **Maximize:** the maximize key (default F11) makes the focused window fill its dockspace; again puts it back. A double-click on a tab does the same. With no focused window, the scene is used.
- **The mesh editor's dockspace:** the *Mesh editor* (a preview of a future asset editor) holds the dockspace `mesh editor`. *Mesh view* and *Mesh details* may only dock there: dragged elsewhere they find no drop target and float inside it. A window can't be dropped into the dockspace it holds.
- **Appearance:** Settings › Appearance changes the look while the editor runs: accent (swatches or any hex colour), brightness (dark, OLED, light), corners, backdrop, density, glow and every colour of the theme by role. The theme fades to each change, and style.cfg is written half a second after the last one, so the launcher shows the same look. Brightness brings that shade's colours; *Reset colours* and *Reset look* go back to the defaults.
- **Graphics:** no setting: the editor draws with the API the project's renderer uses, so the viewport can show the renderer's image without a copy between APIs. When Vulkan fails, the editor uses OpenGL and says why in the status bar.
- **Settings:** a search field and a chip per section (All, Appearance, Key bindings, Windows) that stay above the sections while they scroll. Each section has its title and an explanation on the left and its settings as rows on the right. Every row is open: an icon, the title (the part that matches the search in the accent) and a note on the left, its controls on the right (key caps with Rebind, Default and Unbind; swatches and hex fields; segmented choices; sliders). Each theme colour has an eye button: while it is on, that colour cycles through the rainbow everywhere it is used (not saved). Narrow, the explanation goes above the rows and the controls under each title.
- **Floating windows:** dragged by the empty part of their bar; resized by their edges and corners.
- **Windows of their own:** a tab dropped, or a floating window let go, outside the editor's window gets a window of its own (an engine window without a system frame, with its own presenter and UI). Its tabs switch; its bar moves it and its edges resize it, as for a floating window. Dragged back over the editor, the drop targets show: let go on one and it docks there, let go with it wholly inside the editor (an accent outline says so) and it floats there again. The button at the right of its bar docks it back too. Saved with the layout and opened again at start.
- **How windows open:** Settings › Windows (or View › Windows open floating). *Docked* (the default) puts a window that opens, the first time or reopened, into its dockspace. *Floating* puts it in the middle of its dockspace, floating.
- **Scene:** the project's renderer's image, filling the whole window: the renderer draws at the window's size in pixels and gets a new image when the window is resized. Its top-left pill shows the renderer's view and opens the list of views it offers (Forward+: Lit, Light complexity, Base colour, Normals); its bottom-left pill shows the image's size, and a note at the bottom-right says why there is no image (no renderer plugin, the editor on OpenGL, the renderer not drawing). In a window of its own (another device) the Scene says that it shows in the main window. Over its top-right corner, as in the C++ editor, are the gizmo's cards: move, rotate and scale (W / E / R), Global or Local axes, and Snap; while snapping is on, a second row shows the chosen mode's step (units per axis, degrees, or a scale step). They are saved in editor.cfg.
- **Content:** the C++ editor's content browser: a folder tree on the left (FOLDERS, Collapse, arrows to open folders; it opens to the folder shown), back, forward and up, breadcrumbs, search, refresh and a settings button (a popup with the icons' size) over a grid of cells (folders first, then files, each by name, without extensions; a file's icon sits on a tile with its kind's colour as a strip at the bottom). A click selects, a double-click opens a folder. The icons are the PNGs of `asset/image`, which the build copies next to editor.so (`plugin/editor/image`); missing ones are drawn with std::ui's icons.

## Source layout

Every file pair (`.ed` and `.edh`) is a module named after its path below `src` (`import panels::world;`); everything is in the namespace `GLT::editor`.

| Folder | What is in it |
|---|---|
| `plugin.ed` | The plugin entry (`editor_plugin`): activation, the update loop, keys, saving. |
| `app/` | `state` (what the panels share, requests, notices, the console's lines) and `keymap` (actions, chords, bindings). |
| `config/` | `files`: the config folder and reading and writing style.cfg, editor.cfg and editor.layout. |
| `assets/` | `content`: the content browser's model (kinds by extension, the folder tree, the open folder). |
| `ui/` | `skin` (the look and the painters), `widgets` (panel headings, selectable rows, buttons), `search` (lower case, highlighting a match), `fonts`, `icons` (the pictures of `asset/image`, read once and uploaded by every presenter). |
| `bars/` | `top_bar` and `status_bar`. |
| `panels/` | One module per panel: `viewport`, `world`, `inspector`, `content`, `console`, `mesh` (the mesh editor preview), and `entity_info` (component names and icons, shared by World and Inspector). |
| `settings_page/` | `page` (search, chips, sections) and `rows` (the kinds of rows and their controls). |
| `windows/` | `layouts` (the dockspaces, their start layouts, rules and icons, and what each dock window shows), `presenters` (Vulkan or OpenGL, uploads, screenshots), `scene_link` (the renderer drawing offscreen for the Scene) and `outside` (windows of their own). |

## Files

All files are in `$XDG_CONFIG_HOME/gluttony` (else `~/.config/gluttony`), the launcher's folder.

| File | What it holds |
|---|---|
| `style.cfg` | The look, shared with the launcher. It is read when the editor starts and written by Settings › Appearance. |
| `editor.cfg` | `windows = docked\|floating`, the gizmo (`gizmo.space = world\|local`, `gizmo.snap = on\|off`, `gizmo.snap_translate = x y z`, `gizmo.snap_rotate`, `gizmo.snap_scale`), and the key bindings: `key.<action> = [ctrl+][shift+][alt+][super+]<key>`, empty for none. Key names are `std::windowing::key`'s. The Settings window writes it at once. |
| `editor.layout` | Where every window is, in the main dockspace, the viewport's and the mesh editor's, floating or in windows of their own, and which window is maximized (`std::ui::dock::workspace`). Saved two seconds after a change and when the editor closes. A layout of an earlier version (a focus mode, or the panels in the main dockspace) is replaced by the start layout. |

## Key bindings

| Action | Default |
|---|---|
| Maximize window | F11 |
| Open settings | Ctrl+Comma |
| Move / rotate / scale tool | W / E / R |
| Reset layout | none |
| Quit | Ctrl+Q |

Keys without Ctrl, Alt or Super are left to a text field while one has the keyboard. Function keys and Escape always count.

## Test hooks

These are environment variables, read once at start:

| Variable | Effect |
|---|---|
| `GLT_EDITOR_SCREENSHOT=<file.png>` | Saves the 10th frame and quits. It starts from the default keys and layout and saves neither. |
| `GLT_EDITOR_SCREENSHOT_FRAME=<n>` | Saves the nth frame instead (the renderer needs a few frames to start). |
| `GLT_EDITOR_SCENE_VIEW=<n>` | Starts with the renderer's view n (1: Light complexity with Forward+). |
| `GLT_EDITOR_MAXIMIZE=1` | Maximizes the scene. |
| `GLT_EDITOR_MESH=1` | Shows the mesh editor preview. |
| `GLT_EDITOR_FLOATING=1` | Windows open floating. |
| `GLT_EDITOR_SETTINGS=1` | Opens the settings. |
| `GLT_EDITOR_CAPTURE=1` | Settings › Keys waits for the first binding's keys. |
| `GLT_EDITOR_OPENGL=1` | Draws with OpenGL whatever the renderer uses. |
| `GLT_EDITOR_SNAP=1` | Starts with snapping on (the gizmo's other settings at their defaults). |
| `GLT_VALIDATION=1` | The Vulkan validation layer (as for the renderers), when it is installed. |

## Not yet

- **Scene in windows of their own:** each has its own device, so the renderer's image shows only in the main window.
- **A renderer switched by someone else:** the editor asks for the renderer itself; a switch another plugin asks for (demo_scene's `GLT_DEMO_SWITCH`) detaches the offscreen renderer while the Scene may still show its last image.
- **Play mode:** game plugins would not tick while editing.
- **Component values in the inspector:** needs reflection.
- **Rules:** a window allowed in several dockspaces (only one, or anywhere, today).
- **Dragging back from a window of its own:** a tab dragged from there into the main window (today the dock-back button).
- **Windows of their own share one device:** each has its own Vulkan device for now; with OpenGL they are hidden and reused rather than destroyed (destroying a GL window stalled the others' buffer swaps on Mesa's llvmpipe).
- **Plugin logs:** a plugin's own `std::log` has no session (each binary has its own `std::log` state), so only the engine's log reaches the console.

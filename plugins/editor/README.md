# Editor plugin

The Gluttony editor is a plugin like any other. Its UI is drawn with `std::ui` in the launcher's look.

## How it is loaded

- **When the plugin is there:** `editor.so` in the engine's `plugin` folder makes the engine an editor.
- **When it isn't:** without the file the engine runs the game as usual. A packaged game doesn't ship plugins at all.
- **When it starts:** `load_phase = earliest_possible`, so it is active before the window, the renderer or any game plugin. That is how it takes over what it needs without the engine knowing about it:
  - In `on_activate` it posts `renderer_switch_requested{ .name = "" }`. The engine applies renderer requests made while it starts before it picks a default, so no renderer is attached to the main window.
  - The editor then draws the main window itself, in its first `on_update` that has a window: with Vulkan (`std::ui::vulkan::presenter`, its own device and swapchain on a surface of the main window), or with OpenGL in the window's context (`std::ui::display::presenter`) when the settings say so or Vulkan can't start. The status bar says which (`UI VULKAN`, `UI OPENGL`).

## What the engine gives every plugin

None of these hooks is editor-specific:

| Hook | What it is |
|---|---|
| `update_context.windows` | The engine's `GLT::platform::window_system`. A plugin can draw into a window, read its input and set its title. Main thread only. |
| `GLT::api::log_record` | Every record of the engine's log, posted on the router by `GLT::util::event_sink`. Used for consoles and in-game logs. |
| Start-up renderer requests | A `renderer_switch_requested` posted during the early phases decides the renderer. It wins over `--renderer` and the default. |
| `std::ecs::world::component_names(e)` | The type names of an entity's components (std). |
| `std::ui::dock` | Nested dockspaces (`ws.nest`), dock rules (`ws.restrict`), maximizing (`ws.toggle_maximized`) and windows that open floating (`ws.set_open_floating`) (std). |

## Look

The editor draws with std::ui::styled's theme (colours, corners, glow from style.cfg) and its own painters (`src/skin.ed`): docked stacks are cards with gaps between them, tabs are raised when shown and underlined in the accent when their stack has the focus, fields and segmented controls are sunken, key bindings are drawn as key caps. Text is DM Sans (regular and semibold, std's own faces) with JetBrains Mono for values, times and keys.

## Screens
- **The bars:** the top bar holds the logo, the project, the menus, the tools (in the middle) and how windows open; the tab bar of the editors (Viewport, Mesh editor, Settings) sits under it. The status bar shows a notice or "Ready", the frame time, the world, the plugins, what draws the UI, the maximize keys and the tool.
- **The main dockspace:** the window is one dockspace (`std::ui::dock`), named `editor`, holding the editors as tabs: *Viewport*, *Mesh editor* and *Settings*. The selected one fills the window below the top bar. These three dock only in the main dockspace.
- **The viewport's dockspace:** the *Viewport* holds the dockspace `viewport`: the *Scene* (where the renderer's image will be shown) in the middle, *World* left, *Inspector* right, *Content* and *Console* below. They are part of the viewport, so they are hidden while another editor is selected. The scene stays in the viewport; World, Inspector, Content and Console may be docked in other editors' dockspaces too.
- **Maximize:** the maximize key (default F11) makes the focused window fill its dockspace; again puts it back. A double-click on a tab does the same. With no focused window, the scene is used.
- **The mesh editor's dockspace:** the *Mesh editor* (a preview of a future asset editor) holds the dockspace `mesh editor`. *Mesh view* and *Mesh details* may only dock there: dragged elsewhere they find no drop target and float inside it. A window can't be dropped into the dockspace it holds.
- **Appearance:** Settings › Appearance changes the look while the editor runs: accent (swatches or any hex colour), brightness (dark, OLED, light), corners, backdrop, density, glow and every colour of the theme by role. The theme fades to each change, and style.cfg is written half a second after the last one, so the launcher shows the same look. Brightness brings that shade's colours; *Reset colours* and *Reset look* go back to the defaults.
- **Graphics:** Settings › Graphics picks Vulkan (the default) or OpenGL for the next start. Both draw the same pixels; Vulkan is what lets the viewport show a renderer's image without a copy between APIs. When Vulkan fails, the editor uses OpenGL and says why in the status bar.
- **Settings:** a search field and a chip per section (All, Appearance, Key bindings, Windows, Graphics) above the sections. Each section has its title and an explanation on the left and its settings as rows on the right. Every row is open: an icon, the title (the part that matches the search in the accent) and a note on the left, its controls on the right (key caps with Rebind, Default and Unbind; swatches and hex fields; segmented choices; sliders). Narrow, the explanation goes above the rows and the controls under each title.
- **Floating windows:** dragged by the empty part of their bar; resized by their edges and corners.
- **Windows of their own:** a tab dropped, or a floating window let go, outside the editor's window gets a window of its own (an engine window without a system frame, with its own presenter and UI). Its tabs switch; its bar moves it and its edges resize it, as for a floating window. Dragged back over the editor, the drop targets show: let go on one and it docks there, let go with it wholly inside the editor (an accent outline says so) and it floats there again. The button at the right of its bar docks it back too. Saved with the layout and opened again at start.
- **How windows open:** Settings › Windows (or View › Windows open floating). *Docked* (the default) puts a window that opens, the first time or reopened, into its dockspace. *Floating* puts it in the middle of its dockspace, floating.
- **Scene:** shows a black 1280×720 image until a renderer can draw into a texture for it.

## Files

All files are in `$XDG_CONFIG_HOME/gluttony` (else `~/.config/gluttony`), the launcher's folder.

| File | What it holds |
|---|---|
| `style.cfg` | The look, shared with the launcher. It is read when the editor starts and written by Settings › Appearance. |
| `editor.cfg` | `windows = docked\|floating`, `ui = vulkan\|opengl`, and the key bindings: `key.<action> = [ctrl+][shift+][alt+][super+]<key>`, empty for none. Key names are `std::windowing::key`'s. The Settings window writes it at once. |
| `editor.layout` | Where every window is, in the main dockspace, the viewport's and the mesh editor's, floating or in windows of their own, and which window is maximized (`std::ui::dock::workspace`). Saved two seconds after a change and when the editor closes. A layout of an earlier version (a focus mode, or the panels in the main dockspace) is replaced by the start layout. |

## Key bindings

| Action | Default |
|---|---|
| Maximize window | F11 |
| Open settings | Ctrl+Comma |
| Select / move / rotate / scale tool | Q / W / E / R |
| Reset layout | none |
| Quit | Ctrl+Q |

Keys without Ctrl, Alt or Super are left to a text field while one has the keyboard. Function keys and Escape always count.

## Test hooks

These are environment variables, read once at start:

| Variable | Effect |
|---|---|
| `GLT_EDITOR_SCREENSHOT=<file.png>` | Saves the 10th frame and quits. It starts from the default keys and layout and saves neither. |
| `GLT_EDITOR_MAXIMIZE=1` | Maximizes the scene. |
| `GLT_EDITOR_MESH=1` | Shows the mesh editor preview. |
| `GLT_EDITOR_FLOATING=1` | Windows open floating. |
| `GLT_EDITOR_SETTINGS=1` | Opens the settings. |
| `GLT_EDITOR_CAPTURE=1` | Settings › Keys waits for the first binding's keys. |
| `GLT_EDITOR_OPENGL=1` | Draws with OpenGL whatever the settings say. |
| `GLT_VALIDATION=1` | The Vulkan validation layer (as for the renderers), when it is installed. |

## Not yet

- **Scene in the viewport:** a renderer that draws into an image of the editor's device, shown with `add_view` (next step: the renderer contract needs a way to render offscreen on a device it is given).
- **Play mode:** game plugins would not tick while editing.
- **Component values in the inspector:** needs reflection.
- **Custom title bar:** the window keeps the system's title bar.
- **Rules:** a window allowed in several dockspaces (only one, or anywhere, today).
- **Dragging back from a window of its own:** a tab dragged from there into the main window (today the dock-back button).
- **Windows of their own share one device:** each has its own Vulkan device for now; with OpenGL they are hidden and reused rather than destroyed (destroying a GL window stalled the others' buffer swaps on Mesa's llvmpipe).
- **Plugin logs:** a plugin's own `std::log` has no session (each binary has its own `std::log` state), so only the engine's log reaches the console.

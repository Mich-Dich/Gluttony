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
- **The status bar:** a notice or "Ready", the frame time, the entities and the world's regions (*Sample dungeon · 4/6 regions*), the plugins, what draws the UI, the renderer and its image's size, the maximize keys and the tool.
- **The main dockspace:** the window is one dockspace (`std::ui::dock`), named `editor`, holding the editors as tabs: *Viewport*, *Mesh editor*, *Settings*, *Profiler* and *Material*. The selected one fills the window below the top bar. These five dock only in the main dockspace.
- **The viewport's dockspace:** the *Viewport* holds the dockspace `viewport`: the *Scene* (the renderer's image) in the middle, *World* left, *Inspector* right, *Content* and *Console* below. They are part of the viewport, so they are hidden while another editor is selected. The scene stays in the viewport; World, Inspector, Content and Console may be docked in other editors' dockspaces too.
- **Maximize:** the maximize key (default F11) makes the focused window fill its dockspace; again puts it back. A double-click on a tab does the same. With no focused window, the scene is used.
- **The mesh editor's dockspace:** the *Mesh editor* (a preview of a future asset editor) holds the dockspace `mesh editor`. *Mesh view* and *Mesh details* may only dock there: dragged elsewhere they find no drop target and float inside it. A window can't be dropped into the dockspace it holds.
- **Game input:** Settings › Game input lists every field with `@GLT::input::bind` of the action structs registered (the engine's spectator, a game's), with its binding as text (`w=+z s=-z`, `mouse_delta`, `space=pressed`, ...). A binding is used as soon as the text reads; what is wrong with it shows under the field; *Default* goes back to the `@bind`. Rebindings are saved at once to the project's `config/input.cfg` (`type.field = binding`), which the engine reads at start for the game too.
- **Appearance:** Settings › Appearance changes the look while the editor runs: accent (swatches or any hex colour), brightness (dark, OLED, light), corners, backdrop, density, glow and every colour of the theme by role. The theme fades to each change, and style.cfg is written half a second after the last one, so the launcher shows the same look. Brightness brings that shade's colours; *Reset colours* and *Reset look* go back to the defaults.
- **Graphics:** no setting: the editor draws with the API the project's renderer uses, so the viewport can show the renderer's image without a copy between APIs. When Vulkan fails, the editor uses OpenGL and says why in the status bar.
- **Settings:** a search field and a chip per section (All, Appearance, Key bindings, Windows) that stay above the sections while they scroll. Each section has its title and an explanation on the left and its settings as rows on the right. Every row is open: an icon, the title (the part that matches the search in the accent) and a note on the left, its controls on the right (key caps with Rebind, Default and Unbind; swatches and hex fields; segmented choices; sliders). Each theme colour has an eye button: while it is on, that colour cycles through the rainbow everywhere it is used (not saved). Narrow, the explanation goes above the rows and the controls under each title.
- **Floating windows:** dragged by the empty part of their bar; resized by their edges and corners.
- **Windows of their own:** a tab dropped, or a floating window let go, outside the editor's window gets a window of its own (an engine window without a system frame, with its own presenter and UI; with Vulkan the presenter is on the main window's device, so it can show the Scene and the material preview). Its tabs switch with a click; a tab dragged out of a window of several is torn off into a window of its own that follows the cursor, and dropped over the editor it docks there, so single panels go back by dragging. Its bar moves it and its edges resize it, as for a floating window. Dragged back over the editor, the drop targets show: let go on one and it docks there, let go with it wholly inside the editor (an accent outline says so) and it floats there again. The button at the right of its bar docks it back too. Saved with the layout and opened again at start.
- **How windows open:** Settings › Windows (or View › Windows open floating). *Docked* (the default) puts a window that opens, the first time or reopened, into its dockspace. *Floating* puts it in the middle of its dockspace, floating.
- **Scene:** the project's renderer's image, filling the whole window: the renderer draws at the window's size in pixels and gets a new image when the window is resized. Its top-left pill shows the renderer's view and opens the list of views it offers (Forward+: Lit, Light complexity, Base colour, Normals); its bottom-left pill shows the image's size, and a note at the bottom-right says why there is no image (no renderer plugin, the editor on OpenGL, the renderer not drawing). In a window of its own it shows the same image (the window's presenter is on the main window's device); only with OpenGL does it say that it shows in the main window. When the renderer is detached by someone else's switch, the Scene drops its image at once and its note offers to ask for the renderer again (a click). Over its top-right corner, as in the C++ editor, are the gizmo's cards: move, rotate and scale (W / E / R), Global or Local axes, and Snap; while snapping is on, a second row shows the chosen mode's step (units per axis, degrees, or a scale step). They are saved in editor.cfg.
- **Profiler:** what the engine and its plugins record with std::trace (see edax's `docs/design/stdlib/system/tracing.md`).
  - A window of the main dockspace, like the Settings: closed until opened (View › Profiler, Ctrl+Shift+P, or recording), then a tab beside the Viewport that docks, splits and floats anywhere in the main dockspace. A layout that still has it in the viewport's dockspace (the first version) starts over.
  - *Record* / *Stop* (or F9, or View › Record trace) starts or stops recording in the engine and every plugin, and opens the Profiler; starting forgets the last recording. While recording, the status bar shows REC and the editor collects once a pass, keeping the newest 10 seconds.
  - The timeline shows a strip of every kept frame, a lane per thread (main, render, the pool's workers) and the GPU's passes, and the heap's counters. The wheel zooms, a drag pans (the view stays near the data), Shift + drag selects a stretch of time, a click selects a zone, a double-click fits all; *Follow* keeps the newest frames in sight.
  - Below it, the statistics of the selection or the view: count, total, own time, mean and longest per zone, sortable.
  - *Export* writes the recording as Chrome trace JSON into the project's `traces/` folder (`trace-<date>-<time>.json`), for ui.perfetto.dev.
  - Built with `-Dtracing=off` (or in release), tracing is compiled out of the engine and every plugin: the panel says so and Record does nothing.
  - What the engine records by itself: each pass's events, plugin updates (a zone per plugin), handing the frame to the renderer, world update and the wait for the next pass on the main thread; extract and render on the render thread; the editor's UI and present; the thread pool's tasks, ECS systems and the render graph's GPU passes from std.
- **Material:** the material editor (see `core/material/README.md` for the files), a window of the main dockspace like the Profiler: closed until opened (View › Material editor, Ctrl+Shift+M, a double-click on a `.gmat` or `.gminst` file in Content, *Edit* in the Inspector). A layout from before it gets it, closed.
  - Without a material open it lists every material and instance the library knows (the engine's, the ones code added, the project's files) to open one.
  - The header: the name, where it is from (the file, the engine, code), *not saved*, problems or *drawn as the error material*; *Save* and *Revert* (files with changes), *New instance* (a `.gminst` of it next to it, opened at once), *Apply to selection* (the selected entity is drawn with it), *Close*.
  - Left: the renderer's preview of it on a sphere, a cube or a plane (drawn by the renderer only while the window shows it), and an instance's parents down from its material.
  - Right: the settings (blend, shading, two-sided, alpha cutoff) and the parameters by group, each with an editor for its kind: sliders (with a range) or drags, toggles (a switch says it is compiled in), a drag per component, a colour's swatch and channels, a texture's name with a picker of every texture (the engine's, code's, the content's `.gtex` files). For an instance each row has a box: ticked, the instance overrides it; unticked, the parent's value shows dimmed. Changing a value ticks it.
  - Every change is drawn at once in the Scene and the preview (the library's working copy of the file); *Save* writes the asset file through the registry, *Revert* reads it again. The engine's and code's materials change in memory only.
  - Problems: what is wrong with it, its parents or its textures, and what the renderer couldn't compile, with file and line. A material's code shows below with line numbers, the lines with problems marked; the file is edited in a code editor and read again when saved.
- **World:** the outliner. A toolbar on top: *+ Add* (an empty, a cube, a sphere, a plane, a point or spot light, a camera: three meters in front of the camera, in the selected folder or region), a new folder, and the search. Below it a list that draws only the rows on screen, so it stays fast with millions of entities: the regions under their parents (state, members, *changed*), the global entities as *Global*, and in each the folders, then the entities. A row has an eye (hides the entity, or everything in a folder or region, in the editor only; a folder's eye is closed when all in it are hidden, faint when some are; pressing an eye and moving up or down does the same to every row the mouse passes, like Blender), an arrow, its name (*Entity N* without one) and the icons of what the entity has (mesh, material, lights, camera, children). Folders only sort the list: an entity's folder is its `GLT::world::folder` component (a path like `Lights/Torches`, saved with it), and a folder nothing is in is kept in the world file. Click selects, Ctrl adds or removes, Shift selects the range; dragging moves the selection (or a folder) onto a folder or a region (into another region, the entities keep where they are in the world), and near the list's top or bottom edge (or past it) the list scrolls, faster the further out; double click or F2 renames a folder; Delete deletes the selection or removes the focused folder (what is in it moves up); Ctrl+A selects every entity listed; the right mouse button opens the row's menu (duplicate, hide, show, new folder with the selection, delete; for folders and regions: new folder, rename, select its entities, hide or show all, remove). The footer counts the entities and the selection.

  The search finds entities wherever they are and lists them flat, with where they are: words match the name (all of them; `"torch light"` as a phrase), `-` (or `!`) excludes, `>light` or `has:light` what it has (`light`, `point`, `spot`, `sun`, `camera`, `mesh`, `material`, `observer`, `roaming`, `hidden`, or the name of any component), `region:crypt` (`region:global`), `folder:lights`, `id:42`, and `|` between alternatives: `torch -bracket region:crypt | >camera`. The panel keeps its index of names, folders and regions up to date from the world's changes (made and destroyed entities, changed names, folders, regions, lights and hiding) rather than reading every entity each frame.
- **Regions over the Scene:** every region's bounds (boxes, a sphere's three circles) and every link's opening are drawn over the Scene, seen from the scene's camera: loaded regions in the accent, loading or unloading ones and links in the warning colour, unloaded ones faint, the selected entity's region thicker. The *Regions* toggle next to the view pill turns them off.
- **Sessions:** the engine runs its worlds as sessions (`core/src/game/session.edh`): each with its own ECS world, event router, clock and players. The editor edits the primary session's world (renamed *Edited world*): nothing simulates in it. The panels (World, Inspector, Scene) show the session the Scene shows.
- **Play:** the ▶ button in the middle of the top bar (or F5) makes a new session from a copy of the edited world's entities and shows it in the Scene; the line under the top bar turns the accent while it plays. The keyboard and mouse go to the played session (its player 0) with the cursor captured; Escape gives them back, a click on the Scene takes them again. ⏸ (F6) pauses it and lets it go on. The **1P** button beside ▶ (before Play) chooses how many players Play starts, up to four: each player is a session of its own (a copy of the edited world), player 1 in the Scene and the others in windows of the viewport (*Player 2*, ...), each drawn by an object of the renderer of its own (`view_requested`). A click on a view gives the keyboard and mouse to that player's session (an accent outline), Escape takes them back; ⏸ pauses them all and ■ ends them all. ■ (F5) ends the session and shows the edited world again, as it was: nothing done while playing reaches it, and Save world always saves the edited world. The selection goes when switching (the two worlds have different entities). Without game code, player 0 controls the active camera as a spectator in both sessions.
- **Fly camera:** hold the right button over the Scene: the keyboard and mouse go to the edited session while it is held (cursor captured), whose player 0 controls the active camera as a `GLT::game::spectator`: the mouse turns it, W A S D move it, Space up and Tab down, Shift is faster, the wheel changes the speed. The camera stays a roaming member, so it changes region as it flies; the keys don't pick tools while it flies.
- **Save world:** File › Save world (Ctrl+S) asks the world plugin to write the world file and the regions that changed; the status bar says what was written (or why not).
- **Inspector:** the selected entity's name (or *Entity N*), its number and its region (*in crypt · roaming*, or *global*), then a section per component, open unless the gear at the top right says it starts closed (*Open at first*: every component tools can show, ticked or not; saved in editor.cfg as `inspector.collapsed`). A click on a section's header opens or closes it for every entity until the editor restarts. A section shows what registered the component with `GLT::inspect` (`core/src/inspect/registry.edh`): by default its fields by reflection, edited in place (numbers dragged, enums as segments or a list, text, vectors; a model matrix as position, rotation in degrees and scale; angles in degrees), with std::ui's field annotations (`@std::ui::range`, `@std::ui::unit`, `@std::ui::step`, `@std::ui::label`, `@std::ui::hidden`, `@std::ui::read_only`). A change marks the component changed (so the world plugin saves it), nothing else does. The engine registers its own components when it starts; the editor std's `parent` and `children`. A component nothing registered says so. The mesh's section is a list of the mesh assets to choose from (the engine's resident ones, then the content's `.gmesh` files), the material's the material section below. The bin on a section's header removes the component; *Add component* under the sections lists every registered type the entity hasn't (a search on top) and adds one made with its field defaults. Components registered as managed (`register_managed_component`: parent, children, a region's member, the geometry made from a mesh) are shown but neither added nor removed.

  **A plugin's own components:** in `on_activate`, `GLT::inspect::register_component<my_component>(mut ctx.services.inspectors)` (its fields by reflection), or `register_component_with<my_component>(mut ctx.services.inspectors, draw)` with a function that draws it (it gets the std::ui scope and the world by address, and the entity). `@GLT::inspect::label{ .text = "Spawner" }` on the type names its section. The drawing code is the plugin's: when the plugin is unloaded its entries go too (and come back when it registers them again).
- **Inspector › Material:** for an entity with a geometry, the material it is drawn with (a list of every material and instance; *Edit* opens it in the Material window) and its own values on top (a dynamic instance): each with its editor and a button to take it from the material again, and a list to add one.
- **Content:** the C++ editor's content browser over the project's content (`<project>/asset`, the asset registry's root): a folder tree on the left (FOLDERS, Collapse, arrows to open folders; it opens to the folder shown), back, forward and up, breadcrumbs, search, refresh and a settings button (a popup with the icons' size) over a grid of cells (folders first, then files, each by name, without extensions; a file's icon sits on a tile with its kind's colour as a strip at the bottom). A click selects, a double-click opens a folder (or a material in the Material window) or imports a source file next to it (an image as a `.gtex`, a model (OBJ, FBX, glTF, ...) as a `.gmesh`, a `.material` or `.minst` text as a `.gmat` or `.gminst`, with the factories of engine_factory and assimp_factory, which the editor depends on). *New* (+) makes a folder, a material (from the standard one) or an instance of the selected material in the open folder, or imports the selected source file as one of the kinds it can become. *Import* opens the desktop's file dialog (zenity, or kdialog on KDE): its filters are everything the loaded factories import and then each asset kind (Texture, Mesh, Material, ...), and the file chosen is imported into the open folder (a file that can become several kinds asks which). The right button opens a menu: on a folder (or the room under the cells, for the open folder) New folder, Import, Rename, Delete; on a file Rename, Delete, *Import as …* for a source and *Import again* for an asset whose source file is still there (with the options it was imported with). F2 renames the selection in place (a file keeps its extension), Delete deletes it after a confirmation, and an item dragged onto a folder, in the cells or the tree, moves into it. Renames, moves and deletes go through the asset registry, so assets keep their ids and references keep working; a deleted asset that is in use is unloaded. It reads its folder again when the registry's files change. The icons are the PNGs of `asset/image`, which the build copies next to editor.so (`plugin/editor/image`); missing ones are drawn with std::ui's icons.

## Source layout

Every file pair (`.ed` and `.edh`) is a module named after its path below `src` (`import panel::world;`); everything is in the namespace `GLT::editor`.

| Folder | What is in it |
|---|---|
| `plugin.ed` | The plugin entry (`editor_plugin`): activation, the update loop, keys, saving. |
| `app/` | `state` (what the panels share, requests, notices, the console's lines), `keymap` (actions, chords, bindings), `world_view` (the Scene's region overlay, the fly camera, the world's status line), `outline` (the World panel's index, search and rows) and `outline_edit` (what its rows do to the world: folders, moves, hiding, presets). |
| `config/` | `files`: the config folder and reading and writing style.cfg, editor.cfg and editor.layout. |
| `asset/` | `content`: the content browser's model (kinds by extension, the folder tree, the open folder). |
| `ui/` | `skin` (the look and the painters), `widgets` (panel headings, selectable rows, buttons), `search` (lower case, highlighting a match), `fonts`, `icons` (the pictures of `asset/image`, read once and uploaded by every presenter). |
| `bar/` | `top_bar` and `status_bar`. |
| `panel/` | One module per panel: `viewport`, `world`, `inspector`, `content`, `console`, `profiler` and `material_editor` (main-dockspace windows; the material editor also draws the Inspector's material section), `mesh` (the mesh editor preview), and `entity_info` (component names and icons, shared by World and Inspector). |
| `settings_page/` | `page` (search, chips, sections) and `rows` (the kinds of rows and their controls). |
| `window/` | `layouts` (the dockspaces, their start layouts, rules and icons, and what each dock window shows), `presenters` (Vulkan or OpenGL, uploads, screenshots), `scene_link` (the renderer drawing offscreen for the Scene) and `outside` (windows of their own). |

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
| Open profiler | Ctrl+Shift+P |
| Open material editor | Ctrl+Shift+M |
| Record trace (start or stop) | F9 |
| Save world | Ctrl+S |
| Play / Stop | F5 |
| Pause | F6 |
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
| `GLT_EDITOR_PROFILE=1` | Starts recording and shows the Profiler. |
| `GLT_EDITOR_OPEN_REGIONS=1` | The World panel starts with every region (and *Global*) open. |
| `GLT_EDITOR_FILTER=<text>` | The World panel starts with that search. |
| `GLT_EDITOR_STRESS=<n>` | Adds n named global entities before the first frame, filed in `Stress/Block N/Row M` (a thousand to a row). |
| `EDAX_TRACE=1` | std::trace records from the start (before the editor is up). |
| `GLT_EDITOR_SWITCH_AWAY=<n>` | Asks for no renderer at frame n, as another plugin could (the Scene's detached state). |
| `GLT_EDITOR_RECONNECT=<n>` | Asks for the project's renderer again at frame n. |
| `GLT_VALIDATION=1` | The Vulkan validation layer (as for the renderers), when it is installed. |

## Not yet

- **Making regions in the editor:** regions are made in the world file or by code; the editor shows them but has no gizmo for their bounds yet, and an entity can't be moved into a region from the Inspector.
- **Multiplayer sessions:** Play with several players makes independent copies; a server and clients that only talk through a transport (loopback first) are next, as is a player view in a window of its own (the views show in the main window).
- **Editing a material's code in the editor:** it is shown, marked where it is wrong, and read again when its file changes; a code editor widget would let it be changed here.
- **Rules:** a window allowed in several dockspaces (only one, or anywhere, today).
- **Windows of their own with OpenGL:** they have contexts of their own, so they can't show the Scene; they are hidden and reused rather than destroyed (destroying a GL window stalled the others' buffer swaps on Mesa's llvmpipe).

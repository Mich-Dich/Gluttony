# World plugin (`world`)

A world made of regions, streamed around whatever observes it. The plugin opens the project's world file, keeps its regions in the `GLT::world::world_map` resource, loads the regions the observers want, unloads the ones nobody wants, moves roaming entities between regions and saves what changed.

The contract it fills is in core (`core/src/world/space.edh`): frames, region ids, `member` and `observer` components, the map, the layout interface and the events. Renderers and tools read that; only this plugin changes the map.

## Ideas

The C++ engine used one uniform grid of boxes for three questions. Here they are kept apart (the plan: `claude/world_regions_plan_2026-12-02.md`):

| Question | Answered by |
| --- | --- |
| **Partition:** where are the regions, what shape? | A tree of regions. Each has a frame (an f64 origin and a rotation, in its parent's frame) and a shape in it (an oriented box or a sphere). Links join regions that touch: portals, doors. |
| **Relevance:** which regions matter now? | A layout (`GLT::world::layout`) says how much the observers want each region and at which level of detail. `cells`: links between hand-placed rooms. `grid`: distance. A game may bring its own. |
| **Membership:** which entities belong where? | `GLT::world::member`: *owned* entities load, unload and save with their region; *roaming* ones also move to the region they walk into. Entities without one are global. |

## Coordinates

- An entity's `transform` is f32 and relative to its region's frame. A region's frame is f64, so a dungeon a million meters from the origin is as precise as one at it.
- `GLT::world::world_point` is a position in the whole world (f64). It is a type of its own, so a local position can't be passed for one by mistake.
- `frame.to_world` / `to_local` convert positions; `frame.into(other, m)` re-expresses a transform in another region's frame (what migration does); `frame.relative_to(eye, m)` is what a renderer draws.
- Renderers draw relative to the camera (`GLT::world::view_space`): the GPU never sees large numbers.

## Files

A world is a `.world` file anywhere in the project's content, text in the style of the material files. The session opens the project's start world (`world = ...` in project.edp, relative to `content/`; none: the session starts empty), and `GLT::world::open_world_requested` (posted on the session's router; the editor does when a `.world` is dropped on the Scene) closes the open world, its entities leaving the session, and opens another (a `save_requested` of the same pass is carried out first, so the editor saves the world it leaves); `GLT::world::world_opened` on the engine's router says how it went. A copy (Play) keeps the world of the session it copies. Each region's entities are in a file next to it, `<name>.region` unless the region says `file`, written by `std::ecs::world::save_entities` (std::archive: each component by its persist name, so the files survive renames and missing types). The global entities (in no region: the World panel's *Global*) are always there wherever the observers are, and are kept together in `<world file's stem>.global` next to the world file, written on every save. Among them is the world's own entity (`GLT::world::world_entity`, called *World*: one per world, made when the world has none), which holds what belongs to the whole world, such as the sky and the environment. An entity that must never unload, such as the editor's camera, belongs in Global.

```
world {
    name = "Dungeon";
    layout = cells;             // cells: hops through links; grid: distance
    stream_depth = 2;           // cells: regions this many links away load too
    stream_radius = 48;         // grid: regions closer than this load
    unload_delay = 3;           // seconds a region stays after nothing wants it
    margin = 0.5;               // meters an entity may be outside its region before it changes region
    loads_per_pass = 1;
    start = hall_entrance;      // the region wanted while nothing observes (the camera is in a region file)
    folder = "Global/Stuff";    // a folder of the global entities kept while nothing is in it (one line each)
}

region dungeon {
    origin = (1000000, 0, -1000000);    // in the parent's frame (the world's without a parent)
    box = (30, 6, 34);                  // half extents; or `sphere = 7.2;`
    folder = "Lights/Torches";          // a folder of the region kept while nothing is in it
}

region corridor_b {
    parent = dungeon;
    origin = (11, 0, -22);
    rotation = (0, 90, 0);              // degrees: pitch, yaw, roll
    box = (1.5, 3.5, 4);
    file = "corridor_b.region";         // the default
    lods = 1;
}

link crypt corridor_b {                 // in the first region's frame
    at = (7, 1.2, 0);
    normal = (1, 0, 0);
    size = (3, 2.4);
}

grid {                                  // regions made from a grid: cell_<x>_<y>_<z>
    parent = dungeon;
    origin = (0, 0, 0);
    cell = (32, 16, 32);
    count = (4, 1, 4);
}

grid land {                             // another grid, named: land_<x>_<y>_<z>; a negative index as m<n> (land_m2_0_1)
    origin = (0, 0, 0);
    cell = (512, 2048, 512);
    count = (4, 1, 4);
    first = (-2, 0, -2);                // the first cell's index along each axis
    automatic = true;                   // kept by a GLT::world::region_grid (below)
}
```

**Region grids from components.** An entity with a `GLT::world::region_grid` (core/src/world/space.edh) asks for a grid
of regions around it; a terrain's `terrain_tiles` puts one on its entity, a region per tile. Each pass of the session
the world was opened in, the plugin compares the components with the file's `automatic` grids (`region::grids`). When
they differ it brings every region's entities into the world (what unloaded regions keep in memory, else their files),
makes the map again with the new grids and moves each member: to its region when that is still in the same place, else
to the region holding its position (its transform re-expressed in that frame), global when no region holds it. The
regions with members and those whose files change are loaded and changed; the files of regions that are gone are
deleted when the world is saved. A grid that can't be made (its name taken by a grid written by hand, more than 4096
cells) is told once and left out. A copy (Play) keeps the regions it was made with.

Entities are named and sorted into folders by two components of the engine (`core/src/world/naming.edh`), saved with them: `GLT::world::name` and `GLT::world::folder` (a path, `Lights/Torches`). The editor's World panel shows folders from them; the `folder` lines only keep folders nothing is in (`GLT::world::world_map::folders`).

Meshes are saved as references to mesh assets (`GLT::render::mesh`: the asset's id and path, `engine:cube`, `engine:sphere`, `engine:plane` or a `.gmesh` file of the content); the engine gives each entity the matching `geometry`, which isn't saved. Region files written before meshes were assets don't read any more (*damaged*): delete them.

## Sessions

The plugin keeps what it holds per session in that session's world (`world_plugin::session_world`, a resource made in `on_session_start`): every session reads the world file into its own `world_map`, streams around its own observers with a reading thread of its own, and listens for `save_requested` in its own router. A session made as a copy of another (the editor's Play) takes the regions' states from the original's map, whose loaded regions' entities were copied; the others are read from their files when wanted, so changes the original keeps in memory for unloaded regions aren't in the copy. A copy never saves: only the session the world was opened in writes the files. A tool's preview session (`session_role::preview`, the editor's mesh view) gets nothing: its tool fills its world. `region_loaded` / `region_unloaded` go to the session's router, `world_saved` to the engine's.

## Each pass (of each session)

1. **Saving**, when a `save_requested` came: the world file, the global entities (its `start` becomes the observers' region, so the world opens where it was left) and every region that differs from its file: loaded ones that changed, and unloaded ones that keep changes in memory. Then `world_saved`.
2. **Loading** the regions whose files were read (a thread of its own reads them): their entities go into the world in one step (`load_entities`) and become members of the region. `region_loaded`.
3. **Migration:** roaming members whose transform changed are located again (`world_map.locate`: the deepest region that holds them; the region they are in wins while they are less than `margin` outside it). One that is inside another *loaded* region moves there: its transform is re-expressed in the new frame, so it doesn't jump. A member with no region yet is placed where its transform is.
4. **Changes:** a loaded region whose members' transform, mesh, material, light, camera or membership changed, or whose members came or went, is marked *changed*.
5. **Streaming:** the observers are the entities with `GLT::world::observer` (else the active camera; else the start region). The layout rates every region; a parent is wanted as much as its most wanted child. The streamer starts reading the most wanted regions (at most twice `loads_per_pass` at a time), lets a loaded region nobody wants wait `unload_delay` seconds (*unloading*; wanted again, it is simply loaded again) and then unloads it: its roaming members that are in another loaded region move there first, the rest is saved into memory when it changed (never to its file behind the user's back) and destroyed. `region_unloaded`.

Hysteresis everywhere something could flicker: a loaded region stays one link further (cells) or a quarter of the radius further (grid), it waits for the delay before unloading, and an entity on a border keeps its region within the margin.

## Events

| Event | When |
| --- | --- |
| `GLT::world::save_requested` (request, claimed by this plugin) | Asks for a save. The editor's File › Save world (Ctrl+S) posts it. |
| `GLT::world::world_saved` | After saving: `ok`, a message for the user, how many region files were written. |
| `GLT::world::region_loaded` | A region's entities are in the world. |
| `GLT::world::region_unloaded` | A region's entities left it. |

## In the editor

The World panel lists the regions as a tree with their state and members, and in each its folders and entities (renamed or moved ones mark the region changed); the Scene draws their bounds and links; the Inspector says which region an entity is in; the right mouse button flies the camera through the world; Ctrl+S saves; Play runs a copy (`plugin/editor/README.md`).

## Source layout

Every file pair is a module named after its path below `src`; everything is in the namespace `world_plugin`.

| Folder | What is in it |
| --- | --- |
| `plugin.ed` | The plugin entry: opening a world and switching to another, the pass, saving, the observers. |
| `file/` | `world_file`: reading and writing `.world` files, the grid's regions. |
| `region/` | `store`: region files read on a thread, loading into and unloading from the world, what unloaded regions keep in memory. |
| `layout/` | `cell` and `grid`: the two layouts. |
| `stream/` | `streamer`: priorities, states, which regions to load and unload. |
| `member/` | `migration`: roaming entities changing region, members counted. |

`edaxc test` in `plugin/world` runs `test/world_test.ed`: world files, frames a million meters out, locating with a margin, the cell layout and the streamer's hysteresis, the grid layout, migration between turned regions and a region unloaded into memory and loaded back.

## Test hooks

| Variable | Effect |
| --- | --- |
| `GLT_WORLD_VERBOSE=1` | Prints what is loaded, unloaded and moved. |

## Not yet

- The planet layout (a cube-sphere quadtree whose levels are LODs) and per-LOD payloads: milestone 2. Today `lods` is read and the grid layout picks a level by distance, but regions load the same entities at every level.
- Portal visibility for the cells layout: today it counts links, not what can be seen through them.
- Moving or resizing regions in the editor, and putting an entity into a region from the Inspector.
- Hot reloading the plugin keeps the loaded regions in the world, but the unsaved changes of unloaded regions are lost (the log says how many).
- Saving can write a region whose entities only passed through (a roaming camera that walked in and out): its contents are the same.

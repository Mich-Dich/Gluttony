# Roadmap: mesh editor, discrete LODs and virtual geometry

> **Status:** M0 to M8 done (2026-12-04); M9 and M10 in progress: worker-thread building, the GPU hierarchy traversal and two-pass occlusion culling done. See [Progress](#progress).
> **Based on:** the C++ engine (`Gluttony_cpp_old`: `core/src/asset/mesh.h`, `mesh_lod.*`, `mesh_cluster.*`, the editor's `mesh_editor*` and the rasteriser's `cull.comp` / `virtual_geometry_cull.comp`), the Edax engine as of 2026-12-03 (`.gmesh` v1, `forward_plus`, `assimp_factory`) and a probe build of meshoptimizer v1.3 through `edaxc`'s package system (section 4).

---

## 0. How the work is cut

- **Milestones, not dates.** Each milestone ends with something usable in the editor or the game, not with a layer that waits for the next one.
- **The mesh editor grows with every milestone.** It is the first user of every piece: a feature is done when the editor shows it, a test covers it and the README of its folder describes it.
- **General work goes to std.** Everything that knows nothing about Gluttony's assets, components or renderer (bounds, culling math, the error metric, mesh statistics, GPU timings, indirect draws) lands in the Edax standard library, with its design page under `docs/design/stdlib/` and tests in `tests/`. The engine keeps what is about its data and its renderer.
- **Sizes** are rough estimates of focused work for one person: **S** under a week, **M** 1-3 weeks, **L** 3-6 weeks, **XL** more than 6 weeks.

```mermaid
flowchart LR
    M0[M0 meshoptimizer package] --> M2
    M1[M1 Mesh asset v2] --> M2[M2 Mesh editor and optimizing]
    M1 --> M3[M3 GPU-driven drawing and GPU statistics]
    M2 --> M4[M4 Discrete LODs]
    M3 --> M4
    M0 --> M4
    M4 --> M5[M5 Cluster hierarchy build]
    M5 --> M6[M6 Virtual geometry rendering]
    M3 --> M6
    M4 --> M7[M7 Rendering analysis]
    M6 --> M7
    M7 --> M8[M8 Import and project tools]
    M6 --> M9[M9 Beyond the C++ engine]
    M6 --> M10[M10 Run-time and GPU generation]
```
M0 and M1 can run side by side; M2's preview and statistics don't need M3, its "Optimize" actions need M0.

---

## 1. Where things stand

| Area | Today (Edax engine) | C++ engine |
|---|---|---|
| Mesh asset | `glt.mesh` v1 (`.gmesh`): one vertex stream (`shapes::vertex`: position, normal, tangent, uv), u32 indices, an `info` chunk. No submeshes, no bounds, no material slots | Submeshes with material slots, bounds, colliders, LOD chunks, cluster chunks (`mesh.h`, chunks 0x0001-0x0011) |
| Import | `assimp_factory`: every triangle mesh of a file merged into one, node tree applied | Assimp factory with submeshes per material; LODs generated on import |
| Mesh processing | None | meshoptimizer: `meshopt_simplifyWithAttributes` for LODs, `clusterlod.h` (`clodBuild`) for the cluster hierarchy, `meshopt_optimizeVertexCache` |
| Renderer | `forward_plus`: one `vkCmdDrawIndexed` per entity, no culling of meshes, no GPU timings, no shadows | Instance buffer, `cull.comp` (frustum, LOD by screen size, indirect draws per material), `virtual_geometry_cull.comp`, GPU statistics read back per frame |
| Editor | "Mesh editor" tab with a stand-in view and text (`panel/mesh.ed`); the Content browser imports meshes | Mesh editor window: outliner, 3D preview, inspector with LOD and cluster settings, rendering analysis with a recommendation |
| std | `std::math` has `aabb`, `sphere`, `plane`, `frustum`; `std::parallel`; `std::graphics::graph` knows indirect buffers; the Vulkan device reports `timestamp_period` | n/a |

### What the C++ engine did, in short

- **Discrete LODs:** up to 8 levels (`MAX_LODS`), each simplified from LOD 0 directly (its error is exact, not accumulated), per submesh so material borders survive. Settings per level: screen size, triangle ratio, maximum error. Options: lock borders, auto screen sizes from the achieved error and a pixel error at 1080p, prune small parts, keep a submesh from vanishing, normals of the levels (keep, flat, auto-smooth by angle, smooth). The renderer picks a level by the bounding sphere's projected diameter (`r · |P11| / d`).
- **Virtual geometry:** a mesh uses either discrete LODs or virtual geometry (`detail_mode`), never both. Clusters of 32-256 triangles (128 by default) built with `clodBuild`; each cluster keeps its own bounds, the sphere and error of the group it was simplified from and of the group that replaces it, and a backface cone (80-byte `cluster`). A cluster is drawn when its own error is at most the threshold on screen and its replacement's is not: exactly one version of every piece of surface passes. The GPU tests every cluster (work items of 64 clusters per workgroup, no hierarchy traversal), culls by frustum and cone and emits one indexed indirect draw per cluster into its material's range. Shadows and translucent submeshes keep using the discrete levels.
- **Rendering analysis:** while the mesh is looked at in the preview, GPU statistics (geometry time, GPU time, triangles, draws) are sampled and sorted by the mesh's size on screen (18 half-octave ranges from 4.0 down) and by view direction (8 sectors × 3 heights). Frames drawn with LODs and frames drawn as clusters are kept apart, CPU curves show what each system selects over distance, a "Collect Data" flight samples every distance and direction, the data is saved per asset (`<project>/cache/asset_stats/<uuid>`) and a recommendation says which system suits the mesh: rules of thumb while no numbers exist (below 10,000 triangles clusters can't pay off, above 250,000 they usually do), measured GPU time once it does (differences under 10% are a tie), and "near / far" when each system wins at another distance.

---

## 2. Decisions

1. **The data is in core, the building is a service any plugin can use.** The mesh asset's chunks (submeshes, LOD levels, clusters, their settings) and the selection math are core and std. Building LODs and clusters is the plugin `mesh_optimizer` (load phase `on_demand`): it registers a mesh processing service in the services every session shares. The editor depends on it; so does any game or plugin that makes meshes at run time (procedural generation), which lists it in its own `dependencies`. A game that only draws authored meshes doesn't load it. The service works on plain vertex and index arrays, not only on assets, and is safe to call from worker threads, so a generator can build LODs or clusters of a chunk in the background while the game runs.
2. **One detail mode per mesh**, as in the C++ engine: `discrete_lods` or `virtual_geometry`. With virtual geometry the discrete levels stay as a fallback the user doesn't author (translucent submeshes, later shadows, renderers without the path).
3. **meshoptimizer v1.3 and `clusterlod.h` through the package system**, not a port. `clusterlod.h` is maintained with the library since v1.0 and has a C interface (`clodBuild` with an output callback, `clodBuildHierarchy`). A native Edax port of the simplifier stays an option (M9), with the C++ results as its test oracle.
4. **One GPU-driven draw path for both systems.** M3 replaces the per-entity draws with an instance buffer, compute culling and indirect draws; LODs (M4) and clusters (M6) are two ways of filling the same command ranges. Mesh shaders are a later, optional path (M9).
5. **Every GPU selection has a CPU twin in std** (`std::geometry`): the editor's statistics, the analysis curves and the tests use the same function the shader is written after, with the same constants.
6. **The preview is a renderer view of its own.** The mesh editor asks the active renderer for an offscreen view of a scene the editor owns (the mesh, a ground, three lights), like the material previews; the analysis reads that view's statistics.

---

## 2b. Building on the CPU or on the GPU

Measured numbers first: meshoptimizer's own report on cluster LOD building gives the whole pipeline for a 1.64 billion triangle scene in about three minutes on 16 threads of a Ryzen 7950X, roughly 9.4 million triangles per second including clusterization, simplification and partitioning. A 100,000 triangle procedural chunk is then about 10 ms of one core's share of that work, off the main thread.

| Work | GPU (compute) fit | Plan |
|---|---|---|
| Bounds, cones, cluster spheres, error projection | Excellent: independent per cluster | Compute shaders from M6 on; the same formulas as `std::geometry` |
| Clusterization of arbitrary meshes | Possible (spatial sort by Morton code, then greedy splitting), quality below meshoptimizer's. A 2023 comparison of meshlet strategies found local, greedy builders render fastest | CPU (meshoptimizer) for authored meshes; a GPU builder only for geometry that is born on the GPU |
| Meshlets of procedural geometry made on the GPU | Excellent when the generator knows its structure: a voxel block, a terrain tile or a patch is a cluster by construction. Recent work extracts isosurface meshlets in task and mesh shaders about three orders of magnitude faster than building them afterwards | M10: generators emit clusters directly, with bounds and cones computed in the same dispatch |
| Simplification (quadric edge collapse) | Hard: collapses depend on their neighbours; parallel variants exist but lose quality or determinism | CPU. Procedural LODs come from generating coarser (a lower voxel resolution, a coarser tile), not from simplifying |
| Group partitioning and the cluster DAG | Hard: graph partitioning | CPU |

So the GPU is worth it where the data is made on the GPU and would otherwise be read back: then clusters are built where the triangles are, and the cluster cull of M6 draws them without a round trip. For authored meshes the CPU builds better clusters and is not the bottleneck (it runs once, on import or in the editor).

---

## 3. What std takes

A new module `std::geometry` (engine-agnostic: it works on strided views, not on Gluttony's vertex type) and additions to `std::graphics`.

| Piece | Module | Contents | Milestone |
|---|---|---|---|
| Positions through an accessor | `std::geometry` | Every function takes a span of any vertex type and a callable that gives a vertex's position, so meshes are used where they are | M1 (done) |
| Bounds | `std::geometry` (on `std::math`) | AABB and bounding sphere (Ritter's) of a mesh or of the vertices a part's indices name | M1 (done) |
| Cones | `std::geometry` | Backface cone of a cluster | M5 |
| Indexing | `mesh_optimizer` (M2), `std::geometry` with the native port (M9) | Remove duplicate vertices (exact, or by position only for a position remap), compact unused ones | M2 (done, in the plugin) |
| Triangle checks | `std::geometry` | `check_triangles`: open and non-manifold edges, degenerate and duplicate triangles, unused and split vertices, with vertices welded by position | M2 (done) |
| Statistics | `mesh_optimizer` through `GLT::render::mesh_processor` | Vertex cache (ACMR, ATVR at cache sizes 16 and 32), vertex fetch (overfetch), overdraw (meshoptimizer rasterizes from several directions); triangle area and aspect histograms later | M2 (done, histograms not) |
| Screen metrics | `std::geometry` | Projected sphere diameter as a fraction of the viewport (`r · |P11| / d`), projected error of a sphere and an error, the LOD reference height (1080) | M4 |
| Cluster selection | `std::geometry` | `in_cut(cluster, view)`, `measure_cut`, `collect_cut`: the CPU twin of the cluster shader; colour of a cluster and of a level for debug views | M5 |
| Indirect drawing | `std::graphics` | `draw_indexed_indirect` command struct with C layout, count buffers, helpers that record `vkCmdDrawIndexedIndirectCount`, the graph's indirect buffer usage wired to it | M3 |
| GPU timings | `std::graphics` | A timestamp query pool per frame in flight, named scopes (`begin` / `end` around graph passes), results a few frames later in milliseconds via `timestamp_period`; fed to `std::trace::gpu_zone` so the Profiler shows them | M3 |
| Readback | `std::graphics` | A ring of host-visible buffers for counters written by shaders (triangles, draws, clusters), read when their frame's fence has passed | M3 |
| HZB | `std::graphics` | Depth pyramid build (compute) and the sphere-against-pyramid test as GLSL include | M9 |

meshoptimizer itself doesn't go into std: std has no packages of its own and its algorithms stay engine-agnostic either way. If the native port (M9) happens, the simplifier and the cluster builder join `std::geometry`.

---

## 4. Dependencies outside the feature

| Needed | For | Today | Plan |
|---|---|---|---|
| meshoptimizer as a package | M2, M4, M5 | Probe build works: the CMake reader reads v1.3 with `MESHOPT_INSTALL=OFF`, the library builds (22 units), `meshopt_analyzeVertexCache` called from Edax returns the right ACMR | M0 makes it a plugin dependency |
| `clusterlod.h` bindings | M5 | `import_c_headers` reads `meshoptimizer.h` but not the `clod*` declarations: `clusterlod.h` declares `struct clodBounds { ... }` and then uses `clodBounds` without `struct`, which only C++ allows | M0: `import_c_headers` on a C++ target treats struct and enum tags as type names (or the plugin's own C header re-declares the few types) |
| C++ standard of C++ targets | M0 | A `c_target` with `.language = cpp` is compiled with `-std=c17` (a warning, then g++'s default) | M0: use the target's C++ standard |
| `file(WRITE)` in the CMake reader | M0 | Refused ("changes files while the build is read"); meshoptimizer only needs it for its install files | Allow `file(WRITE/APPEND/MAKE_DIRECTORY)` inside the package's binary directory, which is edaxc's own since `package_work_dir` |
| C callbacks from C threads | M5 | `std::fn_ptr` callbacks work; `clodBuild` calls its output callback from the calling thread | The plugin collects groups in the callback's context struct; nothing shared between threads |
| Submeshes and material slots | M1-M6 | The `material` component holds one material per entity | M1: the mesh asset lists material slots with default materials; the component gets per-slot overrides |
| Background jobs in the editor | M2, M4, M5, M7 | Imports and edits run on the main thread | A job list in the editor state on `std::thread_pool` (`std::parallel`), with progress in the status bar and results applied on the main thread |
| Shadows | Shadow LOD bias | `forward_plus` has none | Kept out of this roadmap: when shadows come, they draw the discrete levels (C++ behaviour), coarser by `shadow_lod_bias` |

---

## 5. Milestones

### M0: meshoptimizer package (S)

- `plugin/mesh_optimizer`: `build.ed` with meshoptimizer v1.3 (`MESHOPT_INSTALL=OFF`), a C++ C target that compiles `clusterlod.h` (`CLUSTERLOD_IMPLEMENTATION`) and imports `meshoptimizer.h` and `clusterlod.h` as the module `meshopt` (namespace `mo`).
- The three `edaxc` fixes of section 4 (tags as type names for C++ targets, the C++ standard, `file(WRITE)` in the binary directory), each with an `action/build` test.
- A test that calls `meshopt_simplify`, `meshopt_buildMeshlets` and `clodBuild` on a generated sphere.

**Done when:** `edaxc test` in `plugin/mesh_optimizer` passes from a fresh clone, and the engine builds it from `core`.

### M1: Mesh asset v2 (M)

- `glt.mesh` version 2: chunks `vertices`, `indices`, `submeshes` (first index, count, material slot), `materials` (slot names and default material refs), `bounds` (AABB and sphere), `info`. Version 1 files load as one submesh with one slot; saving writes version 2.
- `assimp_factory` keeps one submesh per assimp material (meshes of the same material merged), names the slots after the materials, keeps the node tree applied.
- The `material` component: per-slot overrides; `forward_plus` draws one range per submesh.
- std: `std::geometry` mesh views and bounds, design page and tests.

**Done when:** a multi-material FBX imports as one mesh with several slots, each slot shows its own material in the viewport, and v1 assets of the sample project still load.

### M2: Mesh editor and optimizing (M-L)

The stand-in tab becomes the editor of a `.gmesh` (opened from the Content browser by a double-click, several at once as tabs of the mesh dockspace).

- **Preview:** an offscreen view of the editor's preview scene: orbit camera (drag, wheel, frame the mesh), ground and three lights (key, fill, rim; a headlight toggle), render modes Lit, Wireframe over lit, Normals, UVs as a checker, Triangle density (triangles per pixel area, the C++ `tri_density` view), Bounds.
- **Outliner:** the mesh, its submeshes (with material slots), later LOD levels and cluster levels.
- **Inspector:** summary (vertices, triangles, submeshes, bounds, bytes on disk and on the GPU), the source and import options (Import again), material slots.
- **Statistics:** `std::geometry` statistics per submesh: ACMR / ATVR at cache sizes 16 and 32, vertex fetch, overdraw, degenerate and duplicate triangles, open edges.
- **Optimize** (through `mesh_optimizer`): remove duplicate vertices, optimize vertex cache, overdraw and fetch order, each previewed with before / after statistics, then applied as an edit of the asset (saved with Save, undone with Ctrl+Z).

**Done when:** an imported model can be opened, looked at in every render mode, its statistics read, optimized and saved, and the viewport shows the saved result.

### M3: GPU-driven drawing and GPU statistics (L)

- `forward_plus`: an instance buffer (transform, mesh, material slots, flags) per frame in flight; a compute pass culls instances against the frustum and writes indexed indirect commands into per-material ranges; the depth prepass and the forward pass draw with `vkCmdDrawIndexedIndirectCount`. Meshes live in shared vertex and index buffers (suballocated, freed when the asset unloads).
- GPU statistics: timestamps around every pass, counters (instances, draws, triangles) written by the cull shader and read back; per view, so the mesh editor's preview has its own. The Profiler shows the GPU zones.
- std: indirect drawing, GPU timings and readback in `std::graphics` (section 3).

**Done when:** the dungeon sample renders the same as before with one indirect draw per material, the Profiler shows each pass's GPU time, and the statistics of the editor's views are readable by the editor.

### M4: Discrete LODs (M-L)

- Data: `lod_settings` (as in C++: level count, flags, cull screen size, pixel error, attribute weights, smooth angle, per-level screen size / triangle ratio / maximum error), generated `lod_levels`, `lod_ranges`, `lod_indices`, optional `lod_vertices` (recomputed normals).
- `mesh_optimizer`: `build_lods` (every level from LOD 0, per submesh, `meshopt_simplifyWithAttributes` with normal and uv weights, locked borders, prune, the normals methods), `fit_screen_sizes` from the achieved errors, `sanitize`.
- Renderer: the cull shader picks the level by the projected sphere diameter, culls below the cull size; the render mode "Level of detail" colours by level.
- Mesh editor: a "Geometry detail" card (mode), LOD settings with a background rebuild, the levels in the outliner with their triangles and errors, the preview locked to one level (wireframe), the switching distances drawn on a strip under the preview.

**Done when:** a 1M-triangle model gets 4-8 levels in the background, the viewport switches levels with distance without popping that exceeds the pixel error, and the frame time of a field of copies drops accordingly.

### M5: Cluster hierarchy build (M)

- Data: `cluster_settings` (flags, cluster size 32-256, weights, error scale, smooth angle, version), `clusters` (80-byte layout of the C++ `cluster`), `cluster_indices`, `cluster_submeshes`, optional `cluster_vertices`, `validate_clusters` before a file is accepted.
- `mesh_optimizer`: `build_clusters` with `clodBuild` per submesh in parallel, outline locked at submesh seams, the normals methods; `clodBuildHierarchy` stored for M9.
- std: the cluster cut on the CPU (`std::geometry`).
- Mesh editor: switching the mode to virtual geometry builds the hierarchy in the background; statistics (clusters, levels, source and coarsest triangles); the preview shows the CPU cut as a wireframe and cluster colours while M6 isn't there.

**Done when:** the sample models build their hierarchies, the CPU cut over distance matches what the C++ engine computed for the same model and settings, and the files round-trip.

### M6: Virtual geometry rendering (L, XL with the extensions)

- A cluster cull compute pass for the instances in virtual geometry mode: work items of 64 clusters, the LOD test (own error at most the threshold, the replacement's not), frustum and backface cone culling (only for rigid transforms with uniform scale and one-sided materials), one indirect draw per cluster into its material's range, in the same passes as the instances of M3. Translucent submeshes stay on their discrete levels.
- Debug render modes: clusters, levels, triangles, projected error.
- Error threshold and error scale live (no rebuild).

**Done when:** a dense model draws with visibly constant triangle density on screen at every distance, without holes or cracks, and both modes can be switched in the editor while the viewport shows the result.

### M7: Rendering analysis (M)

The left panel of the mesh editor switches between Outliner and Rendering, as in the C++ editor.

- Sampling: the preview view's GPU statistics (M3) every frame, binned by screen size (18 half-octave ranges from 4.0) and direction (8 × 3), kept apart per detail system; skipped for a few frames after the setup changes.
- CPU curves: triangles and draws each system selects over distance (`std::geometry`), a few points per frame.
- "Collect data": the camera flight through every distance and direction, then back in with the fallback levels.
- A virtual geometry estimate for meshes in LOD mode: a cluster build only the panel uses.
- The recommendation (rules of thumb, then measured GPU time with the 10% tie, the near / far split) with a button that switches the mode.
- Persistence: `<project>/cache/asset_stats/<uuid>` through `std::archive`, cleared when the mesh data the samples were measured with changes.

**Done when:** the panel gives the same recommendation as the C++ editor for the reference models (section 6), and its numbers survive closing the editor.

### M8: Import and project tools (S-M)

- `assimp_factory` options: generate LODs on import (count, pixel error), the default detail mode by triangle count, optimize on import.
- "Analyze all meshes" in the Content browser: a report of every mesh with its triangles, mode, LOD levels, recommendation and the data behind it, sortable, opening a mesh from a row.
- Re-import keeps the authored settings (LOD and cluster settings are kept when the source changes; generated data is rebuilt).

### M9: Beyond the C++ engine (XL, each item optional)

- Hierarchy traversal on the GPU over the `clodBuildHierarchy` nodes instead of testing every cluster.
- Two-pass occlusion culling with a depth pyramid (std: HZB), for instances and clusters.
- Streaming cluster pages: the coarse levels resident, the fine ones loaded around the camera.
- A mesh shader path (`VK_EXT_mesh_shader`) where the device has it.
- Virtual geometry in shadow views once shadows exist.
- A native Edax port of the simplifier and the cluster builder into `std::geometry`, checked against meshoptimizer's results.

### M10: Run-time and GPU generation (L)

- The `mesh_optimizer` service from worker threads in a running game: a procedural chunk is simplified into LODs or built into clusters in the background and handed to the renderer as a geometry with detail data (no asset file needed).
- GPU generators: a compute pass that writes triangles grouped as clusters (a voxel block or a tile per cluster), with their bounds, cones and errors, into buffers the cluster cull of M6 reads directly. Coarser levels come from generating at a lower resolution, with the errors of section 2b's formulas.
- A benchmark of both against each other on the same generator, CPU build versus GPU build, frame time and build latency.

---

## Progress

### M9, M10 (in progress)

- **Hierarchy traversal (M9, done):** `mesh_optimizer` builds per part the hierarchy over its cluster groups with `clodBuildHierarchy` (up to 8 children a node, one tree per level) under a root of the part's own and stores it in the detail (`cluster_nodes`: `GLT::render::cluster_node`, 32 bytes; `cluster_roots`; `.gmesh` chunks `cluster_nodes` and `cluster_roots`, optional, so older files still load and draw as before). `forward_plus` goes down it on the GPU, one compute pass per depth (`shader/nodes.comp`), each dispatched indirectly with what the pass before queued; leaves reached become the cluster culling's work items. std: `std::geometry::cut_node` and `traverse_cut`, the CPU twin (test `action/run/geometry_detail`); `mesh_optimizer_test` checks that going down the hierarchy finds the same cut as testing every cluster at eight distances. In the editor, a 102,400-triangle mesh (1,671 clusters) draws the same 467 clusters as before close by with 108 nodes tested, and 115 farther away with 32. The statistics count the nodes tested.
- **Two-pass occlusion culling (M9, done):** instances and clusters. Phase 0 draws what was seen last frame, a depth pyramid is made of its depth, phase 1 tests the rest against it, draws what it sees and keeps it for the next frame (`forward_plus`: `shader/pyramid.comp`, a second command range per group, a second depth prepass). The pyramid's layout and test are in std as the CPU twin (`std::geometry::depth_pyramid`: `build`, `hides`; test `action/run/geometry_depth_pyramid`), not in `std::graphics` as planned: the shaders are the renderer's, the math is engine-agnostic. In the sample dungeon 6 of 56 draws are hidden behind walls, with nothing missing. Not done: the hierarchy's nodes aren't tested against the pyramid (their clusters are), and devices without `drawIndirectCount` don't cull by occlusion.
- Done of them: the processor is safe on any thread and `GLT::render::shared_processor` hands it to a worker, so a game builds levels or clusters of procedural meshes in the background and gives the renderer a geometry with its detail, no asset needed (`mesh_optimizer_test` builds levels on a worker thread).
- Open: streaming cluster pages, a mesh shader path, virtual geometry in shadow views, a native Edax port of the simplifier and the cluster builder, GPU generators writing clusters, and the CPU / GPU build benchmark.

### M0 (done)

- `plugin/mesh_optimizer`: meshoptimizer v1.3 as a package, `clusterlod.h` compiled in a C++ target of the plugin with a C entry point (`glt_clod_build`) whose callback takes the group by pointer, both imported as `meshoptimizer_c`. `process.edh` wraps them for Edax: `analyze`, `optimize_vertex_cache`, `simplify`, `build_meshlets`, `build_cluster_lod`. The test runs them on a subdivided icosahedron (20,480 triangles: ACMR 0.91 to 0.69 after reordering, 211 meshlets, 333 clusters in 9 levels).
- `edaxc`: `import_c_headers` reads struct and enum tags used as type names (C++ spelling of C interfaces); a declaration that uses a type it can't translate is left out with it (`clodBuild`, whose callback takes a struct by value, is reported instead of breaking the build); C++ targets are compiled with their C++ standard (the `c17` default gives C++20); the CMake reader writes `file(WRITE/APPEND/MAKE_DIRECTORY)` inside the package's binary directory. Tests: `action/build/c_import_cpp`, `packages_cmake_reader`.
- Not done: a callback type taking a struct by value is still not translatable (the plugin's C entry point is the way around it).

### M8 (done)

- `assimp_factory` options (group Detail, needing `mesh_optimizer`): `optimize` (merged and reordered on import), `lods` (levels built after level 0), `pixel_error`, `detail_mode` (by triangle count: virtual geometry from 250,000 triangles with its clusters built; levels of detail; virtual geometry). The factory gets the services' processor through a cell its plugin keeps current every pass; without one it imports the mesh as it is and says so in the log.
- *Analyze all meshes* (Content's chart button, or Mesh details without a mesh): every mesh of the project with triangles, vertices, mode, levels, clusters and the recommendation (its saved samples, else the rules of thumb; measured ones in the accent colour), sorted by any column; a click opens the mesh.
- Importing again to the same file keeps the authored detail: the editor reads the old mesh's detail before the import and, after it, builds its levels and clusters again with the settings they had, sets its mode and saves (`authored_detail`, `restore_detail` in `panel/mesh`).

### M7 (done)

- In Mesh details (the UI stays a stand-in): per size bin (18 half-octave ranges from 4.0 down) the triangles each system draws on the CPU (`std::geometry::select_level` for the levels, `measure_cut` for the clusters) and the measured GPU time of the geometry (culling, depth prepass, forward pass: `render_statistics.geometry_ms`) per system, size and direction (8 × 3), sampled from the preview's statistics while it is looked at; no sample while a level is forced, the preview's error is scaled, a few frames after the setup changed, or before a GPU time exists.
- *Collect data*: the flight through every size the camera reaches from outside the sphere and every direction, per system (levels of detail, and virtual geometry when the mesh has clusters), four frames each.
- *Estimate clusters*: a cluster build only the analysis uses, for a mesh without clusters (CPU curve of the cut).
- The recommendation: rules of thumb without measurements of both systems, measured GPU time once there are (under 10 percent a tie), near / far when each wins at another distance; a button switches the mode.
- Persistence: `<project>/cache/asset_stats/<uuid>` through `std::archive` (`analysis_record`), dropped when the mesh data it was measured with changes (a key of vertex, index, level and cluster counts).
- Not done: CPU curves drawn as plots (they are a table), the flight's second pass "back in with the fallback levels" for virtual geometry meshes (their levels are measured in the levels system's pass).

### M6 (done)

- `forward_plus` cluster culling (`shader/clusters.comp`): work items of up to 64 clusters of a record, one workgroup each; the cut test (`in_cut` with the instance's scale on spheres and errors, the cluster's error scale, the threshold `pixel_error / 1080` times the view's error scale), the frustum and, for rigid instances with uniform scale and one-sided materials, the backface cone; one indexed indirect command per drawn cluster into the record's group, in the same passes as the levels. Translucent parts and renderers without `drawIndirectCount` draw the levels.
- Debug views Detail level (the level, or the cluster's level) and Clusters (a colour per cluster); the error threshold and scale apply live (an edit of the settings, no rebuild) and the preview scales the error of its own (`detail_controls.error_scale`).
- Checked in the editor: a 102,400-triangle mesh draws 467 clusters (57 k triangles) close by and 214 (25 k) farther away, without holes.
- Not done: a projected-error debug view, hierarchy traversal (M9).

### M5 (done)

- Data in core (`render/scene.edh`): `detail_mode`, `cluster_settings`, `cluster` (80 bytes, the layout the shaders read), `cluster_part`, the detail's `clusters`, `cluster_parts`, `cluster_indices`, `cluster_levels`; `.gmesh` version 3 chunks `detail`, `clusters`, `cluster_parts`, `cluster_indices`, checked by `validate_detail` when read.
- `mesh_processor::build_clusters`: `clodBuild` per part with normal and uv weights, vertices shared by parts locked (seams stay closed), the cone of each cluster (`std::geometry::cone_of`).
- std: `std::geometry` `cut_cluster`, `in_cut`, `measure_cut`, `collect_cut`, `cone`, `cone_of`, `facing_away`, `level_color`, `cluster_color` (test `action/run/geometry_detail`).
- Mesh editor: the mode, cluster settings, *Build clusters* on a thread of its own, the cluster statistics.
- Not done: normals methods for clusters, `clodBuildHierarchy` stored (M9 would use it).

### M4 (done)

- Data in core: `lod_settings` (levels, auto screen sizes from the pixel error, cull size, normals keep / flat / smooth / auto-smooth with an angle, borders, pruning, parts kept, weights, per-level ratio, error and screen size), `lod_level`, `lod_ranges`, `lod_indices`, `lod_vertex_start` (vertices the levels made for their normals, after level 0's), chunks `lod_levels`, `lod_ranges`, `lod_indices`.
- `mesh_processor::build_lods`: every level from level 0 per part with `meshopt_simplifyWithAttributes`, the error relative to the sphere turned into the screen size (`std::geometry::screen_size_for_error`), sizes kept falling.
- Renderer: the instance culling picks the level by the projected sphere (`select_level`), culls below the cull size; the Detail level view; `detail_controls.forced_level` locks a view to one level.
- std: `view_metrics`, `projected_size`, `projected_error`, `select_level`, `screen_size_for_error`, `reference_height`.
- Mesh editor: the Geometry detail card, the levels with triangles, error and screen size, the settings and *Build levels* in the background, the preview locked to a level, the switching distances drawn on a strip under the preview.
- Not done: the frame-time measure on a field of copies (the analysis measures one mesh), levels in an outliner panel (they are in Mesh details).

### M3 (done)

- GPU instance culling and command packing: records per instance part (`draw_record`, 160 bytes: sphere, instance, group, levels or clusters), instances (`gpu_instance`: model matrix, material, flags), groups (one per pipeline and pool chunk; one per blended draw so they stay back to front) with an atomic count each; one `vkCmdDrawIndexedIndirectCount` per group. The vertex shader finds a draw's instance through its info at `gl_InstanceIndex` (the command's first instance).
- Shared vertex and index buffers: pools per vertex input, chunks suballocated first fit, ranges freed once the frames in flight are done with them.
- Statistics: records, commands drawn, triangles, clusters, draws at a lower level, the GPU time of the frame and of its geometry (`render_statistics`), per view.
- std: `gpu_info.multi_draw_indirect`, `indirect_first_instance`, `indirect_count`, `max_draw_indirect_count`, `draw_indexed_command`, `indexed_command_size`.
- Not done: timestamps per pass beyond the graph's own (the Profiler shows those), the material previews culled (they are drawn directly).

### M2 (done)

- Mesh editor (`plugin/editor/src/panel/mesh.ed`): a double-click on a `.gmesh` in Content opens it, several meshes as tabs of the Mesh view. The preview is a session of its own (`GLT::game::session_role::preview`: nothing simulates, the world plugin leaves it alone) with the mesh, a ground, three directional lights, the bounds' lines and an orbit camera (drag, wheel, Frame), drawn by a view of the renderer (`view_requested`) like the other players' views. The view list is the renderer's own; Ground and Bounds switch on and off.
- `forward_plus` views: Wireframe (the lit image with the edges drawn over it: a pipeline per variant with `VK_POLYGON_MODE_LINE` and a depth bias, when the GPU has `fillModeNonSolid`), UV checker (eight squares per unit, unit lines, magenta without UVs), Triangles (a colour per `gl_PrimitiveID` when the GPU has geometry shaders, per plane otherwise). `std::graphics::vulkan`: `gpu_info.wireframe`, `gpu_info.geometry_shader`, `graphics_pipeline_desc.depth_bias` and `depth_bias_slope`.
- Mesh details: summary (vertices, triangles, vertex size and streams, size on the GPU, bounds), parts with their slots, checks (`std::geometry::check_triangles`), GPU statistics and Optimize with before → after.
- `GLT::render::mesh_processor` (core, `render/mesh_processing.edh`): `analyze` and `optimize` of whole geometries, every stream kept together; `GLT::game::services.mesh_processing` holds the one of the active `mesh_optimizer` plugin (`processor.edh`), so games reach the same code. Optimize keeps every part's range: duplicates merged over all streams, vertex cache and overdraw order per part, fetch order over the whole.
- Edits: `std::asset::registry::replace` puts the optimized mesh in place (edited, and a change `reloaded`, so every entity with the mesh gets the new geometry); Undo and Redo (Edit menu, Ctrl+Z, Ctrl+Shift+Z) step through the mesh's edits; Save writes the file.
- Tests: `action/run/geometry_triangles`, `asset_registry` (replace), `mesh_optimizer_test` (a 61,440-vertex sphere of two parts merged to 10,242 vertices, parts kept, ACMR 3.0 to 0.70), `session_test` (a preview session doesn't simulate).
- Not done: a Triangle density heatmap in triangles per pixel area (the Triangles view shows sizes as noise), Normals as lines, a headlight switch, the Outliner and Inspector panels of the mesh editor (parts are listed in Mesh details), the source and Import again, per-part statistics, background jobs for large meshes (the work runs on the main thread), Revert of an unsaved mesh.

### M1 (done)

- `glt.mesh` version 2: chunks `submeshes`, `slots`, `bounds`; version 1 files load as one part with one slot. `GLT::render::submesh` and `geometry_data::set_submeshes`; `mesh_asset::make_parts`, `mesh_asset::of` (the engine's shapes, with bounds).
- `assimp_factory`: one part per material, slots named after the materials.
- `GLT::render::material::slots` (`for_slot`); `forward_plus` draws each part with its slot's material.
- `std::geometry`: `bounds`, `bounds_of`, `bounding_sphere`, `bounding_sphere_of` (design page `docs/design/stdlib/geometry/geometry.md`, test `action/run/geometry_bounds`). It is an on-demand std module, loaded with `std::math`.
- Tests: `core/test/meshes_test.ed` (parts, slots and bounds round trip, a version 1 file, the engine's meshes, materials per slot), `plugin/assimp_factory` (a two-material OBJ).
- Not done: default materials per slot in the asset (assimp's materials aren't imported yet), editing `slots` in the Inspector beyond the generic list, a visual check of a multi-material model with different materials in the viewport.

---

## 6. Test data and measures

- **Reference models:** the assimp test models already fetched by `assimp_factory` (`2CylinderEngine.glb`, `spider.fbx`), a scanned model of 1-5M triangles (glTF), a low-poly prop (under 5,000 triangles) and a mesh with many materials. The same files are run through the C++ engine once to record its LOD errors, cluster counts and recommendations as expected values.
- **Unit level:** every `std::geometry` function against hand-made meshes (a quad, a cube, a sphere); the cluster cut's invariant (every source triangle covered exactly once for any camera) on random cameras.
- **Engine level:** `edaxc test` in `plugin/mesh_optimizer` (LOD error bounds, monotonic screen sizes, cluster validation, round-trips), in `core` (asset v1 to v2).
- **Frame time:** a benchmark scene (a grid of copies at increasing distance) for each reference model in both modes, with GPU times from M3, run before and after M4 and M6.

---

## 7. Proposed data layout

| Chunk | Contents | Milestone |
|---|---|---|
| `vertices`, `indices` | As today | - |
| `submeshes` | `{ first_index, index_count, material_slot }` per submesh | M1 |
| `materials` | Slot names and default material references | M1 |
| `bounds` | AABB and bounding sphere | M1 |
| `lod_settings` | `lod_settings` (authored) | M4 |
| `lod_levels`, `lod_ranges`, `lod_indices`, `lod_vertices` | Generated levels; ranges address `indices ++ lod_indices`, vertices `vertices ++ lod_vertices` | M4 |
| `detail` | The detail mode | M4 |
| `cluster_settings` | `cluster_settings` (authored) | M5 |
| `clusters`, `cluster_indices`, `cluster_submeshes`, `cluster_vertices`, `cluster_nodes` | Generated hierarchy; indices address `vertices ++ cluster_vertices`; `cluster_nodes` for M9 | M5 |

Authored settings and generated data are separate chunks, so a rebuild never touches what the user set, and a renderer reads only the generated chunks.

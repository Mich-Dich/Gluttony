# Mesh optimizer

Mesh processing with [meshoptimizer](https://github.com/zeux/meshoptimizer) and its `clusterlod.h`: what the mesh editor,
discrete LODs and virtual geometry are built on (`docs/roadmap/mesh_detail.md`).

| Function (`process.edh`) | Does |
| --- | --- |
| `analyze` | Vertex cache (ACMR, ATVR at a cache of 16), vertex fetch (overfetch) and overdraw statistics of a triangle list |
| `optimize_vertex_cache` | The same triangles in an order that shades fewer vertices |
| `simplify` | Fewer triangles while the error stays under a limit (relative to the mesh's extent), open borders kept or not |
| `build_meshlets` | Meshlets of at most a number of vertices and triangles |
| `build_cluster_lod` | The cluster hierarchy of a mesh: every source triangle in one level 0 cluster, coarser clusters made from groups of finer ones, each group with its sphere and error |

The functions take positions as `std::math::vec3` and indices as `u32`; they keep no state, so they can run on worker
threads, also in a running game (procedural meshes).

## The service

While the plugin is active, `GLT::game::services.mesh_processing` holds its `GLT::render::mesh_processor`
(`processor.edh`, the contract in `core/src/render/mesh_processing.edh`), which works on whole geometries
(`GLT::render::geometry_data`, any number of streams of any layout):

| Method | Does |
| --- | --- |
| `analyze` | The statistics of an indexed triangle geometry: ACMR and ATVR at caches of 16 and 32, overfetch for all its streams together, overdraw |
| `optimize` | A copy with duplicate vertices merged (every stream's bytes compared), triangles in vertex cache order and then overdraw order within each part, and vertices in the order they are fetched; the parts keep their ranges and slots. The detail's settings stay, what was built goes (the vertices changed) |
| `build_lods` | A copy with levels of detail (`GLT::render::lod_settings`): every level simplified from level 0 per part (`meshopt_simplifyWithAttributes`, normals and texture coordinates weighted, borders locked, small pieces pruned, a part kept from vanishing), its error, its screen size from the error and the pixel error at 1080 p (falling from level to level) and, unless the normals are kept, vertices of its own with flat, smooth or auto-smoothed normals after level 0's. Built again, the old levels' vertices go first |
| `build_clusters` | A copy with the cluster hierarchy (`GLT::render::cluster_settings`): `clodBuild` per part, the vertices shared by parts locked so their seams stay closed; every cluster with its culling sphere, backface cone (`std::geometry::cone_of`), the bounds and error of the simplification that made it and of the one that replaces it, and its level; then per part the hierarchy over its groups (`clodBuildHierarchy`, up to 8 children a node, one tree per level under a root of the part's own: `cluster_nodes`, `cluster_roots`) |

The editor's mesh window optimizes and builds with it (on a thread of its own); `assimp_factory` builds the detail its import options ask for. A game that makes meshes reaches the same code through its services: the processor is safe on any thread, and `GLT::render::shared_processor` hands it to a worker (the test builds levels that way).

## The library

meshoptimizer is a package of the plugin's `build.ed`, pinned to a tag, fetched into `build/packages/meshoptimizer` and
built as a static library linked into `mesh_optimizer.so`. A C++ target of the plugin (`c/clusterlod.cpp`)
compiles `clusterlod.h`'s implementation; `meshoptimizer.h` and `clusterlod.h` are imported as the Edax module
`meshoptimizer_c` (namespace `mo`). `clodBuild`'s callback takes the group by value: a `std::fn_ptr` passes structs as C
does, so `take_group` is handed to it directly.

## Loading

The load phase is `on_demand`: plugins that use it name it in their `dependencies`.

`edaxc test` here runs `test/mesh_optimizer_test.ed`: statistics, reordering, simplification, meshlets and the cluster
hierarchy of a subdivided icosahedron, then the processor on the same sphere as a geometry of two parts with every
corner a vertex of its own (merged, reordered, parts kept), its levels of detail (fewer triangles and falling screen sizes per level, smooth normals of their own, built again without piling up vertices), its clusters (every source triangle in level 0, a cut far away coarser than near, the hierarchy finding the same cut as testing every cluster at eight distances) and levels built on a worker thread.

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

## The library

meshoptimizer is a package of the plugin's `build.ed`, pinned to a tag, fetched into `build/packages/meshoptimizer` and
built as a static library linked into `mesh_optimizer.so`. A C++ target of the plugin (`c/mesh_optimizer_api.cpp`)
compiles `clusterlod.h`'s implementation and gives it a C entry point whose callback takes the group by pointer
(`glt_clod_build`); `meshoptimizer.h`, `clusterlod.h` and that entry point are imported as the Edax module
`meshoptimizer_c` (namespace `mo`).

## Loading

The load phase is `on_demand`: plugins that use it name it in their `dependencies`.

`edaxc test` here runs `test/mesh_optimizer_test.ed`: statistics, reordering, simplification, meshlets and the cluster
hierarchy of a subdivided icosahedron.

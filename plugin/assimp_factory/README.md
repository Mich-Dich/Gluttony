# Assimp factory

Imports models of every format [assimp](https://github.com/assimp/assimp) reads as the engine's meshes (`glt.mesh`,
`.gmesh`): OBJ, FBX, glTF and GLB, COLLADA, 3DS, Blender, PLY, STL and about 60 more. Files of the formats that carry
rigs (FBX, glTF, GLB, COLLADA, Blender, X, MD5, BVH, MS3D, SMD, B3D, OpenGEX, MD2, MD3) also import as skeletons
(`glt.skeleton`, `.gskel`) and animations (`glt.animation`, `.ganim`). The plugin registers
`assimp_factory::mesh_factory` in the asset registry every session shares (`ctx.services.assets`) when it is activated.

## The library

assimp is a package of the plugin's `build.ed`, pinned to a tag. `edaxc build` fetches it into `build/packages/assimp`,
reads its `CMakeLists.txt` with the Edax compiler's CMake reader and builds it as a static library linked into
`assimp_factory.so`; nothing has to be installed on the machine. Its C API (`assimp/cimport.h`, `scene.h`,
`postprocess.h`) is imported as the Edax module `assimp`, namespace `ai`, through the small C target `assimp_api`
(`c/assimp_api.c`). The package's options leave out assimp's tests, tools, samples and exporters.

The first build compiles assimp (about 200 files) and takes a minute or two; later builds reuse it.

## Import options

`default_options("glt.mesh")` describes the options as an `std::asset::option_set`, so the editor's import window shows
them; `import` reads them back, and options missing from older assets take these defaults:

| Option | Default | Does |
| --- | --- | --- |
| `scale` | 1 | Multiplies every position (0.01 for a file in centimeters) |
| `up_axis` | Y up | The file's up axis (Y, Z or X), turned to the engine's y |
| `flip_winding` | off | Turns every triangle the other way |
| `normals` | From the file, else smooth | Or from the file else flat, or always computed smooth or flat |
| `tangents` | on | Computed from the texture coordinates |
| `flip_uvs` | on | `v` flipped (the engine's images go top to bottom) |
| `merge_vertices` | on | Equal corners become one vertex |
| `cache_order` | on | Triangles reordered for the vertex cache |
| `optimize` | off | Duplicates merged, triangles and vertices reordered for the cache, overdraw and fetching (`GLT::render::mesh_processor::optimize`) |
| `lods` | 0 | Levels of detail built after level 0 (`build_lods`) |
| `pixel_error` | 1 | The error a level or a cluster cut may show, in pixels at 1080 p |
| `detail_mode` | By triangle count | Levels of detail, virtual geometry (its clusters built), or by triangle count: virtual geometry from 250,000 triangles |
| `skinned` | on | A file with bones or animations becomes a skinned mesh (see below); off: one rigid mesh as before |

A skeleton and animations take only `scale` and `up_axis`. Import a skeleton, its animations and its mesh with the same
two values, or the bones and the vertices won't meet.

The detail options need the `mesh_optimizer` plugin: the factory imports with the processor the services have at the
time (the plugin keeps it current every pass); without one it imports the mesh as it is and says so in the log.

## What a model becomes

assimp prepares the scene before it is read: faces are split into triangles, normals and tangents are made where the
file has none, shared corners are joined, the node tree is applied to the vertices and `v` is flipped (the engine's
images go top to bottom). The factory then merges the scene's triangle meshes into one mesh of
`GLT::render::shapes::vertex`, in the space of the model's root, with 32-bit indices. The meshes of one material make
one part (`GLT::render::submesh`) with a material slot named after the material ("Stone"), the materials in the order
the file first uses them; an entity draws each slot with the material its `material` component names for it. The
asset keeps the mesh's bounds (a box and a sphere, `std::geometry`).

- **Tangents:** made orthogonal to the normal; their `w` says which way the bitangent goes. Vertices without texture
  coordinates get some tangent at a right angle to the normal.
- **Left out:** lines and points, materials, textures, cameras, lights.
- **Files beside the model:** a model on disk is read from its path, so the files it names (an OBJ's `.mtl`, a glTF's
  `.bin`) are found. A model in an archive is read from its bytes, where such files can't be found.

- **Progress:** the import reports its steps on the writer (`std::asset::writer::report`): reading the file, building
  the mesh, optimizing, building levels of detail, building clusters, writing. An import dialog that imports on a worker
  thread (`std::asset::registry::begin_import`) shows them in its progress bar.
- **Before importing:** `inspect` reads the file quickly (triangulated, nothing else) and tells an import dialog what is
  in it: triangles, vertices, meshes, parts (one per material), whether the vertices have normals, tangents, UV sets
  and colours, the size and its likely unit ("probably centimeters: scale 0.01" over 200 units), and what isn't
  imported (materials, embedded textures), and how many bones and clips the file has. A file assimp can't read gives one fact saying why.

The extensions are the ones assimp lists (`aiGetExtensionList`), except names too general to mean a model (`xml`,
`raw`), the Quake archive `pk3` and formats of animations only (`bvh`, `md5anim`, `md5camera`); `bvh` and `md5anim`
are still bound to the skeleton and animation kinds.

## Skeletons, animations and skinned meshes

The three kinds read the same file the same way, so they agree on every bone:

- **Skeleton:** every node of the file becomes a bone, parents first, under one more bone named `glt.import_root` whose
  rest holds the scale and the up axis. A clip that moves the file's root keeps them. Repeated node names get `#2`,
  `#3`.
- **Animations:** each of the file's animations is a clip named after it ("clip 2" without a name), its keys turned
  from ticks to seconds (25 ticks a second when the file doesn't say), one track per node it moves.
- **Skinned mesh:** read without applying the node tree. The vertices are placed in the skeleton's rest; a mesh with
  bones keeps them as joints (named after the bone, with the file's inverse bind matrix), a mesh without follows the
  node that draws it fully. Each vertex keeps its four heaviest weights, adding up to one (`skin` stream,
  `GLT::render::skin_vertex`). Optimizing, levels of detail and clusters are skipped for a skinned mesh, since they
  would drop the weights; the log says so when they were asked for.

An entity draws it with `GLT::animation::skeleton` naming the `.gskel` and `GLT::animation::animator` playing a clip
of the `.ganim`; see `core/src/animation`.

## Loading

The load phase is `on_demand`, as for [engine_factory](../engine_factory/README.md): the editor names it in its
`dependencies`, a game doesn't load it.

## Using it

The editor's Content window imports a model with a double-click (or *New* › *Import as …*) and writes the `.gmesh`
next to it. From code:

```edax
std::uuid engine = ctx.services.assets.import(std::filesystem::path::from("/tmp/engine.glb"), "glt.mesh",
    "mesh/engine.gmesh", std::none)?;
```

`edaxc test` here runs `test/assimp_factory_test.ed`: a registry importing an OBJ quad with its `.mtl`, a glTF triangle
with its `.bin` and a moved node, PLY and STL triangles, a broken file, and a rigged glTF strip imported as skeleton,
animation and skinned mesh, then posed at the end of its clip.

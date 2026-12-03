# Assimp factory

Imports models of every format [assimp](https://github.com/assimp/assimp) reads as the engine's meshes (`glt.mesh`,
`.gmesh`): OBJ, FBX, glTF and GLB, COLLADA, 3DS, Blender, PLY, STL and about 60 more. The plugin registers
`assimp_factory::mesh_factory` in the asset registry every session shares (`ctx.services.assets`) when it is activated.

## The library

assimp is a package of the plugin's `build.ed`, pinned to a tag. `edaxc build` fetches it into `build/packages/assimp`,
reads its `CMakeLists.txt` with the Edax compiler's CMake reader and builds it as a static library linked into
`assimp_factory.so`; nothing has to be installed on the machine. Its C API (`assimp/cimport.h`, `scene.h`,
`postprocess.h`) is imported as the Edax module `assimp`, namespace `ai`, through the small C target `assimp_api`
(`c/assimp_api.c`). The package's options leave out assimp's tests, tools, samples and exporters.

The first build compiles assimp (about 200 files) and takes a minute or two; later builds reuse it.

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
- **Left out:** lines and points, materials, textures, cameras, lights, bones and animations.
- **Files beside the model:** a model on disk is read from its path, so the files it names (an OBJ's `.mtl`, a glTF's
  `.bin`) are found. A model in an archive is read from its bytes, where such files can't be found.

The extensions are the ones assimp lists (`aiGetExtensionList`), except names too general to mean a model (`xml`,
`raw`), the Quake archive `pk3` and formats of animations only (`bvh`, `md5anim`, `md5camera`).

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
with its `.bin` and a moved node, PLY and STL triangles, and a broken file.

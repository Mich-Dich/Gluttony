# Importer

Turns files of other formats into the engine's assets. It registers factories in the asset registry every session
shares (`ctx.services.assets`, std::asset) when it is activated; unloading it takes them away again (the plugin manager
calls the registry's `forget_code`), and the assets they made stay.

| Source | Asset | Factory |
| --- | --- | --- |
| `.png`, `.jpg`, `.jpeg`, `.qoi` | `glt.texture` (`.gtex`): the pixels as 8-bit RGBA | `importer::image_factory` |
| `.obj` (Wavefront) | `glt.mesh` (`.gmesh`): triangles of `GLT::render::shapes::vertex` | `importer::model_factory` |
| `.material`, `.minst` (the text form) | `glt.material` (`.gmat`), `glt.material_instance` (`.gminst`) | `importer::material_text_factory` |

Each factory writes its asset with the kind's own handler (`GLT::render::texture_handler`, `GLT::render::mesh_handler`,
the archived default for materials), so a file it imports reads back exactly like one the engine saved.

## Models

Every face becomes triangles (polygons as fans), with one vertex per distinct position, texture coordinate and normal.
Normals the file lacks are the faces', smoothed where faces share a vertex; tangents follow the texture coordinates.
OBJ's `v` grows upwards and the engine's images go top to bottom, so `v` is flipped. Materials, groups and lines are
left out.

## Text materials

The text form is read by core's parser (`GLT::render::parse_material`, `parse_instance`; see
`core/material/README.md`). The paths it names are rewritten as the assets they become: `asset/rock.png` as
`rock.gtex`, `asset/material/stone.material` as `material/stone.gmat`. Importing the materials of a project written
before materials were assets therefore keeps their parents and textures working once those are imported too.

## Using it

The editor's Content window offers the factories for the selected file (*New* › *Import as …*, or a double-click), and
writes the asset next to the source. From code:

```edax
std::uuid rock = ctx.services.assets.import(std::filesystem::path::from("/tmp/rock.png"), "glt.texture",
    "texture/rock.gtex", std::none)?;
```

Imported again to the same place, an asset keeps its id, so references to it stay valid.

`edaxc test` here runs `test/importer_test.ed`: OBJ text, and a registry importing a PNG, a model and text materials.

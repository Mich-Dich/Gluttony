# Engine factories

The engine's own asset factories: they turn images and the text form of materials into the engine's assets. The plugin
registers them in the asset registry every session shares (`ctx.services.assets`, std::asset) when it is activated;
unloading it takes them away again (the plugin manager calls the registry's `forget_code`), and the assets they made
stay.

| Source | Asset | Factory |
| --- | --- | --- |
| `.png`, `.jpg`, `.jpeg`, `.qoi` | `glt.texture` (`.gtex`): the pixels as 8-bit RGBA | `engine_factory::image_factory` |
| `.material`, `.minst` (the text form) | `glt.material` (`.gmat`), `glt.material_instance` (`.gminst`) | `engine_factory::material_text_factory` |

Each factory writes its asset with the kind's own handler (`GLT::render::texture_handler`, the archived default for
materials), so a file it imports reads back exactly like one the engine saved.

The factories need nothing but the Edax standard library. Factories that bring a library of their own are plugins of
their own, so that library is only built and loaded where it is wanted: models are imported by
[assimp_factory](../assimp_factory/README.md).

## Loading

The plugin's load phase is `on_demand`: nothing activates it at startup. The editor names it in its `dependencies`, so
it is active while the editor is, and a game that doesn't load the editor doesn't load the factories either. Other
plugins acquire it the same way (`GLT::plugin_manager::acquire("engine_factory", ...)`).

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

`edaxc test` here runs `test/engine_factory_test.ed`: a registry importing a PNG and text materials.

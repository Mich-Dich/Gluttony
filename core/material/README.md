# Materials

What surfaces are made of, for every renderer. Core defines the asset kinds, the GLSL contract and the library
(`src/render/material.edh`); a renderer compiles materials into its own passes (Forward+ does); the editor edits them
(the Material window, the Inspector, Content).

The model is Unreal's, kept small:

| Unreal | Here |
| --- | --- |
| Material (graph → HLSL, blend mode, shading model, two-sided, usage) | **Material**: a `.gmat` asset with settings, parameters and GLSL code |
| Material instance constant (parent, parameter and base-property overrides, static switches) | **Instance**: a `.gminst` asset naming a parent (a material or another instance) |
| Texture | **Texture**: a `.gtex` asset, 8-bit RGBA; mips are made per usage when it is loaded |
| Material instance dynamic (made at run time) | An entity's **own values**: `GLT::render::material.overrides`, `set_parameter` |
| Material attributes (base colour, metallic, roughness, normal, ...) | `surface_output`, written by `surface()` |
| World position offset | `vertex()` changing `vertex_data` |
| Shader permutations per static switch / base-property override | Shader variants per `shader_key()`, compiled on first use |
| Default material while compiling / on errors | `engine:error`, a magenta checkerboard |

## Files

Materials, instances and textures are binary asset files of the project's content (`<project>/content`), kept by the
registry every session shares (`ctx.services.assets`, std::asset): kinds `glt.material`, `glt.material_instance` and
`glt.texture`. Their ids survive moves and renames, and a file changed on disk is reloaded.

They are written by the editor (the Material window, Content's *New*) and by the factories of the engine_factory
plugin, which turn sources into them: images (PNG, JPEG, QOI) into textures, and the text form below (`.material`, `.minst`) into materials and
instances. Importing rewrites the old paths: `asset/leaves.png` becomes `leaves.gtex`, `asset/material/leaves.material`
becomes `material/leaves.gmat`. The engine's own materials are written in the text form and embedded in the engine.

## The text form

```glsl
// leaves.material: the comments before the first block stay with the material
material {
    blend = masked;               // opaque | masked | translucent | additive
    shading = lit;                // lit | unlit
    two_sided = true;
    alpha_cutoff = 0.5;           // masked: the least opacity drawn
}

parameters {
    color   tint = (1, 1, 1, 1)               { group = "Look"; description = "Multiplies the texture"; }
    float   sway = 0.2                        { min = 0; max = 1; }
    texture leaves = "texture/leaves.gtex"    { usage = color; wrap = repeat; filter = linear; }
    switch  use_wind = true;
}

void vertex(inout vertex_data v) {                          // optional
    if (use_wind) { v.world_position += wind_at(v.world_position) * params.sway * (1.0 - v.uv.y); }
}

void surface(surface_input i, inout surface_output o) {    // required
    vec4 c = sample_texture(params.leaves, i.uv) * params.tint;
    o.base_color = c.rgb;
    o.opacity = c.a;
}
```

- **Kinds:** `float`, `int`, `bool`, `vec2`, `vec3`, `vec4`, `color` (linear RGBA; three numbers get an alpha of 1),
  `texture` (a name), `switch` (a `const bool` of the shader: each combination is a variant of its own).
- **Attributes:** `group` and `description` (the editor), `min`/`max` (a slider when min < max), and for textures
  `usage` (`color`: stored in sRGB, read as linear; `linear`: data such as roughness; `normal`), `wrap` (`repeat`,
  `clamp`, `mirror`) and `filter` (`linear`, `nearest`). A texture named `*normal_map` is a normal map unless it says
  otherwise.
- **Code:** everything after the blocks is GLSL. `params.<name>` reads a parameter; switches are constants
  (`if (use_wind)` is folded away). Errors name the file and its line.

## A background

A material with `domain = background;` in its material block is what the world shows behind everything: the
environment's `background` names it (`engine:sky`, a gradient, by default; an asset pack's, `space_sky:starfield`). Its
code defines `background()` instead of `surface()` (no `vertex()`); it can have parameters, textures and instances like any
material. The renderers draw it into a cube on the GPU whenever it or the environment's `background_resolution`
changes (`GLT::render::background_bake_main`), not every frame, so it can't animate, and add the sun's disc and the fog
on top. A surface material named as the background is reported and leaves the sky black.

```glsl
material {
    domain = background;                          // the material's own: an instance can't change it
}

parameters {
    color zenith = (0.16, 0.32, 0.62, 1);
    color horizon = (0.62, 0.72, 0.82, 1);
}

void background(background_input i, inout background_output o) {
    // i.direction: where it looks (world space, +y up); i.texel_angle: a texel's size in radians
    o.color = mix(params.horizon.rgb, params.zenith.rgb, clamp(i.direction.y, 0.0, 1.0));
}
```

## A sky

`domain = sky;` is a background that lives: its `sky()` runs every frame, so it can move, and it is the light around
everything (in place of the environment's two ambient colours, times `ambient_intensity`). The environment's `background` names
it like any other. Forward+ draws it with its own code, a pixel at a time, and takes its light from a small cube; the path tracer
draws it into its cube every frame.

```glsl
material {
    domain = sky;
}

void sky(sky_input i, inout sky_output o) {
    // i.direction, i.texel_angle, i.time, i.camera_world and i.camera_tile, i.to_sun and i.sunlight (the first directional light),
    // i.laid_over: clouds of a render feature come on top of this by themselves (false: the material has to add them)
    o.color = vec3(0.1, 0.2, 0.4) * (0.5 + 0.5 * i.direction.y);
    o.sun = 1.0;                                  // how much of the sun's own disc is seen there
}
```

A surface with a look of its own (water) asks `sky_light(direction, roughness, light)` for the sky's light: false when the world
has no sky material. The fog takes its colour from the sky behind it by the environment's `fog_sky`.

## Textures of render features

A plugin can fill textures on the GPU every frame and publish them under a name (`src/render/feature.edh`). A material
reads them as its other textures: `texture density = "sky:density" { usage = linear; }`, with `sample_texture_level` for a flat one,
`sample_volume` for a volume and `sample_cube` for a cube. Without the plugin they are black.

## Asset packs

Materials, instances and images can also come with the engine: an asset pack is a folder under the engine's
`asset_pack/` (next to its `plugin/`), read by `GLT::asset::asset_packs` (`core/src/asset/packs`) when the engine starts
and again when a file changes. Its `.material` and `.minst` files (the text form below) and its images (PNG, JPEG, QOI)
are added to the library as `<pack>:<path without the extension>`: `asset_pack/space_sky/starfield.material` is
`space_sky:starfield`. Nothing is imported into the project; a project's material or instance can name a pack's as its
parent.

## An instance

```glsl
// red_leaves.minst
instance {
    parent = "material/leaves.gmat";             // a material or another instance
    two_sided = false;                            // settings it changes (the others come from the parent)
}

parameters {
    tint = (0.8, 0.3, 0.1, 1);
    use_wind = false;
}
```

An instance has no code. Values, switches and settings come from the nearest parent that sets them. A value that
isn't a parameter of the material, or of the wrong kind, is reported and ignored; a missing parent (or a loop) makes
the instance broken.

## Names

- Content files: paths relative to the content folder, `material/stone.gmat`, `material/stone_wet.gminst`,
  `texture/rock.gtex`.
- The engine's: `engine:standard` (metallic-roughness with maps, the default), `engine:unlit`, `engine:glass` (tint, roughness, index of refraction, transmission, the inside's colour after a distance), `engine:error`, `engine:impostor` (a card that turns to the camera and shows the picture of an atlas taken from nearest there: the last level of detail of a tree, made by the graphs' *atlas* node), the background `engine:sky` (zenith, horizon and ground colours); textures
  `engine:white`, `engine:black`, `engine:grey`, `engine:flat_normal`, `engine:checker`.
- From code: any name with a `:` (`demo:gold`), added with `add_material`, `add_instance`, `add_texture`.

## The contract (contract.glsl)

What a material's code can use, the same in every renderer:

- `surface_input`: world position (relative to the camera), normal (facing the viewer on a two-sided back face),
  tangent (w the bitangent's sign), uv, vertex colour, view direction, screen uv, time, front_facing, and where the
  camera is in the world: `camera_world` (its place in its tile, 0 to `WORLD_TILE` = 4096 m on each axis) and
  `camera_tile` (which tile). `camera_world + world_position` is a world position that stays precise however far out
  the camera is, for anything that repeats every 4096 m or a fraction of it (waves, tiling patterns).
- `surface_output` with the defaults the renderer fills in: base colour (white), metallic (0), roughness (0.5),
  specular (0.5 = 4 %), emissive (black), opacity (1), normal (tangent space, (0, 0, 1)), occlusion (1),
  transmission (0), ior (1.5), absorption (black), scattering (black), translucency (0), thickness (0; of a flat card that stands for something thick: how far off the thing
  itself may be, so it doesn't stand in its own shadow).
- `vertex_data`: world position (relative to the camera), normal, tangent, uv, colour, time, `camera_world` and
  `camera_tile`; the vertex in its object's own space (`object_position`), the object's axes in the world
  (`object_axes`) and where it is seen from (`viewer`: the camera, in a shadow map the light).
- `sample_texture`, `sample_texture_level` (also in `vertex()`), `texture_level` (which mip `sample_texture` reads), `texture_size`, `unpack_normal`, `PI`.
- `parameter_at(first, number)`: the vec4 or color parameter `number` places after `first`, for parameters written one after another (`wave_0`, `wave_1`, …). For loops over many of them, instead of copying them into an array: a large array
  doesn't fit into a GPU's registers and is kept in slow memory (the water did that and took several times as long).
- `wind_at(position)`: the world's wind there now (m/s along the world's axes, gusts included; 0 without a wind), what
  `GLT::wind::at` gives the bodies and the particles. `position` as `surface_input` and `vertex_data` have it. For
  `vertex()` first of all: it costs twelve sines. A renderer has `wind_field wind;` in its frame's data
  (`GLT::wind::shader_field_of(world, eye)`) and defines `wind_at` with the contract's `wind_over`.
- `traced_reflection(i, light)`: for glass and water (transmission over 0 in the path tracer's branch), the surface
  forward_plus traced in this fragment's mirror reflection when its ray traced reflections are on (the boat, the coast:
  lit); false where it meets the sky or other water, or otherwise. `traced_reflection_share(i, light)` is the same
  weighed over the reflections traced around the fragment (0 to 1): the water mixes `light` over its own sky colours
  by it, so what is reflected has soft edges and doesn't flicker on ripples.

Unlit surfaces show base colour plus emissive. Translucent ones blend by opacity (drawn after the opaque ones, back to
front), additive ones add their light times opacity, masked ones leave holes where opacity is under the cutoff.
Transmission (glass, water) is the path tracer's: it bends the light by `ior` into the inside, which takes
`absorption` of it per metre and sends `scattering` of it off in other directions (water's blue under the sun).
Translucency is the path tracer's too: that share of a thin surface's diffuse light leaves its other side (a leaf
lit from behind glows; forward_plus ignores it). The path tracer defines `PATH_TRACED`: a material that fakes reflections or the light in water in its own code can
leave that to it (`#ifdef PATH_TRACED`). forward_plus ignores the three; for a glass both draw well, make it translucent with a low
opacity and transmission 1 (the path tracer then refracts instead of blending).

## In code

```edax
import engine::render::material;

// an entity drawn with a material, and a value of its own (a dynamic instance)
ctx.world.spawn(GLT::render::geometry{ .data = mesh }, GLT::render::transform{},
                GLT::render::material{ .asset = std::string::from("material/stone.gminst") });
GLT::render::set_parameter(mut ctx.world, e, "emissive_intensity", GLT::render::parameter_value::number(4.0));

// materials, instances and textures made by code
mut GLT::render::material_library& library = ctx.services.materials;
library.add_texture("demo:tiles", image);
library.add_instance("demo:ground", GLT::render::instance_source{ .parent = std::string::from(GLT::render::standard_material), ... });
library.add_material("demo:hologram", GLT::render::parse_material(std::embed_text("hologram.material")).expect("it reads"));
```

The library is one of the services every session shares, made by the application. A file asked for by name is loaded
through the registry in the next `update(assets, changes)` (once per pass, after the registry's); until then it is drawn
with the standard material, a texture with its usage's fallback. It follows the registry's reloads, checks a
material's code with libshaderc when it is loaded, and resolves names into `material_instance`s: the material, every value and setting decided, the textures
read (with all their mips), and the parameter block packed (std430, declaration order, switches take no room;
a texture is two u32, the renderer's table indices). `shader_key()` tells variants apart: the material's code and
parameter layout (its serial), the switches, blend, shading and two-sided. New defaults and values never compile
anything.

## What a renderer does

1. In `extract`: `library.find_with(component.asset, component.overrides)` for each drawn entity (cache it until the
   component or `library.generation()` changes), and `library.find(GLT::render::error_material)` for failures.
2. Per variant (`shader_key()` and the mesh's attributes): put the contract, its texture functions, the instance's
   `defines()` and `glsl()` before its own pass code, and compile. A failure goes to `library.reports()`
   (`report(material, serial, renderer, message)`), from any thread, and the draw falls back to the error material.
3. Per draw: the instance's `packed()` bytes with the texture slots filled in, wherever its shaders read them from.
4. Offscreen hosts may ask for previews (`offscreen_target.request_preview`): draw the material on a sphere, a cube or
   a plane into an image of its own and `publish_preview` it.

`test/materials_test.ed` checks all of it without a GPU (`edaxc test` in core).

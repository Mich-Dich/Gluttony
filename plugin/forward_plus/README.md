# Forward+ renderer (`forward_plus`)

A renderer plugin (`GLT::api::renderer`, priority 20, so the default when no `--renderer` is given): clustered Forward+ with metallic-roughness shading of the engine's materials (`core/material/README.md`), on Vulkan 1.3.

## A frame

1. **Depth prepass:** opaque and masked triangles write depth (masked ones run their material's `surface()` and leave holes under the cutoff).
2. **Light culling** (compute, `shader/cull.comp`): the view is cut into clusters, 64 × 64 pixel tiles times 24 depth slices that grow exponentially from the near to the far plane. One invocation per cluster builds the cluster's box in view space and lists the point and spot lights whose spheres (position, range) touch it, at most 128 per cluster. Directional lights reach everything and aren't listed.
3. **Forward pass** (`shader/forward.frag` with `surface.glsl`): each fragment runs its material's `surface()`, applies the material's normal (the mesh's tangents, or a frame from the uv derivatives), finds its cluster (tile and depth slice) and shades with the directional lights and its cluster's lights: GGX distribution, Smith-Schlick visibility, Schlick Fresnel, specular from the material, an ambient term times occlusion, and the emissive colour, into an RGBA16F target. Depth is tested against the prepass (not written). Then the translucent (premultiplied) and additive draws, back to front, test depth without writing it. Unlit materials, points and lines show base colour plus emissive.
4. **Tonemapping** (`shader/tonemap.frag`): exposure, the ACES curve (Narkowicz's fit), sRGB encoding into the window's image or the offscreen image.

The frame is laid out with `std::graphics::graph` (barriers, transient memory); the cluster buffer is a transient graph buffer. Buffers reach the shaders through device addresses (`GL_EXT_buffer_reference`): the frame's data (camera, grid, lights, time) and every draw's parameter block per frame in flight, written by the CPU, and the cluster buffer. Textures are in one bindless set (`textures.glsl`): uploaded with all their mips the first time a draw uses them (sRGB images for colour textures), freed after 240 frames without one; six samplers (repeat, clamp, mirror × linear, nearest; 8× anisotropy).

## Materials

- **Variants:** a material is compiled the first time a draw needs it, per `shader_key()` (code, switches, blend, shading, two-sided) and per set of mesh attributes: the header, the stage's and the material's `#define`s, the contract, `common.glsl`, `textures.glsl`, the material's parameter block and code, `draw.glsl`, then `mesh.vert`, `forward.frag` (and `depth.frag` for masked materials). `#line` markers keep the material's file and line in errors. A variant that doesn't compile is reported to the material library (the editor lists it) and drawn with `engine:error`.
- **Pipelines** per mesh key and variant: back faces culled unless the material is two-sided; blending premultiplied (translucent) or additive.
- **Vertex attributes** by name: `position` (location 0), `normal` (1), `color` (2), `uv` (3, 2 floats), `tangent` (4, 4 floats, w the bitangent's sign).
- **Previews:** offscreen, a material the host asks for (`request_preview`) is drawn on a sphere, a cube or a plane with a key and a fill light into an image of its own, after the frame's passes.

## What it reads from the world

| Component | Use |
| --- | --- |
| `geometry` | `position` (1 to 3 floats) is needed; `normal` (3 floats), `color`, `uv` (2 floats) and `tangent` (4 floats) are used when they are there. Triangles without normals use the triangle's own (derivatives). Patches aren't drawn. Its submeshes (index ranges with a material slot) are drawn one by one, each with its slot's material. |
| `transform` | Where a geometry, a light or the camera is: in its region's frame for a member of a region (`GLT::world::member`), else in the world's. |
| `material` | The material or instance it is drawn with (`asset`), per material slot of its mesh (`slots`, where one names its own; the others use `asset`), and its own values (`overrides`, for every slot). Without one: `engine:standard`. |
| `light` | Point (range), spot (inner and outer half angles along the entity's -z) or directional (along -z). Colour × intensity, falling off with the square of the distance, smoothly to 0 at the range. |
| `camera` | The active one with the lowest order: field of view, near, far, clear colour. |

## Large worlds

Everything is drawn relative to the camera (`GLT::world::view_space`, `core/src/world/space.edh`): each region's frame (an f64 origin and a rotation) is made relative to the camera's position in f64 once per frame, and every model matrix and light is that times the entity's f32 transform. The camera itself sits at the origin, so the GPU never sees large coordinates: a dungeon a million meters away is as precise as one at the origin.

## Where it draws

- **A window** (a game): its own device and swapchain on the main window.
- **Offscreen** (the editor, `attach_context.offscreen`): on the host's device, into an RGBA8 image of the size the host asks for (a new one when it changes), left in `SHADER_READ_ONLY_OPTIMAL` and published after each frame. Older images are freed once the host says it no longer shows them. It offers the views **Lit**, **Light complexity** (a heatmap of the lights per cluster: blue few, red 24 or more), **Base colour** and **Normals**.
- **More views** (`GLT::api::view_requested`, the editor's other players): the render system makes another object of this plugin per view, attached offscreen like the first; each keeps GPU copies of its own session's world, and the render thread draws them one after the other. When a view's target or the main one is closed (a renderer switch), the host drops its textures before the images go.

## Environment variables

| Variable | Effect |
| --- | --- |
| `GLT_VALIDATION=1` | The Vulkan validation layer on its own device (offscreen: the host decides). |
| `GLT_FORWARD_VIEW=<n>` | The view to draw in a window (0 Lit, 1 Light complexity, 2 Base colour, 3 Normals). |

## Not there yet

Shadows, image-based lighting (metals reflect only the lights), MSAA or another anti-aliasing, frustum culling of meshes, exposure from the camera or an average luminance, compiling material variants on a worker thread (the first frame that needs one waits for it), compressed textures (KTX2).

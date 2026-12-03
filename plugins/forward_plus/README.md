# Forward+ renderer (`forward_plus`)

A renderer plugin (`GLT::api::renderer`, priority 20, so the default when no `--renderer` is given): clustered Forward+ with metallic-roughness shading, on Vulkan 1.3.

## A frame

1. **Depth prepass:** the lit meshes (triangles) write depth.
2. **Light culling** (compute, `shaders/cull.comp`): the view is cut into clusters, 64 × 64 pixel tiles times 24 depth slices that grow exponentially from the near to the far plane. One invocation per cluster builds the cluster's box in view space and lists the point and spot lights whose spheres (position, range) touch it, at most 128 per cluster. Directional lights reach everything and aren't listed.
3. **Forward pass** (`shaders/forward.frag`): each fragment finds its cluster (tile and depth slice) and shades with the directional lights and its cluster's lights: GGX distribution, Smith-Schlick visibility, Schlick Fresnel, a small ambient term and the emissive colour, into an RGBA16F target. Depth is tested against the prepass (not written). Points and lines aren't lit: they show their colour and write their depth here.
4. **Tonemapping** (`shaders/tonemap.frag`): exposure, the ACES curve (Narkowicz's fit), sRGB encoding into the window's image or the offscreen image.

The frame is laid out with `std::graphics::graph` (barriers, transient memory); the cluster buffer is a transient graph buffer. Buffers reach the shaders through device addresses (`GL_EXT_buffer_reference`): the frame's data (camera, grid, lights) per frame in flight, written by the CPU, and the cluster buffer. The GLSL is embedded and compiled when the renderer attaches (`std::graphics::shaders`, libshaderc).

## What it reads from the world

| Component | Use |
| --- | --- |
| `geometry` | `position` (1 to 3 floats) is needed; `normal` (3 floats) and `color` are used when they are there. Triangles without normals use the triangle's own (derivatives). Patches aren't drawn. |
| `transform` | Where a geometry, a light or the camera is. |
| `material` | Base colour, metallic, roughness, emissive. Without one: white, roughness 0.6, not metallic. |
| `light` | Point (range), spot (inner and outer half angles along the entity's -z) or directional (along -z). Colour × intensity, falling off with the square of the distance, smoothly to 0 at the range. |
| `camera` | The active one with the lowest order: field of view, near, far, clear colour. |

## Where it draws

- **A window** (a game): its own device and swapchain on the main window.
- **Offscreen** (the editor, `attach_context.offscreen`): on the host's device, into an RGBA8 image of the size the host asks for (a new one when it changes), left in `SHADER_READ_ONLY_OPTIMAL` and published after each frame. Older images are freed once the host says it no longer shows them. It offers the views **Lit**, **Light complexity** (a heatmap of the lights per cluster: blue few, red 24 or more), **Base colour** and **Normals**.

## Environment variables

| Variable | Effect |
| --- | --- |
| `GLT_VALIDATION=1` | The Vulkan validation layer on its own device (offscreen: the host decides). |
| `GLT_FORWARD_VIEW=<n>` | The view to draw in a window (0 Lit, 1 Light complexity, 2 Base colour, 3 Normals). |

## Not there yet

Shadows, textures and normal maps, transparency, MSAA or another anti-aliasing, frustum culling of meshes, exposure from the camera or an average luminance.

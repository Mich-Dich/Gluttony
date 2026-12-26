# Forward+ renderer (`forward_plus`)

A renderer plugin (`GLT::api::renderer`, priority 20, so the default when no `--renderer` is given): clustered Forward+ with metallic-roughness shading of the engine's materials (`core/material/README.md`), on Vulkan 1.3.

## A frame

0. **Instance culling** (compute, `shader/instances.comp` with `culling.glsl`): one invocation per draw record (a part of an indexed triangle mesh as one instance draws it) tests the mesh's bounding sphere (computed at upload), moved by the instance's model matrix, against the frustum's six planes, picks the level of detail by the sphere's size on screen (`std::geometry::select_level`; culled below the mesh's cull size) and writes an indexed indirect command into its group's range, packed by an atomic count per group.
0. **Occlusion culling, two phases** (with `drawIndirectCount`): the culling below runs twice. Phase 0 draws what was seen last frame (a visibility entry per record and per cluster of a cluster record, in the frame slot) and the depth prepass draws it. A depth pyramid is made of that depth (`std::geometry::depth_pyramid`'s layout: level 0 the depth image copied into a buffer, each next level the farthest of the 2 × 2 below, `shader/pyramid.comp`, a pass per level). Phase 1 tests everything in the frustum against the pyramid (the sphere's screen rectangle read at the level where it covers 2 × 2 texels, hidden when its nearest depth is behind the farthest there), keeps what it sees for the next frame and draws what phase 0 didn't, into a second range of commands per group; a second depth prepass draws those. What is wrongly kept from last frame costs time, never a missing object. The statistics count what was occluded.
0. **Cluster hierarchy** (compute, `shader/nodes.comp`, virtual geometry): a part whose mesh has a hierarchy (`GLT::render::cluster_node`, built by mesh_optimizer) starts at its root. One pass per depth below the roots: a node in the frustum whose error on screen is over the record's threshold is gone into; an inner node queues its children for the next pass, a leaf (a group of clusters) adds a work item for the cluster culling. The queues live in a slot buffer whose head holds every depth's dispatch (`vkCmdDispatchIndirect`); counts the CPU can't know are counted on the GPU. Parts without a hierarchy (meshes built before it) get a work item per 64 clusters from the CPU, as before. `std::geometry::traverse_cut` is the CPU twin.
0. **Cluster culling** (compute, `shader/clusters.comp`, virtual geometry): one workgroup per work item (up to 64 clusters of a record), dispatched indirectly with the items the CPU and the hierarchy passes wrote. A cluster is drawn when it is in the cut (`std::geometry::in_cut`: its own error on screen at most the threshold, its replacement's over it), in the frustum and, for rigid instances with uniform scale and one-sided materials, not facing away (its backface cone). Each drawn cluster is one indexed indirect command in the same groups.

   Every group (one per pipeline and pool chunk; one per blended draw, so they keep their back-to-front order) is drawn with one `vkCmdDrawIndexedIndirectCount` (the count from the GPU); without that feature level-of-detail records keep a fixed command each (instance count 0 when culled) and meshes in virtual geometry mode draw their levels. Points, lines and the material previews are drawn directly. Each command's first instance names its draw info (instance, debug value): the vertex shader reads the instance's model matrix and material through it.
1. **Depth prepass:** opaque and masked triangles write depth (masked ones run their material's `surface()` and leave holes under the cutoff).
1. **Shadows** (`frame/shadows`, `shader/forward.frag`): one D32 atlas of 8192 × 4096: its left square holds the sun's four cascades (2048² each), its right square is cut into 512² cells. Each frame the first directional light that casts shadows gets the four cascades over its `shadow_distance`: the camera's view from its near plane cut into slices (between logarithmic and even), each slice's bounding sphere seen from the light, its center snapped to the texel grid in world space (f64, so cascades don't shimmer as the camera moves). A caster smaller than about a texel of a cascade is left out of it, and levels of detail are no finer than its texels show. The farthest cascade is drawn every third frame, a little larger than its slice, so it still covers it in between (`shadows.edh`: `far_kept_frames`, `far_room`; sooner when the light or the camera leaves it). Then the spot and point lights in view, ranked by light and size against distance: up to eight spot lights (the first two 2 × 2 cells, the others one) and two point lights (six faces of one cell). Every shadow view is culled by the instance culling in one dispatch for all of them (`instances.comp`, `depth = 1`, workgroup row y is view y: its frustum without the near plane, levels picked as the camera picks them, cluster records drawn from their level 0, blended draws left out) into its own range of the groups' commands, then drawn into its rectangle of the atlas (only the views' rectangles are cleared, not the whole atlas): both faces, a slope-scaled depth bias, depth clamped for cascades (casters between the sun and the view count), clipped for spot and point lights. The forward pass reads the atlas with a comparison sampler (set 1): the point moved along its normal by a texel (more as it turns from the light), filtered with Castaño's optimized PCF (bilinear comparison taps weighted into a smooth tent: 3 × 3 texels in 4 taps, 5 × 5 in 9, 7 × 7 in 16 as the light's softness grows); a directional light's cascade by the view depth (faded over the last tenth of the last), a point light's face by the major axis. Without indirect counts there are no shadows.
1. **Ambient occlusion** (`shader/ssao.comp`, `ssao_blur.comp`): from the depth prepass at half the resolution, each texel's view position and normal (from the neighbours with the smaller depth step), six directions turned per pixel by interleaved gradient noise, four steps each up to `occlusion_radius` on screen; samples above the tangent plane hide the point, fading with distance. Then a 5 × 5 blur weighted by depth. The forward pass multiplies the ambient light by it (never the lights). Off (a texel of 1) when `ambient_occlusion` is 0.
2. **Light culling** (compute, `shader/cull.comp`): the view is cut into clusters, 64 × 64 pixel tiles times 24 depth slices that grow exponentially from the near to the far plane. One invocation per cluster builds the cluster's box in view space and lists the point and spot lights whose spheres (position, range) touch it, at most 128 per cluster. Directional lights reach everything and aren't listed.
3. **Forward pass** (`shader/forward.frag` with `surface.glsl`): each fragment runs its material's `surface()`, applies the material's normal (the mesh's tangents, or a frame from the uv derivatives), finds its cluster (tile and depth slice) and shades with the directional lights and its cluster's lights (each times its shadow): GGX distribution, Smith-Schlick visibility, Schlick Fresnel, specular from the material, the ambient light (from above and from below, by the normal) times occlusion, and the emissive colour, into an RGBA16F target. The sky (`shader/sky.frag`: the environment's background material or a cube code provides) is drawn where no surface is, before what is blended. Fog (`fog_amount` in `common.glsl`): exponential height fog integrated along the view ray from `fog_start` (Quilez's closed form, the height relative to the camera, so it works far from the origin), brighter towards the first directional light; on surfaces (additive light fades in it) and on the sky (towards the far plane). Depth is tested against the prepass (not written). A surface with neither diffuse nor specular light of its own (black, `specular` 0: the water's, which lights itself) skips the lights and their shadows. Then a second pass (`forward blended`, its own GPU time) loads that colour and depth: the translucent (premultiplied) and additive draws, back to front, test depth without writing it, then the particles and the Wireframe view's edges. Unlit materials, points and lines show base colour plus emissive.
4. **Bloom** (`shader/bloom_down.comp`, `bloom_up.comp`): a chain of up to six mip levels from half the size down, each made from the one above with the 13-tap filter of Call of Duty: Advanced Warfare (the first with a Karis average, so single bright pixels don't flicker), then from the smallest up each mixed with the coarser one by `bloom_radius`.
5. **Exposure** (`shader/histogram.comp`, `adapt.comp`, `post.glsl`): a 256-bin histogram of the HDR image's log2 luminance (every second pixel), then one workgroup averages it (the darkest 10 % and the brightest 2 % left out), keeps it within the camera's `min_ev` / `max_ev`, and finds the exposure that brings it to a key brightness: middle grey in bright scenes, less in dark ones (after Krawczyk et al.), so a dark room stays dark. It adapts towards it over `adapt_brighter` / `adapt_darker` seconds. The state stays on the GPU from frame to frame (`render_state.exposure`), nothing waits for it; the offscreen statistics read it for the Scene's line (*exposure +1.3 EV*).
6. **Tonemapping** (`shader/tonemap.frag`): bloom mixed in by `bloom`, the metered (or manual) exposure, AgX (with a mild punchy look), ACES or Khronos PBR Neutral, a vignette, sRGB encoding into the window's image or the offscreen image.
7. **Debug lines** (`shader/debug.vert`, `debug.frag`): the session's `GLT::render::debug_draw` lines over the finished image, one pixel wide and alpha blended: those of batches marked `on_top` over everything, the others tested against the frame's depth (not written). Their points are moved relative to the eye like everything else.

**A sky material** (`domain = sky`): the sky pass runs its code for every pixel (`shader/sky.frag`, a pipeline per variant). It is also drawn into a cube of 64 texels a side each frame, which `shader/sky_light.comp` turns into the light on surfaces: a cube blurred by roughness (its mips) and one of the light a dull surface facing each way gets. They replace the environment's ambient colours, colour the fog (`fog_sky`) and light the water's own colour.

**Render features** (core: `render/feature.edh`): their compute passes run first in the frame (`GLT::render::feature_host`), each in the GPU lane as "feature: ...". Passes that ask for the scene's depth run right after the depth passes (`record_after_depth`, in the pass *render features*). What a feature lays over the picture (clouds) comes over every surface and the sky by its distance, before the fog (`air_before` in `shader/common.glsl`), and its shade on the first directional light dims that light wherever it is added, the traced sun too (`sun_through_shade`). The scene views they ask for (`scene_view`: how far everything opaque is along a direction) are drawn as further shadow views, culled with them, each into a depth image of its own; `shader/scene_view.comp` turns it into meters.

**Water** (`GLT::render::water_volumes`, which a water plugin fills): the body of water nearest the camera reaches the shaders in the frame data (its level and square relative to the camera, its absorption and colour, whether the camera is under its surface: its waves' height at the camera, on the CPU). What is in the water is decided by the surface that is drawn, not worked out a second time: a blended material that writes depth (a water's surface is one) is drawn into a depth image of its own before anything is shaded (the pass **water surface depth**, one texel when there is no water), and a fragment of the forward pass that lies behind that depth is under the water, wave for wave, also where the sea runs up a beach or draws back from it (so a water's surface has to be a blended material with `depth_write`: without it nothing is known to be under it from above). From that depth the fragment has how far the view runs through the water to it (`through_water` colours it by that) and, as how far that way goes down, how deep it is: the sun's and the sky's light are absorbed over that depth (per channel, red first), and the sun's is focused into caustics. **The sun's shadow under water** lies where the water bends the light to: in the water the sun's light goes down steeper than it came (Snell's law at the level, 1.333), so a fragment under water asks the shadow maps about the place where its light went into the water, not about itself. A boat's shadow on the sea floor is then under the boat's own pattern in the caustics and not off to one side (at 5 m and a sun 40 degrees up the two were 3 m apart). What stands in the water still casts its shadow: a second and third lookup along the straight line to the sun tell whether something is in the way before that line leaves the water (three lookups for a fragment under water, one for all others). **The caustics** are the water's own (`water_caustics` in `forward.frag`): the frame has the small waves that focus the light (`water_ripples`, 64 of them from 24 m down to 8 cm as the water plugin's sea has them for its wind) and the stirred water's texture (what a hull leaves); a fragment takes the surface's curvature over it from those (where the sun's light came through, bent by the water), and how bright it is from how much that curvature squeezes or spreads the light on its way down (one over the determinant, red bent a little less than blue). What is finer than the depth lets stay together, or than a pixel, is left out wave by wave, so the net is fine under shallow water, wide and soft further down, with no steps, and it changes with the wind. From under the water the same depth says how far the view runs through it before it comes out (`water_in_front`); only how deep a fragment lies is worked out from the frame's waves (`water_depth`), and there is no air fog. **What isn't drawn:** a surface behind so much water that less than a thousandth of its light gets through (`hidden_by_water`) has the water's colour and nothing of it is worked out, neither its material nor its light. The sky pass shows deep water where the view goes down into the square and meets nothing, and under water the sky through the water up to the drawn surface.

The frame is laid out with `std::graphics::graph` (barriers, transient memory); the cluster buffer is a transient graph buffer.

**Geometry pools:** meshes of one vertex input (mesh key and streams) share vertex and index buffers in chunks of at least 262,144 vertices and 1,048,576 indices (a larger mesh gets a chunk of its size), suballocated first fit; a mesh's indices are level 0's, then its levels', then its clusters'. Ranges of a dropped mesh go back to their chunk once the frames in flight can no longer read them. Its clusters (`GLT::render::cluster`, 80 bytes) are in a storage buffer of their own. Buffers reach the shaders through device addresses (`GL_EXT_buffer_reference`): the frame's data (camera, grid, lights, time) and every draw's parameter block per frame in flight, written by the CPU, and the cluster buffer. Textures are in one bindless set (`textures.glsl`): uploaded with all their mips the first time a draw uses them (sRGB images for colour textures), freed after 240 frames without one; six samplers (repeat, clamp, mirror × linear, nearest; 8× anisotropy).

## Materials

- **Variants:** a material is compiled the first time a draw needs it, per `shader_key()` (code, switches, blend, shading, two-sided) and per set of mesh attributes: the header, the stage's and the material's `#define`s, the contract, `common.glsl`, `textures.glsl`, the material's parameter block and code, `draw.glsl`, then `mesh.vert`, `forward.frag` (and `depth.frag` for masked materials). `#line` markers keep the material's file and line in errors. A variant that doesn't compile is reported to the material library (the editor lists it) and drawn with `engine:error`.
- **Pipelines** per mesh key and variant: back faces culled unless the material is two-sided; blending premultiplied (translucent) or additive.
- **Vertex attributes** by name: `position` (location 0), `normal` (1), `color` (2), `uv` (3, 2 floats), `tangent` (4, 4 floats, w the bitangent's sign), `joints` (5, four u16) with `weights` (6, 4 floats): a skinned mesh (`HAS_SKIN`).
- **Skinned meshes:** an entity whose geometry has `joints` and `weights` and whose `GLT::animation::skeleton_pose` has a skin with a matrix for every joint its vertices name is posed in `mesh.vert`: the weighted sum of its joints' matrices moves the position (before the model), its cofactors the normal, its linear part the tangent. The skins of a frame go into one buffer of the frame slot (three `vec4` rows a matrix); the instance (96 bytes) points at its skin and has `DRAW_SKINNED` set. The prepass, the shadow views and the forward pass use the same vertex shader, so they agree. The culling's sphere of a skinned draw is made on the CPU from the mesh's box moved by every joint (a skinned vertex is a weighted mean of its joints' copies, so it lies inside), and it draws level 0 only (levels and clusters were built for the rest pose). Without a skin, or with one that is too short, the mesh is drawn as stored (its rest).
- **Previews:** offscreen, a material the host asks for (`request_preview`) is drawn on a sphere, a cube or a plane with a key and a fill light into an image of its own, after the frame's passes.

## What it reads from the world

| Component | Use |
| --- | --- |
| `geometry` | `position` (1 to 3 floats) is needed; `normal` (3 floats), `color`, `uv` (2 floats) and `tangent` (4 floats) are used when they are there. Triangles without normals use the triangle's own (derivatives). Patches aren't drawn. Its submeshes (index ranges with a material slot) are drawn one by one, each with its slot's material. Its detail (`GLT::render::mesh_detail`): levels of detail, picked per part by size; clusters, drawn as a cut when its mode is virtual geometry (translucent parts draw their levels). |
| `transform` | Where a geometry, a light or the camera is: in its region's frame for a member of a region (`GLT::world::member`), else in the world's. |
| `material` | The material or instance it is drawn with (`asset`), per material slot of its mesh (`slots`, where one names its own; the others use `asset`), and its own values (`overrides`, for every slot). Without one: `engine:standard`. |
| `light` | Point (range), spot (inner and outer half angles along the entity's -z) or directional (along -z). Colour × intensity, falling off with the square of the distance, smoothly to 0 at the range. |
| `camera` | The active one with the lowest order: field of view, near, far, clear colour. |
| `post_process` | On the camera's entity: automatic or manual exposure (compensation, limits, adaptation times), bloom and its radius, the tonemapper and a vignette. Without one: automatic exposure, a little bloom, AgX. |
| `environment` | The first found: the sky (the camera's clear colour; `material`: its `background` material drawn into a cube `background_resolution` texels a side, by a compute pass in the frame it changes (its variant compiled the first time, its parameter block and textures as a surface's), black when it isn't a background material or doesn't compile (reported to the library); or `provided`: the world's `sky_cubemap`, black without one; each with the disc, limb and glow of the first directional light), the ambient light from above and below, and the fog's settings. Without one: the clear colour (the provided sky when there is one) and a dim grey ambient light. |
| `sky_cubemap` (resource) | A cube of rgb9e5 texels code sets (a sky painted on the CPU); uploaded again whenever its `version` changes, black again when it goes. |
| `debug_draw` (resource) | Layers of lines anyone draws (`GLT::render::set_debug_layer`; the editor's selection outlines): each batch in the frame of an entity's region, depth-tested or on top. |
| `light` (shadows) | `casts_shadows`, a directional light's `shadow_distance` and every light's `shadow_softness`. |

## Large worlds

Everything is drawn relative to the camera (`GLT::world::view_space`, `core/src/world/space.edh`): each region's frame (an f64 origin and a rotation) is made relative to the camera's position in f64 once per frame, and every model matrix and light is that times the entity's f32 transform. The camera itself sits at the origin, so the GPU never sees large coordinates: a dungeon a million meters away is as precise as one at the origin.

## Where it draws

- **A window** (a game): its own device and swapchain on the main window.
- **Offscreen** (the editor, `attach_context.offscreen`): on the host's device, into an RGBA8 image of the size the host asks for (a new one when it changes), left in `SHADER_READ_ONLY_OPTIMAL` and published after each frame. Older images are freed once the host says it no longer shows them. It offers the views **Lit**, **Light complexity** (a heatmap of the lights per cluster: blue few, red 24 or more), **Base colour**, **Normals**, **Wireframe** (the lit image with the triangles' edges over it), **UV checker** (eight squares per unit of the texture coordinates, a line at every unit, magenta for meshes without them), **Triangles** (every triangle in a colour of its own: dense meshes read as noise), **Detail level** (the level of detail, or the cluster's level, each draw is at, in `std::geometry::level_color`) **Clusters** (every cluster in a colour of its own; an object without clusters in one colour) and **Ambient occlusion** (what the ambient light is multiplied by). The host's `detail_controls` (`offscreen_target::set_detail`) force one level for every mesh, scale the errors clusters may show and draw every mesh in one mode.
- **The wireframe:** opaque and masked draws get a third pipeline with `VK_POLYGON_MODE_LINE`, depth tested `LESS_OR_EQUAL` against the prepass and pulled towards the camera by a depth bias, drawn after the forward pass in the Wireframe view. Without `fillModeNonSolid` (`gpu_info.wireframe`) the view shows the lit image only. **Triangles** numbers triangles with `gl_PrimitiveID` when the GPU has geometry shaders (every variant is compiled with `HAS_PRIMITIVE_ID`); without them the colour comes from the triangle's plane, so coplanar neighbours share one.
- **More views** (`GLT::api::view_requested`, the editor's other players): the render system makes another object of this plugin per view, attached offscreen like the first; each keeps GPU copies of its own session's world, and the render thread draws them one after the other. When a view's target or the main one is closed (a renderer switch), the host drops its textures before the images go.

## Statistics

**Resolution** (Game settings, Renderer, **Resolution**): the frame can be drawn smaller than the image it ends in. `resolution` is the share of the image's width and height the depth, the HDR target, the clusters, the ambient occlusion, bloom, metering and the path tracer's lighting are made at (the projection keeps the image's aspect); the tonemap pass scales the HDR target up into the image with its linear sampler. The debug lines are tested against a depth of the image's size then: `depth_upscale.frag` writes the frame's depth into it (the nearest texel, compare always) in a pass of its own. With `gpu_budget` (ms, 0: off) the resolution follows the GPU time of a recent frame (all of the graph's passes): over the budget it drops at once by as much as the budget's share asks for (the pixels go with the square of the side, at least to 70 %), under 70 % of it it climbs by 1/16; never under `lowest_resolution` or over `resolution`, in steps of 1/16 (so the graph's textures are made again only then), and after a change it waits eight frames for timings of the new size. So the same project draws every pixel on a fast GPU and fewer on a slow one.

Offscreen, each frame publishes on the target (`GLT::api::offscreen_target::publish_statistics`) what the culling counted in the newest finished frame (the counters of a frame slot are read when the slot is used again: records, commands drawn, triangles, clusters, hierarchy nodes tested, draws at a lower level), the GPU time of the graph's passes (`forward` and `forward blended` apart, so a trace shows what the water costs) and of its geometry (culling, depth prepass and forward pass): the editor's Scene and Mesh view show them, and the Mesh editor's rendering analysis samples them.

The CPU side is traced in zones the Profiler shows: `forward+ materials` (resolving the entities' materials, cached per entity), `forward+ meshes` (uploads), `forward+ frame data`, `forward+ prepare` with `forward+ draws` (a draw per part; a material drawn on the same kind of mesh again in a frame reuses its pipelines and parameter block) and `forward+ instances`, and `forward+ record` (the graph's passes).

## When the GPU is lost

A driver that waits too long for the GPU gives it up, and everything drawn is gone. The renderer then says in the log which of its passes the GPU was in (`forward+: the GPU was lost in the pass ...`): every pass leaves a mark when it begins and when it ends. It takes a driver with `VK_AMD_buffer_marker` (Mesa's for AMD and for Intel have it, NVIDIA's too); without it the log says that it can't tell in which pass. The marks: `unfinished_passes` of `std::graphics::graph::vulkan`.

## Environment variables

| Variable | Effect |
| --- | --- |
| `GLT_VALIDATION=1` | The Vulkan validation layer on its own device (offscreen: the host decides). |
| `GLT_FORWARD_VIEW=<n>` | The view to draw in a window (0 Lit, 1 Light complexity, 2 Base colour, 3 Normals, 4 Wireframe, 5 UV checker, 6 Triangles, 7 Detail level, 8 Clusters). |
| `GLT_FORWARD_SUN=x,y,z` | Adds a test sun going that way (it casts shadows). |
| `GLT_FORWARD_LAMP=1` | Adds a test spot light at the camera (a flashlight, with a shadow). |
| `GLT_FORWARD_SKY=1` | A world without an environment gets the default one (`engine:sky`). |
| `GLT_FORWARD_SHADOWS=0` | No shadows. |
| `GLT_FORWARD_FOG=<density>` | The environment's fog this thick (with `GLT_FORWARD_SKY=1` when the world has no environment). |

## Ray traced lighting (optional)

On a GPU with ray tracing the path tracer can light Forward+'s pixels (Game settings, **Ray tracing**, all off by default;
nothing of it is made while they are off):

- **Traced shadows:** the sun's light reaching each pixel's surface comes from rays (two to four points of the sun's
  disc, the same every frame, turned per pixel: the outer two first, the inner two only where those two disagree, which
  is at a shadow's edge) instead of the shadow maps: exact and soft, no acne, no cascade edges, dimmed and
  tinted by the water and glass it goes through, and under water focused by the waves (**Traced caustics**: the path
  tracer's caustics map, 32 m square around the camera; beyond it, or with Traced caustics off, Forward+'s own caustics
  as without traced shadows). Under the water's level the ray follows the light: up through the water as steep as the
  water bent it, then on towards the sun (two rays), so the shadow of what floats lies where the caustics have it.
  Other lights keep their shadow maps, and so does a pixel whose traced surface isn't the
  fragment's (glass and water in front: they are drawn over it).
- **Traced reflections:** a smooth surface (roughness under 0.4) reflects what its mirror reflection meets (the sky
  without the sun's disc, or that surface lit by its lights, its own light and the light around it), weighed by Schlick's
  Fresnel and fading out towards roughness 0.4. For glass and water (transmission in a material's path-traced branch)
  the reflection is traced too and, where it meets a surface (not the sky or other water), reaches the material through
  the contract's `traced_reflection`: the water plugin's water shows the boat and the coast over its own sky colours.
  A water pixel takes what was traced for the water around it only where that water is the pixel's own: the two within
  a hundredth of their distance (and 3 cm) of each other, measured across the surface. Not along the view: a low view
  goes many meters further for a wave a few centimeters lower, so measured along it the reflection would come and go
  with the angle whenever the two renderers' waves differ a little. They must not differ much either: the path tracer
  moves a material's vertices with the same `vertex()` and the same inputs, the mesh's colours included.

How: the plugin imports the path tracer's modules (`path_tracer::tracer`, forward_plus/build.ed) and keeps one
`path_tracer::tracer` attached to its device with `attach_hosted` while a setting asks for it. `extract` hands it the
world (another world takes over the meshes of the one before that are of the same geometry, in both renderers:
core's `GLT::render::mesh_keeper`; within a world every geometry is on the GPU once, `GLT::render::shared_meshes`; a play session is a copy of the edited world and has nearly all of them); each frame `record_lighting` records the path tracer's
structures and one ray generation over Forward+'s pixels (through their middles, as rasterized) into the frame's
command buffer, before Forward+'s passes, into a buffer of the slot: per pixel a texel of the sun's light, the
reflection and the surface's distance, then one per pixel for the glass and water in front. `forward.frag` takes a
texel only where its distance is the fragment's (give or take the material's `thickness`: a billboard is flat, the tree
the rays met there isn't).

What it costs is the GPU's time, and most of it is the materials the rays meet, not the rays: a shadow ray through
water runs the water's material once for every water surface it crosses, a caustics photon once each. So the path
tracer asks a material on a shadow ray only for what it lets through (the contract's `SHADOW_RAY`), and the caustics
map has as many photons as `traced_resolution` asks for (a quarter of them at 0.5). A recorded trace shows the time
on the GPU's lane: **traced: scene structures** (building them) and **traced: rays**.

`test/skinned_test.ed` (`edaxc test`) draws a column of two blocks on two joints standing, then bent 90° at the seam:
the arm is drawn where the skin puts it and the top is gone; a skin too short is left out; with traced shadows the
floor under the bent arm is dark (the path tracer skinned its copy) and not right of the standing column.

**A machine that can't trace** has the four settings switched off by itself: the renderer asks the device when it
is attached (`path_tracer::live_tracing_problem`: no ray tracing at all, a GPU built into a processor, for which a frame's rays
are too much (`GLT_TRACE_ON_INTEGRATED=1` in the environment tries anyway), or a driver that only emulates it, see the
path tracer's README), leaves the traced lighting off whatever the settings say, says why once in the log
(`forward+: ray traced lighting is off on this machine: ...`) and marks the settings unavailable
(`std::settings`' `set_unavailable`), so the editor's settings page shows them switched off with the reason. The
values in the project's `settings.cfg` stay as they are: a project whose settings were made on a machine with ray
tracing runs on one without, and still traces on the first. Rays that take over 250 ms a frame two frames in a row
(emulated ray tracing no list knows) are switched off the same way, before the driver loses the device over them.

`test/traced_test.ed` (`edaxc test`) checks it offscreen on lavapipe: without shadow maps a ball's shadow only with
traced shadows, a metal floor mirroring the red ball only with traced reflections, a pool showing its traced
reflection through `traced_reflection`, the plain image again once it is off, and a slab floating on a pond 4 m deep
under a sun 45 degrees up whose shadow on the sand lies 2.5 m from under it (where the bent light is kept off), not
4 m (the straight line), with the shadow maps and with the traced shadows. Lavapipe emulates ray tracing, so
the test needs `GLT_EMULATED_RAY_TRACING=1` in its environment (without it the traced lighting stays off there too
and the test's traced checks fail).

`test/forward_background_test.ed` checks the environment's background material the same way: `engine:sky` blue above
the horizon and darker below, a test background red towards +x and green towards -x, drawn again dimmer when an
instance changes its colour, and a surface material named as the background reported with the sky black
(`GLT_FORWARD_BACKGROUND_PNG=<prefix>` saves the images); then a render feature's textures in a material, and a sky
material: it moves, lights a ball from the right sides (the path tracer's test has the same numbers) and colours the fog.

## Not there yet

The rest of `docs/roadmap/renderer.md`: volumetric light (lamps and the sun scattering in the fog), anti-aliasing (TAA), image-based lighting (metals reflect only the lights and the ambient), refraction. Also: clusters of virtual geometry drawn as a cut in shadow views (they draw their level 0), soft shadows that widen with the distance to the caster, a projected-error debug view, compiling material variants on a worker thread (the first frame that needs one waits for it), compressed textures (KTX2).

## Game settings

The renderer shows a **Renderer** section in the editor's Game settings window (`forward_plus::render_settings`,
through `GLT::settings`; kept in the project's `content/config/settings.cfg`): the draw distance (a camera's far plane
is cut to it), the detail (scales the error the levels of detail may show), shadows on or off, and for every camera:
ambient occlusion on or off, its strength and radius (times the camera's) and its quality (4 × 3, 6 × 4 or 8 × 6
samples), bloom on or off, its strength and spread (times the camera's) and how many levels its chain has (fewer
are cheaper), and the ray traced lighting: traced shadows, traced reflections and the caustics (see above).


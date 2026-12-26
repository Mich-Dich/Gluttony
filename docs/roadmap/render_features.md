# Render features roadmap

> **For:** plugins that add to the picture without a renderer knowing them. First user: the realistic sky (`docs/roadmap/realistic_sky.md`). Later users: the wind's debug view, the water's underwater look, fog volumes, smoke.
>
> **Place:** core (`core/src/render/feature`, `core/material/`), then `forward_plus` and `path_tracer`.
>
> **State (2026-12-24):** RF0 to RF3 and RF5 are done, RF6 and RF7 in another shape than planned (F2: a feature marches its own medium). RF4 is done for what needed it, in a smaller shape (wet surfaces, 2026-12-25). "As built" under each milestone says what differs from the plan. Decided the same day: the sky's render code does not go into the renderers as the water's did; the engine gets a clean interface first, even though that is more work now.

## Goal

A plugin adds a sky, clouds, wet surfaces or a fog volume, and

- no renderer names the plugin, and the plugin names no renderer;
- the same plugin code shows the same thing in Forward+ and in the path tracer;
- with no feature active, a renderer makes nothing and pays nothing;
- a feature plugin can be hot reloaded, although renderers cannot.

## State of the engine today

| Special case in the renderers | Where |
|---|---|
| The water: `water_volumes` in the frame data, the underwater medium, caustics, deep water in the sky pass | `forward_plus` (`common.glsl`, `forward.frag`, `sky.frag`), `path_tracer` (`tracer.ed`, `trace.rgen`) |
| The environment's fog | a closed form in Forward+, a medium in the path tracer, written twice |
| The background | a material domain (`background`), drawn into a cube only when it changes |
| Ray traced lighting | Forward+ imports the path tracer's module directly |

The one clean precedent is the material: its code fills a contract (`surface()`), and each renderer calls that contract in its own way. Materials work in both renderers because they never say when or how they are drawn.

## Shape of the interface

**Not "a plugin adds passes to the renderer's frame".** A path tracer has no "after the depth prepass" to hook into. Free passes would tie every feature to Forward+'s order of passes and leave the path tracer out.

**A feature is to the frame what a material is to a surface.** It contributes in three ways, and each renderer hosts them in its own way:

1. **Resources and compute passes.** GPU work that does not care how the image is made: tables, maps, noise, simulations on a grid. Written against a neutral builder; a result can be published under a name (`sky:cover`) and read by any material as a texture.
2. **Contract points.** Materials of new domains, whose code the renderers call at fixed places (below). They are ordinary materials: parameters, instances, hot reload, compile errors in the editor, variants per renderer.
3. **Scene views.** The scene's depth seen from a camera the feature names. Forward+ draws it with its shadow views, the path tracer with rays.

Things to draw need no fourth way: they are entities with a mesh and a material, as today. A material's `vertex()` can read a published texture, so even a hundred thousand rain streaks are one mesh and one material.

### Contract points

| Domain | The material defines | Forward+ calls it | The path tracer calls it |
|---|---|---|---|
| `sky` | the light arriving from a direction, every frame | the sky pass, the sky light it captures for surfaces | a ray that meets nothing |
| `medium` | what the air holds at a point: how much light it takes, scatters and gives off, and which way it scatters | a volume pass that marches it, and a map of how much sun gets through | free flight sampling along every ray, shadow rays through it |
| `layer` | a change to a surface after its material's `surface()` | the forward pass | the hit shaders |
| `light_filter` | what else stands between a light and a point | where a light is added | where a light is sampled |

```glsl
void sky(sky_input i, inout sky_output o);
void medium(medium_input i, inout medium_output o);
void layer(surface_input i, inout surface_output o);
void light_filter(light_input i, inout light_output o);
```

A medium also says where it is (a box, or a slab between two heights) and the most it can hold, so a renderer can skip empty space. Unreal's volumetric clouds are built the same way: a volume material that the renderer marches.

### Life of a feature

```
interface feature : std::sendable {
    void extract(mut GLT::render::feature_extract& ctx) mut;
    void prepare(mut GLT::render::frame_builder& frame) mut;
}
```

- A plugin registers a **source** in the services. The render system asks every source for one feature object per renderer object (the window's, and each editor view's), as each has GPU copies of its own.
- `extract` runs on the main thread while the render thread is idle: the feature copies what it needs out of the world and names its materials. Everything that reads engine state happens here.
- `prepare` runs on the render thread: the feature declares this frame's resources, compute passes and views, and which materials fill which contract points. It touches only its own state and the builder.
- The feature travels with its renderer object between the two threads, so one thread has it at a time.
- When the plugin is deactivated or reloaded, the render system drops its features between two frames and their GPU resources are retired. That is what lets a feature plugin hot reload.

## Decisions to confirm

| | Decision | Recommended |
|---|---|---|
| F1 | Contract points as material domains, or as GLSL text a feature hands over | Material domains: the library, hot reload and error reports already exist |
| F2 | The volume integrator lives in the renderers and is general, or each medium brings its own march | **Decided 2026-12-24 with the clouds: each medium brings its own march**, for speed. Recommended before was one march in the renderers. A march that knows it draws clouds skips empty sky by their map, takes long steps far away and short ones inside, spends its light steps where they show, and fits its history to them; a general one would do none of that. What a renderer offers instead is small and knows no medium: the scene's depth, a picture laid over the scene by its distance, a shade on the sun |
| F3 | The engine's fog and the water's underwater look move onto features | Yes, after the sky works (RF9). It is the proof that the interface is general, and it removes the special cases |
| F4 | A changed set of layers compiles every material again | Accepted. The set changes when a plugin starts or stops, not while a game runs |

## Milestones

| Milestone | Size | State |
|---|---|---|
| RF0 Spike and contract text | S | done 2026-12-23 |
| RF1 Feature objects and their life | M | done 2026-12-23 |
| RF2 Frame builder: resources and compute passes | L | done 2026-12-23 |
| RF3 Sky domain and sky light | M | done 2026-12-23 |
| RF4 Layers | M | done 2026-12-25 for wetness only: `wet_surfaces`, `make_wet` |
| RF5 Scene views | M | done 2026-12-23 |
| RF6 Media | XL | done 2026-12-24 in another shape: `after_depth`, `lay_over`, `shade_sun` |
| RF7 History for media | M | done 2026-12-24, in the feature that needs it |
| RF8 Light filters | S | planned |
| RF9 The engine's own special cases | L | planned |

### RF0 Spike and contract text

- A throwaway test: a core interface, implemented by one plugin, called by another plugin's object on the render thread. It checks the rules between binaries (effects across binaries, `std::sendable`, what a plugin hands out keeping its library loaded, dropping the objects before a reload).
- The contract's text for the four domains, written and reviewed before any renderer work.
- **Done when:** the test loads and runs; every language conflict found is reported, not worked around.
- **As built:** only `sky`'s contract text is written; `medium`, `layer` and `light_filter` get theirs with RF6, RF4 and RF8. No throwaway test. The object that crosses is a `std::unique_ptr<feature>` inside each renderer's own host, which the compiler proves sendable; interface objects across binaries work as the renderers and the mesh processor already do.

### RF1 Feature objects and their life

- `GLT::render::feature`, `feature_source`, the registry in the services.
- The render system makes, extracts, prepares and drops features for the active renderer and for every view; a part per feature in the Main and Render timing lanes.
- **Done when:** a feature that does nothing is made once per view, survives a renderer switch, and its plugin hot reloads while the editor runs; with no source registered nothing is called.
- **As built:** the renderers own their features (`GLT::render::feature_host`), the render system knows nothing of them. A source that is taken away takes its features with it before the next frame; `plugin_use` keeps the library loaded until then. Tested in `feature_test`. **Not tried:** a hot reload with the editor open.

### RF2 Frame builder: resources and compute passes

- `GLT::render::frame_builder` in core, implemented by both renderers on `std::graphics::graph`:
  - textures (2D, 3D, cube; kept from frame to frame with last frame's copy readable, or for one frame only) and buffers;
  - compute passes from GLSL compiled with a neutral header (the camera and its tile, the time, the sun, last frame's camera), each a named GPU zone;
  - publishing a texture under `<feature>:<name>` into the renderers' texture tables, which get 3D textures on the way.
- **Done when:** a test feature fills a 2D and a 3D texture by compute, a material shows them, and Forward+ and the path tracer give the same pixels on lavapipe.
- **As built:** the builder is one class in core and one host carries it out on Vulkan for every renderer, so a renderer only calls `extract`, `record` and `published`. Textures are kept while they are asked for each frame; there are no buffers and no "last frame's copy" yet (RS2 or RF7 will need the copy).

### RF3 Sky domain and sky light

- `domain = sky`: evaluated every frame, where `background` stays drawn once into a cube. The environment's Background picker lists both.
- Sky light, general in the renderers: nine SH numbers and a small filtered cube captured from whatever the sky is, spread over frames. They replace the two ambient colours when a sky material is set and give metals and water a sky to reflect. Contract: `vec3 sky_light(vec3 direction)`.
- **Done when:** a test sky that changes with the time looks the same in both renderers and lights a grey sphere from the right side; `engine:sky` and `space_sky:starfield` look as before.
- **As built:** `bool sky_light(vec3 direction, float roughness, out vec3 light)`; two filtered cubes (32 texels with 5 mips, 8 texels), no SH numbers, all of it every frame. Also here: the fog takes the sky's colour (`fog_sky`), and `forced_environment`. The ball's light agrees between the renderers within a few steps of 255.

### RF4 Layers

- `domain = layer`: called after `surface()` in the forward pass and in the hit shaders, in a set order. A material setting leaves a material out.
- Variants are keyed on the set of layers. Stubs in core's `check_source` and both renderers from the first day.
- `surface_output` gains what layers need to judge a surface (`porosity`).
- **Done when:** a test layer that whitens faces looking up works in both renderers; every engine material compiles with and without it; a material that opts out is unchanged.
- **As built (2026-12-25), smaller:** a general layer would compile every material once more for each set of layers. The one layer there is a use for is water on surfaces, so that is what the interface says: `frame_builder::wet_surfaces` (how wet, how full the puddles, which two published textures keep the rain off) and `make_wet` in the material contract, which both renderers call after `surface()` on what is opaque. A world without it pays one comparison a pixel. Blended and unlit materials are left out. Snow (RS10) can go the same way or be the reason for real layers.
- `shade_sun` also says how much of its pattern shows in the haze (`beams`, 2026-12-25).

### RF5 Scene views

- A feature asks for the scene's depth from a camera (orthographic or perspective, a size, which draws count, how often).
- Forward+: one more view of the shadow views' culling and drawing, snapped in world space. Path tracer: rays through the same camera.
- **Done when:** the depth of a test scene from above agrees between the two renderers within a set tolerance, also a million meters from the origin.
- **As built:** `frame_builder::view(scene_view)`: a square seen straight ahead, distances in meters as an r32 texture; a frame can skip drawing it. Every opaque and masked surface counts; no choice of draws, no perspective and no glass yet. A feature's own compute pass reads the view of the frame before. Both renderers draw it from the host's list (`feature_host::views`). Checked through the sky's cover in both; the million meters are not tried.

### RF6 Media

- `domain = medium` and its bounds.
- Forward+: a volume pass after the opaque depth. It marches every medium in view (long steps in empty space, short ones inside), steps towards the sun for the light, uses the medium's phase function and a stand-in for light scattered many times, and lays the result over the image with depth in mind. A map of the sun's light through all media, seen along the sun, for the forward pass and the water.
- Path tracer: free flight sampling against the medium's most (delta tracking), shadow rays that take the media's share (ratio tracking). Its existing fog and water media stay as they are until RF9.
- **Done when:** a box of thin fog and a slab of noisy cloud agree in brightness between the two renderers within a set share on three views; a camera inside a medium sees no slices; a medium throws a shadow on the ground.

- **As built (2026-12-24):** no `medium` domain and no march in the renderers (F2). `frame_builder` has `lays_over()`, `lay_over(light, distance)`, `shade_sun(texture, where it lies)`, and a pass can ask for `after_depth`, with `scene_distance(uv)` in its GLSL. Forward+ records those passes after its depth passes, lays the picture over every surface and the sky by its distance (a surface inside the medium gets a part of it), and dims the first directional light with the shade. The path tracer takes the shade only: it lays nothing over its picture, and a sky material is asked for all there is to see (`sky_input.laid_over` false). Checked: a feature of core's tests, the clouds in both renderers by numbers, a camera inside a cloud. A true medium in the path tracer (delta tracking) as a reference is still open; so is a second feature that lays something over the picture (one a frame today).

### RF7 History for media

- The volume pass at a quarter of the pixels a frame, the rest from earlier frames moved with the camera (last frame's camera, a history texture; the first piece of renderer R6). History dropped where it does not fit.
- Edges against geometry scaled up with depth in mind; rays skipped where the depth pyramid shows the medium is hidden.
- **Done when:** the pass costs a quarter or less of RF6's on the tower with no ghosts on a fast camera turn.

- **As built (2026-12-24):** the clouds' own passes do it (`plugin/realistic_sky/shader/cloud_settle.comp`): a quarter of the texels of a picture of half the size a frame, the rest moved with last frame's camera and the wind and held to what this frame sees around it. Rays end at the furthest surface of their neighbourhood, so silhouettes need no second look. Two degrees of turn a frame leave no ghosts. A feature keeps last frame's textures by asking for two in turn; the builder needed nothing new.

### RF8 Light filters

- `domain = light_filter`, called for directional lights first.
- **Done when:** a test filter that stripes the sun's light shows the same stripes in both renderers.

### RF9 The engine's own special cases

- The environment's fog as a built-in medium (`engine:fog`), one text for both renderers.
- The water's underwater look as a feature of the water plugin: a medium, a light filter for the absorbed sun and the caustics. `water_volumes` leaves the renderers' frame data.
- Volumetric light near the camera (renderer R5) reads the same media.
- **Done when:** the renderers no longer name the water or the fog, and the water's and the renderers' tests pass with the same numbers as before.

## Order

RF0, RF1, RF2 come first and in that order. After them RF3, RF4 and RF5 do not depend on each other. RF6 is the largest and comes when the builder has settled; RF7 follows it. The sky roadmap says which of its milestones waits for which of these.

## Rules for every milestone

- Each contract point has a test feature in core's tests and a lavapipe test in both renderers that compares them.
- Nothing is made and nothing is compiled in for a domain no feature uses.
- No screen derivatives in contract code: the path tracer runs it in ray shaders.
- A feature's GPU time shows under its own name in the GPU lane and counts in the GPU budget.
- Tests, the READMEs (core's material README, both renderers') and `CHANGES.md` belong to the milestone.

## Risks

- **The rules between binaries.** A plugin's object calling another plugin's builder on the render thread is new ground for Edax's checks. RF0 exists to find that out first.
- **Two hosts for every contract point.** The work in the renderers is the larger part, and it is general work now: the volume pass must be good for media nobody has written yet.
- **Compile time.** Layers and media are compiled into the renderers' shaders; a new set means new variants and a new ray tracing pipeline.
- **A general march is slower than a special one.** Clouds tuned by hand inside a renderer would be cheaper. The medium's bounds, its "most" and the history of RF7 are there to close that gap; the sky roadmap's budget table is the measure.
- **Moving the water (RF9)** touches the most tested part of the engine. It comes last and keeps the old numbers as its test.

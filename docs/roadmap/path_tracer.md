# Path tracer roadmap

> **What:** a second renderer plugin, `path_tracer`: every pixel path traced on ray tracing hardware (Vulkan `VK_KHR_ray_tracing_pipeline`), in real time. It tests the renderer contract (`core/src/plugin_system/i_renderer.edh`), the plugin API and Edax's Vulkan layer with a renderer built differently from `forward_plus`.
>
> **Where:** `plugin/path_tracer` (its README describes a frame); the ray tracing support in Edax's `std::graphics::vulkan`.
>
> **Targets:** NVIDIA RTX first (the development machine), any GPU with `VK_KHR_ray_tracing_pipeline` after. Without it the plugin fails to attach with a clear reason and the engine stays on `forward_plus`. Mesa's lavapipe (software) runs it too, slowly: the tests and CI use it.

## Decisions

- **A real-time path tracer**, not a hybrid: 1 path per pixel per frame by default, accumulated over frames while nothing moves, so a still camera converges to a clean image; a denoiser (PT2) makes the moving image usable.
- **The ray tracing pipeline**, not ray queries: a material is shader code (`core/material/contract.glsl`), and each material variant becomes a hit group (its `surface()` in the closest-hit shader, an any-hit shader for masked materials). Material code stays separate, and the GPU sorts the hits.
- **Lower priority than `forward_plus`** (10 against 20): chosen with `--renderer path_tracer` (the command line's renderer is the project's renderer for that run) or `plugins = path_tracer` in project.edp.
- **Same contract, same truth:** it reads the same components as `forward_plus` (`core/src/render/scene.edh`), the same material contract and the same environment. Nothing in a world is specific to one renderer.

## The editor stays agnostic

The editor never names the renderer in the Mesh editor or anywhere a user edits content. What the path tracer adds shows only where renderers already show their own things:

- **View modes** (`offscreen_target::offer_views`): the View panel's and the Mesh editor's view menus list them like forward_plus's.
- **Settings pages** (`GLT::settings`, `window: game`): samples per pixel, bounces, the accumulation limit, the denoiser.
- **Statistics** (`render_statistics`): a renderer reports what it measures. Counts it doesn't measure (draws, clusters, levels of detail drawn) stay 0, and the editor hides a row whose count no renderer reported, instead of showing 0.

## Status

| Milestone | State |
| --- | --- |
| PT0 Ray tracing in Edax's Vulkan layer | done |
| PT1 First image | done (tested on lavapipe; RTX to check) |
| PT2 Denoiser and motion | done (variance-guided filter, anti-aliasing; tested on lavapipe) |
| PT3 Many lights (ReSTIR DI) | done |
| PT4 Indirect light quality (ReSTIR GI or a radiance cache) | done (ReSTIR GI; a radiance cache open) |
| PT5 Moving geometry | done (`vertex()` refitted, particles) |
| PT6 Levels of detail and virtual geometry | planned |
| PT7 Glass, translucency, fog | done (caustics moved to PT9) |
| PT8 Speed | started (traced at half the width and height by default, scaled up) |
| PT9 Caustics | started (the sun's through water and glass: a map of where its rays land) |

## PT0 Ray tracing in Edax's Vulkan layer (done)

- The registry describes `VK_KHR_acceleration_structure`, `VK_KHR_ray_tracing_pipeline`, `VK_KHR_deferred_host_operations` and `VK_KHR_ray_query`.
- `device` turns ray tracing on when the GPU has it (like every optional feature): `gpu_info.ray_tracing`, `ray_query` and the properties a renderer needs (shader group handle size and alignments, the deepest recursion, the scratch alignment).
- Acceleration structures (bottom level from triangles, top level from instances; build sizes, scratch, device addresses), ray tracing pipelines and shader binding tables in `std::graphics::vulkan`.
- **Done when:** a test builds a BLAS and a TLAS, traces a triangle into an image and reads it back, validation clean on lavapipe. ✓

## PT1 First image (done)

- **Acceleration structures:** a bottom-level structure per mesh part (level 0, triangles, opaque unless its material is masked or blended), built when the mesh is first seen, rebuilt when its geometry changes, compacted; one top-level structure per frame of every instance, positions relative to the camera (as forward_plus: large worlds stay precise).
- **Materials:** a hit group per material variant: `surface()` in the closest-hit shader, an any-hit shader for masked materials (cutoff) and blended ones (stochastic: a hit is kept with the opacity's probability). Textures read at a level from the ray's footprint (ray cones), since there are no screen derivatives.
- **Light:** the sky or the environment's colour where rays miss (the sky cubemap when a sky plugin paints one, the sun's disc); the sun and every point and spot light by next-event estimation with a shadow ray; emissive surfaces where paths hit them; GGX specular and Lambert diffuse, the same parameters as forward_plus.
- **Accumulation:** frames add up while the camera, the instances and the materials don't change, up to a limit; any change starts again.
- **Exposure and tonemapping** as forward_plus (manual or automatic exposure, AgX, ACES, PBR Neutral).
- **View modes:** Lit, Base colour, Normals, Roughness, Emissive, Samples (how far the accumulation is), Bounce count heatmap.
- **Where it draws:** a window (its own device) and offscreen (the editor's device), with statistics (GPU time, samples, triangles in the scene).
- **Also:** the editor's debug lines (selection) over the image, hidden behind surfaces unless on top; material previews traced on the preview's shape; `samples` in `render_statistics`, and the editor leaves out the counts a renderer doesn't measure.
- **Done when:** a scene renders with its materials, lights and the sun, converges when still and starts again when something moves; the editor runs with `--renderer path_tracer`. ✓ `test/render_test.ed` checks it on lavapipe with validation on; the editor was run with it (Xvfb, lavapipe). To check on the RTX machine: speed, and the window (swapchain) path.

## PT2 Denoiser and motion (done, first version)

- **G-buffer from the paths:** the light reaching the first surface over its albedo (demodulated: the filter leaves textures sharp), the albedo, what the first surface sends itself (emission, the sky: not filtered), its normal and distance, and where it was last frame.
- **Motion:** every instance carries last frame's model (relative to last frame's camera); a moved mesh (`vertex()`) its last frame's positions (the other frame slot's copy). The first hit knows where it was, and whether it moved.
- **History** (`shader/temporal.comp`): last frame's history read where the surface was (bilinear, each tap only where distance and normal agree), the new frame weighed 1 / frames. Per pixel: a surface that moved keeps `history_frames` (24), one that stood still keeps more while the camera or lights move (4×) and everything up to the limit while nothing does; then tracing stops. A material whose values changed once (an editor's edit) starts its pixels again; values changing every frame (the water's phases) only shorten them. A firefly is held to 4× its brightest neighbour.
- **Filter** (`shader/denoise.comp`): 4 à-trous steps (1, 2, 4, 8 pixels) of a 5 × 5 B3 kernel, stopped by normal, distance and brightness relative to the local noise; it gives way to the history from 16 to 256 frames. The last step puts the image together.
- **Translucent surfaces** stay the first surface: they send their light weighed by their opacity and the path goes on through them with the rest's chance (no flicker between the water and what is under it).
- Settings: `denoise`, `history_frames`.
- **Done when:** one path per pixel looks smooth, moving objects don't smear. ✓ on lavapipe (`render_test`: 1 frame is smooth apart from a few speckles; moving and recolouring checked). To check on the RTX with the water racer.
- **Variance-guided filter** (SVGF): ✓ the history carries its brightness's moments (`shader/temporal.comp`, two persistent images by parity); `shader/variance.comp` turns them into the noise left per pixel (7 × 7 neighbours on the same surface while the history is younger than 4 frames) beside the light, and the filter's brightness test is relative to it (3 × 3 blurred), the variance filtered along by the squared weights. `render_test`: one frame on the shaded floor, neighbouring pixels differ by 2.6 with the filter against 28.0 without.
- **Anti-aliasing** (`shader/taa.comp`): ✓ after the filter, last frame's result reprojected through the motion, clamped to the 3 × 3 neighbourhood in YCoCg, at least 10 % of the new frame (setting `anti_aliasing`). The sky and surfaces' own light (not in the history) get smooth edges too. `render_test`: no ghost where the moved sphere was.
- Left out on purpose: the filter's first step fed back into the history (SVGF does it): it would blur what a still camera converges to.
- **Next:** a learned denoiser (DLSS Ray Reconstruction / OIDN) when available.
- A renderer switch in the editor (forward_plus and the path tracer side by side without restarting): the engine runs one renderer plugin per project today.

## PT3 Many lights

- ReSTIR DI: ✓ (`shader/trace.rgen`, Bitterli et al. 2020).
  - Every lit surface tries `light_candidates` (8) lights and points on them and keeps one by its unshadowed brightness (resampled importance sampling), then one shadow ray.
  - At a path's first lit surface, last frame's reservoir where the surface was (through the motion and last frame's camera) and 3 neighbours' within 8 pixels of it are taken in, each only where its surface's distance and normal fit. Candidates are capped at 20× (temporal) and 2× (spatial).
  - A reservoir whose light was shadowed is stored with weight 0 (visibility reuse). Two buffers of `gpu_reservoir` (32 bytes per pixel) by parity, a barrier between frames. Setting `reuse_lights`.
  - Biased (no MIS between reservoirs): the spatial cap keeps it small. `render_test` with 64 lamps: unfiltered after 4 frames the floor spreads 30.7 reused, 40.4 resampled alone, 63.4 one light at random; after 64 frames 203.1 against 201.1 resampled alone (one at random: 169, its rare bright samples cut by the history's firefly limit).
- Glowing surfaces as lights: ✓ (`shader/emission.comp`).
  - A part whose material may emit (its code sets `o.emissive`; not unlit, not moved, values not changing every frame) has `surface()` run at each triangle's middle once per part, mesh and material values: each triangle's light and a list of the emitting ones. Their count is read back when the frame is done.
  - From then on the part is a `gpu_emitter` (model, buffers, list, start in the frame's numbering of all emitting triangles). Candidates are half lights, half emitting triangles (uniform, a uniform point on the triangle; light × cosine × area / distance²); a reservoir's light number has bit 31 for triangles.
  - A path meeting a sampled triangle after a rough bounce adds nothing (the bounce before sampled it); seen directly or after a mirror-like bounce it adds its light. Setting `glowing_lights`.
  - `render_test`: a glowing box over a dark floor, 8 frames unfiltered: noise 7.0 sampled against 67.3 met by paths only. Without the firefly limit both settle at 228.
- Fixed with it: the history and the anti-aliasing read last frame where the sample's random point within the pixel was, so a still image blurred a little every frame (a lit spot under a lamp faded 227 → 202 over 1000 frames). The motion now carries where the pixel's middle was (the sample's place moved along the surface's plane to the middle's ray); still images stay put.
- With that, the unbiasedness checks (firefly limit off, 1000–2000 frames): 64 lamps 203.7 reused, 203.7 resampled, 202.2 one at random; the glowing box 228.3 sampled, 229.1 met.
- Next: MIS between sampled lights and bounces (mirror-like surfaces double a sampled triangle's light), lights picked by power.

## PT4 Indirect light quality

- ReSTIR GI: ✓ (`shader/trace.rgen`, Ouyang et al. 2021).
  - The first sample's first bounce off a rough surface (roughness ≥ 0.25) records the light the path had before it, the throughput after it and where the bounce came back from (its point, normal and the light it brought: what the rest of the path gathered, divided by the bounce's throughput). The sky counts as a point far along the direction.
  - That sample competes with last frame's reservoir where the surface was (capped at 20 candidates) and 3 neighbours' within 16 pixels (4 each). A reused point is re-weighed by its light here times the Jacobian (cos here × distance² there over cos there × distance² here, kept only between 0.1 and 10) and gets a shadow ray when chosen.
  - `gpu_gi_reservoir` (64 bytes per pixel), two buffers by parity. Setting `reuse_bounces`.
  - Fixed on the way, in both reuses: a reservoir that kept nothing (all its candidates gave 0) or whose light is gone was skipped whole, so its candidates were not counted and the others' weights came out too large. Bounces off a small glowing box settled twice as bright as the truth at the floor's dim edges; now its candidates count with weight 0.
  - `render_test` on the glowing box not sampled as a light: after 8 frames, unfiltered, 60.9 off the settled image reused against 170.5 for the paths' own bounces; after 400 frames 227.7 against 228.1 for the box sampled as a light.
  - Unbiasedness check (firefly limit off, 2000 frames, the whole floor against the paths' own bounces): temporal reuse alone 0.99, with the neighbours 0.975 (the spatial reuse has no MIS, like ReSTIR DI).
- Next: a world-space radiance cache for dark interiors lit through openings (where the first bounce rarely finds the light), reuse for the second bounce, MIS between reservoirs.

## PT5 Moving geometry

- Materials with `vertex()` (waves, wind): ✓ the first part's material moves the whole mesh in a compute pass (`shader/deform.comp`, forward_plus's inputs: camera-relative positions, `camera_world`, `camera_tile`, `time`), into a copy per frame slot. ✓ Its structures are refitted to the moved positions every frame (`fast_build_updatable`, `vk::update_bottom`) and built again every 60 frames (`refits_before_rebuild`). `render_test` checks a wave's edge against the CPU's twin of it at two times, the second on refitted structures: what a boat floating on the water needs.
- Particles: ✓ procedural geometry (`shader/particle.glsl`; Edax: `vk::box_geometry`, `bottom_box_sizes`, `build_bottom_boxes`). Every emitter's particles are boxes in one bottom-level structure built every frame, one instance of it whose hit groups (the first two of the table) intersect them: a droplet is a glossy ellipsoid stretched along its motion (water that refracts since PT7), a spot a soft disc facing the ray; both are translucent first surfaces (the denoiser's motion follows them), added ones add light. `render_test` checks a droplet, a spot, an added glow and a stretched droplet.
- Next: refraction through droplets (PT7), particles hitting the water (rain, splashes: the engine's particles end in the water already), deforming only meshes whose material moves them in this frame.

## PT6 Levels of detail and virtual geometry

- A BLAS per level of detail, picked per instance like forward_plus; clusters as cluster-level structures once the API exists outside one vendor.

## PT7 Glass, translucency, fog

- Glass: ✓.
  - The material contract has `transmission` (0), `ior` (1.5) and `absorption` (black, per metre). forward_plus ignores them (it blends translucent materials by opacity). A material whose code sets `o.transmission` (and isn't unlit) refracts in the path tracer: its instances run the shadow any-hit shader, and a blended one is always hit (it refracts instead of blending).
  - At such a surface, a path goes through or off the boundary with the transmission's chance: a GGX visible normal (rough glass frosts), Fresnel's equations for the index of refraction (total internal reflection included), Smith's masking as the weight, the base colour on the way in. Front or back comes from the mesh's normal (`HIT_BACK_FACE`). Its specular_bounce stays what it was, so lights behind glass are met as the bounce before would have met them, and none are counted twice. Lights sampled at the surface count only for the share that doesn't go through. A first surface of glass isn't divided by its colour (the denoiser keeps what shows through).
  - Inside (after going in through a front face), the path loses `exp(-absorption × distance)` until it leaves through a back face. One inside at a time.
  - Shadow rays: through such a surface dimmed by transmission × (1 − Fresnel) × the colour on the way in, unbent: glass casts a light shadow with no caustics. Geometry runs any-hit once per triangle (`any_hit_once`), so each surface dims once.
  - `engine:glass`: tint (alpha: forward_plus's opacity), roughness, ior, transmission, the inside's colour after a distance (absorption = −ln(colour) / distance).
  - `render_test`: a glass ball in front of a wall red on the left, blue on the right shows it mirrored (240 blue left of its middle, 241 red right of it); a block whose inside takes red (3 per metre) shows the white wall cyan (24, 239, 239); under a sun from above, the floor under a ball of `engine:glass` 176 against 102 under a white one.
- Water and the light in it: ✓.
  - The contract has `scattering` (black, per metre): what the inside sends off in other directions. Path tracer shaders define `PATH_TRACED`, so a material can leave what it fakes (reflections, light in water) to the path tracer.
  - Inside a medium that scatters, the path samples where the light scatters: a distance from one channel picked at random, weighed against all three channels' chances (spectral MIS). There it samples the lights (isotropic phase: a shading point with metallic −1) and goes on in a random direction (a bounce; Russian roulette as at surfaces). A medium that only absorbs just dims the way. ReSTIR GI is left out for paths in a scattering medium.
  - Shadow rays count the insides they cross: Σ extinction × t at back faces − Σ at front faces (the length inside each, in any hit order), so light under water arrives dimmed by the water above. Glass's absorption in shadows comes from the same sum.
  - A camera under a body of water's level (`GLT::render::water_volumes`, nearest body, `under_water`) starts its paths in it. Absorption is the body's; scattering is 2 × absorption × colour / (1 − colour) from its deep colour, as the water material makes it. The first surface's own light and the sky are dimmed on the way too; a scatter before any surface becomes the pixel's first surface.
  - The water plugin's material (`water_racer/plugin/water`) under `PATH_TRACED`: plain water (2 % head-on, index 1.333, transmission 1 − foam), the ocean's absorption, the scattering from its water colour, white foam.
  - `render_test`, under a sun: white sand under red-taking water 2, 169, 188 (beside it 231, 235, 236); water that scatters blue over black ground 16, 81, 99, the same without scattering 0, 25, 29; a camera under a water volume's level sees a white wall 3 m away as 0, 173, 197 (above water 240).
- The environment's fog as a medium: ✓.
  - Paths in the air go through the fog of `GLT::render::environment` (forward_plus's model: density at `fog_height`, exponentially thinner above it by `fog_falloff`, thicker below, from `fog_start` on the camera's rays). Where its optical depth reaches −ln(u) (closed form, so the exact distance) the light scatters: the fog adds its own light (`fog_color`, so fog alone settles at that colour like forward_plus's), keeps `fog_scattering` of the light (albedo), samples the lights with Henyey-Greenstein's phase (g 0.6: mostly forwards; water keeps g 0) and goes on in a direction drawn from it. Shadow rays from points in the air are dimmed by the fog's optical depth to the light (so homogeneous fog without falloff, endless, lets no sunlight in).
  - A scatter before any surface is the pixel's first surface (as under water). Paths in water or glass skip the fog.
  - `render_test`: fog of its own light 0.2 at 0.5 per metre over a black wall 10 m away shows 111, a grey wall of 0.2 × (1 − e⁻⁵) without fog 111; fog thinning upwards lit by a sun low ahead (albedo 0.9) 218 looking towards it, 26 away.
- Insides within insides: ✓. A path keeps the inside it was in when it goes into another (glass in water: one level kept, air beyond); leaving, it is back in that one, and the boundary bends by the two insides' indices. Shadow rays add up every inside they cross already.
- Smooth boundaries (roughness under 0.1) of glass and water don't count as bounces, up to 8 of them a path, so light gets through a droplet or a glass with a few insides to cross; the lights and bounces reused (ReSTIR) are those of the first surface that isn't such a boundary.
- Particles that refract: ✓. A droplet is water (index 1.333) tinted by its colour on the way in; fading, it is there for its alpha's share of the paths (by chance, the same for a path's way in and out). Shadow rays go through it dimmed to 92 % of its colour. Particle geometry runs any-hit once per particle.
- Thin translucency: ✓. The contract has `translucency` (0): the share of a thin surface's diffuse light that leaves its other side, by Lambert's law, tinted by its colour (`evaluate_thin`). Lights behind such a surface are sampled too (their shadow rays leave from the back), and its paths go through with half that chance. `engine:standard` has a `translucency` parameter. forward_plus ignores it.
- Local fog: a closed mesh whose material sets `o.transmission` 1, `o.ior` 1 and `o.scattering` is a volume of fog (no visible boundary).
- `render_test`: a clear droplet over the sky shows the sky (105, 132, 187 against 111, 139, 197); a red-tinted droplet stretched along its motion tints the sky behind it red to its end; over white ground that shows its light, under a thin glass slab near the top of 1 m of red-taking water 91, 216, 226 (228, 237, 238 when leaving the glass left the path in the air); a box of fog 146 against the ground's 240; a leaf lit from above seen from below 66, 193, 66, the same leaf letting nothing through 0.
- Quality fixes after the first look at the water racer (fog and water were much noisier than before):
  - A camera ray's surface stays the pixel's first surface however fog or water scatter it on the way (the sky, seen through fog or water, a surface 10 km away), so the history holds. Before, the place it scattered was the surface, new every frame: the history started again every frame (fog over 64 frames: neighbours differed by 54, now 8). What the fog and water let through to that surface (or the sky) is worked out, not left to chance, so its own light doesn't flicker.
  - Rough water and glass sample the lights for their reflection (`dielectric_reflection`): the sun's glints were only met by paths hitting its disc, as sparse white specks. Off a near mirror (roughness under 0.05) paths still meet the disc.
  - A ripple's normal that sends a way to the wrong side of the surface mirrors it back across instead of ending the path (black specks).
  - The camera's ray on glass or water traces its reflection first: where it reaches the sky, the sky's share comes in at once and the path goes on through (sky and deep water mix smoothly, not as specks of either). Unfiltered after 8 frames the water plugin's sea at a low angle: neighbours 13 against 42.
  - A way out of water that never ends takes all of it (clear water with no floor showed the sky below).
- Second look at the water racer (flicker on camera moves, drag lines behind moving things, flickering edges, slow, dark water):
  - What glass and water the camera sees reflect (the sky, its lights, what the reflection meets, a wave behind) is worked out in full every frame and kept out of the history: averaged over frames a reflection, which doesn't move with the surface, smeared and dragged behind as the water or the camera moved. The history holds only what comes through.
  - Edges: a pixel on an edge whose four nearest last-frame pixels saw another surface takes the same surface one pixel further on (it lost its history every frame); the anti-aliasing takes at most half of a history that just started (it showed the raw frame); its history is pulled towards the neighbours' middle instead of clamped channel by channel (colours below zero: black specks); the history holds the light with its albedo (an edge's average of two surfaces), divided by this frame's albedo for the filter.
  - Shadow rays through water reflect as light from their outside end would: an unbent ray from the sea floor towards a low sun was past the angle of total internal reflection, so the floor and the water's inside got no sun at all; the length inside is the bent way's.
  - `sea_scene` (a test sea to look at: PNGs and numbers) in the plugin's tests.

## PT8 Speed (started)

- Done: `render_scale` (0.25 to 1, default 0.5) traces that share of the width and height; the anti-aliasing reads the traced image between its pixels and scales it up, gathering detail over the frames (4.7× faster traces in the test sea, a little softer). Paths whose light is all but gone (deep water) stop.
- Next: shader execution reordering (`VK_NV_ray_tracing_invocation_reorder` where the GPU has it), opacity micromaps for masked foliage, half-resolution indirect light, BLAS compaction on a worker.

## Lighting forward_plus

- `attach_hosted` and `record_lighting`: the tracer lights another renderer's pixels in that renderer's frames (no image of its own, `trace.rgen` with `HOSTED_LIGHTING`): the sun's light reaching the first opaque surface, what it reflects, its distance, the reflection of the glass or water in front. forward_plus uses it for its optional ray traced lighting (`docs/roadmap/renderer.md`, R10). Instance masks: what may let light through has bit 2 alone, everything else every other bit.

## PT9 Caustics (started)

- Done: the sun's light through water (and glass) seen from above. Every traced frame, rays from the sun on a square grid (1024 × 1024) go through the first surface that lets light through (only those instances are in their way: instance mask bit 2), bend by its normal and index, and are counted where they land in a map 32 m square around the camera (512 × 512 cells on the world's grid, with the heights they landed at). A shadow ray to the sun that went through water or glass is multiplied by last frame's map there: the rays over what flat water would bring (a tent 1.5 cells each way around the point), where they landed at about that height, fading out at the map's edges, times the body of water's `caustics`. The trace's own threads trace the rays (no pass of its own); `trace_settings.caustics` turns them off.
- Light focused by refraction or reflection onto a diffuse surface: the waves' patterns on the sea floor, a glass's bright spot. Paths find them only when a bounce off the floor happens to hit the sun's disc through the water, so they come out as sparse fireflies; shadow rays don't bend, so next-event estimation can't find them.
- Candidates: manifold next-event estimation (Hanika et al. 2015: shadow rays that solve for the bent way through one smooth surface, the water's), photon or path guiding (a cache of where light through the surface lands), or for the water alone a caustics texture from the waves (as forward_plus has) weighed into the sun's light under the surface.


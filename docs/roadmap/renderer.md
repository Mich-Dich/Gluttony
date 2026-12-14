# Renderer roadmap

> **For:** the Beacon game (`game_idea/beacon/docs/design`). Lighting is its main storytelling tool: dark spaces lit only by the Shell's lamp, cathedral-scale light-ups when power returns, a dim sun and the planet as backlight through windows, huge starlit and liminal halls under flat, even light, fog and glass that holds light. No skeletal animation.
>
> **Where:** the `forward_plus` plugin (its README describes a frame), core's components in `core/src/render/scene.edh`.

## Status

| Milestone | State |
| --- | --- |
| R1 Exposure and bloom | done |
| R2 Shadows | done |
| R3 Sky and ambient light | done |
| R4 SSAO | done |
| R5 Fog, then volumetric light | height fog done; volumetric light next |
| R6 Anti-aliasing (TAA) | planned |
| R7 Glass: refraction, lit translucency | planned |
| R8 Reflections: probes, then SSR | planned |
| R9 Particles (dust, sparks, thrusters) | planned, needs R7's order-independent transparency |
| R10 Ray traced lighting (optional) | started: the sun's shadows, reflections, glass and water reflections |

## R1 Exposure and bloom (done)

- `GLT::render::post_process` on the camera: automatic or manual exposure (EV), compensation, the limits it adapts within, adaptation times (darker scenes slower, as eyes), bloom and its radius, tonemapper (AgX, ACES, PBR Neutral), vignette.
- On the GPU only: a luminance histogram, its trimmed average, an exposure that brings it to a key brightness that is lower in dark scenes (a dark room stays dark: the lamp matters), adapted over time. Nothing waits for it on the CPU.
- Bloom: 13-tap down chain (Karis average first), tent filter up.
- **Done when:** a scene going from emergency lights to full light adapts smoothly; emissive strips and lamps glow. ✓

## R2 Shadows (done)

- One 4096² atlas; the sun gets four stable cascades over its `shadow_distance` (snapped in world space with f64, so no shimmering at a million meters from the origin), spot lights (the Shell's lamp first by importance) one view, point lights six.
- Shadow views reuse the GPU culling: each is a range of the groups' commands, culled against its own frustum, with the camera's levels of detail.
- Soft edges: 3 × 3 hardware-compared taps, `shadow_softness` per light; normal offset and slope bias against acne.
- **Done when:** the sun through a window throws crisp shadows across a hall; the lamp's light is blocked by what is in front of it. ✓
- Later: virtual geometry drawn as a cut in shadow views (today level 0), PCSS (softer further from the caster), a per-entity "casts no shadow" for things around a light, cached shadow views for lights and casters that don't move (most of the Vault).

## R3 Sky and ambient light (done)

- `GLT::render::environment` (one per world): the sun's disc with limb darkening and glow, ambient light from above and below. The space sky (stars in three layers, a galactic band with dust lanes, two-colour nebulae) moved into the `space_sky` extension plugin: it painted a cube (`GLT::render::sky_cubemap`) the renderer drew.
- Since then the background is a material (`domain = background`, `background()` instead of `surface()`): the environment names it (`background`, default `engine:sky`, a gradient), and forward_plus and the path tracer draw it into a cube (`background_size` texels a side) on the GPU whenever it changes. The space sky is now the `space_sky` asset pack (`space_sky:starfield`), no plugin; `sky_cubemap` stays for skies code paints (`sky = provided`).
- **Done when:** the Outer Hull's EVA shows a sky worth looking at and the sun blooms. ✓
- Later: an image of the home world as a backdrop texture, or a planet shader (a sphere with atmosphere and terminator) for the main vista.

## R4 SSAO (done)

- Ambient occlusion from the depth prepass (GTAO-style, half resolution, normals reconstructed from depth), blurred with depth awareness, multiplied into the ambient term only.
- Matters most in the liminal halls: flat, even light makes geometry read as cardboard without contact shadows.
- **Done when:** corners, rows of seats and the bases of pillars darken under flat light; nothing changes in direct light. ✓ (the Scene's *Ambient occlusion* view shows it; `ambient_occlusion` and `occlusion_radius` on the camera's post_process)
- Later: GTAO's cosine weighting and a temporal accumulation once R6's history exists; bent normals.

## R5 Fog and volumetric light

- Distance and height fog from the environment, on surfaces and the sky, with in-scattering towards the sun. ✓
- Then a froxel grid (the light culling's clusters at a finer depth): the shadowed sun and spot lights scatter in it, so the lamp's cone and light shafts through the Vault's windows are visible; dust density as a 3D noise.
- **Done when:** the lamp's beam is visible in a dusty hall and stops where something blocks it.

## R6 Anti-aliasing

- Motion vectors from the depth prepass (camera and object motion), TAA with neighbourhood clamping, a sharpening pass; jittered projection.
- The history also feeds SSR and a temporal SSAO.
- **Done when:** the thin rails and repeated geometry of the Docks don't crawl when the camera moves.

## R7 Glass that holds light

- Refraction from a copy of the opaque image (roughness picks a blurred mip), lit translucent surfaces with shadows, weighted blended order-independent transparency for overlapping glass and particles.
- Hologram support in materials (scanlines, flicker, dissolve) already works through material code; additive blending exists.

## R8 Reflections

- Reflection probes (boxes captured on demand, filtered for roughness), blended by volume; SSR on top once R6's history exists.

## R9 Particles

- GPU particles (dust in light shafts, sparks, snow, thruster exhaust), sorted or blended with R7's OIT, lit by the clustered lights.

## R10 Ray traced lighting (optional)

- On a GPU with ray tracing, the path tracer lights Forward+'s pixels (Game settings, Ray tracing; all off by default):
  the plugin imports `path_tracer::tracer`, attaches one to its device (`attach_hosted`) while a setting asks for it,
  and each frame records the path tracer's structures and one ray generation over its pixels into its own command
  buffer (`record_lighting`): per pixel the sun's light reaching the surface Forward+ draws as opaque, what it
  reflects, its distance, and the reflection of the glass or water in front.
- Done: traced shadows of the sun (soft, through water and glass, the waves' caustics under water; Forward+'s own
  pattern where the caustics map doesn't reach or they are off), reflections of smooth surfaces (roughness under 0.4),
  glass and water reflections where they meet a surface (not the sky or other water) through the contract's
  `traced_reflection` (the water plugin uses it). `plugin/forward_plus/test/traced_test.ed` checks them on lavapipe
  (the caustics on sand under wavy water too).
- Next: rough reflections (sampled, filtered), traced ambient occlusion, one bounce of indirect light (the path
  tracer's ReSTIR GI and denoiser), shadows of the other lights, the shadow maps of the sun left out when every pixel
  takes the traced light.

## Not planned

Skeletal animation.

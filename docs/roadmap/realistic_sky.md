# Realistic sky roadmap

> **For:** outdoor games on a flat world, Storm Keeper first (its storm phases are wind, then waves, then rain and gusts).
>
> **Place:** a new plugin `plugin/realistic_sky` (namespace `sky`). It draws through render features (`docs/roadmap/render_features.md`) and reads and sets the engine's wind (`docs/roadmap/wind.md`). No renderer names it.
>
> **State (2026-12-25):** RS0 to RS4, RS6 to RS9 and RS11 are done, of RS5 the weather by place (areas that you put into the world). Next: the rest of RS5 (weather that moves by itself, a schedule of storms), RS10 (snow on the ground) or RS12 (rain and thunder to hear). Left of the planet: the air itself (its colour, thickness, the planet's radius) is still the Earth's (`shader/air.glsl`), more than one star or moon. This file is `Gluttony/docs/roadmap/realistic_sky.md`.

## Goal

One plugin that gives a world a sky and weather that look real and act on the world:

- a physical atmosphere with the sun, the moon and stars over a full day;
- volumetric clouds that are lit, cast shadows and can be flown through;
- rain and snow that fall only where the sky can reach, splash where they land and are lit by the scene's lights;
- surfaces that get wet, hold puddles, dry again, and collect snow;
- water that drips from the edges of covered places after it has collected there;
- thunderstorms, and the sound of all of it;
- one weather state that the wind, the ocean, the particles, the audio and game code all read.

## Scope

**In:** a flat world. Up is +y everywhere, the ground level is one height (the sea level), the world may be any size in x and z. The camera goes from the ground to above the clouds.

**Out:** round worlds and planets seen from orbit, real fluid simulation of weather, ice on water, the wind itself (its own roadmap).

**Flat world, round atmosphere.** The geometry stays flat, but the atmosphere's math still uses a round planet under the camera (radius 6360 km). Only the curve gives the right colour at the horizon, long sunsets and the dark band of the planet's shadow at dusk. Clouds are a slab between two heights that is bent down towards the horizon by the same curve, so far clouds meet the horizon and do not float up to it. The planet's radius and the up direction stay parameters, so a later planet version is not blocked.

## State of the engine today

Read from the code and the READMEs on 2026-12-23.

| Part | There | Missing for this plugin |
|---|---|---|
| Sky | `environment` with a background material drawn into a cube **only when it changes**, the sun's disc, two ambient colours | A sky every frame and sky light that follows it (RF3) |
| Fog | A closed form in Forward+, a real medium in the path tracer | Media a plugin can bring (RF6) |
| Forward+ history | None: no motion vectors, no TAA | Needed to make clouds cheap (RF7) |
| Reflections in Forward+ | Lights and ambient only; traced reflections on ray tracing GPUs | Wet ground needs a sky to mirror (RF3), better with renderer R8 |
| Shadow views | Atlas, culled per view on the GPU, snapped in world space with f64 | Reused for the cover map (RF5) |
| Particles | CPU simulation, spots and droplets | Counts for rain; solved without a simulation (RS7) |
| Textures | 2D only in the renderers' tables; live textures are rgba8 | 3D textures and textures made on the GPU, by name (RF2) |
| Material contract | `surface()`, `vertex()`, `background()`; no screen derivatives | A step after `surface()` (RF4) |
| Wind | Three separate winds | One wind (wind roadmap, W0) |
| Hardware | RTX 4070 Ti tower, Intel Arc laptop, `set_unavailable` | Quality levels per feature |

## Design in short

### The plugin and the engine

The plugin holds everything of the sky, on the CPU and on the GPU. It reaches the picture only through render features:

| Part of the sky | Through |
|---|---|
| Atmosphere tables, weather map, cloud noise, wetness and snow maps, drip edges | compute passes and named textures (RF2) |
| The sky's colour, the sun, the moon, the stars | a `sky` material, `sky:atmosphere` (RF3) |
| Haze in front of far things, clouds, rain shafts | `medium` materials, `sky:air` and `sky:clouds` (RF6) |
| Wet surfaces, puddles, snow cover | a `layer` material, `sky:weather` (RF4) |
| The cover map | a scene view from where the rain comes (RF5) |
| Rain streaks, snow flakes, splashes, drips, lightning | meshes with surface materials whose `vertex()` reads the maps; no new interface |

On the CPU it owns the time of day, the sun's and moon's place, the weather state and its presets, the weather map, the storm schedule, lightning, sound, the Inspector and the editor panel, script and graph nodes.

With the plugin off, the engine and the renderers have nothing of the sky in them.

### The path tracer as the reference

Clouds and wet surfaces are approximations in Forward+. The path tracer runs the same medium and the same layer with real light transport. Each look milestone has a test that compares the two on fixed views, so the fast version is tuned against a known answer and not by eye alone.

### One weather state

Everything reads the same few numbers. A preset is a set of them, a storm is a schedule of presets.

| Value | Read by |
|---|---|
| Cloud cover, cloud kind, cloud base and top | clouds, sky light, the sun's strength on the ground |
| Haze (humidity) | atmosphere, visibility |
| Rain rate, snow rate (mm per hour) | falling rain and snow, wet maps, puddles, drips, water rings, sound |
| Temperature | rain or snow, drying, melting |
| Prevailing wind | written into `GLT::wind`; everything reads it from there |
| Lightning rate | bolts, flashes, thunder |
| Wetness and snow depth (results) | materials, game code |

The state is a function of seed and time. The same seed gives the same weather on every machine and in every test.

### World anchoring

Sky content is anchored in the world, not to the camera: the weather map and the noise repeat on a whole number of `WORLD_TILE`s, and positions use the camera's tile as the materials do. Maps around the camera (cover, wetness, snow) are snapped to their texel grid in world space with f64, as the shadow cascades are.

## Decisions

| | Decision | State |
|---|---|---|
| D1 | Where the render code lives | **Decided 2026-12-23:** a clean interface in the engine first (render features), not sky code inside the renderers |
| D2 | Light units: the engine's relative units, or physical units (lux, cd/m²) | open; recommended: relative, with one scale for the sky. **2026-12-23:** built as recommended: relative |
| D3 | Camera range: ground only, up to above the clouds, or space | open; recommended: up to above the clouds. **2026-12-23:** built for the ground up to 90 km; tried from the ground only |
| D4 | Weather: one global state, global plus a moving map of local weather, or a simulation | open; recommended: global plus a moving map, so a front can be seen coming |
| D5 | Sun and moon from date, time and latitude, or a hand-set path | open; recommended: from date, time and latitude, with a simple "sun angle" mode beside it. **2026-12-23:** built as recommended; no "sun angle" mode yet |
| D6 | Which surfaces react to weather: all unless a material opts out, or only those that opt in | open; recommended: all unless a material opts out |
| D7 | First target: rain and storm (Storm Keeper), or snow | open; recommended: rain and storm |
| D8 | The lowest machine everything must run on | open; recommended: the Arc laptop for atmosphere, low clouds, rain and wet surfaces |
| D9 | Drops on the camera's lens | open; recommended: later, as an option |
| D10 | Wind as part of the sky | **Decided 2026-12-23:** no, its own part of the engine; the weather writes the prevailing wind |

## Milestones

Sizes compare the milestones with each other (S, M, L); they are not dates. "Needs" names milestones of the render features (RF) and the wind (W).

| Milestone | Size | Needs | State |
|---|---|---|---|
| RS0 Plugin, time of day, weather state | S | W0, RF1 | done 2026-12-23 |
| RS1 Atmosphere | M | RF2, RF3 | done 2026-12-23 |
| RS2 Cloud shapes | L | RF6 | done 2026-12-24, high cirrus 2026-12-25 |
| RS3 Cloud light and cloud shadows | M | RF6 | done 2026-12-24, without a path traced reference |
| RS4 Cloud speed | S | RF7 | done 2026-12-24, times on real GPUs open |
| RS5 Weather that moves | M | RS2 | weather by place done 2026-12-25; moving by itself planned |
| RS6 Cover map | S | RF5 | done 2026-12-23 |
| RS7 Falling rain and snow | L | RS6 | done 2026-12-23, rain shafts 2026-12-25; sleet open |
| RS8 Wet surfaces and puddles | L | RF4, RS6 | done 2026-12-25 |
| RS9 Drips and runoff | M | RS8 | drips done 2026-12-25; runoff planned |
| RS10 Snow on the ground | L | RS8 | planned |
| RS11 Thunderstorms | M | RS3, RS5 | done 2026-12-25 |
| RS12 Sound | S | RS6, RS7 | planned |
| RS13 Editor tools | M | - | planned |
| RS14 Later | - | - | ideas |

### RS0 Plugin, time of day, weather state

- `plugin/realistic_sky`: an extension with `ticks = true`, builds like the water plugin (`add_plugin`, links `engine`, exports its modules as `sky`), `edaxc test` without a window. It registers its feature source; hot reload works from the first day.
- Component `sky::sky` on the World entity: date, time, latitude, north, how fast time runs. It turns the first directional light (the sun) and a second one for the moon, and sets their colour and strength. One of the two casts the shadows; they cross over at dusk.
- `sky::weather`: the values of the table above, presets (clear, fair, cloudy, overcast, drizzle, rain, storm, snow, blizzard, fog), a blend from one to another over a given time. It writes the prevailing wind.
- Script API and graph nodes: get and set time, get the weather, blend to a preset.
- Until RS1: the weather drives the existing fog and the two ambient colours, so something shows at once.
- **Done when:** the time slider moves the sun and the light changes from noon to dusk; a blend from clear to storm raises the ocean's waves through the wind; tests check the sun's height against known values (noon at the solstices for a latitude) and that seed plus time gives the same state twice.
- **As built:** the component is `sky::day` (a component can't have its namespace's name), labelled "Sky". One directional light is the sun and, once the sun is down, the moon, so there is always one set of shadows. The fog and the sky are set through `forced_environment`, not in the world's Environment. No seed: nothing in the weather is random yet. No graph nodes of its own: Get and Set component do it.

### RS1 Atmosphere

- The sky as light scattered in air (Hillaire 2020): a transmittance table, a multiple scattering table and a sky view table as compute passes. Air, haze and ozone; haze follows the weather.
- `sky:atmosphere`, a `sky` material that reads the tables. The sun's disc takes its colour through the air (red at the horizon). The moon with its phase. At night the stars of `space_sky:starfield`, turned with the time and dimmed by the sky's own light.
- Sky light on surfaces comes from RF3 by itself. The water material mirrors the real sky through `sky_light()` (an open point on `docs/todos.md`).
- Haze in front of far things: until RF6 the tables drive the environment's fog; after it `sky:air` is a medium.
- **Done when:** a day runs from sunrise to night with no setting touched; far islands fade into blue haze; Forward+ and the path tracer agree on the sky's colour at the zenith and the horizon at noon and at sunset within a set tolerance; the sea reflects the sky it is under.
- **As built:** as planned, with the stars drawn by `sky:atmosphere` itself (an asset pack's material can't be used inside another). A closed cover of clouds is an even grey until RS2.
- **Checked** on a software device (no real GPU): both renderers at ten moments, compared by numbers at noon, at sunset and in rain (`picture_test`); the engine with the ocean at noon, sunset, in a storm and at night. **Not checked:** the cost on a real GPU, a hot reload of the plugin, the Inspector by hand, the camera above the clouds.

### RS2 Cloud shapes

- Noise as 3D textures, made by compute the first time and kept in `cache/`: a base shape (128³, Perlin-Worley and Worley), detail (32³), a curl map.
- The weather map: a 2D texture (cover, kind, rain) that repeats and drifts with the prevailing wind.
- `sky:clouds`, a `medium` material: a height profile per kind (stratus, stratocumulus, cumulus, the tower and anvil of a storm cloud), cover from the map, edges worn by the detail noise, sheared by the wind with height. Its bounds are the slab; its "most" comes from the weather map, so empty sky is skipped. High cirrus as a flat layer in the sky material.
- **Done when:** a field of cumulus, a grey deck and a storm tower each read as that kind in a still frame; clouds pass behind terrain; a camera flying through a cloud sees no slices.
- **As built (2026-12-24):** not a `medium` material but passes of the sky's feature (`src/clouds`, `shader/clouds.glsl`; render features' F2). One 128³ shape with mips, one 64³ detail, made at start by compute (not kept in `cache/`: it takes milliseconds on a GPU), and a map (cover, how high) of 65 km in 512 texels; no curl map. Both volumes are turned out of the world's axes by 3-4-5 triangles, so their texels don't show and still repeat with the map. The tops lean with the wind.

### RS3 Cloud light and cloud shadows

- The medium's part of the light: a phase function with a forward and a back lobe (bright rims towards the sun), how much sky light from above and ground light from below a point gets, dark bases under thick cloud. Moonlit clouds at night.
- The path traced clouds are the reference picture; the medium's numbers are tuned until Forward+'s volume pass agrees.
- Clouds light the world through RF6's map of the sun through media (shadows on the sea and the land) and RF3's sky light (an overcast day turns flat and grey by itself). Light shafts come with volumetric light (RF9).
- **Done when:** broken cloud at sunset shows lit rims and dark bases; cloud shadows move over the sea and the islands; Forward+'s cloud brightness is within a set share of the path traced reference on three views.
- **As built (2026-12-24):** five steps towards the light (three on low), for every second sample; light scattered once and a few times by two lobes each, light scattered many times as in a thick slab. The haze under a covered sky has the brightness of the clouds from below, fitted to pictures of them. The shade is a map of 32 km around the camera laid along the light; what is inside the layer gets a part of it. No path traced reference: the numbers were judged by the slab's known transmission and by eye. Light shafts are left for RF9.

### RS4 Cloud speed

- RF7 does the general part. Here: the quality levels (off, low, medium, high) as Game settings, the step counts per level, and a cheap mode for weak GPUs (far clouds drawn into a dome texture over many frames).
- **Done when:** the targets in the budget table are met on the tower and the laptop; a fast camera turn and a fast-running clock show no ghosts and no crawling.
- **As built (2026-12-24):** the levels differ in steps (40, 64, 96 at most), light steps (3, 4, 5) and the picture's size (a third, half, half of the image's width and height); the dome is always there for the light around. On the cloud's software GPU, 1920 x 1080 and medium-sized heaps, the marched part costs two to four times what the sky's own table does. The targets on the tower and the laptop are not measured.

### RS5 Weather that moves

- The weather map changes: cells form, grow into storm clouds, rain out and fade (drifting noise with rules, not a fluid simulation). The global state is the average, the map is the place-to-place difference.
- Rain belongs to its cloud: the map's rain value drives the rain at the ground under it, and a grey shaft of rain hangs under a raining cloud in the distance (a second part of the medium).
- `sky::storm`: a schedule of presets over time (Storm Keeper's phases). It also blends the ocean's presets, which closes the "storms that blend water presets" gap of the procedural roadmap.
- `sky::weather_at(place, time)` for game code, and weather volumes that override an area.
- **Done when:** a front is seen coming from the horizon, reaches the camera at the scheduled time, and it rains under it and not beside it; the ocean and the wind follow without a script touching them.
- **As built (2026-12-25), the weather by place:** `sky::weather_area` on an entity: a circle or an outline through child entities, a transition in meters and in seconds. How areas mix is core's (`GLT::area`), so the water has the same for its seas; the two plugins stay independent, a storm's sky does not raise the sea. `sky::weather_at(world, place)`; the clouds, the rain under them, the haze and the lightning of an area are seen from outside, its wind is there. Seen up to 64 km away. **Open:** everything that moves by itself, the schedule, painting the map.

### RS6 Cover map

This is how rain knows what is covered.

- A scene view from where the rain comes from: straight down, slanted with the wind. Two squares around the camera (about 64 m with 6 cm texels, 512 m with 50 cm texels). Opaque and masked surfaces and glass count; the water's surface does not. Published as `sky:cover`.
- `rain_reach(position)` in the plugin's shared GLSL: 0 under cover, 1 in the open, soft at the edge. Everything after this milestone reads it.
- CPU twin `sky::covered(world, point)`: a physics ray against the rain's direction, for the listener, for shelter in game code, for tests.
- A Scene view "Rain cover".
- Known limit: the map is one height per texel. A balcony under a roof counts as covered by the roof only; what the balcony itself covers is not seen. A second layer answers that later.
- **Done when:** a slab over a floor leaves a dry shape that leans with the wind (test with pixel numbers, in both renderers); under a pier and inside the boat's deckhouse nothing is reached; the CPU twin agrees with the map at sample points.
- **As built:** `rain_reach(position, off)` in `shader/cover.glsl`, hard at the edge; two views of 1024 texels (64 m every other frame, 512 m every sixteenth), 400 m along the falling direction. The direction is the prevailing wind's, never flatter than 60 degrees; gusts don't turn it. Glass doesn't count yet. The debug view is the weather's *Show cover* (the CPU twin's answers as lines). Tested with a slab in both renderers, upright and in wind; the twin itself has no number test.

### RS7 Falling rain and snow

- No simulation and no new interface: one mesh of many quads and a material. A drop's place is a function of its number and the time, wrapped in a box around the camera, worked out in `vertex()`. A hundred thousand streaks cost vertex work only.
- A streak is stretched by its speed, slanted by `wind_at()`, cut where `sky:cover` says it has landed, and lit by the sun, the sky and the clustered lights: a searchlight's beam shows the rain.
- Three depths: single streaks near the camera, sheets further out, the rain shafts of RS5 in the distance. Rain thickens the haze by its rate.
- Splashes the same way: a quad's place is a random column, its height read from the cover map in `vertex()`. On the ocean the water material reads the rain rate, draws rings and damps the small waves.
- Snow: slower, larger, tumbling in the wind; sleet between the two by temperature.
- Path tracer: the same mesh is moved on the GPU and traced as water; how many drops it can carry is open, a thin medium stands in beyond that.
- **Done when:** drizzle, rain and a cloudburst are told apart at a glance; no streak and no splash under cover; the searchlight lights the rain; the cost is inside the budget table.
- **As built:** four kinds of entity that follow the camera (drops, flakes, sheets far off, splashes), made while something falls; `sky:state` carries where everything is. The path tracer lays them over the image without a path of their own (a blended material with translucency). Drops lean with the prevailing wind, not with `wind_at()`, so that they agree with the cover. The sea's rings come through `environment.rain`. **Open:** sleet by temperature, the shafts (RS5), rings under a roof, the searchlight tried by eye, cost on a real GPU.

### RS8 Wet surfaces and puddles

- Maps around the camera on the cover map's footprint, updated by compute every frame: wetness, puddle water, snow depth. They rise with rain times reach and fall with drying (temperature, sun, wind). Outside the maps a global value from the weather's history stands in, so a place reached after rain is wet.
- `sky:weather`, a `layer` material: it darkens porous surfaces, lowers roughness, lays a water film over them, fills dips with puddles, draws ripple rings where rain reaches, and lets streaks run down steep faces.
- Wet only looks wet with something to mirror: RF3's sky light everywhere, traced reflections on ray tracing GPUs, screen space reflections when renderer R8 has them.
- The sea's run-up can write into the same wetness map, which gives dark wet sand behind a wave (open on `docs/todos.md`).
- **Done when:** a quay and a deck darken and shine in rain and dry over minutes after it; under the pier stays dry; puddles stand in the dips and ripple only where rain reaches; the path tracer shows the same wet patches.
- **As built (2026-12-25), simpler:** no maps of wetness. How wet the place around the camera is follows from its weather over time (`sky::wetness`), and the cover map says each frame where it is dry; so there is nothing to keep, a place that is reached after rain is wet, and the cost is a few reads a pixel while it is wet and none while it is dry. Not a `layer` material but `make_wet` in the material contract, called by both renderers after `surface()` (RF4). Puddles stand on level ground where a noise says. **Open:** streaks on walls, a material's own dips, the sea's run-up, the ground of a far storm seen from a dry place.

### RS9 Drips and runoff

- Drip edges come from the cover map: a texel whose neighbour is much lower is the edge of a cover. A compute pass lists these edges.
- Water collected on the cover flows downhill on the cover's own heights (a few steps of flow on the map), so low corners and roof valleys get more.
- Along each edge drops fall at a rate from rain times collected water: single drops in light rain, lines in rain, a sheet in a cloudburst. They keep falling for a while after the rain and thin out.
- A drop lands on what the map shows just outside the edge: a splash, a wet line on the ground (into the wetness map), a dark streak on the wall under the edge.
- Optional pieces to place by hand: `sky::drain` (a gutter's end, a scupper on the boat's deck) and `sky::leak` (a drip indoors).
- **Done when:** a line of drops falls from the pier's and the deckhouse roof's edges once rain has run for some seconds, more at the low corner, still falling a minute after the rain; each lands on the surface below with a splash and leaves a wet line.
- **As built (2026-12-25), the drips:** no list of edges: 9000 quads around the camera each search three meters of the cover map for an edge in `vertex()`; those that find one let drops fall from it. More while it rains and while puddles are full. **Open:** runoff to low corners, the splash and the wet line where they land, `sky::drain` and `sky::leak`.

### RS10 Snow on the ground

- The snow depth map of RS8 grows where snow reaches and the surface faces up. The layer blends to snow from the top faces down, rounds edges as it thickens and adds sparkle.
- Melting by temperature and sun; snow turns to slush, then to wet.
- Real height: vertices moved on terrain, later caps on meshes. Tracks: bodies press into a map around the camera, as bodies stir the water.
- A blizzard: low visibility and snow drifting over the ground.
- **Done when:** snow builds over minutes on roofs, ground and rocks and not under cover; steep faces stay bare; sunny sides melt first; a body leaves a track.

### RS11 Thunderstorms

- Bolts as branching bright meshes from cloud to ground or inside a cloud, with several strokes in a row.
- Light: a short flash on the world and a glow inside the cloud medium near the bolt.
- `sky::lightning_strike{place, time}` as an event for game code.
- A setting that limits the flash for players who are sensitive to it.
- **Done when:** a storm cloud lights up from inside, a bolt lights the sea for a moment, and game code gets the strike's place.
- **As built (2026-12-25):** flashes come at random times as often as the weather says (`src/lightning`), in the world's weather around the camera, in an area anywhere inside. A bolt is one mesh laid out from its number; the clouds are lit in a pass after they are put together, so a flash leaves nothing in the next frames; a point light lights the world, the haze gets paler. Game code reads `sky::now::thunder`. The game settings dim it or switch it off.

### RS12 Sound

- Rain as a bed that follows the rate, drops on what is near the listener, both muffled when the listener is covered (the CPU twin of RS6).
- Thunder that comes later the further the strike was, and rumbles more with distance. The wind's sound belongs to the wind.
- **Done when:** walking under a roof changes the rain's sound; thunder follows its flash by the right time.

### RS13 Editor tools

Each milestone brings its Inspector fields and its Scene view. This milestone adds the rest.

- A Weather panel: a clock to drag, the presets, a timeline of a storm.
- Presets and storms as assets in Content.
- Painting the weather map and placing weather volumes.
- A settings page "Sky and weather" with the quality levels, with `set_unavailable` for what a machine can't run.
- **Done when:** a storm for a Storm Keeper level is made and played back in the editor with no code.

### RS14 Later

Clouds in reflections, rainbows, heat haze, aurora, waterspouts, drops on the lens, icicles, a planet version, nearer clouds as voxels for long flights through them (Nubis Cubed).

## Order across the three roadmaps

| Step | Wind | Render features | Sky | On screen after it |
|---|---|---|---|---|
| 1 | W0 | RF0, RF1, RF2, RF3 | RS0, RS1 | A real sky over a full day, lighting the world; one wind |
| 2 | W1 | RF5 | RS6, RS7 | Rain and snow that respect cover; wind pushing bodies |
| 3 | | RF6 | RS2, RS3 | Volumetric clouds with shadows |
| 4 | | RF4 | RS8, RS9 | Wet surfaces, puddles, drips |
| 5 | | RF7 | RS4, RS5 | Clouds inside the budget; fronts that move |
| 6 | W2, W3 | RF8, RF9 | RS11, RS12, RS10, RS13 | Storms, sound, snow, tools; shelter from wind; the water and the fog on features |

Step 1 carries most of the setup and shows the least. Steps 2 and 3 can swap: rain first gives Storm Keeper a storm it can play in sooner, clouds first gives the better picture sooner.

## Budget targets

Targets to design against, not measurements. GPU time a frame at the view's size.

| Part | Tower (RTX 4070 Ti), high | Laptop (Intel Arc), low |
|---|---|---|
| Atmosphere tables and haze | 0.3 ms | 0.5 ms |
| Clouds (after RS4) | 1.5 ms | 3 ms |
| Cover map | 0.4 ms | 0.6 ms, drawn every second frame |
| Rain or snow | 0.6 ms | 1 ms |
| Weather layer in the forward pass | 0.3 ms | 0.8 ms |
| Wetness maps, drips | 0.2 ms | 0.3 ms |

The laptop's forward pass is already the larger part of its frame, so there the resolution governor and the quality levels decide.

## Rules for every milestone

- Tests, the plugin's README and `CHANGES.md` belong to the milestone.
- Nothing is made while the sky is off or absent.
- The plugin's GLSL uses no screen derivatives.
- Every GPU decision that game code may ask about has a CPU twin with a test that the two agree.
- Each look milestone has a lavapipe test with pixel numbers in both renderers.
- A demo hook (`GLT_SKY_DEMO`) for pictures without the editor, as the water has.

## Risks

- **The interface comes first.** The sky shows nothing until RF0 to RF3 stand; that is the price of decision D1.
- **Clouds through a general volume pass** may cost more than clouds written into a renderer by hand. The budget table is the measure; the medium's bounds and RF7 are the means.
- **The laptop.** Clouds and the weather layer add per-pixel work to a frame that is GPU-bound there.
- **One height per texel in the cover map.** Stated in RS6.
- **Wet without reflections looks only dark.** RS8 depends on RF3's sky light and gets better with R8.
- **Day to night is a range of a million to one.** Relative units and automatic exposure have to carry it; the camera's EV limits may need new defaults.
- **Moving clouds restart the path tracer's history.** Its picture of a cloudy sky converges only while time stands still, or needs a filter that follows the drift.

## References

From memory; to be checked against the sources when a milestone starts.

- Hillaire, "A Scalable and Production Ready Sky and Atmosphere Rendering Technique", EGSR 2020.
- Bruneton and Neyret, "Precomputed Atmospheric Scattering", EGSR 2008.
- Schneider, "The Real-time Volumetric Cloudscapes of Horizon Zero Dawn", SIGGRAPH 2015; "Nubis: Authoring Real-Time Volumetric Cloudscapes with the Decima Engine", 2017; "Nubis, Evolved", 2022; "Nubis Cubed", 2023.
- Hillaire, "Physically Based Sky, Atmosphere and Cloud Rendering in Frostbite", SIGGRAPH 2016.
- Bauer, "Creating the Atmospheric World of Red Dead Redemption 2", SIGGRAPH 2019.
- Wrenninge, Kulla and Lundqvist, "Oz: The Great and Volumetric", SIGGRAPH 2013.
- Jendersie and d'Eon, "An Approximate Mie Scattering Function for Fog and Cloud Rendering", SIGGRAPH 2023.
- Novák, Georgiev, Hanika and Jarosz, "Monte Carlo Methods for Volumetric Light Transport Simulation", 2018.
- Tatarchuk, "Artist-Directable Real-Time Rain Rendering in City Environments", SIGGRAPH 2006.
- Garg and Nayar, "Photorealistic Rendering of Rain Streaks", SIGGRAPH 2006.
- Lagarde, the "Water drop" articles on wet surfaces, 2012 to 2013.
- Barré-Brisebois, "Deformable Snow Rendering in Batman: Arkham Origins", GDC 2014.

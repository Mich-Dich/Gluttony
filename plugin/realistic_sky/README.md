# Realistic sky (`realistic_sky`)

A sky for outdoor worlds: the sun, the moon and the stars where they really are for a day, an hour and a place on Earth, or on
a planet of your own with its star; the light the air makes of them; volumetric clouds; a weather that everything reads; and rain and snow that know what is covered. The plan is
`docs/roadmap/realistic_sky.md`; what is here are its steps RS0 (time and weather), RS1 (the atmosphere), RS2 to RS4 (the clouds, their light and
their speed), RS6 (the cover) and RS7 (rain and snow). Surfaces don't get wet yet, and the weather is the same everywhere.

## Using it

Switch the plugin on for the project (the launcher's plugin page), pick any entity (the World entity, an empty one) and
add **Sky** in the Inspector. Add **Weather**, on the same entity or another, for clouds, haze, wind, rain and snow. One of each
counts: the first found. The world needs a directional light: the first one becomes the sun, and the moon at night (the log
says so when there is none).

**Sky** (`sky::day`):

| Field | Meaning |
|---|---|
| Hour, day of the year | Solar time: the sun stands highest at 12 |
| Day length | Minutes a whole day takes while the game runs. 0 (the default): time stands still |
| Latitude, north, ground | Where on the planet, where north is (0: -z), and the height the air is thickest at |
| Axis tilt | How far the planet's axis leans: the seasons. 23.44 is the Earth, 0 has none, 98 is Uranus |
| Days in a year | Of any length; spring begins after the same share of it as on the Earth (day 79 of 365) |
| Near end, far end, nearest on day | The orbit's closest and farthest point from the star in million km (147.1 and 152.1), and when it is closest. The star's size in the sky follows the distance: a far end three times the near one lets it grow and shrink to three times its size over the year. The planet is faster near its star (Kepler) |
| Star: size, colour | Its width in suns, and the colour of its light, which the sky, the ground and the moon take on |
| Sunlight, dimmer far away | How strong the star is 149.6 million km away, before the air; the sky's light follows it. *Dimmer far away*: a quarter of it at twice the distance |
| Moonlight, moon's size, month and age, stars | How bright the nights are, how large the moon looks, and when it is full |
| Turns the light | Off: the world's directional light stays as it is |
| Draws the sky | Off: the world keeps its Environment's sky and fog |

**Weather** (`sky::weather`): a preset (clear, fair, cloudy, overcast, drizzle, rain, storm, snow, blizzard, fog) sets
every value; a value changed afterwards makes it custom. After a change the weather becomes the new one within `blend`
seconds. *Show while editing* (on) has it in the editor's Scene too, with rain and snow falling; off, the sky is clear there
until the game runs. *Paused* stops it, in the game and while editing: rain and snow hang in the air, and a weather that is picked
is there at once. The wind goes on. *Makes the wind* hands its wind to the engine (`GLT::wind`), and with it to the sea, the particles, bodies and sound.

**Clouds** lie between the weather's *Base* and *Top* over the ground. *Cover* is the share of the sky they take, *Kind* what they look
like: 0 a flat layer, 0.5 heaps, 1 a storm's towers. They drift with the wind at their height, are lit by the sun or the moon,
shade the world under them, and the camera can fly into and over them. **How well they are drawn** is in the game settings (*Sky*,
*Clouds*): low, medium and high differ in the steps through a cloud and the picture's size; off gives a covered sky an even grey.

**Rain and snow** fall where the weather says so, leaning with the prevailing wind, and stop at what is over a place: a roof,
a pier, a boat's deck. They need nothing set up: whatever is drawn and opaque covers, moving things too. Glass doesn't
yet. Rain splashes where it lands, and water shows its rings. *Show cover* in the Weather draws lines on the ground around the
camera: blue where the rain lands, orange where something is over it (what has a collider; with the physics plugin).

While a world has a Sky, renderers show its surroundings in place of the Environment's (`GLT::render::forced_environment`). The
Environment itself is not changed; the brightness of the sun's disc still comes from it, its size from the star and its distance. The directional light's
direction, colour and strength **are** written into its components.

**From code:** import the plugin's modules in the game's `build.ed`
(`graph.import_modules(game, graph.dependency(std::build::local{ .path = ".../plugin/realistic_sky" }), "sky")`), then

```
world.get_mut<sky::weather>(root).preset = sky::weather_preset::storm;     // comes over `blend` seconds
world.get_mut<sky::day>(root).time = 19.5;
sky::now& n = world.resource<sky::now>();                                  // the weather and the heavens as they are now
bool dry = sky::covered(world, lantern_at);                                // whether something solid keeps the rain off a point
```

**From script graphs:** *Get component* and *Set component* with `Sky` and `Weather`.

## How it works

- **`src/almanac`:** the planet's place on its ellipse by Kepler's equation (for the Earth the sun is right to a tenth of a
  degree), the moon on the sun's path, the stars' turn.
- **`src/weather`:** the presets and the blend, a function of the time since the change: the same choices at the
  same times give the same weather, whatever the frame rate.
- **`src/air`:** what light loses on its way through the air, for the directional light's colour.
- **`src/sky`:** `sky::update`, once a pass: moves the clock (kept in f64) and writes light, surroundings and wind.
- **`src/feature` and `shader/`:** the picture, a render feature (core: `render/feature.edh`), so no renderer knows this
  plugin. Tables after Hillaire 2020, by compute: light through the air (256 x 64) and light scattered more than once
  (32 x 32) when the haze changes, the sky from the camera's height (384 x 192) when it, the haze or a light changed. The material
  `sky:atmosphere` (`domain = sky`) reads them and adds the moon with its phase and the stars. `shader/air.glsl` is shared by all.
- **`src/clouds` and `shader/clouds.glsl`:** how much cloud there is at a point: noise (a volume of 128 texels a side for the
  shape, one of 64 for the edges, both made once on the GPU) filled up as far as a map of 65 km and the weather's cover say, under a
  profile of the height that the kind decides. A view is marched with long steps until it meets cloud, short ones inside, and a
  few steps from there to the sun. The light that is scattered once or a few times follows its angle (bright rims towards the sun);
  what is scattered many times comes through as in a thick white slab, so undersides are grey and never black.
  - *The picture:* half the image's width and height, a quarter of its texels a frame (`cloud_view.comp`, after the scene's depth),
    put together with the last frames' (`cloud_settle.comp`: moved with the camera and the wind; the mean of about 16 of a texel's own samples, so thin edges hold
    still, and what this frame sees nowhere near fades out in a few frames). An image whose resolution follows the GPU budget keeps the last frames' picture.
    The renderer lays it over the scene by its distance (core: `frame_builder::lay_over`).
  - *All around:* `sky:clouds`, a table like the sky's (256 x 128; 512 x 256 where it is the picture itself, in the path tracer), a
    sixteenth of it a frame: the light around, reflections.
  - *The shade:* how much of the sun gets through to a place, laid along the light on the clouds' base, 32 km of it in 512 texels, a
    sixteenth a frame (`frame_builder::shade_sun`).
  - The passes run over a few texels while the sky is clear: their shaders are compiled when the world loads, not with the first cloud.
- **`src/fall`:** how fast rain and snow fall, which way, and how far they came (kept in f64); the entities that show them
  (*Rain*, *Snow*, *Rain far off*, *Rain splashes*: made at run time, never saved). They are there as long as the world has a
  Weather, hidden while nothing falls, so that the first drop compiles nothing.
- **The cover:** two scene views (core: `scene_view`) along the falling direction, 64 m wide every other frame and 512 m every
  sixteenth, as `sky:cover` and `sky:cover_far`: how far the rain gets. `shader/cover.glsl` has `rain_reach(p, off)` for any
  material that names those textures and `sky:state`. The direction is the prevailing wind's: a gust doesn't turn it.
- **`sky:falling` and `sky:splash`:** meshes of loose quads. `vertex()` puts every drop into a box of the world around the
  camera, so nothing is simulated and nothing is sent to the GPU per drop. Half of the drops are in a box of 16 m, half in one of 32 m.
- **The haze** of far things is the environment's fog in the sky's colour behind it (`fog_sky`). Haze thicker than 0.12 per
  km counts as fog near the ground and is left out of the tables.
- **Red is taken at 640 nm**, not the usual 680: the usual numbers make dusk purple.

## Not yet

- The weather is the same everywhere: no front to see coming, no rain that belongs to one cloud (RS5). No thin high cloud, no
  lightning in a storm's towers, no shafts of light under the clouds.
- The path tracer shows the clouds as a part of its sky: from the ground it is the same picture, but a mountain or the camera can't be in them.
- Clouds are not in the sky's own haze: it is as bright under a single large cloud as beside it.
- The times on real GPUs are not measured (the budget is in the roadmap).

## Test

`edaxc test` runs `sky_test` (no window): the sun's height at the solstices and equinoxes, the moon's phases, the blend in fine and
coarse steps, light, surroundings and wind of a world, given back when the sky goes, what falls and what shows it. Beside `forward_plus`
and `path_tracer` it also runs `picture_test`: the same world in both renderers at noon, at sunset and in rain, and in fair and covered weather, compared by numbers
(`GLT_EMULATED_RAY_TRACING=1` on a software device), then a slab over a floor in upright and in slanted rain: the dry place has to
be where the slab covers it. `GLT_SKY_PNG=<prefix>` saves the views, `GLT_SKY_PNG_SIZE=<width>` their size, `GLT_SKY_PNG_ONLY=<name>` one alone,
`GLT_SKY_PNG_FORWARD=1` Forward+ alone (more views than the test compares: clouds from under, in and over them, at sunset and at night).

`GLT_SKY_DEMO="<hour> <weather> <latitude> <day>"` gives any world a sky (with `GLT_WATER_DEMO=1`: over the sea),
`GLT_SKY_DEMO_DAY=<minutes>` lets its time run, `GLT_SKY_DEMO_PLANET="<tilt> <near end> <far end> <star's size> <red> <green> <blue> <moon's size>"`
puts it on another planet, `GLT_SKY_DEMO_COVER=1` shows the cover.

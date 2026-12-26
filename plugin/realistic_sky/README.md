# Realistic sky (`realistic_sky`)

A sky for outdoor worlds: the sun, the moon and the stars where they really are for a day, an hour and a place on Earth, or on
a planet of your own with its star; the light the air makes of them; volumetric clouds; a weather that everything reads, and others
in places of their own, seen from far away; rain and snow that know what is covered, wet ground, puddles and drips; lightning. The plan is
`docs/roadmap/realistic_sky.md`; what is here are its steps RS0 to RS4 and RS6 to RS9, RS11 without its sound, and the weather by place of RS5.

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

**Weather in one place** (*Weather area*, `sky::weather_area`, on any entity): another weather than the world's inside an area, a storm over an
island, fog in a bay. It is seen from outside: the clouds stand over the area, the rain hangs under them, lightning flashes in them. The
world needs a Sky, not a Weather (without one it is clear around the area).

| Field | Meaning |
|---|---|
| Active | Off: the weather there goes back to what it is without the area |
| Shape | *Circle* around the entity, or *Outline*: a smooth closed line through its **Outline points**, child entities that you move in the Scene. An outline without points gets six to begin with; duplicate one for more, its *Order* says where in the line it is |
| Radius, filled, ring's width | *Filled* off is a ring: only along the edge, *Ring's width* to either side |
| Transition | The meters around it over which its weather fades into the one outside |
| Transition time | How long a change takes: switched on or off, or another weather (while editing: a second at most) |
| Weather | As in Weather: a preset or values of your own |

Areas that lie over each other: those whose weathers differ by less than a tenth of what each value ranges over are **one** area; nothing adds up. Of
areas that say something else the one **changed or switched on last** counts, and takes its place over its transition time. Moving an
area or changing its shape is no such change. The order is saved with the world. Its wind is there too (`GLT::wind::at`), the world's large
wind (`prevailing`, what the clouds drift with) stays as it is. The sea is the water plugin's: it has areas of its own (*Sea area*).
A small storm doesn't tower as high as a large one: an area's clouds reach three times as far up from their base as the area reaches from its
middle at most (1.5 km at least), and get lower towards its edge. At most twelve areas are looked for in the clouds of a view, the nearest ones; they are drawn up to 64 km away.

**Clouds** lie between the weather's *Base* and *Top* over the ground. *Cover* is the share of the sky they take, *Kind* what they look
like: 0 a flat layer, 0.5 heaps, 1 a storm's towers. They drift with the wind at their height, are lit by the sun or the moon,
shade the world under them, and the camera can fly into and over them. **How well they are drawn** is in the game settings (*Sky*,
*Clouds*): low, medium and high differ in the steps through a cloud and the picture's size; off gives a covered sky an even grey.
*High clouds* are veils and feathers of ice nine kilometers up, behind everything else, with a faint ring around the sun. Between
clouds the haze shows **beams** of light (Forward+; the path tracer's haze has them by itself).

**Lightning** comes as often a minute as the weather's *Lightning* says: around the camera in the world's weather, anywhere inside an area
with its own. Nearly half of the flashes are bolts to the ground. A flash lights the clouds and the rain it is in, the haze and the world. The game
settings (*Sky*, *Lightning*) make it fainter or switch it off, for players who don't bear flashing light. `world.resource<sky::now>().thunder.flashes`
has the flashes of the moment with their places, for thunder and what they strike.

**Wet ground:** rain makes everything opaque that it reaches dark and glossy within half a minute, fills puddles on level ground in a few,
and drips from the edges of what is over dry places. Then it dries, faster in warmth, wind and sun, the puddles last. What is under a roof stays
dry. Things that move (bodies and their parts) get wet but have no puddles. Nothing has to be set up.

**Rain and snow** fall where the weather says so, leaning with the prevailing wind, and stop at what is over a place: a roof,
a pier, a boat's deck. They need nothing set up: whatever is drawn and opaque covers, moving things too. Glass doesn't
yet. Rain splashes where it lands, and water shows its rings and the drops' small crowns. *Show cover* in the Weather draws lines on the ground around the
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
sky::conditions there = sky::weather_at(world, island_at);                 // the weather of another place, areas counted
world.get_mut<sky::weather_area>(storm).active = false;                    // the storm goes, over its transition time
```

**From script graphs:** *Get component* and *Set component* with `Sky`, `Weather` and `Weather area`.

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
  - *Weather by place:* the areas are drawn into two maps around the camera (`weather_map.comp`: 16 km and 131 km wide, 512 texels each), only
    when they change or the camera has gone a kilometer. A view looks only where the world's layer or an area is, and marches there with
    steps that fit the clouds at each place. Where an area's clouds end
    their edge bulges out and in by up to 300 m and more (the weather is looked up a little beside the place), so it is a heap of heads and not a wall. An area's haze and rain
    that is thicker than the camera's own is marched with them; the camera's own is the renderer's fog.
  - *Lightning* on the clouds is a pass of its own (`cloud_flash.comp`) while there is a flash: the picture the next frames go on from never has it.
  - The passes run over a few texels while the sky is clear: their shaders are compiled when the world loads, not with the first cloud.
- **`src/fall`:** how fast rain and snow fall, which way, and how far they came (kept in f64); the entities that show them
  (*Rain*, *Snow*, *Rain far off*, *Rain splashes*, *Drips*: made at run time, never saved). They are there as long as the world has a
  Weather, hidden while nothing falls, so that the first drop compiles nothing.
- **The cover:** two scene views (core: `scene_view`) along the falling direction, 64 m wide every other frame and 512 m every
  sixteenth, as `sky:cover` and `sky:cover_far`: how far the rain gets. `shader/cover.glsl` has `rain_reach(p, off)` for any
  material that names those textures and `sky:state`. The direction is the prevailing wind's: a gust doesn't turn it.
- **`src/places`:** gathers the weather areas into a `GLT::area::field` (core: `world/area.edh`), which knows how areas mix.
- **`src/lightning`, `sky:bolt`:** when and where it flashes; a bolt is one mesh of ribbons that `vertex()` lays out from its number.
- **How wet it is** where the camera is, `sky::wetness` in `src/fall`, goes to the renderers as `frame_builder::wet_surfaces` (core), with the
  cover as what keeps dry; `make_wet` in the material contract does the rest in both of them.
- **`sky:falling` and `sky:splash`:** meshes of loose quads. `vertex()` puts every drop into a box of the world around the
  camera, so nothing is simulated and nothing is sent to the GPU per drop. Half of the drops are in a box of 16 m, half in one of 32 m.
- **The haze** of far things is the environment's fog in the sky's colour behind it (`fog_sky`). Haze thicker than 0.12 per
  km counts as fog near the ground and is left out of the tables.
- **Red is taken at 640 nm**, not the usual 680: the usual numbers make dusk purple.

## Not yet

- Weather that moves by itself: cells that grow and rain out, a schedule of storms (RS5). An area can be moved by code or an animation.
- No thunder (RS12), no snow on the ground (RS10).
- What is wet is what the camera's own weather leaves: from a dry place a far storm's ground looks dry. Puddles know nothing of a material's
  dips, only of level ground; water doesn't run down walls.
- Looking out of an area with thick haze the haze goes on beyond its edge.
- The path tracer shows the clouds as a part of its sky, where a flash lights them as if all were as far as it is: from the ground it is the same picture, but a mountain or the camera can't be in them.
- Clouds are not in the sky's own haze: it is as bright under a single large cloud as beside it.
- The times on real GPUs are not measured (the budget is in the roadmap).

## Test

`edaxc test` runs `sky_test` (no window): the sun's height at the solstices and equinoxes, the moon's phases, the blend in fine and
coarse steps, light, surroundings and wind of a world, given back when the sky goes, areas in it (where their weather is, which one counts, how slowly it changes), lightning, how the world gets wet and dries, what falls and what shows it. Beside `forward_plus`
and `path_tracer` it also runs `picture_test`: the same world in both renderers at noon, at sunset and in rain, in fair and covered weather, with a storm in one place, and on wet ground, compared by numbers
(`GLT_EMULATED_RAY_TRACING=1` on a software device), then a slab over a floor in upright and in slanted rain: the dry place has to
be where the slab covers it. `GLT_SKY_PNG=<prefix>` saves the views, `GLT_SKY_PNG_SIZE=<width>` their size, `GLT_SKY_PNG_ONLY=<name>` one alone,
`GLT_SKY_PNG_FORWARD=1` Forward+ alone (more views than the test compares: clouds from under, in and over them, at sunset and at night).

`GLT_SKY_DEMO="<hour> <weather> <latitude> <day>"` gives any world a sky (with `GLT_WATER_DEMO=1`: over the sea),
`GLT_SKY_DEMO_DAY=<minutes>` lets its time run, `GLT_SKY_DEMO_PLANET="<tilt> <near end> <far end> <star's size> <red> <green> <blue> <moon's size>"`
puts it on another planet, `GLT_SKY_DEMO_COVER=1` shows the cover, `GLT_SKY_DEMO_STORM="<m ahead of the camera> <m to its right> <radius>"` puts a storm there (a fourth word: with an outline).

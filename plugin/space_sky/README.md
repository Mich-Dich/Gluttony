# Space sky plugin

An extension plugin (no target): the sky of space for worlds that want one. It paints stars, a galactic band and
nebulae into a cube and hands it to the renderer as the world's `GLT::render::sky_cubemap`; the renderer draws it
behind everything, adds the sun's disc and glow, and fogs it like the rest.

## Using it

Give the world's own entity (**World**, at the top of the World panel's Global group) the **Space sky** component (`space_sky::starfield`, saved as `space_sky.starfield`):

| Field | What it does |
| --- | --- |
| `star_density` | How many stars (about 25 000 at 0.5): three layers, the fainter two gathering in the band |
| `star_brightness` | How bright they are (HDR: the brightest bloom) |
| `band` | How strong the galactic band is: more stars, dust lanes that dim it, a faint glow along it |
| `nebula_color`, `nebula_tint`, `nebula_brightness` | The two colours of the nebulae and how bright they are (0: none) |
| `seed` | Another number, another sky (the band's direction too) |
| `resolution` | Texels along a face side, 256 to 2048; 1024 keeps stars about a pixel wide |

The first starfield found is painted; without one the world gets no sky from this plugin. An environment
(`GLT::render::environment`) with its sky set to `provided` (the default) shows it; without an environment it shows too.

## How it works

- Each session paints on a thread of its own (a 1024 cube takes a second or two in a debug build); the old picture stays
  until the new one is done, and a starfield changed meanwhile is painted again after it.
- The nebulae and the band's glow are worked out on a coarse grid per face and blended (they change slowly); the stars
  are put in one by one, spread over the four texels around them.
- Texels are rgb9e5 (`GLT::render::pack_rgb9e5`): 4 bytes of HDR colour each, 24 MiB for a 1024 cube.
- Turned off, its component values stay in the region files as stored data and come back when it runs again. The launcher
  names the region files that use it before it is turned off (`cache/plugin_features.cfg`, written by the engine).

## Test hooks

- `GLT_SPACE_SKY=1` paints the default starfield for worlds without one.
- `GLT_SPACE_SKY_VERBOSE=1` logs how long each picture took.

`edaxc test` in `plugin/space_sky` checks the picture without a window.

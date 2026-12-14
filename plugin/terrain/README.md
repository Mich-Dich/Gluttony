# Terrain plugin

Procedural terrain from layered noise: for now the sea floor under the water plugin's ocean. An entity with a
`terrain::field` ("Field" in the Inspector) and a transform gets:

- a mesh of `resolution` × `resolution` samples over a square of `size` meters around the entity, with normals and
  vertex colours (sand, rock on the steep parts, weed in patches), drawn with the standard material;
- with `collide`, a still height field collider made from the same heights, so what moves can rest on it.

Both are made again when a field changes. The same field always makes the same ground; another `seed` makes another.

## Using it

1. It lives in the engine's plugin folder and builds with the engine; a project turns it on with `terrain` in the
   `plugins` line of its `project.edp` (see "Where it lives").
2. In the editor: a new entity, Add component › Field. Its origin is the middle of the square, and the heights are
   relative to it, so leave the entity at the water's level (y = 0) and set `height`.
3. Defaults: 512 m square, 256 samples (2 m apart), the ground around 5.5 m down and rising or sinking up to 3.5 m
   (between about 2 and 9 m deep), so you can see the bottom from the boats.

## The shape

```
hills  = fbm(p)                                         p = (x, z) / feature_size, `octaves` layers, `roughness` gain
ridged = (1 - |fbm(1.7 p + offset)|)^2 * 2 - 1          the noise folded at its zero line: sharp crests
shape  = mix(hills, ridged, ridges)
shape *= 1 - 0.75 * plains                              only where shape < 0: valleys flatten into plains
height = height + relief * shape
height = mix(height, min(edge_height, height), smoothstep(1 - edge_width, 1, distance to the middle / half the side))
```

| Field | Meaning |
|---|---|
| `size`, `resolution` | The square's side; samples across (a multiple of 8, 16 to 2048) |
| `height`, `relief` | The middle height from the entity; how far hills rise and valleys sink |
| `feature_size` | How wide the largest hills are |
| `octaves`, `roughness` | Layers of noise and how strong the smaller ones are |
| `ridges`, `plains` | Sharp ridges instead of rolling hills; flat sandy valleys |
| `seed` | Another seed, another ground |
| `edge_height`, `edge_width` | Towards the square's edge the ground slopes down to `edge_height` over `edge_width` of the square, so it fades into deep water instead of ending at a cliff |
| `sand_color`, `rock_color`, `weed_color`, `rock_slope`, `weed` | The colours, how steep the ground gets before it is rock, how much of the sand has weed |
| `collide` | A height field collider |

## Where it lives

Like the water plugin it builds wherever it is: in the engine's plugin folder (where it is now, core is `../../core`)
or in a project's `plugin/` folder (into `<project>/build/plugin`) with the engine's core from `-Dengine=<path>` or
`GLT_ENGINE_CORE`. Its modules are exported as `terrain`, so game code can make fields (`import terrain::field;`), as
Storm Keeper's harbour does for its sea floor.

```sh
cd plugin/terrain
GLT_ENGINE_CORE=/home/mich/workspace/Gluttony/core edaxc build
GLT_ENGINE_CORE=/home/mich/workspace/Gluttony/core edaxc test
```

## Files

| File | Content |
|---|---|
| `src/field.edh/.ed` | `terrain::field`, the heights, the vertices and indices, the mesh |
| `src/plugin.ed` | The plugin: the Inspector entry, each session's fields made into meshes and colliders |
| `test/terrain_test.ed` | Without a window: the heights (within the relief, by seed), the mesh (a vertex per sample, normals along the slopes, facing up) |

`GLT_TERRAIN_DEMO=1` gives a session's world without a field one (a test hook; the water demo then leaves out its own
floor).

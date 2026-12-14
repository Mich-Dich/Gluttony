# Space sky (asset pack `space_sky`)

Stars, a galactic band with dust lanes and two-coloured nebulae as the world's background, drawn on the GPU by the
renderers (forward_plus and the path tracer) from a background material. It replaces the old `space_sky` plugin: no code,
nothing to build.

## Using it

1. Copy this folder into the engine's `asset_pack/` folder, next to its `plugin/` folder:
   `build/engine/debug/asset_pack/space_sky/` (and `release/` for a release engine). The engine reads it when it starts and
   reads a changed file again while it runs.
2. In the editor, select the World and open its **Environment**: set **Sky** to `material` and pick
   **space_sky:starfield** as the **Background**.

In code:

```edax
world.get_mut<GLT::render::environment>(root).sky = GLT::render::sky_kind::material;
world.get_mut<GLT::render::environment>(root).background = std::string::from("space_sky:starfield");
```

## Files

| File | Name in the engine | What |
|---|---|---|
| `starfield.material` | `space_sky:starfield` | the background material (`domain = background`) |

Its parameters (Stars: `star_density`, `star_brightness`, `band`; Nebulae: `nebula_color`, `nebula_tint`,
`nebula_brightness`; Picture: `seed`) are the old plugin's starfield fields. The old `resolution` is now the
environment's **Background size** (texels along a cube face; 1024 keeps the stars about a texel wide). The cube is
drawn again whenever a value changes, so the sky can't animate.

A sky of your own: make an instance next to it, e.g. `red_nebulae.minst`, which becomes `space_sky:red_nebulae`:

```
instance {
    parent = "space_sky:starfield";
}

parameters {
    nebula_color = (0.6, 0.15, 0.1, 1);
    seed = 7;
}
```

An instance or material in a project's own content can name `space_sky:starfield` as its parent too.

## Worlds that used the plugin

The plugin's `space_sky.starfield` component isn't read any more: a world that has one keeps it unread (the ECS carries
unknown components along and saves them again), and it draws nothing. Set the
World's background as above and copy the starfield's values into an instance if they weren't the defaults.

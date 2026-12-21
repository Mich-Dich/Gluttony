# Gluttony changes (2026-12-21)

Written straight into `~/workspace/Gluttony`. Needs the Edax changes of the same day (`@std::optimize` as a file
annotation): build and install edaxc first. Nothing was committed.

- **Hot code optimized in debug builds.** 24 core files start with `@std::optimize{ .level = speed };`:
  `animation/` (animator, clip, graph, ik, pose, skeleton), `procmesh/` (geometry, ops, curves, edits, nodes, solid,
  sdf, collider, output, graph), `graph/` (runtime, expression, flow), `render/` (particles, shapes, follow, mesh) and
  `script/graph.ed`. The editor-facing code (procmesh component, convert, recipe, library, the material system, the
  application) stays unoptimized and steppable.
- **Whole plugins at speed** (`g.optimize_files(t, "src/**/*.ed", speed)` in their build.ed): forward_plus,
  path_tracer, water, terrain, mesh_optimizer, physics, audio, space_sky, assimp_factory. Not: editor, world,
  engine_factory. A file of them can still say `@std::optimize{ .level = none };` to be stepped through.
- **`core/tool/mode_bench.ed`** (`sh tool/mode_bench.sh` in core): animation, particles and a procedural graph timed in
  the debug build and in release.

# Gluttony changes (2026-12-20)

Written straight into `~/workspace/Gluttony`. Needs the Edax changes of the same day. Nothing was committed.

- **Class access labels:** `public:` / `private:` removed in 78 files; what the header declares is public, what only
  the `.ed` adds is private. `protected:` sections stay.
- **Raw addresses:** every `&x` / `mut &x` became `std::raw::address_of(x)` / `std::raw::address_of(mut x)`.
- **`std::log::assert` → `std::log::ensure`.**
- **Redundant `_ =`** (W4151): 1076 removed. Redundant `unsafe std::sendable`/`shareable` promises removed (W4232).
- **Type-erased registries use `std::any_ref` / `std::any_mut`** instead of raw pointers plus a type id:
  `core/src/inspect/registry`, `core/src/settings/registry`, `core/src/input/action`, `core/src/game/services.ed`,
  `plugin/editor/src/panel/inspector.ed`. The `unsafe` blocks there are gone.
- **`std::plain_bits`:** `hash_items` in `plugin/path_tracer` (`tracer.ed`, `scene/materials.ed`) is constrained with it.
  `GLT::script::plain` stays: it also allows bools, enums and padding, a different rule.
- **forward_plus GPU structs** (`plugin/forward_plus/src/frame/state.edh`): `@std::layout{ .no_implicit_padding = true }`
  and `@std::graphics::layout::block{ .rules = std430 }`; padding written as `std::padding<N>`.
  **Bug found:** `frame_globals` was 872 bytes, not a multiple of 16 under `buffer_reference_align 16`. It now ends with
  `std::padding<12>` and is 880 bytes (the comment said 848).
- **`type x = ...;`** aliases in `core/src/util/dedicated_thread.edh` (and `rvec3` in edax's jolt package).

Every Gluttony and jolt target root, test and build.ed checks with 0 errors and 0 warnings.

## SIMD (later the same day)
Release build, one thread, in the cloud; every result is the same as before, bit for bit, unless it says otherwise.
- **Distance fields** (`core/src/procmesh/sdf.ed`): the field is evaluated for 8 points at once (`distances`, f32x8),
  the grid and the normals in `sample_grid` / `field_normals` (`@std::simd::multiversion`: AVX2 where the CPU has it),
  with no allocation per sample; the surface's cells and edges are found 16 at a time from a sign row.
  A noisy rock at 2 cm: 1064 ms → 204 ms; at 5 cm: 162 ms → 39 ms. Same geometry bytes.
- **Terrain** (`plugin/terrain/src/field.ed`): `heights_of` fills rows 8 samples at a time (`heights_at`), `vertices_of`
  takes the weed noise from a row pass. 1024 × 1024 with an island: heights 218 ms → 55 ms, vertices 97 ms → 47 ms.
  `terrain_test` checks every height against `height_at` and prints the timing.
- **Texture mips** (`core/src/render/material.ed`): sRGB to linear from a 256-entry table made at compile time, a texel's
  four channels as one f32x4, linear to sRGB with the vector `pow`. Same bytes; a 2048² colour texture's chain
  about 200 ms → about 160 ms (the table did most; the rest is copying).
- **Water** (`core/src/render/water.ed`): `water_at` works on four waves at a time in f64x4 (wave data prepared once per
  sample), multiversioned. 100 000 samples of 32 waves: 233 ms → 95 ms, with two breaking trains 541 ms → 253 ms (the
  breakers stay scalar). Sums agree to 1e-15.

// The material contract: what a material's code can use and what it writes, the same in every renderer
// (core: render/material.edh). A renderer puts this text after its own declarations and before the material's
// parameter block and code, and defines the texture functions declared at the end.
//
// A material's code defines
//     void surface(surface_input i, inout surface_output o)      the surface at a point: always
//     void vertex(inout vertex_data v)                           moves vertices (wind, waves): optional
// A background material (`domain = background;` in its material block) defines only
//     void background(background_input i, inout background_output o)   the colour seen in a direction
// The renderers draw it into a cube when it changes (not every frame), so it can't animate, and they add the sun's
// disc and the fog on top of it.
// and reads its parameters through `params` (params.roughness, params.base_color_map), its switches as constants
// (`if (use_detail)` is decided when the shader is compiled). The path tracer defines PATH_TRACED, for materials that
// fake in their own code what it does by itself (reflections, light through water): `#ifdef PATH_TRACED`.

const float PI = 3.14159265358979;

// The world is cut into tiles of this many meters on each axis for the materials: camera_world is where the camera is in
// its tile, camera_tile which tile (the camera is at camera_tile * WORLD_TILE + camera_world). Positions in the shaders
// are relative to the camera, so camera_world + world_position is a world position that stays precise however far from
// the origin the camera is, for anything that repeats every WORLD_TILE meters or a fraction of it (waves, tiling)
const float WORLD_TILE = 4096.0;

// A texture parameter: an image and a sampler of the renderer's tables. Read it with sample_texture
struct texture_slot {
    uint image;
    uint sampling;               // which of the renderer's samplers (the parameter's wrap and filter)
};

// What surface() knows about the point it shades
struct surface_input {
    vec3  world_position;
    vec3  world_normal;         // the mesh's normal, normalized; on a two-sided material's back face it faces the viewer
    vec4  world_tangent;        // xyz the tangent, w the bitangent's sign; vec4(0.0) when the mesh has none
    vec2  uv;                   // the mesh's "uv"; (0, 0) when it has none
    vec4  color;                // the mesh's "color"; white when it has none
    vec3  view_direction;       // from the point to the camera, normalized
    vec2  screen_uv;            // where on the screen, 0 to 1 from the top left
    float time;                 // seconds since the renderer started
    bool  front_facing;
    vec3  camera_world;         // where the camera is in its tile of the world (0 to WORLD_TILE on each axis)
    vec3  camera_tile;          // which tile (whole numbers)
};

// What surface() decides. The renderer fills in the defaults before it calls surface()
struct surface_output {
    vec3  base_color;           // linear RGB; white
    float metallic;             // 0
    float roughness;            // 0.5
    float specular;             // 0.5: how much non-metals reflect head-on (0.5 is 4 %)
    vec3  emissive;             // light of its own, linear RGB, may be over 1; black
    float opacity;              // 1; translucent and additive materials blend by it, masked ones compare it with the cutoff
    vec3  normal;               // in tangent space: (0, 0, 1) is the mesh's own normal
    float occlusion;            // 1; how much ambient light reaches the point
    float transmission;         // 0; how much of the light it doesn't reflect goes through it, bent by `ior` (glass and
                                // water: 1). The path tracer refracts it; forward_plus ignores it (it blends by opacity)
    float ior;                  // 1.5; the index of refraction behind the surface (water 1.33, glass 1.5, diamond 2.4)
    vec3  absorption;           // black; what the inside takes of the light going through it, per metre and channel
    vec3  scattering;           // black; what the inside sends off in other directions, per metre and channel (water's
                                // blue, milk, smoke): the path tracer's light inside lit by the sun through the surface
    float translucency;         // 0; how much of its diffuse light a thin surface (a leaf, paper, a curtain) sends out of
                                // its other side instead, tinted by its colour: lit from behind it glows (path tracer)
};

// What background() knows: the direction it is asked about (world space, normalized: +y is up), the angle a texel of
// the cube it is drawn into covers (radians: what is smaller blinks and aliases; a star a texel wide is that size) and
// where the camera is, as in surface_input
struct background_input {
    vec3  direction;
    float texel_angle;
    vec3  camera_world;
    vec3  camera_tile;
};

// What background() decides: linear HDR light, may be over 1 (it blooms); black before it is called
struct background_output {
    vec3  color;
};

// What vertex() may change before the vertex is projected, in world space
struct vertex_data {
    vec3  world_position;
    vec3  world_normal;
    vec4  world_tangent;
    vec2  uv;
    vec4  color;
    float time;
    vec3  camera_world;         // as in surface_input (read only)
    vec3  camera_tile;
};

// A texel of `t` at `uv`, filtered with the parameter's sampler. sample_texture picks the mip level from the screen
// (fragments only); sample_texture_level takes it, so vertex() can read textures too
vec4 sample_texture(texture_slot t, vec2 uv);
vec4 sample_texture_level(texture_slot t, vec2 uv, float level);

// The size of `t`'s first mip level in texels
vec2 texture_size(texture_slot t);

// What the renderer traced for this fragment of glass or water (o.transmission > 0 in the path tracer's eyes): the light
// of the surface its mirror reflection meets (the boat, the coast: lit, not the sky or other water), when forward_plus's
// ray traced reflections are on and this fragment is the surface traced. False otherwise (the reflection meets the sky
// or a wave; the path tracer reflects by itself; vertex(); other renderers): the material shows its own idea of what it
// reflects then
bool traced_reflection(surface_input i, out vec3 light);

// The same, weighed: how much of this fragment's mirror reflection meets a surface (0 to 1) and that surface's light,
// both taken over the traced reflections of the same glass or water around the fragment. A material mixes its own
// reflection with `light` by it (mix(own, light, share)), so the edge of what is reflected fades over a few pixels and
// rippled water shows a steady, soft reflection where single pixels would flicker between it and the sky. 0 where
// traced_reflection is false
float traced_reflection_share(surface_input i, out vec3 light);

// A tangent-space normal from a normal map's texel (0 to 1 becomes -1 to 1), its slope scaled by `strength`
vec3 unpack_normal(vec4 texel, float strength) {
    vec3 n = texel.xyz * 2.0 - 1.0;
    n.xy *= strength;
    return normalize(vec3(n.xy, max(n.z, 1e-3)));
}

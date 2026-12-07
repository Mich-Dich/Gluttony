// The material contract: what a material's code can use and what it writes, the same in every renderer
// (core: render/material.edh). A renderer puts this text after its own declarations and before the material's
// parameter block and code, and defines the texture functions declared at the end.
//
// A material's code defines
//     void surface(surface_input i, inout surface_output o)      the surface at a point: always
//     void vertex(inout vertex_data v)                           moves vertices (wind, waves): optional
// and reads its parameters through `params` (params.roughness, params.base_color_map), its switches as constants
// (`if (use_detail)` is decided when the shader is compiled).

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

// A tangent-space normal from a normal map's texel (0 to 1 becomes -1 to 1), its slope scaled by `strength`
vec3 unpack_normal(vec4 texel, float strength) {
    vec3 n = texel.xyz * 2.0 - 1.0;
    n.xy *= strength;
    return normalize(vec3(n.xy, max(n.z, 1e-3)));
}

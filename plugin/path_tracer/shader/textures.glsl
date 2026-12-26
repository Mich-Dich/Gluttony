// The material contract's texture functions: every texture and sampler in one bindless set (set 0), indexed by a
// texture_slot of the material's parameters. Rays have no screen derivatives: sample_texture reads the level of the ray
// cone's footprint (Akenine-Möller et al. 2019), which the hit shader works out before it calls surface()

layout(set = 0, binding = 0) uniform texture2D bound_textures[];
layout(set = 0, binding = 2) uniform sampler bound_samplers[];

// log2 of the footprint's size per texel of a 1 x 1 texture at this hit; a texture of w x h texels adds 0.5 log2(w h)
float pt_footprint = 0.0;

// (the same binding: every image is in one table, whatever its shape)
layout(set = 0, binding = 0) uniform texture3D bound_volumes[];
layout(set = 0, binding = 0) uniform textureCube bound_cubes[];

vec4 sample_volume(texture_slot t, vec3 at, float level) {
    return textureLod(sampler3D(bound_volumes[nonuniformEXT(t.image)], bound_samplers[nonuniformEXT(t.sampling)]), at, level);
}

vec4 sample_cube(texture_slot t, vec3 direction, float level) {
    return textureLod(samplerCube(bound_cubes[nonuniformEXT(t.image)], bound_samplers[nonuniformEXT(t.sampling)]), direction, level);
}

vec4 sample_texture_level(texture_slot t, vec2 uv, float level) {
    return textureLod(sampler2D(bound_textures[nonuniformEXT(t.image)], bound_samplers[nonuniformEXT(t.sampling)]), uv, level);
}

vec2 texture_size(texture_slot t) {
    return vec2(textureSize(sampler2D(bound_textures[nonuniformEXT(t.image)], bound_samplers[nonuniformEXT(t.sampling)]), 0));
}

bool traced_reflection(surface_input i, out vec3 light) {
    light = vec3(0.0);
    return false;
}

float traced_reflection_share(surface_input i, out vec3 light) {
    light = vec3(0.0);
    return 0.0;
}

float texture_level(texture_slot t, vec2 uv) {
    vec2 size = texture_size(t);
    return max(pt_footprint + 0.5 * log2(max(size.x * size.y, 1.0)), 0.0);
}

vec4 sample_texture(texture_slot t, vec2 uv) {
    return sample_texture_level(t, uv, texture_level(t, uv));
}

// The material contract's texture functions: every texture and sampler of the renderer in one bindless set (set 0),
// indexed by a texture_slot of the material's parameters.

layout(set = 0, binding = 0) uniform texture2D bound_textures[];
layout(set = 0, binding = 2) uniform sampler bound_samplers[];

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

vec4 sample_texture(texture_slot t, vec2 uv) {
#ifdef STAGE_FRAGMENT
    return texture(sampler2D(bound_textures[nonuniformEXT(t.image)], bound_samplers[nonuniformEXT(t.sampling)]), uv);
#else
    return sample_texture_level(t, uv, 0.0);
#endif
}

float texture_level(texture_slot t, vec2 uv) {
#ifdef STAGE_FRAGMENT
    return max(textureQueryLod(sampler2D(bound_textures[nonuniformEXT(t.image)], bound_samplers[nonuniformEXT(t.sampling)]), uv).y, 0.0);
#else
    return 0.0;
#endif
}

vec2 texture_size(texture_slot t) {
    return vec2(textureSize(sampler2D(bound_textures[nonuniformEXT(t.image)], bound_samplers[nonuniformEXT(t.sampling)]), 0));
}

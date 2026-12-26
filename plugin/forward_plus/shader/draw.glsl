// The push constants of every draw (mesh.vert, depth.frag, forward.frag): 32 bytes. A draw's model matrix and material
// are its instance's; the vertex shader finds the instance through the draw's info at gl_InstanceIndex (the first
// instance its command or call gave) and passes its number on, so the fragment shaders read the same instance. The
// material's parameter block is read through `params`, which main() sets.

const uint DRAW_UNLIT = 1u;     // points and lines: base colour plus emissive, unlit
const uint DRAW_MOVES = 4u;     // it moves by itself (a body, or a part of one): no puddles stand on it
const uint DRAW_SKINNED = 2u;   // `skin` holds the matrices of the joints its vertices name

// A skin's matrices: three rows each, joint after joint
layout(buffer_reference, std430, buffer_reference_align = 16) readonly buffer skin_matrices {
    vec4 rows[];
};

struct draw_instance {
    mat4 model;
    material_parameters material;
    uint flags;
    float alpha_cutoff;         // masked materials: the least opacity drawn
    skin_matrices skin;
    uvec2 skin_padding;
};

layout(buffer_reference, std430, buffer_reference_align = 16) readonly buffer instance_list {
    draw_instance items[];
};

// What a command draws: its instance, and what debug views colour it by (level << 24 | cluster or instance)
struct draw_info {
    uint instance;
    uint debug;
};

layout(buffer_reference, std430, buffer_reference_align = 8) readonly buffer info_list {
    draw_info items[];
};

layout(push_constant, std430) uniform draw_constants {
    frame_data frame;
    cluster_data clusters;
    instance_list instances;
    info_list infos;
} pc;

// The contract's wind_at
vec3 wind_at(vec3 world_position) {
    return wind_over(pc.frame.wind, world_position);
}

// The contract's sky_light: a sky material's light, where it is bound (common.glsl)
#ifdef SKY_LIGHT_BOUND
const float SKY_BLURRED_MIPS = 5.0;     // forward_plus::sky_blurred_mips

bool sky_light(vec3 direction, float roughness, out vec3 light) {
    light = vec3(0.0);
    if (pc.frame.sky.y < 0.5) {
        return false;
    }
    light = textureLod(sky_blurred, direction, clamp(roughness, 0.0, 1.0) * (SKY_BLURRED_MIPS - 1.0)).rgb * pc.frame.sky.z;
    return true;
}
#else
bool sky_light(vec3 direction, float roughness, out vec3 light) {
    light = vec3(0.0);
    return false;
}
#endif

// The contract's traced_reflection_share: the path tracer's texels for the glass or water around this fragment (after
// the opaque texels in frame.traced; a texel's distance is the glass' or water's, positive where its reflection met a
// surface, negative where it met none). Over the texels up to two away whose surface is the fragment's, nearer ones
// weighing more: the share whose reflection met a surface, and those surfaces' light. A texel's surface is the
// fragment's when the two lie within a hundredth of their distance (and 3 cm) of each other across the surface, the
// slope of the surface let in. Across it, not along the view: a view that grazes the water goes many meters further
// for a wave a few centimeters lower, so along the view the same surface would count as another one at a low angle
// whenever the two renderers' waves differ a little
float traced_reflection_share(surface_input i, out vec3 light) {
    light = vec3(0.0);
#ifdef STAGE_FRAGMENT
    frame_data f = pc.frame;
    if ((f.traced_flags & TRACED_REFLECTIONS) == 0u) {
        return 0.0;
    }
    float distance = length(i.world_position - f.camera_position.xyz);
    uvec2 size = uvec2(f.traced_width, max(f.traced_height, 1u));
    vec2 share = vec2(size) / f.screen.xy;
    // the fragment among the texels, and how much further a texel's surface is per texel away from it
    vec2 p = gl_FragCoord.xy * share - 0.5;
    ivec2 middle = ivec2(floor(p + 0.5));
    float per_texel = fwidth(distance) / min(share.x, share.y);
    float slack = (0.01 * distance + 0.03) / clamp(abs(dot(i.world_normal, i.view_direction)), 0.05, 1.0);
    uint plane = size.x * size.y;
    float surface = 0.0;
    float met = 0.0;
    for (int y = -2; y <= 2; y++) {
        for (int x = -2; x <= 2; x++) {
            ivec2 q = middle + ivec2(x, y);
            if (any(lessThan(q, ivec2(0))) || any(greaterThanEqual(q, ivec2(size)))) {
                continue;
            }
            vec2 off = vec2(q) - p;
            uvec4 texel = f.traced.items[plane + uint(q.y) * size.x + uint(q.x)];
            float traced = uintBitsToFloat(texel.w);
            if (traced == 0.0 || abs(abs(traced) - distance) > slack + per_texel * (length(off) + 0.5)) {
                continue;
            }
            float weight = exp(-dot(off, off) * 0.3);
            surface += weight;
            if (traced > 0.0) {
                light += vec3(unpackHalf2x16(texel.x), unpackHalf2x16(texel.y).x) * weight;
                met += weight;
            }
        }
    }
    if (met <= 0.0) {
        return 0.0;
    }
    light /= met;
    return met / surface;
#else
    return 0.0;
#endif
}

// The contract's traced_reflection: true where most of the fragment's reflection meets a surface
bool traced_reflection(surface_input i, out vec3 light) {
    return traced_reflection_share(i, light) >= 0.5;
}

// The colours of the debug views: std::geometry::level_color and cluster_color, the same hash and hues
vec3 debug_hue(float h) {
    return clamp(vec3(abs(h * 6.0 - 3.0) - 1.0, 2.0 - abs(h * 6.0 - 2.0), 2.0 - abs(h * 6.0 - 4.0)), 0.0, 1.0);
}

vec3 level_color(uint level) {
    return debug_hue(fract(float(level) * 0.618034)) * 0.8 + 0.1;
}

vec3 cluster_color(uint index) {
    uint h = index * 747796405u + 2891336453u;
    h = ((h >> ((h >> 28u) + 4u)) ^ h) * 277803737u;
    h = (h >> 22u) ^ h;
    return debug_hue(float(h & 0xffffu) / 65535.0) * 0.75 + 0.15;
}

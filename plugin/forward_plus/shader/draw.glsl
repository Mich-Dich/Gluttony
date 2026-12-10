// The push constants of every draw (mesh.vert, depth.frag, forward.frag): 32 bytes. A draw's model matrix and material
// are its instance's; the vertex shader finds the instance through the draw's info at gl_InstanceIndex (the first
// instance its command or call gave) and passes its number on, so the fragment shaders read the same instance. The
// material's parameter block is read through `params`, which main() sets.

const uint DRAW_UNLIT = 1u;     // points and lines: base colour plus emissive, unlit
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

// The contract's traced_reflection: the path tracer's texel for this fragment's glass or water (after the opaque texels
// in frame.traced), where its distance is the fragment's
bool traced_reflection(surface_input i, out vec3 light) {
    light = vec3(0.0);
#ifdef STAGE_FRAGMENT
    frame_data f = pc.frame;
    if ((f.traced_flags & TRACED_REFLECTIONS) == 0u) {
        return false;
    }
    ivec2 pixel = ivec2(gl_FragCoord.xy);
    uint pixels = f.traced_width * uint(f.screen.y);
    uvec4 texel = f.traced.items[pixels + uint(pixel.y) * f.traced_width + uint(pixel.x)];
    float traced = uintBitsToFloat(texel.w);
    float distance = length(i.world_position - f.camera_position.xyz);
    if (traced <= 0.0 || abs(traced - distance) > 0.01 * distance + 0.03) {
        return false;
    }
    light = vec3(unpackHalf2x16(texel.x), unpackHalf2x16(texel.y).x);
    return true;
#else
    return false;
#endif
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

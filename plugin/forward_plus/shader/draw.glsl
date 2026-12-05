// The push constants of every draw (mesh.vert, depth.frag, forward.frag): 32 bytes. A draw's model matrix and material
// are its instance's; the vertex shader finds the instance through the draw's info at gl_InstanceIndex (the first
// instance its command or call gave) and passes its number on, so the fragment shaders read the same instance. The
// material's parameter block is read through `params`, which main() sets.

const uint DRAW_UNLIT = 1u;     // points and lines: base colour plus emissive, unlit

struct draw_instance {
    mat4 model;
    material_parameters material;
    uint flags;
    float alpha_cutoff;         // masked materials: the least opacity drawn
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

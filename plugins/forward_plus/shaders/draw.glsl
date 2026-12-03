// The push constants of every draw (mesh.vert, depth.frag, forward.frag): 120 bytes

const uint DRAW_UNLIT = 1u;     // points and lines: their colour as it is

layout(push_constant, std430) uniform draw_constants {
    mat4 model;
    vec4 base_color;
    vec4 emissive_roughness;    // emissive RGB, roughness
    float metallic;
    uint flags;
    frame_data frame;
    cluster_data clusters;
} pc;

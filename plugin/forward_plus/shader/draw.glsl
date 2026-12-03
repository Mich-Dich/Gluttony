// The push constants of every draw (mesh.vert, depth.frag, forward.frag): 96 bytes. The material's parameter block is
// read through `params`, which main() sets from `material`.

const uint DRAW_UNLIT = 1u;     // points and lines: base colour plus emissive, unlit

layout(push_constant, std430) uniform draw_constants {
    mat4 model;
    frame_data frame;
    cluster_data clusters;
    material_parameters material;
    uint flags;
    float alpha_cutoff;         // masked materials: the least opacity drawn
} pc;

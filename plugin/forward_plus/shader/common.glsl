// What every shader of the Forward+ renderer shares: the frame's data, the lights and the clusters. The renderer puts
// "#version", the extensions, its #defines and (draw shaders) the material contract before this text; then come
// textures.glsl, the material, draw.glsl and the shader's own text.

// The most lights one cluster lists; more are dropped (the heatmap shows the cluster as full)
const uint MAX_LIGHTS_PER_CLUSTER = 128u;

const uint LIGHT_POINT = 0u;
const uint LIGHT_SPOT = 1u;
const uint LIGHT_DIRECTIONAL = 2u;

// A light in world space: position and range, colour times intensity, direction (where the light goes) and kind, and
// the cosines of a spot's outer and inner half angles
struct light {
    vec4 position_range;
    vec4 color_intensity;
    vec4 direction_kind;
    vec4 cone;
};

layout(buffer_reference, std430, buffer_reference_align = 16) readonly buffer light_list {
    light items[];
};

// The frame: the camera, the cluster grid and the lights (directional ones first). Written by the CPU every frame
layout(buffer_reference, std430, buffer_reference_align = 16) readonly buffer frame_data {
    mat4 view;
    mat4 projection;
    mat4 view_projection;
    mat4 inverse_projection;
    vec4 camera_position;
    uvec4 grid;                 // clusters across, down, deep; the tile size in pixels
    vec4 screen;                // width, height, 1 / width, 1 / height
    vec4 depth_slicing;         // near, far, slices / log(far / near), slices * log(near) / log(far / near)
    uint light_count;
    uint directional_count;
    uint view_mode;             // 0 lit, 1 light complexity, 2 base colour, 3 normals
    float exposure;
    vec4 ambient;
    light_list lights;
    float time;                 // seconds since the renderer was attached
};

// Per cluster the number of lights that touch it, then per cluster MAX_LIGHTS_PER_CLUSTER light indices
layout(buffer_reference, std430, buffer_reference_align = 4) buffer cluster_data {
    uint values[];
};

uint cluster_total(frame_data f) {
    return f.grid.x * f.grid.y * f.grid.z;
}

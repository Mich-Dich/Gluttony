// What every shader of the Forward+ renderer shares: the frame's data, the lights and the clusters. The renderer puts
// "#version", the extensions, its #defines and (draw shaders) the material contract before this text; then come
// textures.glsl, the material, draw.glsl and the shader's own text.

// The most lights one cluster lists; more are dropped (the heatmap shows the cluster as full)
const uint MAX_LIGHTS_PER_CLUSTER = 128u;

const uint LIGHT_POINT = 0u;
const uint LIGHT_SPOT = 1u;
const uint LIGHT_DIRECTIONAL = 2u;

// A light in world space: position and range, colour times intensity, direction (where the light goes) and kind, the
// cosines of a spot's outer and inner half angles, and its shadow: its first shadow view (-1: none) and how many
struct light {
    vec4 position_range;
    vec4 color_intensity;
    vec4 direction_kind;
    vec4 cone;
    vec4 shadow;
};

// A view of the shadow atlas (forward_plus::shadow_view): where in the atlas, how a (camera relative) world position
// gets there, the light's position and whether the view is a perspective one, a texel's size (at distance 1 for a
// perspective view), the view distance a cascade covers up to and the filter's radius in texels
struct shadow_view {
    mat4 view_projection;
    vec4 rect;
    vec4 position;
    float texel;
    float split;
    float softness;
    float pad;
};

layout(buffer_reference, std430, buffer_reference_align = 16) readonly buffer shadow_list {
    shadow_view items[];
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
    uint view_mode;             // 0 lit, 1 light complexity, 2 base colour, 3 normals, 4 wireframe, 5 uv checker, 6 triangles, 7 detail level, 8 clusters, 9 ambient occlusion
    float exposure;
    vec4 ambient;
    light_list lights;
    float time;                 // seconds since the renderer was attached
    uint forced_level;          // every mesh at this level of detail (0xffffffff: by its size)
    float error_scale;          // multiplies the errors clusters may show
    uint use_occlusion;         // 1: the forward pass reads the ambient occlusion
    shadow_list shadows;        // the shadow views
    uint shadow_count;
    uint shadow_pad;
    uint shadow_pad_1;
    uint shadow_pad_2;
    vec4 ambient_below;         // the ambient light from below (`ambient`: from above)
    vec4 sky;                   // x: 1 when the sky cube is drawn (0: the clear colour)
    vec4 sky_pad_1;
    vec4 sky_pad_2;
    vec4 sun;                   // cos of the disc's half size, its brightness, its light (-1: none)
    vec4 fog_color;             // rgb, density
    vec4 fog;                   // height, falloff, start, scattering
};

// The fog between the camera and `p` (camera relative): how much of what is there it hides (0 to 1) and its colour.
// Its density is fog_color.w at the fog's height and falls off exponentially above it (fog.y per meter; 0: the same
// everywhere), integrated along the ray from fog.z meters on (Quilez's closed form). Looking towards the first
// directional light it glows with that light (fog.w). fog.x is the fog's height relative to the camera
float fog_amount(frame_data f, vec3 p, out vec3 fog_rgb) {
    fog_rgb = f.fog_color.rgb;
    float density = f.fog_color.w;
    if (density <= 0.0) {
        return 0.0;
    }
    float dist = length(p);
    float inside = max(dist - f.fog.z, 0.0);
    if (inside <= 0.0) {
        return 0.0;
    }
    vec3 dir = p / max(dist, 1e-5);
    float falloff = f.fog.y;
    float start_y = dir.y * (dist - inside);                    // where the ray enters the fog, relative to the camera
    float optical;
    if (falloff <= 0.0) {
        optical = density * inside;
    } else {
        float rise = dir.y * inside;
        float base = density * exp(-falloff * (start_y - f.fog.x));
        float k = falloff * rise;
        optical = base * inside * (abs(k) > 1e-4 ? (1.0 - exp(-k)) / k : 1.0);
    }
    if (f.directional_count > 0u && f.fog.w > 0.0) {
        light l = f.lights.items[0];
        float phase = pow(max(dot(dir, -l.direction_kind.xyz), 0.0), 8.0);
        fog_rgb += l.color_intensity.rgb * 0.05 * phase * f.fog.w;
    }
    return clamp(1.0 - exp(-max(optical, 0.0)), 0.0, 1.0);
}

// Per cluster the number of lights that touch it, then per cluster MAX_LIGHTS_PER_CLUSTER light indices
layout(buffer_reference, std430, buffer_reference_align = 4) buffer cluster_data {
    uint values[];
};

uint cluster_total(frame_data f) {
    return f.grid.x * f.grid.y * f.grid.z;
}

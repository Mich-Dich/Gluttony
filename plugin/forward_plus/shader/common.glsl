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

// The path tracer's lighting texels (path_tracer::lighting_texel, 16 bytes), one per pixel (then one per pixel of the
// glass and water in front: their reflection, rgb, and their distance)
layout(buffer_reference, std430, buffer_reference_align = 16) readonly buffer traced_list {
    uvec4 items[];
};

const uint TRACED_SHADOWS = 1u;         // the sun's light is the traced one (path_tracer::lighting_shadows)
const uint TRACED_REFLECTIONS = 2u;     // smooth surfaces reflect what the traced texel holds
const uint TRACED_CAUSTICS = 4u;        // the traced sun's light holds the waves' caustics (up to traced_reach)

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
    vec4 camera_world;          // xyz: where the camera is in its tile of the world (the materials' camera_world)
    vec4 camera_tile;           // xyz: which tile (WORLD_TILE meters on each axis)
    vec4 sun;                   // cos of the disc's half size, its brightness, its light (-1: none)
    vec4 fog_color;             // rgb, density
    vec4 fog;                   // height, falloff, start, scattering
    vec4 water_level;           // the level relative to the camera, 1 with water, 1 when the camera is under it, caustics
    vec4 water_area;            // the square's center relative to the camera (x, z), half its side
    vec4 water_absorption;      // rgb per meter
    vec4 water_scatter;         // rgb: the colour of deep water
    vec4 water_shape;           // the crests' lean (chop), how many water_waves, the sum of their heights (m: the most
                                // they lift the surface above the level)
    vec4 water_waves[16];       // n.x, n.z (radians per meter), height (m), phase at the camera (rad)
    traced_list traced;         // the path tracer's lighting of this frame's pixels (TRACED_* in traced_flags), then
                                // with TRACED_REFLECTIONS one more each for the glass and water in front
    uint traced_flags;          // 0: none
    uint traced_width;          // its pixels across
    float traced_reach;         // with traced caustics: how far from the camera (x or z, m) they reach
};

// The path tracer's lighting of a pixel (path_tracer::lighting_texel): the sun's light reaching the pixel's first opaque
// surface, what that surface reflects, and the surface's distance from the camera (negative: nothing reflected; 0: no
// surface). `distance` is the fragment's: the texel is the fragment's only where the traced surface is that far (a
// surface in front of it, glass or water, has its own). False without one
bool traced_at(frame_data f, ivec2 pixel, float distance, out vec3 sun, out vec3 reflection, out bool reflects) {
    sun = vec3(1.0);
    reflection = vec3(0.0);
    reflects = false;
    if (f.traced_flags == 0u) {
        return false;
    }
    uvec4 texel = f.traced.items[uint(pixel.y) * f.traced_width + uint(pixel.x)];
    float traced = uintBitsToFloat(texel.w);
    float away = abs(traced);
    if (away <= 0.0 || abs(away - distance) > 0.01 * distance + 0.03) {
        return false;
    }
    vec2 a = unpackHalf2x16(texel.x);
    vec2 b = unpackHalf2x16(texel.y);
    vec2 c = unpackHalf2x16(texel.z);
    sun = vec3(a, b.x);
    reflection = vec3(b.y, c);
    reflects = traced > 0.0;
    return true;
}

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

// ---- water: the body of water nearest the camera (frame.water_*, GLT::render::water_volumes) ----------------------

bool water_on(frame_data f) {
    return f.water_level.y > 0.5;
}

bool camera_under_water(frame_data f) {
    return f.water_level.z > 0.5;
}

// Whether `p` (camera relative, x and z) is over the water's square
bool over_water(frame_data f, vec2 p) {
    return all(lessThan(abs(p - f.water_area.xy), vec2(f.water_area.z)));
}

// The water's surface over `p` (camera relative, x and z): its height relative to the camera, with the waves. The
// crests lean (chop), so the point of the surface over `p` came from beside it: found in a few steps
float water_surface(frame_data f, vec2 p) {
    int count = min(int(f.water_shape.y), 16);
    float chop = f.water_shape.x;
    vec2 from = p;
    for (int step = 0; step < 3 && chop > 0.0; step++) {
        vec2 moved = vec2(0.0);
        for (int i = 0; i < count; i++) {
            vec4 w = f.water_waves[i];
            vec2 k = w.xy;
            float kl = max(length(k), 1e-6);
            moved -= (k / kl) * (chop * w.z * sin(dot(k, from) + w.w));
        }
        from = p - moved;
    }
    float height = 0.0;
    for (int i = 0; i < count; i++) {
        vec4 w = f.water_waves[i];
        height += w.z * cos(dot(w.xy, from) + w.w);
    }
    return f.water_level.x + height;
}

// The water's surface over `p` (camera relative) where `p` can be under it, for water_depth_from and water_path_from:
// the waves lift it no more than water_shape.z over the level, so a point higher than that is above it without
// working the waves out. -1e30 (far below everything) there, without water, and beside the square while the camera is
// above the water (water_path_from looks at the surface beside the square only from under it)
float water_surface_near(frame_data f, vec3 p) {
    if (!water_on(f) || p.y >= f.water_level.x + f.water_shape.z) {
        return -1e30;
    }
    if (!camera_under_water(f) && !over_water(f, p.xz)) {
        return -1e30;
    }
    return water_surface(f, p.xz);
}

// How many meters `p` (camera relative) is under the water's surface (0: above it or beside the square), the surface
// over it being `surface` (water_surface_near)
float water_depth_from(frame_data f, vec3 p, float surface) {
    if (!water_on(f) || !over_water(f, p.xz)) {
        return 0.0;
    }
    return max(surface - p.y, 0.0);
}

float water_depth(frame_data f, vec3 p) {
    return water_depth_from(f, p, water_surface_near(f, p));
}

// How far along `dir` (from the camera) the ray meets the surface: from where it meets the level, moved to the waves
// in two steps
float water_crossing(frame_data f, vec3 dir) {
    float t = f.water_level.x / dir.y;
    for (int step = 0; step < 2; step++) {
        t = max(water_surface(f, dir.xz * t) / dir.y, 0.0);
    }
    return t;
}

// How far the ray from the camera to `p` (camera relative) goes through water: under the surface the camera sees
// through water until the ray comes up through the level; above it, from where the ray goes down through the level.
// `surface` the surface over `p` (water_surface_near)
float water_path_from(frame_data f, vec3 p, float surface) {
    if (!water_on(f)) {
        return 0.0;
    }
    float dist = length(p);
    vec3 dir = p / max(dist, 1e-6);
    if (camera_under_water(f)) {
        if (dir.y > 1e-5 && p.y > surface) {
            return min(dist, water_crossing(f, dir));
        }
        return dist;
    }
    if (!over_water(f, p.xz) || p.y >= surface) {
        return 0.0;
    }
    float enter = dir.y < -1e-5 ? min(water_crossing(f, dir), dist) : 0.0;
    return max(dist - enter, 0.0);
}

float water_path(frame_data f, vec3 p) {
    return water_path_from(f, p, water_surface_near(f, p));
}

// `color` seen through `path` meters of water: absorbed (red first), and the water's own colour where it is thick
vec3 through_water(frame_data f, vec3 color, float path) {
    vec3 t = exp(-f.water_absorption.rgb * path);
    return color * t + f.water_scatter.rgb * (1.0 - t);
}

// The pattern of light the waves focus on what is under the surface (0 to about 1): the edges of moving cells, two
// sizes; `p` a world position (x, z, meters), repeating every 4096 m
float water_caustics(vec2 p, float time) {
    float c = 0.0;
    float scale = 0.55;
    for (int layer = 0; layer < 2; layer++) {
        vec2 q = p * scale + vec2(float(layer) * 17.3, float(layer) * 5.1);
        q += 0.35 * vec2(sin(q.y * 0.9 + time * 0.7), sin(q.x * 0.8 - time * 0.6));     // bent, not straight cells
        vec2 cell = floor(q);
        vec2 inside = q - cell;
        float first = 8.0;
        float second = 8.0;
        for (int y = -1; y <= 1; y++) {
            for (int x = -1; x <= 1; x++) {
                vec2 at = cell + vec2(x, y);
                vec2 wrapped = mod(at, 4096.0 * scale);
                uint h = uint(int(wrapped.x)) * 1597334677u ^ uint(int(wrapped.y)) * 3812015801u ^ uint(layer) * 2798796415u;
                h = (h ^ (h >> 16)) * 2246822519u;
                vec2 jitter = vec2(float(h & 0xffffu), float(h >> 16)) / 65535.0;
                vec2 point = vec2(x, y) + 0.5 + 0.4 * sin(time * (0.6 + 0.4 * float(layer)) + jitter * 6.2831);
                float d = length(point - inside);
                if (d < first) {
                    second = first;
                    first = d;
                } else if (d < second) {
                    second = d;
                }
            }
        }
        c += pow(clamp(1.0 - (second - first) * 2.2, 0.0, 1.0), 5.0) * (layer == 0 ? 1.0 : 0.5);
        scale *= 2.3;
    }
    return c * 0.7;
}

// Per cluster the number of lights that touch it, then per cluster MAX_LIGHTS_PER_CLUSTER light indices
layout(buffer_reference, std430, buffer_reference_align = 4) buffer cluster_data {
    uint values[];
};

uint cluster_total(frame_data f) {
    return f.grid.x * f.grid.y * f.grid.z;
}

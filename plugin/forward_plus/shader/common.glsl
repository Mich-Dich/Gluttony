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
    vec4 sky;                   // x: 1 when a sky is drawn (0: the clear colour), y: 1 when it lights the world (a sky
                                // material: its light in place of `ambient` and `ambient_below`), z: how strongly, w: how much of the fog's colour is its light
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
                                // they lift the surface above the level), how many water_ripples
    vec4 water_waves[16];       // n.x, n.z (radians per meter), height (m), phase at the camera (rad)
    vec4 water_ripples[64];     // the same of the small waves that focus the light (the caustics), the longest first
    vec4 water_stirred[4];      // the stirred water's rectangles, the finest first (water_stirred_count of them): the
                                // center relative to the camera (x, z), the side along its x (m), the share of that
                                // side over which it gives way at its edge
    vec4 water_stirred_turn[4]; // how each lies: its x along this of the world's x and z (1, 0: not turned), its side
                                // along its z (m), the share of that side over which it gives way
    uint water_stirred_images[4]; // each one's texture (how the water rises along x in green and along z in blue, 128
                                // level, 127 more a slope of 1) in the bindless table
    traced_list traced;         // the path tracer's lighting of this frame's pixels (TRACED_* in traced_flags), then
                                // with TRACED_REFLECTIONS one more each for the glass and water in front
    uint traced_flags;          // 0: none
    uint traced_width;          // its texels across (the image's pixels, or fewer: traced at a share of the resolution)
    float traced_reach;         // with traced caustics: how far from the camera (x or z, m) they reach
    uint traced_height;         // its texels down
    uint water_stirred_count;   // how many squares of stirred water there are,
    uint water_stirred_sampling; // and the sampler their textures are read with
    vec4 air;                   // x: 1 when a render feature lays something over the picture, y: 1 when one shades the
                                // first directional light, under z, not over w (m over the camera)
    vec4 shade_across;          // where a point is in that shade's texture (it repeats): u, v
    vec4 shade_down;
    wind_field wind;            // the world's wind (the contract's wind_at)
    wet_world wet;              // what rain leaves on surfaces (the contract's make_wet)
    vec4 beams;                 // of the shade on the first directional light: how much of its pattern shows in the haze, the
                                // light it lets through on average
    vec4 viewer;                // who looks (the contract's vertex_data.viewer): the camera, a shadow view's light
};

// The traced texels of a fragment at `at` (gl_FragCoord.xy), `distance` from the camera: `count` of them (1 when every
// pixel has its own texel; else the 4 around it, the rays being traced at a share of the resolution), each with its
// place in a plane of texels and its weight. `slack` is how far a texel's surface may be from `distance` to be the
// fragment's: `slope` (the distance's change over a pixel: the caller's fwidth) lets the next texel's place on a
// slanted surface in
void traced_texels(frame_data f, vec2 at, float distance, float slope, out uint places[4], out float weights[4], out int count,
        out float slack) {
    uvec2 size = uvec2(f.traced_width, max(f.traced_height, 1u));
    slack = 0.01 * distance + 0.03;
    if (vec2(size) == f.screen.xy) {
        ivec2 pixel = ivec2(at);
        places[0] = uint(pixel.y) * size.x + uint(pixel.x);
        weights[0] = 1.0;
        count = 1;
        return;
    }
    vec2 share = vec2(size) / f.screen.xy;
    slack += slope * 1.5 / min(share.x, share.y);
    vec2 p = at * share - 0.5;
    ivec2 base = ivec2(floor(p));
    vec2 w = p - vec2(base);
    for (int k = 0; k < 4; k++) {
        ivec2 q = clamp(base + ivec2(k & 1, k >> 1), ivec2(0), ivec2(size) - 1);
        places[k] = uint(q.y) * size.x + uint(q.x);
        // (never nothing: a fragment on a texel's corner still takes the others when its own isn't its surface)
        weights[k] = ((k & 1) == 0 ? 1.0 - w.x : w.x) * ((k >> 1) == 0 ? 1.0 - w.y : w.y) + 0.02;
    }
    count = 4;
}

// The path tracer's lighting of a fragment (path_tracer::lighting_texel): the sun's light reaching the first opaque
// surface there, what that surface reflects, and the surface's distance from the camera (negative: nothing reflected;
// 0: no surface). `at` is gl_FragCoord.xy, `distance` the fragment's and `slope` its change over a pixel (fwidth): only
// texels whose traced surface is that far are the fragment's (a surface in front of it, glass or water, has its own;
// traced at a share of the resolution, the texels around the fragment are weighed by how near they are). False
// without one. `thick`: how much farther off a surface may be and still be the fragment's (surface_output.thickness)
bool traced_at(frame_data f, vec2 at, float distance, float slope, float thick, out vec3 sun, out vec3 reflection, out bool reflects) {
    sun = vec3(1.0);
    reflection = vec3(0.0);
    reflects = false;
    if (f.traced_flags == 0u) {
        return false;
    }
    uint places[4];
    float weights[4];
    int count;
    float slack;
    traced_texels(f, at, distance, slope, places, weights, count, slack);
    slack += thick;
    vec3 sun_sum = vec3(0.0);
    vec3 reflection_sum = vec3(0.0);
    float found = 0.0;
    float mirrors = 0.0;
    // (with several texels: the one nearest the fragment's distance, should none be within the slack)
    uvec4 nearest = uvec4(0u);
    float nearest_off = 1e30;
    for (int k = 0; k < count; k++) {
        uvec4 texel = f.traced.items[places[k]];
        float traced = uintBitsToFloat(texel.w);
        float away = abs(traced);
        if (away <= 0.0) {
            continue;
        }
        float off = abs(away - distance);
        if (off < nearest_off) {
            nearest_off = off;
            nearest = texel;
        }
        if (off > slack) {
            continue;
        }
        vec2 a = unpackHalf2x16(texel.x);
        vec2 b = unpackHalf2x16(texel.y);
        sun_sum += vec3(a, b.x) * weights[k];
        found += weights[k];
        if (traced > 0.0) {
            reflection_sum += vec3(b.y, unpackHalf2x16(texel.z)) * weights[k];
            mirrors += weights[k];
        }
    }
    if (found <= 0.0) {
        // between the texels of a broken surface (the crests of waves far away) none is exactly the fragment's: the
        // nearest one still is its surface a little further along, so its light doesn't drop out from pixel to pixel
        if (count == 1 || nearest_off > 4.0 * slack) {
            return false;
        }
        vec2 b = unpackHalf2x16(nearest.y);
        sun = vec3(unpackHalf2x16(nearest.x), b.x);
        reflects = uintBitsToFloat(nearest.w) > 0.0;
        if (reflects) {
            reflection = vec3(b.y, unpackHalf2x16(nearest.z));
        }
        return true;
    }
    sun = sun_sum / found;
    // (the texels that reflect speak for the fragment: a rough neighbour says nothing about a smooth surface)
    reflects = mirrors > 0.0;
    if (reflects) {
        reflection = reflection_sum / mirrors;
    }
    return true;
}

// The fog between the camera and `p` (camera relative): how much of what is there it hides (0 to 1) and its colour.
// Its density is fog_color.w at the fog's height and falls off exponentially above it (fog.y per meter; 0: the same
// everywhere), integrated along the ray from fog.z meters on (Quilez's closed form). Looking towards the first
// directional light it glows with that light (fog.w). fog.x is the fog's height relative to the camera
// With a sky material f.sky.w of that colour is the sky's light behind the fog: who has the blurred sky bound mixes it
// in (fog_way: which way to look it up)
vec3 fog_way(vec3 p) {
    vec3 d = normalize(p + vec3(0.0, 1e-4, 0.0));
    return normalize(vec3(d.x, max(d.y, 0.0) + 0.03, d.z));
}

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

// The water's surface over `p` (camera relative, x and z): its height relative to the camera, with `share` of the
// waves. The crests lean (chop), so the point of the surface over `p` came from beside it: found in a few steps
float water_surface(frame_data f, vec2 p, float share) {
    int count = min(int(f.water_shape.y), 16);
    float chop = f.water_shape.x * share;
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
    return f.water_level.x + height * share;
}

// The water's surface over `p` (camera relative) where `p` can be under it, for water_depth_from and water_path_from:
// the waves lift it no more than water_shape.z over the level, so a point higher than that is above it without
// working the waves out. -1e30 (far below everything) there, without water, and beside the square while the camera is
// above the water (water_path_from looks at the surface beside the square only from under it). The waves are the
// frame's: as the land leaves them at the camera. From above the water the forward pass does not use this for what it
// draws: it has the depth of the surface that is drawn (forward.frag's front_depth)
float water_surface_near(frame_data f, vec3 p) {
    if (!water_on(f) || p.y >= f.water_level.x + f.water_shape.z) {
        return -1e30;
    }
    if (!camera_under_water(f) && !over_water(f, p.xz)) {
        return -1e30;
    }
    return water_surface(f, p.xz, 1.0);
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

// How far in front of the camera (m along its view) what has the depth `depth` in the picture is, for any projection
float depth_ahead(frame_data f, float depth) {
    return -(f.projection[3][2] - depth * f.projection[3][3]) / (depth * f.projection[2][3] - f.projection[2][2]);
}

// How far along `dir` (from the camera) the ray meets the surface: from where it meets the level, moved to the waves
// in two steps
float water_crossing(frame_data f, vec3 dir) {
    float t = f.water_level.x / dir.y;
    for (int step = 0; step < 2; step++) {
        t = max(water_surface(f, dir.xz * t, 1.0) / dir.y, 0.0);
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

// A sky material's light, blurred once a frame (shader/sky_light.comp): as surfaces of a roughness mirror it (its mips),
// and what a dull surface facing each way gets of it. Bound in the forward pass (forward_plus::has_sky_light)
#ifdef SKY_LIGHT_BOUND
layout(set = 1, binding = 4) uniform samplerCube sky_blurred;
layout(set = 1, binding = 5) uniform samplerCube sky_around;
layout(set = 1, binding = 6) uniform sampler2D air_light;
layout(set = 1, binding = 7) uniform sampler2D air_distance;
layout(set = 1, binding = 8) uniform sampler2D sun_shade;

// The share of the first directional light that a render feature's shade (clouds) lets through to `p` (camera relative)
float sun_through_shade(frame_data f, vec3 p) {
    if (f.air.y < 0.5) {
        return 1.0;
    }
    float under = clamp((f.air.w - p.y) / max(f.air.w - f.air.z, 0.001), 0.0, 1.0);
    vec2 at = fract(vec2(dot(f.shade_across.xyz, p) + f.shade_across.w, dot(f.shade_down.xyz, p) + f.shade_down.w));
    return mix(1.0, textureLod(sun_shade, at, 0.0).r, under);
}

// The beams between clouds: `color` at the pixel `at`, `p` relative to the camera (`far` away: the sky), brighter where the haze before
// it is in the light and darker where it is in the clouds' shade. The haze itself (fog_amount) knows only its average
vec3 beams_before(frame_data f, vec3 color, vec2 at, vec3 p) {
    if (f.beams.x <= 0.0 || f.air.y < 0.5 || f.sun.z < 0.0) {
        return color;
    }
    light sun = f.lights.items[uint(f.sun.z)];
    vec3 to_sun = -sun.direction_kind.xyz;
    float away = length(p);
    vec3 d = p / max(away, 1e-3);
    // (up to the clouds' base: over it nothing is under their shade)
    away = min(away, 8000.0);
    if (d.y > 0.0) {
        away = min(away, max(f.air.z, 0.0) / d.y);
    }
    float density = max(f.fog_color.w, 1.2e-5);
    float whole = 1.0 - exp(-density * away);
    float c = dot(d, to_sun);
    const float G = 0.72;
    float onwards = (1.0 - G * G) / (4.0 * PI * pow(1.0 + G * G - 2.0 * G * c, 1.5)) + 0.02;
    // (thin haze, or a view across the light: they couldn't be seen)
    float strength = (onwards * whole - 0.008) * f.beams.x * 0.8;
    if (strength <= 0.0) {
        return color;
    }
    // (places along the view as the haze's light comes from them, others for each pixel)
    float dither = fract(52.9829189 * fract(dot(floor(at), vec2(0.06711056, 0.00583715))));
    const int STEPS = 9;
    float lit = 0.0;
    for (int i = 0; i < STEPS; i++) {
        float t = -log(1.0 - whole * (float(i) + dither) / float(STEPS)) / density;
        lit += sun_through_shade(f, d * t) / float(STEPS);
    }
    vec3 more = sun.color_intensity.rgb * (strength * (lit - f.beams.y));
    return max(color + more, color * 0.55);
}

// `color`, `away` meters from the camera at the pixel `at` (gl_FragCoord.xy), with what a render feature lays over the picture
// (clouds): all of what lies before it, a part when it is inside
vec3 air_before(frame_data f, vec3 color, vec2 at, float away) {
    if (f.air.x < 0.5) {
        return color;
    }
    vec2 uv = at * f.screen.zw;
    vec2 there = textureLod(air_distance, uv, 0.0).rg * 1000.0;
    if (away <= there.x) {
        return color;
    }
    vec4 air = textureLod(air_light, uv, 0.0);
    float share = clamp((away - there.x) / max(2.0 * (there.y - there.x), 1.0), 0.0, 1.0);
#ifdef MATERIAL_BLEND_ADDITIVE
    return color * mix(1.0, air.a, share);
#else
    return color * mix(1.0, air.a, share) + air.rgb * share;
#endif
}
#endif

// The colour of deep water: as the ocean has it, for a clear day; under a sky material times the light there is over it
// (1 on such a day)
vec3 deep_water(frame_data f) {
#ifdef SKY_LIGHT_BOUND
    if (f.sky.y > 0.5) {
        vec3 day = textureLod(sky_around, vec3(0.0, 1.0, 0.0), 0.0).rgb * f.sky.z;
        if (f.directional_count > 0u && f.sun.z >= 0.0) {
            light sun = f.lights.items[uint(f.sun.z)];
            day += sun.color_intensity.rgb * max(-sun.direction_kind.y, 0.0) / PI;
        }
        return f.water_scatter.rgb * day;
    }
#endif
    return f.water_scatter.rgb;
}

// Whether so much water takes all light there is: less than a thousandth gets through, of any colour
bool hidden_by_water(frame_data f, float path) {
    return path * min(min(f.water_absorption.r, f.water_absorption.g), f.water_absorption.b) > 7.0;
}

// `color` seen through `path` meters of water: absorbed (red first), and the water's own colour where it is thick
vec3 through_water(frame_data f, vec3 color, float path) {
    vec3 t = exp(-f.water_absorption.rgb * path);
    return color * t + deep_water(f) * (1.0 - t);
}

// Per cluster the number of lights that touch it, then per cluster MAX_LIGHTS_PER_CLUSTER light indices
layout(buffer_reference, std430, buffer_reference_align = 4) buffer cluster_data {
    uint values[];
};

uint cluster_total(frame_data f) {
    return f.grid.x * f.grid.y * f.grid.z;
}

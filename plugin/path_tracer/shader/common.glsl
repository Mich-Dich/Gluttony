// What every ray tracing shader of the path tracer shares: the frame's data, the instances and lights, the payloads,
// random numbers and the surface model. The renderer puts "#version", the extensions, its #defines and the material
// contract before this text; then come textures.glsl and (hit shaders) the material and hit.glsl.

const uint LIGHT_POINT = 0u;
const uint LIGHT_SPOT = 1u;
const uint LIGHT_DIRECTIONAL = 2u;

// A light relative to the camera: position and range, colour times intensity, direction (where the light goes) and
// kind, the cosines of a spot's outer and inner half angles
struct light {
    vec4 position_range;
    vec4 color_intensity;
    vec4 direction_kind;
    vec4 cone;
};

layout(buffer_reference, std430, buffer_reference_align = 16) readonly buffer light_list {
    light items[];
};

// What a vertex carries besides its position (path_tracer::gpu_vertex, 48 bytes)
struct shading_vertex {
    vec4 normal_u;              // xyz the normal (0: none), w the uv's u
    vec4 tangent;               // xyz the tangent, w the bitangent's sign (0: none)
    vec4 v_color;               // x the uv's v; y and z the colour as bits: four half floats (red and green, blue and alpha)
};

// A vertex's colour as its mesh has it: any numbers, not only 0 to 1 (a material's vertex() may read sizes or counts
// from it, as the water's rings do, and hand others on to its surface())
vec4 vertex_color(shading_vertex s) {
    return vec4(unpackHalf2x16(floatBitsToUint(s.v_color.y)), unpackHalf2x16(floatBitsToUint(s.v_color.z)));
}

// The bits of a colour for a shading_vertex's y and z
vec2 vertex_color_bits(vec4 color) {
    vec4 kept = clamp(color, vec4(-65000.0), vec4(65000.0));
    return vec2(uintBitsToFloat(packHalf2x16(kept.rg)), uintBitsToFloat(packHalf2x16(kept.ba)));
}

layout(buffer_reference, std430, buffer_reference_align = 16) readonly buffer vertex_list {
    shading_vertex items[];
};

layout(buffer_reference, std430, buffer_reference_align = 4) readonly buffer index_list {
    uint items[];
};

layout(buffer_reference, scalar, buffer_reference_align = 4) readonly buffer position_list {
    vec3 items[];
};

const uint INSTANCE_UNLIT = 1u;         // base colour plus emissive, no light
const uint INSTANCE_TWO_SIDED = 2u;
const uint INSTANCE_MASKED = 4u;        // holes under the alpha cutoff
const uint INSTANCE_BLENDED = 8u;       // translucent or additive: hit with the opacity's probability
const uint INSTANCE_CHANGED = 16u;      // its material's values changed since last frame (its pixels' history is short)
const uint INSTANCE_RESTART = 32u;      // they changed now after they stood still (its pixels' history starts again)
const uint INSTANCE_EMITTER = 64u;      // its emitting triangles are lights (instance_data.emission)
const uint HIT_SAMPLED_LIGHT = 128u;    // payload only: the triangle hit is one the lights sample
const uint INSTANCE_REFRACTS = 256u;    // its material may let light through (transmission)
const uint MASK_REFRACTS = 2u;          // the structures' instance mask of what may let light through (only this bit; the
                                        // others have every other bit, but for the next)
const uint MASK_BLENDED = 4u;           // and of what is blended over the image (translucent, additive, particles; only this bit)
const uint MASK_LOOKED_UP = 0x7fu;      // what a ray that asks for the surface it meets sees: all but the instances whose material isn't in the
                                        // pipeline yet, which only throw shadows (bit 0x80 alone)
const uint INSTANCE_ADDITIVE = 1024u;   // blended, and it only adds its light: none is taken from what is behind it
const uint HIT_BACK_FACE = 512u;        // payload only: the ray hit the mesh's back (it leaves the inside)

// Each triangle's light of an emitting part: rgb what it sends out, a 1 where the lights sample it
layout(buffer_reference, std430, buffer_reference_align = 16) readonly buffer triangle_light_list {
    vec4 items[];
};

// The emitting triangles of a part, by their index in the part
layout(buffer_reference, std430, buffer_reference_align = 4) readonly buffer triangle_index_list {
    uint items[];
};

// An emitting part as the lights sample it (path_tracer::gpu_emitter, 96 bytes): where it is (relative to the camera),
// its mesh's buffers, its emitting triangles and their light, where they start in the frame's numbering of all
// emitting triangles
struct emitter {
    vec4 model[3];
    position_list positions;
    index_list indices;
    triangle_index_list list;
    triangle_light_list emission;
    uint first_index;
    uint start;
    uint count;
    uint two_sided;
};

layout(buffer_reference, std430, buffer_reference_align = 16) readonly buffer emitter_list {
    emitter items[];
};

// An instance of a mesh part (path_tracer::gpu_instance, 112 bytes): what its triangles are made of, its material's
// parameter block
struct instance_data {
    vertex_list vertices;
    index_list indices;
    position_list positions;
    uint64_t material;
    position_list previous_positions;   // a moved mesh's positions last frame (0: `previous` places them)
    uint first_index;           // the part's first index (the BLAS's triangles are the part's)
    uint flags;
    float alpha_cutoff;
    uint pad_0;
    triangle_light_list emission;   // its part's light per triangle (a > 0: a light), when INSTANCE_EMITTER
    vec4 previous[3];           // last frame's model relative to last frame's camera, row by row (motion)
};

layout(buffer_reference, std430, buffer_reference_align = 16) readonly buffer instance_list {
    instance_data items[];
};

// A particle relative to the camera (path_tracer::gpu_particle, 80 bytes): an ellipsoid `radius` across its motion and
// `length` along it, or (spots) a soft disc facing the ray, its edge fading over `softness` of its radius
struct particle {
    vec4 center_radius;
    vec4 axis_length;           // xyz the direction it is stretched along (0: none), w the half length along it
    vec4 color;                 // linear, straight alpha
    vec4 motion_flags;          // xyz how far it moved since last frame, w PARTICLE_* flags
    vec4 look;                  // x the share the light shades it, y softness
};

const uint PARTICLE_ADDED = 1u;         // adds its light (glow), lets everything through
const uint PARTICLE_DROPLET = 2u;       // a clear bead: a glossy ellipsoid; else a soft spot facing the ray

layout(buffer_reference, std430, buffer_reference_align = 16) readonly buffer particle_list {
    particle items[];
};

// A pixel's light reservoir at its first surface (path_tracer::gpu_reservoir, 32 bytes, ReSTIR DI): the light and
// where on it (u, v: a sun's disc), the candidates it stands for, its weight (the chosen light's share of the light
// over its target value), and the surface it was chosen for
struct reservoir {
    uint light;
    float count;
    float weight;
    float u;
    float v;
    float distance;
    uint normal;                // octahedral, 2 x 16 bits
    float pad;
};

layout(buffer_reference, std430, buffer_reference_align = 16) buffer reservoir_list {
    reservoir items[];
};

const uint REUSE_TEMPORAL = 1u;
const uint REUSE_SPATIAL = 2u;
const uint REUSE_BOUNCES = 4u;          // the first bounce's light (ReSTIR GI)

// A pixel's bounce reservoir at its first surface (path_tracer::gpu_gi_reservoir, 64 bytes, ReSTIR GI): the point the
// light came back from (relative to its frame's camera), its normal, the light it sent back towards the first surface,
// the candidates it stands for and its weight, and the first surface it was chosen for
struct gi_reservoir {
    vec3 point;
    float weight;
    vec3 normal;
    float count;
    vec3 light;
    uint origin_normal;         // octahedral, 2 x 16 bits
    vec3 origin;
    float pad;
};

layout(buffer_reference, std430, buffer_reference_align = 16) buffer gi_reservoir_list {
    gi_reservoir items[];
};

// The caustics map's cells (2 x size²): how many of the sun's rays through the water landed in each, then the sum of the
// heights they landed at (relative to the water's level, 1/64 m, as signed)
layout(buffer_reference, std430, buffer_reference_align = 4) buffer caustic_map {
    uint items[];
};

// The lighting another renderer asked for (path_tracer::lighting_texel per pixel of its image): the sun's light reaching
// its first opaque surface (rgb, half floats), what the surface reflects (rgb), and the surface's distance (negative:
// nothing reflected; 0: no surface)
layout(buffer_reference, std430, buffer_reference_align = 16) buffer lighting_list {
    uvec4 items[];
};

const uint LIGHTING_SHADOWS = 1u;       // the sun's light reaching the surface
const uint LIGHTING_REFLECTIONS = 2u;   // what smooth surfaces reflect

// The frame (path_tracer::frame_data), written by the CPU every frame. Positions are relative to the camera
layout(buffer_reference, std430, buffer_reference_align = 16) readonly buffer frame_data {
    mat4 camera_to_world;       // the camera's rotation (it sits at the origin)
    mat4 inverse_projection;
    vec4 screen;                // width, height, 1 / width, 1 / height
    vec4 camera_world;          // xyz: where the camera is in its tile of the world (the materials' camera_world)
    vec4 camera_tile;           // xyz: which tile
    vec4 ambient_above;         // rgb times the intensity; w 1 when the sky cube is the sky (0: sky_color)
    vec4 ambient_below;         // w: how much of the fog's own light is a sky material's behind it
    vec4 sky_color;             // the camera's clear colour
    vec4 sun;                   // cos of the disc's half size, its brightness, its light (-1: none), tan of the half size
    light_list lights;
    instance_list instances;
    uint light_count;
    uint frame;                 // frames traced since attach (random numbers)
    uint accumulated;           // samples per pixel accumulated before this frame (0: start again)
    uint samples;               // paths per pixel this frame
    uint bounces;               // the most surfaces a path bounces off
    uint view_mode;             // 0 lit, 1 base colour, 2 normals, 3 roughness, 4 emissive, 5 samples, 6 bounces
    float time;
    float pixel_spread;         // the angle a pixel covers (ray cones)
    float indirect_clamp;       // the most luminance a bounce adds to a path (0: no limit)
    float roulette;             // bounces before Russian roulette
    particle_list particles;    // this frame's (procedural geometry of the particles' instance)
    vec4 eye_motion;            // xyz how far the camera moved since last frame
    vec4 camera_absorption;     // rgb: what the medium the camera is in (water) takes per metre; w: what the nearest body of water takes at least of any colour
    vec4 camera_scattering;     // rgb: and sends off in other directions
    vec4 fog_color;             // the environment's fog: rgb its own light, w its density at its height (0: none)
    vec4 fog;                   // its height relative to the camera, how fast it thins above it (per metre), where it
                                // starts from the camera, the share of the light it takes that it sends off (albedo)
    uint particle_count;
    uint light_candidates;      // lights tried per surface (resampled importance sampling)
    uint reuse;                 // REUSE_* bits
    uint pad_0;
    reservoir_list reservoirs;  // this frame's, one per pixel
    reservoir_list previous_reservoirs;
    wind_field wind;            // the world's wind (the contract's wind_at)
    mat4 previous_view_projection;  // last frame's camera (at its origin)
    emitter_list emitters;      // this frame's emitting parts
    uint emitter_count;
    uint emitter_triangles;     // their emitting triangles
    gi_reservoir_list gi_reservoirs;    // this frame's bounce reservoirs, one per pixel
    gi_reservoir_list previous_gi_reservoirs;
    vec4 caustics_area;         // the caustics map: its corner (x, z) relative to the camera, its side, the water's level
    vec4 previous_caustics_area;    // last frame's map, the same way (relative to this frame's camera)
    vec4 caustics_rays;         // the sun's rays: their square's corner (x, z), its side, the rays a cell gets on flat water
    vec4 shade_across;          // where a point is in the texture of a render feature's shade on the sun (it repeats): u, v
    vec4 shade_down;
    vec4 shade;                 // y: 1 when there is one, under z, not over w (m over the camera)
    caustic_map caustics;       // this frame's: every cell's rays landed, then the sum of their heights (1/64 m)
    caustic_map previous_caustics;
    uint caustics_size;         // cells along a side (0: no map)
    uint caustics_photons;      // rays along a side
    float caustics_strength;    // how much the waves' focusing shows (the water's caustics)
    uint lighting_flags;        // LIGHTING_* (another renderer's lighting: HOSTED_LIGHTING)
    lighting_list lighting;     // a lighting texel per pixel of the host's image
    uint lighting_width;        // its pixels across
    float water_level;          // the nearest body of water's level relative to the camera (far below without one)
    wet_world wet;              // what rain leaves on surfaces (the contract's make_wet)
};

// What a radiance ray brings back: the surface it hit (t < 0: nothing, the sky) as its material decided
struct radiance_payload {
    vec3  base_color;
    float t;
    vec3  normal;               // the shading normal (the material's), facing the ray's origin side
    float metallic;
    vec3  geometric;            // the triangle's normal on the side the ray came from
    float roughness;
    vec3  emissive;
    float specular;
    float cone_width;           // in: the ray cone's width at its origin
    float cone_spread;          // in: its angle
    uint  flags;                // out: INSTANCE_UNLIT
    uint  seed;                 // in: random numbers for stochastic transparency
    vec3  previous;             // out: where the hit point was last frame, relative to last frame's camera (motion)
    float opacity;              // out: the material's (translucent and additive ones let the path through by it)
    vec3  absorption;           // out: what the inside takes per metre
    vec3  scattering;           // out: what the inside sends off in other directions per metre
    float translucency;         // out: the share of the diffuse light a thin surface sends out of its other side
    float transmission;         // out: how much of the light not reflected goes through (0 for a blended surface)
    float ior;                  // out: the index of refraction behind the surface
};

// What a shadow ray brings back: 1 when it reached its end, what of the light the surfaces it went through let pass, and
// how much the insides it crossed took (their extinction times the distance at their back faces less at their front
// faces: the distance inside each, whatever order the hits come in)
struct shadow_payload {
    uint visible;
    vec3 through;
    vec3 optical;
    float before;       // the way the light has behind it where the ray starts (the first part of a bent way)
    uint bent;          // 1: the ray follows the light inside the water or glass it leaves (else: its way outside)
    uint crossed;       // the boundaries of water and glass it went through
};

// RANDOM NUMBERS ------------------------------------------------------------------------------------------------------

uint pcg_hash(uint v) {
    uint state = v * 747796405u + 2891336453u;
    uint word = ((state >> ((state >> 28u) + 4u)) ^ state) * 277803737u;
    return (word >> 22u) ^ word;
}

float random_float(inout uint state) {
    state = state * 747796405u + 2891336453u;
    uint word = ((state >> ((state >> 28u) + 4u)) ^ state) * 277803737u;
    word = (word >> 22u) ^ word;
    return float(word >> 8u) * (1.0 / 16777216.0);
}

vec2 random_vec2(inout uint state) {
    return vec2(random_float(state), random_float(state));
}

// SAMPLING ------------------------------------------------------------------------------------------------------------

const float PT_PI = 3.14159265358979;

float pt_luminance(vec3 c) {
    return dot(c, vec3(0.2126, 0.7152, 0.0722));
}

// An orthonormal basis around `n` (Duff et al. 2017)
void basis_of(vec3 n, out vec3 t, out vec3 b) {
    float s = n.z >= 0.0 ? 1.0 : -1.0;
    float a = -1.0 / (s + n.z);
    float c = n.x * n.y * a;
    t = vec3(1.0 + s * n.x * n.x * a, s * c, -s * n.x);
    b = vec3(c, s + n.y * n.y * a, -n.y);
}

vec3 cosine_direction(vec3 n, vec2 u) {
    float r = sqrt(u.x);
    float phi = 2.0 * PT_PI * u.y;
    vec3 t;
    vec3 b;
    basis_of(n, t, b);
    return normalize(t * (r * cos(phi)) + b * (r * sin(phi)) + n * sqrt(max(0.0, 1.0 - u.x)));
}

// A direction in the cone around `axis` whose half angle has the tangent `spread` (a sun's disc), uniform on the disc
vec3 cone_direction(vec3 axis, float spread, vec2 u) {
    float r = sqrt(u.x) * spread;
    float phi = 2.0 * PT_PI * u.y;
    vec3 t;
    vec3 b;
    basis_of(axis, t, b);
    return normalize(axis + t * (r * cos(phi)) + b * (r * sin(phi)));
}

// A visible normal of GGX (Heitz 2018) in the frame where `ve` (the view) is in tangent space, roughness `alpha`
vec3 ggx_visible_normal(vec3 ve, float alpha, vec2 u) {
    vec3 vh = normalize(vec3(alpha * ve.x, alpha * ve.y, ve.z));
    float lensq = vh.x * vh.x + vh.y * vh.y;
    vec3 t1 = lensq > 0.0 ? vec3(-vh.y, vh.x, 0.0) * inversesqrt(lensq) : vec3(1.0, 0.0, 0.0);
    vec3 t2 = cross(vh, t1);
    float r = sqrt(u.x);
    float phi = 2.0 * PT_PI * u.y;
    float p1 = r * cos(phi);
    float p2 = r * sin(phi);
    float s = 0.5 * (1.0 + vh.z);
    p2 = (1.0 - s) * sqrt(max(0.0, 1.0 - p1 * p1)) + s * p2;
    vec3 nh = p1 * t1 + p2 * t2 + sqrt(max(0.0, 1.0 - p1 * p1 - p2 * p2)) * vh;
    return normalize(vec3(alpha * nh.x, alpha * nh.y, max(0.0, nh.z)));
}

// THE SURFACE MODEL ---------------------------------------------------------------------------------------------------
// forward_plus's: Lambert diffuse, GGX distribution, Smith visibility and Schlick's Fresnel, specular 0.5 = 4 %

float ggx_d(float n_h, float a2) {
    float d = n_h * n_h * (a2 - 1.0) + 1.0;
    return a2 / (PT_PI * d * d);
}

float smith_g1(float n_x, float a2) {
    return 2.0 * n_x / (n_x + sqrt(a2 + (1.0 - a2) * n_x * n_x));
}

vec3 fresnel(vec3 f0, float v_h) {
    return f0 + (1.0 - f0) * pow(1.0 - clamp(v_h, 0.0, 1.0), 5.0);
}

// The share a smooth boundary reflects of light arriving at cosine `cos_i` (Fresnel's equations, unpolarized), `eta`
// the index of refraction before it over the one behind it; 1 where all of it reflects
float dielectric_fresnel(float cos_i, float eta) {
    float sin2_t = eta * eta * (1.0 - cos_i * cos_i);
    if (sin2_t >= 1.0) {
        return 1.0;
    }
    float cos_t = sqrt(1.0 - sin2_t);
    float rs = (eta * cos_i - cos_t) / (eta * cos_i + cos_t);
    float rp = (cos_i - eta * cos_t) / (cos_i + eta * cos_t);
    return 0.5 * (rs * rs + rp * rp);
}

vec3 f0_of(vec3 base, float metallic, float specular) {
    return mix(vec3(0.16 * specular * specular), base, metallic);
}

float alpha_of(float roughness) {
    float r = clamp(roughness, 0.03, 1.0);
    return r * r;
}

// The chance a bounce samples the specular lobe instead of the diffuse one
float specular_chance(vec3 base, float metallic, float specular, vec3 n, vec3 v) {
    vec3 f = fresnel(f0_of(base, metallic, specular), max(dot(n, v), 0.0));
    float s = pt_luminance(f);
    float d = pt_luminance(base) * (1.0 - metallic);
    return clamp(s / max(s + d, 1e-4), 0.1, 0.9);
}

// The light the surface sends towards `v` per unit of light arriving from `l`, times the cosine at `l`
vec3 evaluate_surface(vec3 base, float metallic, float roughness, float specular, vec3 n, vec3 v, vec3 l) {
    float n_l = dot(n, l);
    float n_v = dot(n, v);
    if (n_l <= 0.0 || n_v <= 0.0) {
        return vec3(0.0);
    }
    vec3 h = normalize(v + l);
    float a2 = alpha_of(roughness) * alpha_of(roughness);
    vec3 f = fresnel(f0_of(base, metallic, specular), dot(v, h));
    float d = ggx_d(max(dot(n, h), 0.0), a2);
    float g = smith_g1(n_l, a2) * smith_g1(n_v, a2);
    vec3 spec = f * (d * g / max(4.0 * n_l * n_v, 1e-6));
    vec3 diffuse = (1.0 - f) * base * (1.0 - metallic) / PT_PI;
    return (diffuse + spec) * n_l;
}

// What the boundary of glass or water reflects towards `v` of light from `l` (GGX, Fresnel's equations for `eta`, the
// index before it over the one behind), times the cosine; nothing for a near mirror (paths meet the lights it shows)
vec3 dielectric_reflection(vec3 n, vec3 v, vec3 l, float roughness, float eta) {
    float n_l = dot(n, l);
    float n_v = dot(n, v);
    if (n_l <= 0.0 || n_v <= 0.0 || roughness < 0.05) {
        return vec3(0.0);
    }
    vec3 h = normalize(v + l);
    float a2 = alpha_of(roughness) * alpha_of(roughness);
    float reflected = dielectric_fresnel(max(dot(v, h), 0.0), eta);
    return vec3(reflected * ggx_d(max(dot(n, h), 0.0), a2) * smith_g1(n_l, a2) * smith_g1(n_v, a2) / max(4.0 * n_v, 1e-6));
}

// evaluate_surface for a thin surface that sends `translucency` of its diffuse light out of its other side: towards
// `l` on `v`'s side less of the diffuse, behind it Lambert's by that share (and the colour)
vec3 evaluate_thin(vec3 base, float metallic, float roughness, float specular, float translucency, vec3 n, vec3 v, vec3 l) {
    vec3 reflected = evaluate_surface(base, metallic, roughness, specular, n, v, l);
    if (translucency <= 0.0 || dot(n, v) <= 0.0) {
        return reflected;
    }
    float n_l = dot(n, l);
    if (n_l < 0.0) {
        return base * (translucency * (1.0 - metallic) / PT_PI * -n_l);
    }
    vec3 f = fresnel(f0_of(base, metallic, specular), dot(v, normalize(v + l)));
    return max(reflected - (1.0 - f) * base * (translucency * (1.0 - metallic) / PT_PI * n_l), vec3(0.0));
}

// The probability density of sampling `l` from `v` (both lobes, by `chance`)
float surface_pdf(vec3 base, float metallic, float roughness, float specular, vec3 n, vec3 v, vec3 l, float chance) {
    float n_l = dot(n, l);
    float n_v = dot(n, v);
    if (n_l <= 0.0 || n_v <= 0.0) {
        return 0.0;
    }
    vec3 h = normalize(v + l);
    float a2 = alpha_of(roughness) * alpha_of(roughness);
    float spec = ggx_d(max(dot(n, h), 0.0), a2) * smith_g1(n_v, a2) / (4.0 * n_v);
    float diffuse = n_l / PT_PI;
    return chance * spec + (1.0 - chance) * diffuse;
}

// A ray's next origin off the surface: Wächter and Binder's offset along the geometric normal (Ray Tracing Gems ch. 6)
vec3 offset_ray(vec3 p, vec3 n) {
    const float origin = 1.0 / 32.0;
    const float float_scale = 1.0 / 65536.0;
    const float int_scale = 256.0;
    ivec3 of_i = ivec3(int_scale * n.x, int_scale * n.y, int_scale * n.z);
    vec3 p_i = vec3(
        intBitsToFloat(floatBitsToInt(p.x) + ((p.x < 0.0) ? -of_i.x : of_i.x)),
        intBitsToFloat(floatBitsToInt(p.y) + ((p.y < 0.0) ? -of_i.y : of_i.y)),
        intBitsToFloat(floatBitsToInt(p.z) + ((p.z < 0.0) ? -of_i.z : of_i.z)));
    return vec3(abs(p.x) < origin ? p.x + float_scale * n.x : p_i.x,
                abs(p.y) < origin ? p.y + float_scale * n.y : p_i.y,
                abs(p.z) < origin ? p.z + float_scale * n.z : p_i.z);
}

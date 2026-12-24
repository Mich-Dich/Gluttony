// A background or sky material drawn into a cube (core: GLT::render::background_bake_main): one thread per texel, z the
// face in Vulkan's order (+x, -x, +y, -y, +z, -z), rows from the top as seen from inside. The renderer puts this after
// the contract, its texture functions and the material's glsl().

layout(local_size_x = 8, local_size_y = 8, local_size_z = 1) in;

layout(set = 1, binding = 0, rgba16f) uniform writeonly imageCube background_target;

layout(push_constant, std430) uniform background_constants {
    material_parameters block;
    uint size;
    float time;
    vec4 camera_world;
    vec4 camera_tile;
    vec4 to_sun;
    vec4 sunlight;
} pc;

// (a background is drawn when it changes, not every frame: no wind moves it; and the sky is not lit by itself)
vec3 wind_at(vec3 world_position) {
    return vec3(0.0);
}

bool sky_light(vec3 direction, float roughness, out vec3 light) {
    light = vec3(0.0);
    return false;
}

// The direction through texel (s, t) of `face`, s and t from -1 to 1 (left to right, top to bottom)
vec3 cube_direction(uint face, float s, float t) {
    switch (face) {
        case 0u: return vec3(1.0, -t, -s);
        case 1u: return vec3(-1.0, -t, s);
        case 2u: return vec3(s, 1.0, t);
        case 3u: return vec3(s, -1.0, -t);
        case 4u: return vec3(s, -t, 1.0);
        default: return vec3(-s, -t, -1.0);
    }
}

void main() {
    uvec3 id = gl_GlobalInvocationID;
    if (id.x >= pc.size || id.y >= pc.size) {
        return;
    }
    params = pc.block;
    float st_scale = 2.0 / float(pc.size);
    vec3 d = normalize(cube_direction(id.z, (float(id.x) + 0.5) * st_scale - 1.0, (float(id.y) + 0.5) * st_scale - 1.0));
#ifdef MATERIAL_DOMAIN_SKY
    // (how much of the sun's disc is seen there: in alpha)
    sky_input i = sky_input(d, st_scale, pc.time, pc.camera_world.xyz, pc.camera_tile.xyz, pc.to_sun.xyz, pc.sunlight.rgb, false);
    sky_output o = sky_output(vec3(0.0), 1.0);
    sky(i, o);
    imageStore(background_target, ivec3(id), vec4(max(o.color, vec3(0.0)), clamp(o.sun, 0.0, 1.0)));
#else
    background_input i = background_input(d, st_scale, vec3(0.0), vec3(0.0));
    background_output o = background_output(vec3(0.0));
    background(i, o);
    imageStore(background_target, ivec3(id), vec4(max(o.color, vec3(0.0)), 1.0));
#endif
}

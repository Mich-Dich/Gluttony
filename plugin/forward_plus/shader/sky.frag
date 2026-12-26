// The sky, looked at along the view direction of each pixel: the world's sky cube (a plugin's picture, black without
// one; or what a sky material's code gives for the direction, the material before this text), the disc and glow of the
// first directional light (the frame's sun) and the fog towards the far plane. HDR: the bright parts bloom. With a clear colour for a sky it only draws the deep water seen through a water surface.

layout(location = 0) in vec2 v_ndc;
layout(location = 0) out vec4 out_color;

layout(set = 1, binding = 2) uniform samplerCube sky_cube;

// The depth of the water's surface as it is drawn (forward.frag)
layout(set = 1, binding = 3) uniform sampler2D front_depth;

layout(push_constant, std430) uniform sky_constants {
    frame_data frame;
#ifdef MATERIAL_DOMAIN_SKY
    material_parameters material;
#else
    uvec2 material;
#endif
    uvec4 unused;
} pc;

#ifdef MATERIAL_DOMAIN_SKY
vec3 wind_at(vec3 world_position) {
    return wind_over(pc.frame.wind, world_position);
}

// (the sky is not lit by itself)
bool sky_light(vec3 direction, float roughness, out vec3 light) {
    light = vec3(0.0);
    return false;
}
#endif

void main() {
    frame_data f = pc.frame;
    vec4 view = f.inverse_projection * vec4(v_ndc, 1.0, 1.0);
    vec3 d = normalize(transpose(mat3(f.view)) * normalize(view.xyz / view.w));

    // water: under it the sky is seen through the water up to its surface as it is drawn, and not at all where that is far or
    // there is none; above it, a view going down into the water's square with nothing below meets deep water
    float in_water = 0.0;
    bool deep = false;
    if (water_on(f)) {
        if (camera_under_water(f)) {
            float front = texelFetch(front_depth, ivec2(gl_FragCoord.xy), 0).r;
            in_water = front < 1.0 ? depth_ahead(f, front) * length(view.xyz / view.z) : 0.0;
            deep = d.y <= 1e-4 || front >= 1.0 || hidden_by_water(f, in_water);
        } else {
            deep = d.y < -1e-4 && over_water(f, d.xz * (f.water_level.x / d.y));
        }
    }
    if (deep) {
        out_color = vec4(deep_water(f), 1.0);
        return;
    }
    // (a clear colour for a sky: it stays where no water is)
    if (f.sky.x < 0.5) {
        discard;
    }

    int sun_index = int(f.sun.z);
    float sun_seen = 1.0;
#ifdef MATERIAL_DOMAIN_SKY
    params = pc.material;
    sky_input i = sky_input(d, 2.0 * abs(f.inverse_projection[1][1]) * f.screen.w, f.time, f.camera_world.xyz, f.camera_tile.xyz,
        vec3(0.0, 1.0, 0.0), vec3(0.0), f.air.x > 0.5);
    if (sun_index >= 0 && uint(sun_index) < f.directional_count) {
        i.to_sun = -f.lights.items[sun_index].direction_kind.xyz;
        i.sunlight = f.lights.items[sun_index].color_intensity.rgb;
    }
    sky_output o = sky_output(vec3(0.0), 1.0);
    sky(i, o);
    vec3 color = max(o.color, vec3(0.0));
    sun_seen = clamp(o.sun, 0.0, 1.0);
#else
    vec3 color = texture(sky_cube, d).rgb;
#endif
    if (sun_index >= 0 && uint(sun_index) < f.directional_count) {
        light l = f.lights.items[sun_index];
        vec3 to_sun = -l.direction_kind.xyz;
        float c = dot(d, to_sun);
        float edge = 1.0 - f.sun.x;
        float disc = smoothstep(f.sun.x - edge * 0.08, f.sun.x + edge * 0.08, c);
        float r = clamp((1.0 - c) / max(edge, 1e-6), 0.0, 1.0);
        disc *= 1.0 - 0.45 * (1.0 - sqrt(max(1.0 - r, 0.0)));      // darker towards the limb
        // (the glow around it: a sky material's air has its own)
#ifdef MATERIAL_DOMAIN_SKY
        color += l.color_intensity.rgb * (disc * f.sun.y * sun_seen);
#else
        float glow = pow(max(c, 0.0), 2000.0) * 0.6 + pow(max(c, 0.0), 120.0) * 0.06 + pow(max(c, 0.0), 12.0) * 0.006;
        color += l.color_intensity.rgb * (disc * f.sun.y + glow * f.sun.y * 0.1);
#endif
    }
    color = air_before(f, color, gl_FragCoord.xy, 1e9);
    // the fog towards the far plane hides the sky where it is thick (it thins upwards above its height)
    vec3 fog_rgb;
    float fogged = fog_amount(f, d * f.depth_slicing.y, fog_rgb);
#ifdef MATERIAL_DOMAIN_SKY
    if (f.sky.y > 0.5) {
        fog_rgb = mix(fog_rgb, textureLod(sky_blurred, fog_way(d), 1.0).rgb, f.sky.w);
    }
#endif
    color = mix(color, fog_rgb, fogged);
    color = beams_before(f, color, gl_FragCoord.xy, d * 1e5);

    if (in_water > 0.0) {
        color = through_water(f, color, in_water);
    }
    out_color = vec4(color, 1.0);
}

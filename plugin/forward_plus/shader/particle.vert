// Particles (GLT::render::particle_emitter): a quad per instance facing the camera, turned by the particle's rotation
// or stretched along its velocity, shaded by the frame's ambient light and sun, fogged and seen through water like the
// surfaces. Its colour leaves premultiplied: blended ones keep their alpha, added ones write 0 (they only add). A droplet
// also hands the fragment shader where the sun is across the quad, for its glint.

layout(location = 0) in vec4 in_position;       // relative to the eye, half the quad's side
layout(location = 1) in vec4 in_color;          // linear, straight alpha
layout(location = 2) in vec4 in_motion;         // velocity (the eye's frame), stretch (seconds)
layout(location = 3) in vec4 in_shape;          // rotation, flags (1 added, 2 a droplet), lit, softness

layout(push_constant, std430) uniform particle_constants {
    frame_data frame;
} pc;

layout(location = 0) out vec2 v_corner;
layout(location = 1) out vec4 v_color;
layout(location = 2) out float v_softness;
layout(location = 3) out vec3 v_droplet;        // on: the sun's direction across the quad (x, y), its glint (z); else 0

const vec2 corners[6] = vec2[6](vec2(-1.0, -1.0), vec2(1.0, -1.0), vec2(1.0, 1.0), vec2(-1.0, -1.0), vec2(1.0, 1.0), vec2(-1.0, 1.0));

void main() {
    frame_data f = pc.frame;
    vec2 c = corners[gl_VertexIndex % 6];
    vec3 center = in_position.xyz;
    float size = in_position.w;
    // the camera's right and up, from the view's rows
    vec3 right = vec3(f.view[0][0], f.view[1][0], f.view[2][0]);
    vec3 up = vec3(f.view[0][1], f.view[1][1], f.view[2][1]);
    vec3 offset;
    vec3 side_axis = right;
    vec3 up_axis = up;
    float speed = length(in_motion.xyz);
    if (in_motion.w > 0.0 && speed > 1e-4) {
        // stretched along its motion: as long as it travels in `stretch` seconds, as wide as it is
        vec3 to_eye = normalize(-center);
        vec3 along = in_motion.xyz / speed;
        vec3 across = cross(along, to_eye);
        float across_length = length(across);
        across = across_length > 1e-4 ? across / across_length : right;
        offset = across * (c.x * size) + along * (c.y * (size + speed * in_motion.w * 0.5));
        side_axis = across;
        up_axis = along;
    } else {
        float s = sin(in_shape.x);
        float k = cos(in_shape.x);
        vec2 turned = vec2(c.x * k - c.y * s, c.x * s + c.y * k);
        offset = (right * turned.x + up * turned.y) * size;
        side_axis = right * k + up * s;
        up_axis = up * k - right * s;
    }
    vec3 at = center + offset;
    gl_Position = f.view_projection * vec4(at, 1.0);

    // the light it gets: the ambient light (from above and below, half each) and the sun's, half facing it
    vec3 light = (f.ambient.rgb + f.ambient_below.rgb) * 0.5;
    if (f.sky.y > 0.5) {
        light = (textureLod(sky_around, vec3(0.0, 1.0, 0.0), 0.0).rgb + textureLod(sky_around, vec3(0.0, -1.0, 0.0), 0.0).rgb) * 0.5 * f.sky.z;
    }
    int flags = int(in_shape.y + 0.5);
    bool adds = (flags & 1) != 0;
    bool droplet = (flags & 2) != 0;
    v_droplet = vec3(0.0);
    int sun_index = int(f.sun.z);
    if (sun_index >= 0 && uint(sun_index) < f.directional_count) {
        vec3 sun_rgb = f.lights.items[sun_index].color_intensity.rgb;
        light += sun_rgb * (0.5 / 3.14159265);
        if (droplet) {
            // the glint sits on the side facing the sun; its strength: the sun's brightness against the light around
            vec3 to_sun = -f.lights.items[sun_index].direction_kind.xyz;
            vec2 across_quad = vec2(dot(to_sun, side_axis), dot(to_sun, up_axis));
            float sun_level = max(max(sun_rgb.r, sun_rgb.g), sun_rgb.b);
            v_droplet = vec3(across_quad * 0.45, max(sun_level * 0.15, 0.05));
        }
    }
    if (droplet && v_droplet.z == 0.0) {
        v_droplet = vec3(0.0, 0.3, 0.05);
    }
    vec3 rgb = in_color.rgb * mix(vec3(1.0), light, in_shape.z);
    float alpha = in_color.a;
    // what lies between it and the eye: water, then fog
    if (water_on(f)) {
        float path = water_path(f, center);
        if (path > 0.0) {
            float through = exp(-path * 0.25);
            rgb = through_water(f, rgb, path);
            alpha *= through;
        }
    }
    vec3 fog_rgb;
    float fogged = fog_amount(f, center, fog_rgb);
    if (f.sky.y > 0.5) {
        fog_rgb = mix(fog_rgb, textureLod(sky_blurred, fog_way(center), 1.0).rgb, f.sky.w);
    }
    rgb = adds ? rgb * (1.0 - fogged) : mix(rgb, fog_rgb, fogged);
    v_color = vec4(rgb * alpha, adds ? 0.0 : alpha);
    v_corner = c;
    v_softness = in_shape.w;
}

// The sky, looked at along the view direction of each pixel: the world's sky cube (a plugin's picture, black without
// one), the disc and glow of the first directional light (the frame's sun) and the fog towards the far plane. HDR: the
// bright parts bloom.

layout(location = 0) in vec2 v_ndc;
layout(location = 0) out vec4 out_color;

layout(set = 1, binding = 2) uniform samplerCube sky_cube;

layout(push_constant, std430) uniform sky_constants {
    frame_data frame;
} pc;

void main() {
    frame_data f = pc.frame;
    vec4 view = f.inverse_projection * vec4(v_ndc, 1.0, 1.0);
    vec3 d = normalize(transpose(mat3(f.view)) * normalize(view.xyz / view.w));

    vec3 color = texture(sky_cube, d).rgb;
    int sun_index = int(f.sun.z);
    if (sun_index >= 0 && uint(sun_index) < f.directional_count) {
        light l = f.lights.items[sun_index];
        vec3 to_sun = -l.direction_kind.xyz;
        float c = dot(d, to_sun);
        float edge = 1.0 - f.sun.x;
        float disc = smoothstep(f.sun.x - edge * 0.08, f.sun.x + edge * 0.08, c);
        float r = clamp((1.0 - c) / max(edge, 1e-6), 0.0, 1.0);
        disc *= 1.0 - 0.45 * (1.0 - sqrt(max(1.0 - r, 0.0)));      // darker towards the limb
        float glow = pow(max(c, 0.0), 2000.0) * 0.6 + pow(max(c, 0.0), 120.0) * 0.06 + pow(max(c, 0.0), 12.0) * 0.006;
        color += l.color_intensity.rgb * (disc * f.sun.y + glow * f.sun.y * 0.1);
    }
    // the fog towards the far plane hides the sky where it is thick (it thins upwards above its height)
    vec3 fog_rgb;
    float fogged = fog_amount(f, d * f.depth_slicing.y, fog_rgb);
    out_color = vec4(mix(color, fog_rgb, fogged), 1.0);
}

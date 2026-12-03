// From the HDR target to the display: exposure, the ACES filmic curve (Narkowicz's fit) and the sRGB encoding (the
// targets are UNORM). In the light complexity view the heatmap is shown as it is.

layout(location = 0) in vec2 v_uv;
layout(location = 0) out vec4 out_color;

layout(set = 0, binding = 0) uniform sampler2D hdr;

layout(push_constant, std430) uniform tonemap_constants {
    float exposure;
    uint view_mode;
} pc;

vec3 aces(vec3 x) {
    return clamp((x * (2.51 * x + 0.03)) / (x * (2.43 * x + 0.59) + 0.14), 0.0, 1.0);
}

vec3 to_srgb(vec3 c) {
    vec3 low = c * 12.92;
    vec3 high = 1.055 * pow(c, vec3(1.0 / 2.4)) - 0.055;
    return mix(low, high, step(vec3(0.0031308), c));
}

void main() {
    vec3 c = texture(hdr, v_uv).rgb;
    vec3 mapped = pc.view_mode == 0u ? aces(c * pc.exposure) : clamp(c, 0.0, 1.0);
    out_color = vec4(to_srgb(mapped), 1.0);
}

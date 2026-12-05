// From the HDR target to the display: bloom mixed in, the exposure (metered on the GPU, or fixed), a tonemapping curve
// (ACES, AgX or Khronos PBR Neutral), a vignette and the sRGB encoding (the targets are UNORM). The debug views show
// their values as they are.

layout(location = 0) in vec2 v_uv;
layout(location = 0) out vec4 out_color;

layout(set = 0, binding = 0) uniform sampler2D hdr;
layout(set = 0, binding = 1) uniform sampler2D bloom;

layout(push_constant, std430) uniform tonemap_constants {
    exposure_data data;     // read when `metered` is 1
    float exposure;         // used when `metered` is 0
    float bloom_amount;
    uint view_mode;
    uint tonemapper;        // 0 ACES, 1 AgX, 2 Khronos PBR Neutral
    float vignette;
    uint metered;
} pc;

vec3 aces(vec3 x) {
    return clamp((x * (2.51 * x + 0.03)) / (x * (2.43 * x + 0.59) + 0.14), 0.0, 1.0);
}

// AgX: Troy Sobotka's curve, in the polynomial fit of Benjamin Wrensch; linear out
vec3 agx_contrast(vec3 x) {
    vec3 x2 = x * x;
    vec3 x4 = x2 * x2;
    return 15.5 * x4 * x2 - 40.14 * x4 * x + 31.96 * x4 - 6.868 * x2 * x + 0.4298 * x2 + 0.1191 * x - 0.00232;
}

vec3 agx(vec3 color) {
    const mat3 inset = mat3(0.842479062253094, 0.0423282422610123, 0.0423756549057051,
                            0.0784335999999992, 0.878468636469772, 0.0784336,
                            0.0792237451477643, 0.0791661274605434, 0.879142973793104);
    const mat3 outset = mat3(1.19687900512017, -0.0528968517574562, -0.0529716355144438,
                             -0.0980208811401368, 1.15190312990417, -0.0980434501171241,
                             -0.0990297440797205, -0.0989611768448433, 1.15107367264116);
    const float low = -12.47393;
    const float high = 4.026069;
    vec3 v = inset * max(color, vec3(1e-10));
    v = (clamp(log2(v), low, high) - low) / (high - low);
    v = clamp(agx_contrast(v), 0.0, 1.0);
    // a mild look: a little more contrast and saturation than the base curve (its "punchy" look, halved)
    v = pow(v, vec3(1.2));
    float luma = dot(v, vec3(0.2126, 0.7152, 0.0722));
    v = clamp(luma + 1.2 * (v - luma), 0.0, 1.0);
    return clamp(pow(outset * v, vec3(2.2)), 0.0, 1.0);
}

// Khronos PBR Neutral: colours as they are up to the highlights, which are compressed and desaturated
vec3 neutral(vec3 color) {
    const float start = 0.8 - 0.04;
    const float desaturation = 0.15;
    float x = min(color.r, min(color.g, color.b));
    float offset = x < 0.08 ? x - 6.25 * x * x : 0.04;
    color -= offset;
    float peak = max(color.r, max(color.g, color.b));
    if (peak < start) {
        return clamp(color, 0.0, 1.0);
    }
    const float d = 1.0 - start;
    float new_peak = 1.0 - d * d / (peak + d - start);
    color *= new_peak / peak;
    float g = 1.0 - 1.0 / (desaturation * (peak - new_peak) + 1.0);
    return clamp(mix(color, vec3(new_peak), g), 0.0, 1.0);
}

vec3 to_srgb(vec3 c) {
    vec3 low = c * 12.92;
    vec3 high = 1.055 * pow(c, vec3(1.0 / 2.4)) - 0.055;
    return mix(low, high, step(vec3(0.0031308), c));
}

void main() {
    vec3 c = texture(hdr, v_uv).rgb;
    // the lit views (lit, wireframe) are finished; the others show their values as they are
    bool lit = pc.view_mode == 0u || pc.view_mode == 4u;
    if (!lit) {
        out_color = vec4(to_srgb(clamp(c, 0.0, 1.0)), 1.0);
        return;
    }
    if (pc.bloom_amount > 0.0) {
        c = mix(c, texture(bloom, v_uv).rgb, pc.bloom_amount);
    }
    float exposure = pc.metered == 1u ? pc.data.exposure : pc.exposure;
    c *= exposure > 0.0 ? exposure : 1.0;
    vec3 mapped = pc.tonemapper == 1u ? agx(c) : (pc.tonemapper == 2u ? neutral(c) : aces(c));
    if (pc.vignette > 0.0) {
        vec2 d = v_uv - 0.5;
        mapped *= clamp(1.0 - pc.vignette * dot(d, d) * 2.2, 0.0, 1.0);
    }
    out_color = vec4(to_srgb(mapped), 1.0);
}

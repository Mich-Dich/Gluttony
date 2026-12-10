// From the denoised image to the display: the exposure (metered or fixed), a
// tonemapping curve (ACES, AgX or Khronos PBR Neutral, as forward_plus), a vignette and the sRGB encoding (the targets
// are UNORM). The other views show the first surface's values, the frames in the history or the bounces.

layout(location = 0) in vec2 v_uv;
layout(location = 0) out vec4 out_color;

layout(set = 0, binding = 0, rgba16f) uniform readonly image2D lit;        // the denoised image, a the frames in it
layout(set = 0, binding = 1, rgba16f) uniform readonly image2D first_surface;

layout(push_constant, std430) uniform finish_constants {
    exposure_data data;
    uint view_mode;             // 0 lit, 1 base colour, 2 normals, 3 roughness, 4 emissive, 5 samples, 6 bounces
    uint tonemapper;            // 0 ACES, 1 AgX, 2 Khronos PBR Neutral
    float vignette;
    float sample_limit;         // the samples view's full scale (frames)
    float bounce_limit;         // the bounces view's full scale
    float fixed_exposure;       // used instead of the metered one when above 0 (material previews)
} pc;

vec3 aces(vec3 x) {
    return clamp((x * (2.51 * x + 0.03)) / (x * (2.43 * x + 0.59) + 0.14), 0.0, 1.0);
}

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
    v = pow(v, vec3(1.2));
    float luma = dot(v, vec3(0.2126, 0.7152, 0.0722));
    v = clamp(luma + 1.2 * (v - luma), 0.0, 1.0);
    return clamp(pow(outset * v, vec3(2.2)), 0.0, 1.0);
}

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

// blue (none) over green and yellow to red (all)
vec3 heat(float t) {
    t = clamp(t, 0.0, 1.0);
    return clamp(vec3(1.5 - abs(4.0 * t - 3.0), 1.5 - abs(4.0 * t - 2.0), 1.5 - abs(4.0 * t - 1.0)), 0.0, 1.0);
}

void main() {
    ivec2 size = imageSize(lit);
    ivec2 at = clamp(ivec2(v_uv * vec2(size)), ivec2(0), size - 1);
    vec4 image = imageLoad(lit, at);
    if (pc.view_mode == 5u) {
        out_color = vec4(to_srgb(heat(image.a / max(pc.sample_limit, 1.0))), 1.0);
        return;
    }
    if (pc.view_mode != 0u) {
        ivec2 traced = imageSize(first_surface);
        vec4 values = imageLoad(first_surface, clamp(ivec2(v_uv * vec2(traced)), ivec2(0), traced - 1));
        vec3 c = pc.view_mode == 6u ? heat(values.r / max(pc.bounce_limit, 1.0)) : clamp(values.rgb, 0.0, 1.0);
        out_color = vec4(to_srgb(c), 1.0);
        return;
    }
    vec3 c = image.rgb;
    float exposure = pc.fixed_exposure > 0.0 ? pc.fixed_exposure : pc.data.exposure;
    c *= exposure > 0.0 ? exposure : 1.0;
    vec3 mapped = pc.tonemapper == 1u ? agx(c) : (pc.tonemapper == 2u ? neutral(c) : aces(c));
    if (pc.vignette > 0.0) {
        vec2 d = v_uv - 0.5;
        mapped *= clamp(1.0 - pc.vignette * dot(d, d) * 2.2, 0.0, 1.0);
    }
    out_color = vec4(to_srgb(mapped), 1.0);
}

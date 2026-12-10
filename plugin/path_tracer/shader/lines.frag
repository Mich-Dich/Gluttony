// Debug lines over the finished image: those not on top are hidden behind the first surface the pixel's middle ray hit
// (its distance, which the ray generation shader keeps; 0 where it hit nothing).

layout(location = 0) in vec4 v_color;
layout(location = 1) in vec3 v_position;
layout(location = 0) out vec4 out_color;

layout(set = 0, binding = 0, rgba16f) uniform readonly image2D lit;        // the image (its size: the target's)
layout(set = 0, binding = 2, rgba32f) uniform readonly image2D geometry;   // w the distance (at the traced size)

layout(push_constant, std430) uniform line_constants {
    mat4 view_projection;
    uint tested;
} pc;

void main() {
    if (pc.tested == 1u) {
        ivec2 traced = imageSize(geometry);
        ivec2 at = clamp(ivec2(gl_FragCoord.xy * vec2(traced) / vec2(imageSize(lit))), ivec2(0), traced - 1);
        float d = imageLoad(geometry, at).w;
        if (d > 0.0 && length(v_position) > d * 1.002 + 0.005) {
            discard;
        }
    }
    out_color = v_color;
}

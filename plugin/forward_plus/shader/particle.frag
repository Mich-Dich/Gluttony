// Particles: a round spot, its edge fading over `softness` of its radius; or a droplet: a clear bead whose rim catches
// more light than its middle (seen through it), with a glint towards the sun. Premultiplied.

layout(location = 0) in vec2 v_corner;
layout(location = 1) in vec4 v_color;
layout(location = 2) in float v_softness;
layout(location = 3) in vec3 v_droplet;
layout(location = 0) out vec4 out_color;

void main() {
    float d = length(v_corner);
    if (d >= 1.0) {
        discard;
    }
    float edge = max(v_softness, 0.001);
    float cover = 1.0 - smoothstep(1.0 - edge, 1.0, d);
    if (v_droplet.z <= 0.0) {
        out_color = v_color * cover;
        return;
    }
    // the bead: half as covering in its middle as at its rim
    float rim = mix(0.5, 1.0, d * d);
    // the glint: a small bright spot on the sun's side, added on top (its alpha unchanged)
    float glint = exp(-dot(v_corner - v_droplet.xy, v_corner - v_droplet.xy) * 40.0) * v_droplet.z * 8.0;
    vec4 body = v_color * (cover * rim);
    out_color = vec4(body.rgb + vec3(glint) * cover * v_color.a, body.a);
}

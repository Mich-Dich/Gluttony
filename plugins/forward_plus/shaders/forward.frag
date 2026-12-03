// The forward pass: metallic-roughness shading (GGX distribution, Smith-Schlick visibility, Schlick Fresnel) with the
// directional lights and the local lights of the fragment's cluster, into the HDR target. Points and lines (DRAW_UNLIT)
// show their colour. View modes: the lights per cluster as a heatmap over the lit image, the base colour, the normals.

layout(location = 0) in vec3 v_world;
layout(location = 1) in vec3 v_normal;
layout(location = 2) in vec4 v_color;

layout(location = 0) out vec4 out_color;

const float PI = 3.14159265;

float distribution_ggx(float n_dot_h, float alpha) {
    float a2 = alpha * alpha;
    float d = n_dot_h * n_dot_h * (a2 - 1.0) + 1.0;
    return a2 / (PI * d * d);
}

float visibility_smith(float n_dot_v, float n_dot_l, float alpha) {
    float k = alpha * 0.5;
    float gv = n_dot_v / (n_dot_v * (1.0 - k) + k);
    float gl = n_dot_l / (n_dot_l * (1.0 - k) + k);
    return gv * gl / max(4.0 * n_dot_v * n_dot_l, 1e-4);
}

vec3 fresnel_schlick(float v_dot_h, vec3 f0) {
    return f0 + (1.0 - f0) * pow(1.0 - v_dot_h, 5.0);
}

// The light leaving towards the eye for light arriving from `to_light` with `radiance`
vec3 shade(vec3 n, vec3 v, vec3 to_light, vec3 radiance, vec3 albedo, float metallic, float roughness) {
    vec3 h = normalize(v + to_light);
    float n_dot_l = max(dot(n, to_light), 0.0);
    if (n_dot_l <= 0.0) {
        return vec3(0.0);
    }
    float n_dot_v = max(dot(n, v), 1e-4);
    float n_dot_h = max(dot(n, h), 0.0);
    float v_dot_h = max(dot(v, h), 0.0);
    float alpha = max(roughness * roughness, 0.002);
    vec3 f0 = mix(vec3(0.04), albedo, metallic);
    vec3 f = fresnel_schlick(v_dot_h, f0);
    vec3 specular = f * distribution_ggx(n_dot_h, alpha) * visibility_smith(n_dot_v, n_dot_l, alpha);
    vec3 diffuse = (1.0 - f) * (1.0 - metallic) * albedo / PI;
    return (diffuse + specular) * radiance * n_dot_l;
}

// How much of a local light reaches a point `dist` away: inverse square, faded smoothly to 0 at the range
float falloff(float dist, float range) {
    float ratio = dist / range;
    float window = clamp(1.0 - ratio * ratio * ratio * ratio, 0.0, 1.0);
    return window * window / max(dist * dist, 1e-4);
}

// Blue (few lights) over green and yellow to red (many)
vec3 heat(uint count) {
    float t = clamp(float(count) / 24.0, 0.0, 1.0);
    vec3 cold = vec3(0.05, 0.1, 0.6);
    vec3 mid = vec3(0.1, 0.85, 0.3);
    vec3 warm = vec3(1.0, 0.85, 0.1);
    vec3 hot = vec3(1.0, 0.1, 0.05);
    if (t < 0.33) return mix(cold, mid, t / 0.33);
    if (t < 0.66) return mix(mid, warm, (t - 0.33) / 0.33);
    return mix(warm, hot, (t - 0.66) / 0.34);
}

void main() {
    frame_data f = pc.frame;
    vec4 base = pc.base_color * v_color;
    vec3 emissive = pc.emissive_roughness.rgb;
    if ((pc.flags & DRAW_UNLIT) != 0u) {
        out_color = vec4(base.rgb + emissive, 1.0);
        return;
    }

    vec3 v = normalize(f.camera_position.xyz - v_world);
    vec3 n = v_normal;
    if (dot(n, n) < 1e-8) {
        n = cross(dFdx(v_world), dFdy(v_world));    // no normals: the triangle's own
    }
    n = normalize(n);
    if (dot(n, v) < 0.0) {
        n = -n;                                     // seen from behind: light that side
    }
    if (f.view_mode == 2u) {
        out_color = vec4(base.rgb, 1.0);
        return;
    }
    if (f.view_mode == 3u) {
        out_color = vec4(n * 0.5 + 0.5, 1.0);
        return;
    }

    float metallic = clamp(pc.metallic, 0.0, 1.0);
    float roughness = clamp(pc.emissive_roughness.a, 0.04, 1.0);
    vec3 color = f.ambient.rgb * base.rgb * (1.0 - 0.5 * metallic) + emissive;

    for (uint i = 0u; i < f.directional_count; i++) {
        light l = f.lights.items[i];
        color += shade(n, v, -l.direction_kind.xyz, l.color_intensity.rgb, base.rgb, metallic, roughness);
    }

    // the fragment's cluster: its tile and its depth slice
    float view_z = -(f.view * vec4(v_world, 1.0)).z;
    uvec2 tile = min(uvec2(gl_FragCoord.xy) / f.grid.w, f.grid.xy - 1u);
    uint slice = uint(clamp(log(max(view_z, 1e-4)) * f.depth_slicing.z - f.depth_slicing.w, 0.0, float(f.grid.z - 1u)));
    uint index = tile.x + tile.y * f.grid.x + slice * f.grid.x * f.grid.y;
    uint count = pc.clusters.values[index];
    uint first = cluster_total(f) + index * MAX_LIGHTS_PER_CLUSTER;
    uint listed = min(count, MAX_LIGHTS_PER_CLUSTER);
    for (uint k = 0u; k < listed; k++) {
        light l = f.lights.items[pc.clusters.values[first + k]];
        vec3 to_light = l.position_range.xyz - v_world;
        float dist = length(to_light);
        if (dist >= l.position_range.w) {
            continue;
        }
        to_light /= max(dist, 1e-4);
        float amount = falloff(dist, l.position_range.w);
        if (uint(l.direction_kind.w) == LIGHT_SPOT) {
            float cos_angle = dot(-to_light, l.direction_kind.xyz);
            amount *= smoothstep(l.cone.x, l.cone.y, cos_angle);
        }
        if (amount > 0.0) {
            color += shade(n, v, to_light, l.color_intensity.rgb * amount, base.rgb, metallic, roughness);
        }
    }

    if (f.view_mode == 1u) {
        float luminance = dot(color, vec3(0.2126, 0.7152, 0.0722));
        color = mix(vec3(luminance * 0.25), heat(count), 0.7);
    }
    out_color = vec4(color, 1.0);
}

// The forward pass: the material's surface (surface.glsl) shaded with metallic-roughness (GGX distribution,
// Smith-Schlick visibility, Schlick Fresnel) by the directional lights and the local lights of the fragment's cluster,
// into the HDR target. Unlit materials, points and lines (DRAW_UNLIT) show base colour plus emissive. Masked materials
// leave holes under their cutoff; translucent ones come out premultiplied by their opacity, additive ones as light to
// add. View modes: the lights per cluster as a heatmap over the lit image, the base colour, the normals.

layout(location = 0) out vec4 out_color;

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
vec3 shade(vec3 n, vec3 v, vec3 to_light, vec3 radiance, vec3 albedo, float metallic, float roughness, vec3 f0) {
    vec3 h = normalize(v + to_light);
    float n_dot_l = max(dot(n, to_light), 0.0);
    if (n_dot_l <= 0.0) {
        return vec3(0.0);
    }
    float n_dot_v = max(dot(n, v), 1e-4);
    float n_dot_h = max(dot(n, h), 0.0);
    float v_dot_h = max(dot(v, h), 0.0);
    float alpha = max(roughness * roughness, 0.002);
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

// What the fragment writes for `color` with the material's opacity: premultiplied for translucent materials, light
// to add for additive ones, opaque otherwise
vec4 blended(vec3 color, float opacity) {
#if defined(MATERIAL_BLEND_TRANSLUCENT)
    float a = clamp(opacity, 0.0, 1.0);
    return vec4(color * a, a);
#elif defined(MATERIAL_BLEND_ADDITIVE)
    return vec4(color * clamp(opacity, 0.0, 1.0), 0.0);
#else
    return vec4(color, 1.0);
#endif
}

void main() {
    frame_data f = pc.frame;
    vec3 n;
    surface_output o = evaluate_surface(n);
#ifdef MATERIAL_BLEND_MASKED
    if (o.opacity < pc.alpha_cutoff) {
        discard;
    }
#endif
    vec3 base = max(o.base_color, vec3(0.0));
    if (f.view_mode == 2u) {
        out_color = blended(base, o.opacity);
        return;
    }
    if (f.view_mode == 3u) {
        out_color = blended(n * 0.5 + 0.5, o.opacity);
        return;
    }
    bool unlit = (pc.flags & DRAW_UNLIT) != 0u;
#ifdef MATERIAL_UNLIT
    unlit = true;
#endif
    if (unlit) {
        out_color = blended(base + o.emissive, o.opacity);
        return;
    }

    vec3 v = normalize(f.camera_position.xyz - v_world);
    float metallic = clamp(o.metallic, 0.0, 1.0);
    float roughness = clamp(o.roughness, 0.04, 1.0);
    vec3 f0 = mix(vec3(0.08 * clamp(o.specular, 0.0, 1.0)), base, metallic);
    vec3 color = f.ambient.rgb * base * (1.0 - 0.5 * metallic) * clamp(o.occlusion, 0.0, 1.0) + o.emissive;

    for (uint i = 0u; i < f.directional_count; i++) {
        light l = f.lights.items[i];
        color += shade(n, v, -l.direction_kind.xyz, l.color_intensity.rgb, base, metallic, roughness, f0);
    }

    // the fragment's cluster: its tile and its depth slice (no local lights, no cluster buffer: a preview)
    uint count = 0u;
    if (f.light_count > f.directional_count) {
        float view_z = -(f.view * vec4(v_world, 1.0)).z;
        uvec2 tile = min(uvec2(gl_FragCoord.xy) / f.grid.w, f.grid.xy - 1u);
        uint slice = uint(clamp(log(max(view_z, 1e-4)) * f.depth_slicing.z - f.depth_slicing.w, 0.0, float(f.grid.z - 1u)));
        uint index = tile.x + tile.y * f.grid.x + slice * f.grid.x * f.grid.y;
        count = pc.clusters.values[index];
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
                color += shade(n, v, to_light, l.color_intensity.rgb * amount, base, metallic, roughness, f0);
            }
        }
    }

    if (f.view_mode == 1u) {
        float luminance = dot(color, vec3(0.2126, 0.7152, 0.0722));
        color = mix(vec3(luminance * 0.25), heat(count), 0.7);
    }
    out_color = blended(color, o.opacity);
}

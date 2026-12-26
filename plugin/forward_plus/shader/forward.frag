// The forward pass: the material's surface (surface.glsl) shaded with metallic-roughness (GGX distribution,
// Smith-Schlick visibility, Schlick Fresnel) by the directional lights and the local lights of the fragment's cluster,
// into the HDR target. Unlit materials, points and lines (DRAW_UNLIT) show base colour plus emissive. Masked materials
// leave holes under their cutoff; translucent ones come out premultiplied by their opacity, additive ones as light to
// add. View modes: the lights per cluster as a heatmap over the lit image, the base colour, the normals, the lit image
// (the Wireframe view: wire.frag draws the edges over it), a checker of the texture coordinates and every triangle in a
// colour of its own; the level of detail (or cluster level) of every draw, and every cluster in a colour of its own.

layout(location = 0) out vec4 out_color;

// The shadow atlas (forward_plus::shadow_view each names its rectangle), read with a comparison sampler
layout(set = 1, binding = 0) uniform sampler2DShadow shadow_atlas;

// The ambient occlusion of the camera's view (half resolution, 1: open), read when the frame says so
layout(set = 1, binding = 1) uniform sampler2D ambient_occlusion;

// The depth of the water's surface as it is drawn (of the nearest blended surface that writes depth; far where there
// is none), drawn before this pass: what lies behind it is in the water
layout(set = 1, binding = 3) uniform sampler2D front_depth;

// How far in front of the camera (m along its view) the water's drawn surface is at this fragment, or a negative
// number when there is none before the fragment
float water_in_front(frame_data f) {
    float front = texelFetch(front_depth, ivec2(gl_FragCoord.xy), 0).r;
    return front >= gl_FragCoord.z - 1e-7 ? -1.0 : depth_ahead(f, front);
}

// The light of a sun (`to_sun`) that the water's waves focus on a point `under` meters below the surface, `p` its
// place (camera relative): 1 as much as flat water would let through, per colour. The surface bends the light by a
// quarter of its slope, so `under` meters down a ray lands slope * under / 4 beside where it would have: where the
// surface curves like a lens (a crest) the rays crowd together, under a trough they part. How bright that makes a
// place is how much smaller the patch of floor is that a patch of surface lights: one over the determinant of what
// the curvature (the second derivatives of the surface's height) does to it there. The curvature is that of the
// water's small waves at this moment (frame.water_ripples: the sea's own, as its wind makes them), and the stirred
// water's (what a hull leaves), so the pattern is the sea's:
// fine, quick and sharp under a breeze in shallow water, wide and slow under a swell further down, crossed by a
// boat's wake. What is finer than the light can stay together that far down (the sun is a disc, the water scatters)
// is left out, more of it the deeper, so the net widens and softens with the depth by itself, with no steps; and so
// is what is finer than a pixel shows (`pixel`: how many meters of the ground one covers here), which would flicker
vec3 water_caustics(frame_data f, vec3 p, float under, vec3 to_sun, float pixel) {
    // where the light came through the surface: up from `p` along the sun's way as the water bends it
    vec2 flat_sun = to_sun.xz / 1.333;
    float steep = sqrt(max(1.0 - dot(flat_sun, flat_sun), 0.05));
    vec2 at = p.xz + flat_sun / steep * under;
    float thrown = 0.25 * under / steep;
    float smeared = length(vec2(0.004 + 0.02 * under, 0.6 * pixel));    // m: what is finer than this is gone here
    vec3 curved = vec3(0.0);                        // minus the height's second derivatives: xx, zz, xz
    // (the longest first: from the first that is too fine on, all are)
    int ripples = min(int(f.water_shape.w), 64);
    for (int i = 0; i < ripples; i++) {
        vec4 w = f.water_ripples[i];
        float kept = exp(-0.5 * dot(w.xy, w.xy) * smeared * smeared);
        if (kept < 0.002) {
            break;
        }
        float bend = w.z * cos(dot(w.xy, at) + w.w) * kept;
        curved += bend * vec3(w.x * w.x, w.y * w.y, w.x * w.y);
    }
    // the stirred water: its slopes are in its rectangles' textures, their change from one texel to the next is the
    // curvature. Where rectangles lie over each other the first (the finest) is the water, the next where that one
    // gives way at its edge
    float open = 1.0;
    for (uint number = 0u; number < min(f.water_stirred_count, 4u) && open > 0.0; number++) {
        vec4 square = f.water_stirred[number];
        vec4 turn = f.water_stirred_turn[number];
        // (as the rectangle lies: along its own x and z)
        vec2 from = at - square.xy;
        vec2 uv = vec2(dot(from, turn.xy), dot(from, vec2(-turn.y, turn.x))) / vec2(square.z, turn.z) + 0.5;
        float inside = (1.0 - smoothstep(0.5 - square.w, 0.5 - square.w / 9.0, abs(uv.x - 0.5))) *
            (1.0 - smoothstep(0.5 - turn.w, 0.5 - turn.w / 9.0, abs(uv.y - 0.5)));
        if (inside <= 0.0) {
            continue;
        }
        texture_slot stirred = texture_slot(f.water_stirred_images[number], f.water_stirred_sampling);
        vec2 texel = 1.0 / texture_size(stirred);
        float cell = square.z * texel.x;
        vec2 east = sample_texture_level(stirred, uv + vec2(texel.x, 0.0), 0.0).gb;
        vec2 west = sample_texture_level(stirred, uv - vec2(texel.x, 0.0), 0.0).gb;
        vec2 south = sample_texture_level(stirred, uv + vec2(0.0, texel.y), 0.0).gb;
        vec2 north = sample_texture_level(stirred, uv - vec2(0.0, texel.y), 0.0).gb;
        float kept = inside * open * exp(-0.5 * smeared * smeared / (cell * cell));
        // (along the rectangle's own x and z, then along the world's)
        vec3 bent = vec3(east.x - west.x, south.y - north.y, 0.5 * (south.x - north.x + east.y - west.y)) / cell;
        curved -= kept * vec3(turn.x * turn.x * bent.x - 2.0 * turn.x * turn.y * bent.z + turn.y * turn.y * bent.y,
            turn.y * turn.y * bent.x + 2.0 * turn.x * turn.y * bent.z + turn.x * turn.x * bent.y,
            turn.x * turn.y * (bent.x - bent.y) + (turn.x * turn.x - turn.y * turn.y) * bent.z);
        open *= 1.0 - inside;
    }
    // (red is bent a little less than blue: the bright lines have coloured edges)
    vec3 throws = thrown * vec3(0.97, 1.0, 1.035);
    vec3 landed = (1.0 - throws * curved.x) * (1.0 - throws * curved.y) - throws * throws * curved.z * curved.z;
    vec3 light = min(1.0 / sqrt(landed * landed + 0.03), vec3(4.0));
    // how much of it shows: the water's own setting, none right under the surface (nothing is focused yet), less
    // far down (the water scatters it away)
    float shows = clamp(f.water_level.w, 0.0, 2.0) * smoothstep(0.0, 0.25, under) * exp(-under * 0.06);
    return max(mix(vec3(1.0), light, shows), vec3(0.0));
}

// The surface's own normal for the shadows' offset (not the material's): the mesh's, or the triangle's
vec3 shadow_normal() {
    vec3 g = v_normal;
    if (dot(g, g) < 1e-8) {
        g = cross(dFdx(v_world), dFdy(v_world));
    }
    g = normalize(g);
    return gl_FrontFacing ? g : -g;
}

// One tap of the shadow filter: the atlas at `base` moved by (`u`, `v`) texels, kept inside the view's rectangle
float shadow_tap(vec2 base, float u, float v, vec2 texel, vec2 low, vec2 high, float depth) {
    return texture(shadow_atlas, vec3(clamp(base + vec2(u, v) * texel, low, high), depth));
}

// How much of a shadow view's light reaches the point `p` with the normal `g`: 1 lit, 0 in its shadow. The point is
// moved along its normal by a texel (more as the surface turns from the light) so it doesn't shadow itself, and then by
// `moved`: the place asked about lies that far from the surface (where its light came into the water). The atlas
// is read with Castaño's optimized PCF (each tap a bilinear comparison weighted so that together they make a smooth
// tent): 3 x 3 texels with 4 taps, 5 x 5 with 9 or 7 x 7 with 16 as the view's softness grows
float view_shadow(shadow_view v, vec3 p, vec3 g, float n_dot_l, float light_distance, vec3 moved) {
    float texel_size = v.position.w > 0.5 ? v.texel * light_distance : v.texel;
    vec3 q = p + g * texel_size * (1.0 + 2.0 * (1.0 - n_dot_l)) + moved;
    vec4 clip = v.view_projection * vec4(q, 1.0);
    if (clip.w <= 0.0) {
        return 1.0;
    }
    vec3 ndc = clip.xyz / clip.w;
    if (abs(ndc.x) > 1.0 || abs(ndc.y) > 1.0 || ndc.z > 1.0) {
        return 1.0;
    }
    float depth = clamp(ndc.z, 0.0, 1.0);
    vec2 size = vec2(textureSize(shadow_atlas, 0));
    vec2 texel = 1.0 / size;
    vec2 uv = v.rect.xy + (ndc.xy * 0.5 + 0.5) * v.rect.zw;
    vec2 low = v.rect.xy + texel * 0.5;
    vec2 high = v.rect.xy + v.rect.zw - texel * 0.5;
    vec2 at = uv * size;
    vec2 base_texel = floor(at + 0.5);
    float s = at.x + 0.5 - base_texel.x;
    float t = at.y + 0.5 - base_texel.y;
    vec2 base = (base_texel - 0.5) * texel;
    float sum = 0.0;
    if (v.softness < 1.2) {
        float uw0 = 3.0 - 2.0 * s;
        float uw1 = 1.0 + 2.0 * s;
        float u0 = (2.0 - s) / uw0 - 1.0;
        float u1 = s / uw1 + 1.0;
        float vw0 = 3.0 - 2.0 * t;
        float vw1 = 1.0 + 2.0 * t;
        float v0 = (2.0 - t) / vw0 - 1.0;
        float v1 = t / vw1 + 1.0;
        sum += uw0 * vw0 * shadow_tap(base, u0, v0, texel, low, high, depth);
        sum += uw1 * vw0 * shadow_tap(base, u1, v0, texel, low, high, depth);
        sum += uw0 * vw1 * shadow_tap(base, u0, v1, texel, low, high, depth);
        sum += uw1 * vw1 * shadow_tap(base, u1, v1, texel, low, high, depth);
        return sum / 16.0;
    }
    if (v.softness < 2.2) {
        float uw0 = 4.0 - 3.0 * s;
        float uw1 = 7.0;
        float uw2 = 1.0 + 3.0 * s;
        float u0 = (3.0 - 2.0 * s) / uw0 - 2.0;
        float u1 = (3.0 + s) / uw1;
        float u2 = s / uw2 + 2.0;
        float vw0 = 4.0 - 3.0 * t;
        float vw1 = 7.0;
        float vw2 = 1.0 + 3.0 * t;
        float v0 = (3.0 - 2.0 * t) / vw0 - 2.0;
        float v1 = (3.0 + t) / vw1;
        float v2 = t / vw2 + 2.0;
        sum += uw0 * vw0 * shadow_tap(base, u0, v0, texel, low, high, depth);
        sum += uw1 * vw0 * shadow_tap(base, u1, v0, texel, low, high, depth);
        sum += uw2 * vw0 * shadow_tap(base, u2, v0, texel, low, high, depth);
        sum += uw0 * vw1 * shadow_tap(base, u0, v1, texel, low, high, depth);
        sum += uw1 * vw1 * shadow_tap(base, u1, v1, texel, low, high, depth);
        sum += uw2 * vw1 * shadow_tap(base, u2, v1, texel, low, high, depth);
        sum += uw0 * vw2 * shadow_tap(base, u0, v2, texel, low, high, depth);
        sum += uw1 * vw2 * shadow_tap(base, u1, v2, texel, low, high, depth);
        sum += uw2 * vw2 * shadow_tap(base, u2, v2, texel, low, high, depth);
        return sum / 144.0;
    }
    float uw[4] = float[4](5.0 * s - 6.0, 11.0 * s - 28.0, -(11.0 * s + 17.0), -(5.0 * s + 1.0));
    float us[4] = float[4]((4.0 * s - 5.0) / uw[0] - 3.0, (4.0 * s - 16.0) / uw[1] - 1.0, -(7.0 * s + 5.0) / uw[2] + 1.0, -s / uw[3] + 3.0);
    float vw[4] = float[4](5.0 * t - 6.0, 11.0 * t - 28.0, -(11.0 * t + 17.0), -(5.0 * t + 1.0));
    float vs[4] = float[4]((4.0 * t - 5.0) / vw[0] - 3.0, (4.0 * t - 16.0) / vw[1] - 1.0, -(7.0 * t + 5.0) / vw[2] + 1.0, -t / vw[3] + 3.0);
    for (int y = 0; y < 4; y++) {
        for (int x = 0; x < 4; x++) {
            sum += uw[x] * vw[y] * shadow_tap(base, us[x], vs[y], texel, low, high, depth);
        }
    }
    return sum / 2704.0;
}

// The shadow on `p` from light `l` (1 without one): a directional light's cascade by the point's distance along the
// view (faded out over the last tenth of the last one), a spot light's view, a point light's face. `moved`: see
// view_shadow
float light_shadow(light l, vec3 p, vec3 g, float n_dot_l, float view_depth, vec3 moved) {
    int first = int(l.shadow.x);
    int count = int(l.shadow.y);
    frame_data f = pc.frame;
    if (first < 0 || count <= 0 || n_dot_l <= 0.0) {
        return 1.0;
    }
    // (which view it is first, then its look once for all kinds: the filter is long, and every copy of it takes registers)
    uint kind = uint(l.direction_kind.w);
    int at = 0;
    float distance_to_light = 1.0;
    float fade = 1.0;
    if (kind == LIGHT_DIRECTIONAL) {
        while (at < count && view_depth > f.shadows.items[first + at].split) {
            at++;
        }
        if (at == count) {
            return 1.0;
        }
        if (at == count - 1) {
            float split = f.shadows.items[first + at].split;
            fade = clamp((split - view_depth) / (split * 0.1), 0.0, 1.0);
        }
    } else {
        vec3 d = p - l.position_range.xyz;
        distance_to_light = length(d);
        if (kind == LIGHT_POINT && count >= 6) {
            vec3 a = abs(d);
            if (a.x >= a.y && a.x >= a.z) {
                at = d.x > 0.0 ? 0 : 1;
            } else if (a.y >= a.z) {
                at = d.y > 0.0 ? 2 : 3;
            } else {
                at = d.z > 0.0 ? 4 : 5;
            }
        }
    }
    return mix(1.0, view_shadow(f.shadows.items[first + at], p, g, n_dot_l, distance_to_light, moved), fade);
}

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

// What the lights, the sky and the material itself send from the fragment towards the eye, before what lies between them:
// `under` meters of water are over it. `count`: how many local lights its cluster has
vec3 lit_surface(frame_data f, surface_output o, vec3 n, vec3 base, float view_depth, float under, float pixel_across, float traced_slope, vec3 g, out uint count) {
    vec3 v = normalize(f.camera_position.xyz - v_world);
    float metallic = clamp(o.metallic, 0.0, 1.0);
    float roughness = clamp(o.roughness, 0.04, 1.0);
    vec3 f0 = mix(vec3(0.08 * clamp(o.specular, 0.0, 1.0)), base, metallic);
    vec3 ambient = mix(f.ambient_below.rgb, f.ambient.rgb, clamp(n.y * 0.5 + 0.5, 0.0, 1.0));
    float occluded = clamp(o.occlusion, 0.0, 1.0);
    if (f.use_occlusion == 1u) {
        occluded *= texture(ambient_occlusion, gl_FragCoord.xy * f.screen.zw).r;
    }
    vec3 color = ambient * base * (1.0 - 0.5 * metallic) * occluded + o.emissive;
    // a sky material's light in its place: all around for the diffuse part, along the reflection for the rest (how much of
    // it a surface sends back: the split sum's second half, fitted by Karis 2014)
    vec3 sky_reflected = vec3(0.0);
    if (f.sky.y > 0.5) {
        color = textureLod(sky_around, n, 0.0).rgb * f.sky.z * base * (1.0 - metallic) * occluded + o.emissive;
        if (max(max(f0.r, f0.g), f0.b) > 0.0) {
            vec4 r = roughness * vec4(-1.0, -0.0275, -0.572, 0.022) + vec4(1.0, 0.0425, 1.04, -0.04);
            float n_v = clamp(dot(n, v), 0.0, 1.0);
            float a004 = min(r.x * r.x, exp2(-9.28 * n_v)) * r.x + r.y;
            vec2 ab = vec2(-1.04, 1.04) * a004 + r.zw;
            vec3 along;
            sky_light(reflect(-v, n), roughness, along);
            sky_reflected = along * (f0 * ab.x + ab.y) * occluded;
        }
    }
    // a surface without diffuse or specular light of its own (black, specular 0: the water's, which lights itself)
    // takes nothing from the lights, so their shadows aren't looked up either
    vec3 diffuse_part = base * (1.0 - metallic);
    bool takes_light = max(max(f0.r, f0.g), f0.b) > 0.0 || max(max(diffuse_part.r, diffuse_part.g), diffuse_part.b) > 0.0;
    uint directionals = takes_light ? f.directional_count : 0u;

    if (under > 0.0) {
        color *= exp(-f.water_absorption.rgb * under);   // the sky's light comes down through the water too
        sky_reflected = vec3(0.0);
    }
    // the path tracer's lighting of this pixel (when it is this fragment's surface): the sun's light that reaches it
    // (through water and glass, with the caustics) instead of the shadow maps, and what a smooth surface reflects
    vec3 traced_sun;
    vec3 traced_reflection;
    bool traced_reflects;
    float traced_distance = length(v_world - f.camera_position.xyz);
    bool traced = traced_at(f, gl_FragCoord.xy, traced_distance, traced_slope, o.thickness, traced_sun, traced_reflection,
        traced_reflects);
    if (traced && traced_reflects && (f.traced_flags & TRACED_REFLECTIONS) != 0u && roughness < 0.4) {
        float n_dot_v = clamp(dot(n, v), 0.0, 1.0);
        vec3 reflected = f0 + (max(vec3(1.0 - roughness), f0) - f0) * pow(1.0 - n_dot_v, 5.0);
        // (the rays that meet nothing bring the sky back themselves)
        float mirrors = 1.0 - smoothstep(0.25, 0.4, roughness);
        color += reflected * traced_reflection * occluded * mirrors;
        sky_reflected *= 1.0 - mirrors;
    }
    color += sky_reflected;
    for (uint i = 0u; i < directionals; i++) {
        light l = f.lights.items[i];
        vec3 to_sun = -l.direction_kind.xyz;
        if (traced && (f.traced_flags & TRACED_SHADOWS) != 0u && float(i) == f.sun.z) {
            vec3 arriving = l.color_intensity.rgb * traced_sun * sun_through_shade(f, v_world);
            // under water where the traced caustics don't reach (or are off): this renderer's own pattern
            if (under > 0.0) {
                vec2 off = abs(v_world.xz - f.camera_position.xz);
                float own = (f.traced_flags & TRACED_CAUSTICS) == 0u ? 1.0
                    : smoothstep(f.traced_reach * 0.84, f.traced_reach, max(off.x, off.y));
                arriving *= mix(vec3(1.0), water_caustics(f, v_world, under, to_sun, pixel_across), own);
            }
            if (dot(arriving, arriving) > 0.0) {
                color += shade(n, v, to_sun, arriving, base, metallic, roughness, f0);
            }
            continue;
        }
        float down = max(under, 0.0) * 1.5;     // the light's way in the water (a sun at the horizon: as steep as it gets)
        vec3 ways[3] = vec3[3](to_sun * o.thickness, vec3(0.0), vec3(0.0));
        int asked = 1;
        if (under > 0.0 && to_sun.y > 0.0) {
            // under water the light came down bent: steeper than the sun stands, from where it went into the water.
            // What floats there casts the shadow (so it lies where the water's pattern of light has it); what stands
            // in the water between here and the surface still does too: whatever the straight way to the sun meets
            // before it leaves the water
            vec3 inside = vec3(to_sun.x, 0.0, to_sun.z) / 1.333;
            inside.y = sqrt(max(1.0 - dot(inside, inside), 0.0));
            down = under / inside.y;
            ways[0] = inside * down;
            ways[2] = to_sun * (under / max(to_sun.y, 0.2));
            asked = 3;
        }
        float seen[3] = float[3](1.0, 0.0, 0.0);
        for (int k = 0; k < asked && seen[0] > 0.0; k++) {
            seen[k] = light_shadow(l, v_world, g, dot(g, to_sun), view_depth, ways[k]);
        }
        float lit = seen[0] * (1.0 - clamp(seen[2] - seen[1], 0.0, 1.0));
        if (lit > 0.0) {
            vec3 arriving = l.color_intensity.rgb * lit;
            if (float(i) == f.sun.z) {
                arriving *= sun_through_shade(f, v_world);
            }
            if (under > 0.0) {
                arriving *= exp(-f.water_absorption.rgb * down) * water_caustics(f, v_world, under, to_sun, pixel_across);
            }
            color += shade(n, v, to_sun, arriving, base, metallic, roughness, f0);
        }
    }

    // the fragment's cluster: its tile and its depth slice (no local lights, no cluster buffer: a preview)
    count = 0u;
    if (f.light_count > f.directional_count) {
        float view_z = view_depth;
        uvec2 tile = min(uvec2(gl_FragCoord.xy) / f.grid.w, f.grid.xy - 1u);
        uint slice = uint(clamp(log(max(view_z, 1e-4)) * f.depth_slicing.z - f.depth_slicing.w, 0.0, float(f.grid.z - 1u)));
        uint index = tile.x + tile.y * f.grid.x + slice * f.grid.x * f.grid.y;
        count = pc.clusters.values[index];
        uint first = cluster_total(f) + index * MAX_LIGHTS_PER_CLUSTER;
        uint listed = takes_light ? min(count, MAX_LIGHTS_PER_CLUSTER) : 0u;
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
                amount *= light_shadow(l, v_world, g, dot(g, to_light), view_depth, to_light * o.thickness);
            }
            if (amount > 0.0) {
                color += shade(n, v, to_light, l.color_intensity.rgb * amount, base, metallic, roughness, f0);
            }
        }
    }
    return color;
}

// What is left of `color` on its way from the fragment to the eye, `away` meters: through `in_water` meters of water, then the
// air with its fog and what lies in it (none of that under water)
vec3 on_its_way(frame_data f, vec3 color, float in_water, float away) {
    if (in_water > 0.0) {
#ifdef MATERIAL_BLEND_ADDITIVE
        color *= exp(-f.water_absorption.rgb * in_water);
#else
        color = through_water(f, color, in_water);
#endif
    }
    if (!camera_under_water(f)) {
        color = air_before(f, color, gl_FragCoord.xy, away);
        vec3 fog_rgb;
        float fogged = fog_amount(f, v_world - f.camera_position.xyz, fog_rgb);
        if (f.sky.y > 0.5) {
            fog_rgb = mix(fog_rgb, textureLod(sky_blurred, fog_way(v_world - f.camera_position.xyz), 1.0).rgb, f.sky.w);
        }
#ifdef MATERIAL_BLEND_ADDITIVE
        color *= 1.0 - fogged;
#else
        color = mix(color, fog_rgb, fogged);
#ifndef MATERIAL_BLEND_TRANSLUCENT
        color = beams_before(f, color, gl_FragCoord.xy, v_world - f.camera_position.xyz);
#endif
#endif
    }
    return color;
}

void main() {
    frame_data f = pc.frame;
    float view_depth = -(f.view * vec4(v_world, 1.0)).z;
    float away = length(v_world - f.camera_position.xyz);
    // the water between the camera and the surface, m: from above what lies behind the water's surface as it is drawn, from
    // under it what lies before that
    float in_water = 0.0;
    // and over the surface: the sun's light comes through it (absorbed on its way down) and is focused into caustics by the
    // waves. None over the water's own surface and what floats in it
    float under = 0.0;
    if (water_on(f)) {
        float surface_ahead = water_in_front(f);
        float before_it = surface_ahead < 0.0 ? away : away * clamp(surface_ahead / max(view_depth, 1e-4), 0.0, 1.0);
        if (camera_under_water(f)) {
            in_water = before_it;
#if !defined(MATERIAL_BLEND_TRANSLUCENT) && !defined(MATERIAL_BLEND_ADDITIVE)
            under = water_depth(f, v_world);
        } else if (surface_ahead >= 0.0) {
            // (so deep under the surface this is about as far as the way through the water goes down)
            in_water = away - before_it;
            under = max(in_water * max(-v_world.y / max(away, 1e-6), 0.0), 0.001);
#endif
        }
    }
    // (so much water that nothing of the surface is to be seen: it isn't worked out. The holes of masked ones have to be, and
    // unlit ones show through any water)
    bool hidden = hidden_by_water(f, in_water) && f.view_mode == 0u && (this_instance().flags & DRAW_UNLIT) == 0u;
#if !defined(MATERIAL_BLEND_OPAQUE) || defined(MATERIAL_UNLIT)
    hidden = false;
#endif
    vec3 n = vec3(0.0, 1.0, 0.0);
    surface_output o = plain_surface(0.0);
    if (!hidden) {
        o = evaluate_surface(n);
    }
#ifdef MATERIAL_BLEND_MASKED
    if (o.opacity < this_instance().alpha_cutoff) {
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
    // light from the camera's side, so the shape reads in the views without lighting
    float facing = 0.35 + 0.65 * abs(dot(n, normalize(f.camera_position.xyz - v_world)));
    if (f.view_mode == 5u) {
        // eight squares per unit of the texture coordinates, a grid line at every unit; magenta: none
        vec2 cells = floor(v_uv * 8.0);
        float even = mod(cells.x + cells.y, 2.0);
        vec3 checker = mix(vec3(0.18, 0.18, 0.2), vec3(0.85, 0.85, 0.82), even);
        vec2 unit = abs(fract(v_uv + 0.5) - 0.5) / max(fwidth(v_uv), vec2(1e-5));
        checker = mix(vec3(0.95, 0.35, 0.1), checker, clamp(min(unit.x, unit.y) - 0.5, 0.0, 1.0));
#ifndef HAS_UV
        checker = vec3(0.9, 0.1, 0.8);
#endif
        out_color = blended(checker * facing, o.opacity);
        return;
    }
    if (f.view_mode == 6u) {
        // a colour from the triangle's number (without gl_PrimitiveID: from its plane, so coplanar neighbours share
        // one): small triangles make noise, large ones flat patches
#ifdef HAS_PRIMITIVE_ID
        uint h = uint(gl_PrimitiveID) * 2654435761u;
#else
        vec3 facet = normalize(cross(dFdx(v_world), dFdy(v_world)));
        uvec3 q = uvec3(ivec3(facet * 1024.0) + 1024);
        uint h = (q.x * 73856093u) ^ (q.y * 19349663u) ^ (q.z * 83492791u)
            ^ uint(int(dot(facet, v_world) * 256.0)) * 2654435761u;
#endif
        h ^= h >> 15;
        h *= 2246822519u;
        h ^= h >> 13;
        vec3 color = vec3(float(h & 255u), float((h >> 8) & 255u), float((h >> 16) & 255u)) / 255.0;
        out_color = blended((0.25 + 0.75 * color) * facing, o.opacity);
        return;
    }
    if (f.view_mode == 7u || f.view_mode == 8u) {
        // the level of detail or cluster level each draw is at, or every cluster (a mesh without clusters: every
        // object) in a colour of its own
        vec3 color = f.view_mode == 7u ? level_color(v_debug >> 24u) : cluster_color(v_debug & 0xffffffu);
        out_color = blended(color * facing, o.opacity);
        return;
    }
    if (f.view_mode == 9u) {
        // the ambient occlusion the ambient light is multiplied by (the material's times the view's)
        float ao = clamp(o.occlusion, 0.0, 1.0);
        if (f.use_occlusion == 1u) {
            ao *= texture(ambient_occlusion, gl_FragCoord.xy * f.screen.zw).r;
        }
        out_color = blended(vec3(ao), o.opacity);
        return;
    }
    bool unlit = (this_instance().flags & DRAW_UNLIT) != 0u;
#ifdef MATERIAL_UNLIT
    unlit = true;
#endif
    if (unlit) {
        out_color = blended(base + o.emissive, o.opacity);
        return;
    }

    // (taken here: there are none inside a branch)
    vec3 g = shadow_normal();
    float pixel_across = max(length(dFdx(v_world.xz)), length(dFdy(v_world.xz)));
    float slope = fwidth(away);
    uint count = 0u;
    vec3 color = vec3(0.0);
    if (!hidden) {
        color = lit_surface(f, o, n, base, view_depth, under, pixel_across, slope, g, count);
    }

    if (f.view_mode == 1u) {
        float luminance = dot(color, vec3(0.2126, 0.7152, 0.0722));
        color = mix(vec3(luminance * 0.25), heat(count), 0.7);
    } else {
        color = on_its_way(f, color, in_water, away);
    }
    out_color = blended(color, o.opacity);
}

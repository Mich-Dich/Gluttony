// What the forward pass and the masked depth prepass share: the material's surface at this fragment, with the mesh's
// normal and tangent frame worked out and the material's tangent-space normal applied.

layout(location = 0) in vec3 v_world;
layout(location = 1) in vec3 v_normal;
layout(location = 2) in vec4 v_color;
layout(location = 3) in vec2 v_uv;
layout(location = 4) in vec4 v_tangent;
layout(location = 5) flat in uint v_instance;
layout(location = 6) flat in uint v_debug;

// The fragment's instance (what the vertex shader read)
draw_instance this_instance() {
    return pc.instances.items[v_instance];
}

// A surface as a material finds it before it says what it is, `lit` (0: nothing of it is) of its light
surface_output plain_surface(float lit) {
    surface_output o;
    o.base_color = vec3(lit);
    o.metallic = 0.0;
    o.roughness = 0.5;
    o.specular = 0.5 * lit;
    o.emissive = vec3(0.0);
    o.opacity = 1.0;
    o.normal = vec3(0.0, 0.0, 1.0);
    o.occlusion = 1.0;
    o.transmission = 0.0;
    o.ior = 1.5;
    o.absorption = vec3(0.0);
    o.scattering = vec3(0.0);
    o.translucency = 0.0;
    o.thickness = 0.0;
    return o;
}

// The material's surface; `n` the shading normal (world space, facing the viewer on two-sided back faces)
surface_output evaluate_surface(out vec3 n) {
    params = this_instance().material;
    frame_data f = pc.frame;
    vec3 v = normalize(f.camera_position.xyz - v_world);

    // the mesh's normal: its own, or the triangle's (from the derivatives) when it has none
    vec3 geometric = v_normal;
    bool derived = dot(geometric, geometric) < 1e-8;
    if (derived) {
        geometric = cross(dFdx(v_world), dFdy(v_world));
    }
    geometric = normalize(geometric);
    if (derived) {
        if (dot(geometric, v) < 0.0) {
            geometric = -geometric;
        }
    } else if (!gl_FrontFacing) {
        geometric = -geometric;                     // a two-sided material's back face (one-sided ones are culled)
    }

    surface_input i;
    i.world_position = v_world;
    i.world_normal = geometric;
    i.world_tangent = v_tangent;
    i.uv = v_uv;
    i.color = v_color;
    i.view_direction = v;
    i.screen_uv = gl_FragCoord.xy * f.screen.zw;
    i.time = f.time;
    i.front_facing = gl_FrontFacing;
    i.camera_world = f.camera_world.xyz;
    i.camera_tile = f.camera_tile.xyz;

    surface_output o = plain_surface(1.0);
    surface(i, o);

    // the tangent frame: the mesh's tangents, else one from the texture coordinates' derivatives
    n = geometric;
    vec3 tn = o.normal;
    if (abs(tn.x) + abs(tn.y) > 1e-4) {
        vec3 t;
        vec3 b;
        bool have = false;
        if (dot(v_tangent.xyz, v_tangent.xyz) > 1e-8) {
            t = normalize(v_tangent.xyz - geometric * dot(geometric, v_tangent.xyz));
            b = cross(geometric, t) * (v_tangent.w < 0.0 ? -1.0 : 1.0);
            have = true;
        } else {
            vec3 dp1 = dFdx(v_world);
            vec3 dp2 = dFdy(v_world);
            vec2 duv1 = dFdx(v_uv);
            vec2 duv2 = dFdy(v_uv);
            vec3 dp2perp = cross(dp2, geometric);
            vec3 dp1perp = cross(geometric, dp1);
            t = dp2perp * duv1.x + dp1perp * duv2.x;
            b = dp2perp * duv1.y + dp1perp * duv2.y;
            float longest = max(dot(t, t), dot(b, b));
            if (longest > 1e-20) {
                float scale = inversesqrt(longest);
                t *= scale;
                b *= scale;
                have = true;
            }
        }
        if (have) {
            n = normalize(t * tn.x + b * tn.y + geometric * tn.z);
        }
    }
#if !defined(MATERIAL_BLEND_TRANSLUCENT) && !defined(MATERIAL_BLEND_ADDITIVE) && !defined(MATERIAL_UNLIT)
    make_wet(f.wet, o, n, geometric, v_world, f.camera_world.xyz, f.time, (this_instance().flags & DRAW_MOVES) != 0u);
#endif
    return o;
}

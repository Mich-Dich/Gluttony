// What the hit shaders share (closest.rchit, opacity.rahit, shadow.rahit): the material's surface where a ray hit an
// instance's triangle, with the mesh's attributes interpolated, the ray cone's texture level and the normal frame.

layout(push_constant, std430) uniform trace_constants {
    frame_data frame;
} pc;

// The contract's wind_at
vec3 wind_at(vec3 world_position) {
    return wind_over(pc.frame.wind, world_position);
}

// (the tracer's own rays bring the sky back)
bool sky_light(vec3 direction, float roughness, out vec3 light) {
    light = vec3(0.0);
    return false;
}

hitAttributeEXT vec2 hit_barycentrics;

// The hit's triangle and its surface
struct hit_surface {
    surface_input i;
    surface_output o;
    vec3 geometric;             // the triangle's normal on the side the ray came from, world space
    vec3 normal;                // the shading normal: the material's applied to the mesh's frame, same side
    uint flags;                 // the instance's
};

// The material's surface at the hit; `cone_width` is the ray cone's width there (0: texture level 0)
hit_surface surface_at_hit(float cone_width) {
    instance_data inst = pc.frame.instances.items[gl_InstanceCustomIndexEXT];
    params = material_parameters(inst.material);
    uint first = inst.first_index + uint(gl_PrimitiveID) * 3u;
    uint i0 = inst.indices.items[first];
    uint i1 = inst.indices.items[first + 1u];
    uint i2 = inst.indices.items[first + 2u];
    shading_vertex a = inst.vertices.items[i0];
    shading_vertex b = inst.vertices.items[i1];
    shading_vertex c = inst.vertices.items[i2];
    vec3 p0 = inst.positions.items[i0];
    vec3 p1 = inst.positions.items[i1];
    vec3 p2 = inst.positions.items[i2];
    vec3 w = vec3(1.0 - hit_barycentrics.x - hit_barycentrics.y, hit_barycentrics.x, hit_barycentrics.y);
    vec3 dir = gl_WorldRayDirectionEXT;

    // the triangle in world space (relative to the camera), its normal on the ray's side
    mat3 to_world = mat3(gl_ObjectToWorldEXT);
    vec3 e1 = to_world * (p1 - p0);
    vec3 e2 = to_world * (p2 - p0);
    vec3 face = cross(e1, e2);
    float area = length(face);
    face = area > 0.0 ? face / area : vec3(0.0, 0.0, 1.0);
    vec3 n_object = a.normal_u.xyz * w.x + b.normal_u.xyz * w.y + c.normal_u.xyz * w.z;
    bool has_normal = dot(n_object, n_object) > 1e-8;
    vec3 n = has_normal ? normalize((n_object * gl_WorldToObjectEXT).xyz) : face;
    // front: the side the mesh's normal (or the counter-clockwise winding) faces
    bool front = dot(n, dir) < 0.0;
    vec3 geometric = dot(face, dir) < 0.0 ? face : -face;
    if (!front) {
        n = -n;
    }

    vec2 uv0 = vec2(a.normal_u.w, a.v_color.x);
    vec2 uv1 = vec2(b.normal_u.w, b.v_color.x);
    vec2 uv2 = vec2(c.normal_u.w, c.v_color.x);
    vec2 uv = uv0 * w.x + uv1 * w.y + uv2 * w.z;
    vec4 tangent = a.tangent * w.x + b.tangent * w.y + c.tangent * w.z;
    vec4 color = vertex_color(a) * w.x + vertex_color(b) * w.y + vertex_color(c) * w.z;

    // the texture level: the uv area per world area of the triangle, times the cone's width over the cosine
    vec2 duv1 = uv1 - uv0;
    vec2 duv2 = uv2 - uv0;
    float uv_area = abs(duv1.x * duv2.y - duv2.x * duv1.y);
    if (uv_area > 0.0 && area > 0.0 && cone_width > 0.0) {
        float cosine = max(abs(dot(face, dir)), 0.05);
        pt_footprint = 0.5 * log2(uv_area / area) + log2(cone_width / cosine);
    } else {
        pt_footprint = 0.0;
    }

    hit_surface h;
    h.flags = inst.flags;
    h.geometric = geometric;
    h.i.world_position = gl_WorldRayOriginEXT + dir * gl_HitTEXT;
    h.i.world_normal = n;
    h.i.world_tangent = dot(tangent.xyz, tangent.xyz) > 1e-8 ? vec4(normalize(to_world * tangent.xyz), tangent.w) : vec4(0.0);
    h.i.uv = uv;
    h.i.color = color;
    h.i.view_direction = -dir;
    h.i.screen_uv = (vec2(gl_LaunchIDEXT.xy) + 0.5) * pc.frame.screen.zw;
    h.i.time = pc.frame.time;
    h.i.front_facing = front;
    h.i.camera_world = pc.frame.camera_world.xyz;
    h.i.camera_tile = pc.frame.camera_tile.xyz;

    h.o.base_color = vec3(1.0);
    h.o.metallic = 0.0;
    h.o.roughness = 0.5;
    h.o.specular = 0.5;
    h.o.emissive = vec3(0.0);
    h.o.opacity = 1.0;
    h.o.normal = vec3(0.0, 0.0, 1.0);
    h.o.occlusion = 1.0;
    h.o.transmission = 0.0;
    h.o.ior = 1.5;
    h.o.absorption = vec3(0.0);
    h.o.scattering = vec3(0.0);
    h.o.translucency = 0.0;
    h.o.thickness = 0.0;
    surface(h.i, h.o);

    // the material's normal in the mesh's tangent frame, or one from the texture coordinates
    h.normal = n;
    vec3 tn = h.o.normal;
    if (abs(tn.x) + abs(tn.y) > 1e-4) {
        vec3 t;
        vec3 bt;
        bool have = false;
        if (dot(h.i.world_tangent.xyz, h.i.world_tangent.xyz) > 1e-8) {
            t = normalize(h.i.world_tangent.xyz - n * dot(n, h.i.world_tangent.xyz));
            bt = cross(n, t) * (h.i.world_tangent.w < 0.0 ? -1.0 : 1.0);
            have = true;
        } else {
            float det = duv1.x * duv2.y - duv2.x * duv1.y;
            if (abs(det) > 1e-12) {
                float r = 1.0 / det;
                vec3 tu = (e1 * duv2.y - e2 * duv1.y) * r;
                vec3 tv = (e2 * duv1.x - e1 * duv2.x) * r;
                t = tu - n * dot(n, tu);
                bt = tv - n * dot(n, tv);
                have = dot(t, t) > 1e-12 && dot(bt, bt) > 1e-12;
                if (have) {
                    t = normalize(t);
                    bt = normalize(bt);
                }
            }
        }
        if (have) {
            vec3 shaded = normalize(t * tn.x + bt * tn.y + n * tn.z);
            // never facing away from the ray (the path would leak through the surface)
            h.normal = dot(shaded, -dir) > 0.0 ? shaded : n;
        }
    }
    if ((h.flags & (INSTANCE_UNLIT | INSTANCE_BLENDED | INSTANCE_REFRACTS)) == 0u) {
        make_wet(pc.frame.wet, h.o, h.normal, n, h.i.world_position, pc.frame.camera_world.xyz, pc.frame.time, false);
    }
    return h;
}

// Whether a hit on a masked or blended instance counts: masked under the cutoff doesn't; blended counts with the
// opacity's probability for shadow rays (`stochastic`; an additive one takes no light), always for radiance rays (the path goes
// through it then)
bool hit_counts(hit_surface h, uint seed, bool stochastic) {
    instance_data inst = pc.frame.instances.items[gl_InstanceCustomIndexEXT];
    if ((h.flags & INSTANCE_MASKED) != 0u) {
        return h.o.opacity >= inst.alpha_cutoff;
    }
    if (stochastic && (h.flags & INSTANCE_ADDITIVE) != 0u) {
        return false;
    }
    if (stochastic && (h.flags & INSTANCE_BLENDED) != 0u) {
        uint s = pcg_hash(seed ^ pcg_hash(uint(gl_PrimitiveID) * 9781u + uint(gl_InstanceCustomIndexEXT)));
        return random_float(s) < clamp(h.o.opacity, 0.0, 1.0);
    }
    return true;
}

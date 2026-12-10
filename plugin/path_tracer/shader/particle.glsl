// The particles' hit groups (procedural: the particles' instance is a structure of boxes, one per particle). One text,
// three shaders by their #define: PARTICLE_INTERSECTION finds where a ray meets a particle, PARTICLE_CLOSEST fills a
// radiance ray's payload, PARTICLE_SHADOW lets a shadow ray through by the particle's opacity.
//
// A droplet is an ellipsoid of water: `radius` across its motion and its half length along it (a sphere when it
// doesn't move or isn't stretched), that reflects and refracts like water, tinted by its colour; as it fades (its
// alpha) it is there for that share of the rays (by chance, the same for a path's way in and out). A spot is a soft
// disc through the particle's middle that faces the ray, its edge fading over `softness` of its radius. The hit
// attribute is how much of the particle covers the ray there (1 inside a droplet).

layout(push_constant, std430) uniform trace_constants {
    frame_data frame;
} pc;

hitAttributeEXT vec2 particle_hit;      // x how much the particle covers the ray, y unused

// `p` in the particle's space: its stretch along `axis` undone (scaled by radius / length), so the ellipsoid is a
// sphere of `radius`
vec3 unstretched(vec3 p, vec3 axis, float squeeze) {
    return p + axis * (dot(p, axis) * (squeeze - 1.0));
}

#ifdef PARTICLE_INTERSECTION

void main() {
    particle q = pc.frame.particles.items[gl_PrimitiveID];
    float r = q.center_radius.w;
    vec3 axis = q.axis_length.xyz;
    float squeeze = q.axis_length.w > 0.0 ? r / q.axis_length.w : 1.0;
    vec3 o = unstretched(gl_WorldRayOriginEXT - q.center_radius.xyz, axis, squeeze);
    vec3 d = unstretched(gl_WorldRayDirectionEXT, axis, squeeze);
    float dd = dot(d, d);
    if (dd <= 0.0 || r <= 0.0) {
        return;
    }
    uint flags = uint(q.motion_flags.w + 0.5);
    if ((flags & PARTICLE_DROPLET) != 0u) {
        float alpha = clamp(q.color.a, 0.0, 1.0);
        if (alpha < 1.0) {
            uint seed = pcg_hash(gl_LaunchIDEXT.x * 1973u + gl_LaunchIDEXT.y * 9277u + pc.frame.frame * 26699u
                + uint(gl_PrimitiveID) * 7919u);
            if (random_float(seed) >= alpha) {
                return;
            }
        }
        // where the ray enters the ellipsoid (from inside: where it leaves)
        float b = dot(o, d);
        float c = dot(o, o) - r * r;
        float disc = b * b - dd * c;
        if (disc < 0.0) {
            return;
        }
        float root = sqrt(disc);
        float t = (-b - root) / dd;
        if (t < gl_RayTminEXT) {
            t = (-b + root) / dd;
        }
        if (t >= gl_RayTminEXT && t <= gl_RayTmaxEXT) {
            particle_hit = vec2(1.0, 0.0);
            reportIntersectionEXT(t, 0u);
        }
        return;
    }
    // a spot: where the ray passes its middle closest, covered by how near
    float t = -dot(o, d) / dd;
    if (t < gl_RayTminEXT || t > gl_RayTmaxEXT) {
        return;
    }
    float distance = length(o + d * t) / r;
    if (distance >= 1.0) {
        return;
    }
    float softness = max(q.look.y, 0.001);
    particle_hit = vec2(1.0 - smoothstep(1.0 - softness, 1.0, distance), 0.0);
    reportIntersectionEXT(t, 0u);
}

#endif

#ifdef PARTICLE_CLOSEST

layout(location = 0) rayPayloadInEXT radiance_payload payload;

void main() {
    particle q = pc.frame.particles.items[gl_PrimitiveID];
    uint flags = uint(q.motion_flags.w + 0.5);
    vec3 dir = gl_WorldRayDirectionEXT;
    vec3 p = gl_WorldRayOriginEXT + dir * gl_HitTEXT;
    float r = q.center_radius.w;
    vec3 axis = q.axis_length.xyz;
    float squeeze = q.axis_length.w > 0.0 ? r / q.axis_length.w : 1.0;
    float lit = clamp(q.look.x, 0.0, 1.0);
    float coverage = clamp(particle_hit.x, 0.0, 1.0);
    vec3 color = q.color.rgb;
    float alpha = clamp(q.color.a, 0.0, 1.0);

    vec3 n;
    if ((flags & PARTICLE_DROPLET) != 0u) {
        // the ellipsoid's normal: the sphere's in the particle's space, squeezed back (the stretch's inverse transpose)
        vec3 local = unstretched(p - q.center_radius.xyz, axis, squeeze);
        n = normalize(unstretched(local, axis, squeeze));
        bool from_inside = dot(n, dir) > 0.0;
        if (from_inside) {
            n = -n;
        }
        // water: it refracts (the path tracer's transmission), tinted by its colour on the way in
        payload.t = gl_HitTEXT;
        payload.normal = n;
        payload.geometric = n;
        payload.metallic = 0.0;
        payload.roughness = 0.02;
        payload.specular = 0.25;            // water's 2 % at normal incidence
        payload.previous = p - q.motion_flags.xyz + pc.frame.eye_motion.xyz;
        payload.base_color = clamp(color, vec3(0.0), vec3(1.0));
        payload.emissive = vec3(0.0);
        payload.opacity = 1.0;
        payload.flags = from_inside ? HIT_BACK_FACE : 0u;
        payload.transmission = 1.0;
        payload.ior = 1.333;
        payload.absorption = vec3(0.0);
        payload.scattering = vec3(0.0);
        payload.translucency = 0.0;
        return;
    } else {
        n = -dir;
        payload.roughness = 1.0;
        payload.specular = 0.0;
    }
    payload.t = gl_HitTEXT;
    payload.normal = n;
    payload.geometric = n;
    payload.metallic = 0.0;
    payload.previous = p - q.motion_flags.xyz + pc.frame.eye_motion.xyz;
    if ((flags & PARTICLE_ADDED) != 0u) {
        // light added in front of what is behind: the path goes through it nearly always and takes its light then
        const float stops = 0.05;
        payload.base_color = vec3(0.0);
        payload.emissive = color * (alpha * coverage / stops);
        payload.opacity = stops;
        payload.flags = INSTANCE_BLENDED | INSTANCE_UNLIT;
    } else {
        // the light shades `lit` of it; the rest is its own colour
        payload.base_color = color * lit;
        payload.emissive = color * (1.0 - lit);
        payload.opacity = alpha * coverage;
        payload.flags = INSTANCE_BLENDED;
    }
}

#endif

#ifdef PARTICLE_SHADOW

layout(location = 1) rayPayloadInEXT shadow_payload shadow;

void main() {
    particle q = pc.frame.particles.items[gl_PrimitiveID];
    uint flags = uint(q.motion_flags.w + 0.5);
    if ((flags & PARTICLE_ADDED) != 0u) {
        ignoreIntersectionEXT;
    }
    if ((flags & PARTICLE_DROPLET) != 0u) {
        // through both of its surfaces (about 4 % reflected in all), unbent, tinted by its colour
        shadow.through *= clamp(q.color.rgb, vec3(0.0), vec3(1.0)) * 0.92;
        ignoreIntersectionEXT;
    }
    float opacity = clamp(q.color.a, 0.0, 1.0) * clamp(particle_hit.x, 0.0, 1.0);
    uint seed = pcg_hash(gl_LaunchIDEXT.x * 1973u + gl_LaunchIDEXT.y * 9277u + pc.frame.frame * 26699u + uint(gl_PrimitiveID) * 7919u);
    if (random_float(seed) >= opacity) {
        ignoreIntersectionEXT;
    }
}

#endif

// A radiance ray's closest hit: the material's surface there, into the payload

layout(location = 0) rayPayloadInEXT radiance_payload payload;

void main() {
    hit_surface h = surface_at_hit(payload.cone_width + payload.cone_spread * gl_HitTEXT);
    payload.t = gl_HitTEXT;
    payload.base_color = h.o.base_color;
    payload.normal = h.normal;
    payload.geometric = h.geometric;
    payload.metallic = clamp(h.o.metallic, 0.0, 1.0);
    payload.roughness = clamp(h.o.roughness, 0.0, 1.0);
    payload.specular = clamp(h.o.specular, 0.0, 1.0);
    payload.emissive = max(h.o.emissive, vec3(0.0));
    payload.flags = h.flags;
    payload.opacity = clamp(h.o.opacity, 0.0, 1.0);
    if ((h.flags & INSTANCE_ADDITIVE) != 0u) {
        // it adds its light and takes none: all of that light, from a surface that nearly every path goes through
        const float NEARLY_NOTHING = 1.0 / 1024.0;
        vec3 own = payload.emissive + ((h.flags & INSTANCE_UNLIT) != 0u ? payload.base_color : vec3(0.0));
        payload.emissive = own * (payload.opacity / NEARLY_NOTHING);
        payload.base_color = vec3(0.0);
        payload.opacity = NEARLY_NOTHING;
    }
    payload.transmission = 0.0;
    payload.ior = max(h.o.ior, 1.0);
    payload.absorption = max(h.o.absorption, vec3(0.0));
    payload.scattering = max(h.o.scattering, vec3(0.0));
    payload.translucency = clamp(h.o.translucency, 0.0, 1.0);
    if (!h.i.front_facing) {
        payload.flags |= HIT_BACK_FACE;
    }
    // light going through refracts instead of blending: the surface is always hit
    if ((h.flags & INSTANCE_REFRACTS) != 0u && h.o.transmission > 0.0) {
        payload.transmission = clamp(h.o.transmission, 0.0, 1.0);
        payload.flags &= ~INSTANCE_BLENDED;
        payload.opacity = 1.0;
    }
    instance_data inst = pc.frame.instances.items[gl_InstanceCustomIndexEXT];
    // a triangle the lights sample: paths that meet it after a rough bounce leave its light to them
    if ((h.flags & INSTANCE_EMITTER) != 0u && inst.emission.items[gl_PrimitiveID].a > 0.0) {
        payload.flags |= HIT_SAMPLED_LIGHT;
    }
    if (uint64_t(inst.previous_positions) != 0ul) {
        // a moved mesh: where its triangle's corners were last frame
        uint first = inst.first_index + uint(gl_PrimitiveID) * 3u;
        vec3 w = vec3(1.0 - hit_barycentrics.x - hit_barycentrics.y, hit_barycentrics.x, hit_barycentrics.y);
        payload.previous = inst.previous_positions.items[inst.indices.items[first]] * w.x
            + inst.previous_positions.items[inst.indices.items[first + 1u]] * w.y
            + inst.previous_positions.items[inst.indices.items[first + 2u]] * w.z;
    } else {
        vec4 object = vec4(gl_WorldToObjectEXT * vec4(h.i.world_position, 1.0), 1.0);
        payload.previous = vec3(dot(inst.previous[0], object), dot(inst.previous[1], object), dot(inst.previous[2], object));
    }
}

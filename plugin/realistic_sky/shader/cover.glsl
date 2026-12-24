// After state.glsl, for the materials that ask what the rain reaches: they have the parameters `cover` ("sky:cover") and
// `cover_far` ("sky:cover_far"), filter = nearest

// Where the world point `p` (relative to the camera) is in the cover that starts at state texel `first`: u, v, and how
// many meters along the falling direction from where the cover starts
vec3 cover_place(int first, vec3 p) {
    vec4 one = vec4(p, 1.0);
    return vec3(dot(state_of(first), one), dot(state_of(first + 1), one), dot(state_of(first + 2), one));
}

// Whether rain falling now gets to `p` (relative to the camera): 1, or 0 where something solid is in its way.
// `off` meters of something don't count (a point on a surface is on it, not under it)
float rain_reach(vec3 p, float off) {
    vec3 at = cover_place(14, p);
    if (all(greaterThan(at.xy, vec2(0.01))) && all(lessThan(at.xy, vec2(0.99)))) {
        return at.z - off <= sample_texture_level(params.cover, at.xy, 0.0).x ? 1.0 : 0.0;
    }
    at = cover_place(17, p);
    if (all(greaterThan(at.xy, vec2(0.0))) && all(lessThan(at.xy, vec2(1.0)))) {
        return at.z - off - 0.5 <= sample_texture_level(params.cover_far, at.xy, 0.0).x ? 1.0 : 0.0;
    }
    return 1.0;
}

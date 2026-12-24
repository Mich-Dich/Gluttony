// The clouds: how much of them there is at a point, how their light gets to the camera. After air.glsl, in passes with the
// textures cloud_shape, cloud_detail, cloud_map, through, seen and state and the parameters of src/clouds. Lengths are
// meters here; a point is relative to the camera across, its height is over the ground

const float CLOUD_MAP = 65536.0;                // the map repeats after this many meters, the others a whole number of times in it
const float CLOUD_SHAPE = CLOUD_MAP / 15.0;
const float CLOUD_DETAIL = CLOUD_MAP / 200.0;
// Both are turned, so that no edge follows their texels: by 3-4-5 triangles, about the vertical and about x. A step of the map's
// size is then still a whole number of theirs, as long as five (turned twice: 25) of them go into it a whole number of times
const mat3 TURNED_ONCE = mat3(0.6, 0.0, 0.8, 0.0, 1.0, 0.0, -0.8, 0.0, 0.6);
const mat3 TURNED_TWICE = mat3(0.6, 0.64, 0.48, 0.0, 0.6, -0.8, -0.8, 0.48, 0.36);
const float CLOUD_FAR = 90000.0;                // nothing is drawn further away
const float CLOUD_CURVE = 0.5 / (GROUND_RADIUS * 1000.0);

// The clouds over a place: how much of their shape is filled (0: clear), and where in the layer their tops are
struct cloud_column {
    float cover;
    float top;
};

cloud_column column_over(vec2 at) {
    vec2 m = textureLod(cloud_map, (at + params.place.xz) / CLOUD_MAP, 0.0).rg;
    float cover = params.layer.z;
    // (from the edge of a cloud to its middle over a third of the map's values, over none of them when all is covered)
    float edge = 0.34;
    cloud_column c;
    c.cover = clamp((m.r - (1.0 - cover * (1.0 + edge))) / edge, 0.0, 1.0);
    float kind = params.layer.w;
    float heaped = mix(0.3, 1.0, clamp(0.25 + 0.75 * m.g, 0.0, 1.0) * sqrt(c.cover));
    float towering = mix(0.45, 1.0, smoothstep(0.2, 0.7, m.g + 0.4 * c.cover));
    c.top = mix(mix(0.92, heaped, smoothstep(0.1, 0.4, kind)), towering, smoothstep(0.6, 1.0, kind));
    return c;
}

// The share of the shape that is cloud at the height `h` (0 to 1 in the layer) of a column
float filled_at(cloud_column c, float h) {
    float kind = params.layer.w;
    float round_top = 1.0 - smoothstep(c.top * mix(0.8, 0.35, smoothstep(0.1, 0.45, kind)), c.top, h);
    float flat_base = smoothstep(0.0, 0.07, h);
    // a storm's tower spreads out under the top of the layer
    float spread = smoothstep(0.7, 1.0, kind) * smoothstep(0.65, 0.9, h);
    return mix(c.cover, sqrt(c.cover), spread) * round_top * flat_base;
}

// How much light a meter of the cloud takes at `p` (its y: over the ground), a column known to have some there. `mip` for the
// shape; `fine`: how much of the edges' detail
float cloud_at(vec3 p, cloud_column c, float mip, float fine) {
    float h = (p.y - params.layer.x) / (params.layer.y - params.layer.x);
    float filled = filled_at(c, h);
    if (filled <= 0.01) {
        return 0.0;
    }
    vec3 at = vec3(p.x + params.place.x, p.y + params.place.w, p.z + params.place.z);
    // (the tops lean with the wind)
    at.xz += params.lean.xy * h;
    float shape = textureLod(cloud_shape, TURNED_ONCE * at / CLOUD_SHAPE, mip).r;
    float d = clamp((shape - 1.0 + filled) / filled, 0.0, 1.0);
    if (d <= 0.0) {
        return 0.0;
    }
    if (fine > 0.0) {
        float lumps = textureLod(cloud_detail, TURNED_TWICE * (at + vec3(0.0, params.lean.z, 0.0)) / CLOUD_DETAIL, 0.0).r;
        // (wisps under the cloud and where it is thin, lumps above)
        float worn = mix(lumps, 1.0 - lumps, clamp(h * 6.0, 0.0, 1.0) * smoothstep(0.0, 0.35, d) * 0.8) * params.amount.w * fine;
        d = clamp((d - worn) / (1.0 - worn), 0.0, 1.0);
    }
    return d * mix(0.55, 1.0, h) * params.amount.x;
}

// How much cloud lies between `p` and the light: a few steps, each longer than the one before
float cloud_towards(vec3 p, vec3 to_light, float mip) {
    float reach = clamp((params.layer.y - p.y) / max(to_light.y, 0.12), 60.0, 3500.0);
    int steps = int(params.amount.z);
    float sum = 0.0;
    float before = 0.0;
    for (int i = 1; i <= steps; i++) {
        float share = float(i) / float(steps);
        float next = reach * share * share;
        vec3 q = p + to_light * mix(before, next, 0.55);
        cloud_column c = column_over(q.xz);
        if (c.cover > 0.0) {
            sum += cloud_at(q, c, mip + share, 0.0) * (next - before);
        }
        before = next;
    }
    return sum;
}

float towards_phase(float c, float g) {
    float d = 1.0 + g * g - 2.0 * g * c;
    return (1.0 - g * g) / (4.0 * PI * d * sqrt(d));
}

// The light a cloud sends on where `depth` of cloud lies between it and the light, the turn's cosine `c`: once scattered
// (mostly onwards: the bright rims towards the sun), a few times, and many times over, when it comes from everywhere and gets
// through the thickest cloud in part
float scattered_on(float depth, float c) {
    float once = mix(towards_phase(c, 0.82), towards_phase(c, -0.25), 0.35) * exp(-depth);
    float again = 0.5 * mix(towards_phase(c, 0.45), towards_phase(c, -0.1), 0.35) * exp(-0.3 * depth);
    float many = (0.9 / (1.0 + 0.35 * depth) + 1.0 / (1.0 + 0.08 * depth)) / (4.0 * PI);
    return once + again + many;
}

// What the air from the camera to `away` meters lets through, up to a height of `over`, its haze only from `from` on (the
// renderer's fog has it up to there)
vec3 air_before_cloud(float over, float away, float from) {
    float low = params.haze.z;
    float high = over / 1000.0;
    float way = away / 1000.0;
    float climb = high - low;
    float by_air = abs(climb) > 1e-3 ? 8.0 * (exp(-low / 8.0) - exp(-high / 8.0)) / climb : exp(-low / 8.0);
    low += climb * clamp(from / away, 0.0, 1.0);
    climb = high - low;
    float by_haze = abs(climb) > 1e-3 ? params.haze.y * (exp(-low / params.haze.y) - exp(-high / params.haze.y)) / climb : exp(-low / params.haze.y);
    return exp(-(AIR_SCATTERS * by_air * way + vec3(params.haze.x * (1.0 + HAZE_TAKES) * by_haze * max(way - from / 1000.0, 0.0))));
}

// How far along a view that starts at the height `start` and climbs by `up` the height `level` is: the nearest and the
// furthest place (-1: none, or behind)
vec2 ways_to(float start, float up, float level) {
    float c = start - level;
    float k = CLOUD_CURVE * (1.0 - up * up);
    float inside = up * up - 4.0 * k * c;
    if (inside < 0.0) {
        return vec2(-1.0);
    }
    float q = -0.5 * (up + (up >= 0.0 ? 1.0 : -1.0) * sqrt(inside));
    float a = abs(q) > 1e-9 ? c / q : -1.0;
    float b = k > 1e-14 ? q / k : -1.0;
    vec2 near_far = vec2(min(a, b), max(a, b));
    return near_far.x > 0.0 ? near_far : vec2(near_far.y > 0.0 ? near_far.y : -1.0, near_far.y);
}

// The part of a view through the layer: from, to (to <= from: none)
vec2 way_through(vec3 d, float limit) {
    float start = params.place.y;
    float base = params.layer.x;
    float top = params.layer.y;
    vec2 at_base = ways_to(start, d.y, base);
    vec2 at_top = ways_to(start, d.y, top);
    vec2 way;
    if (start < base) {
        // (the ground is in the way of a view that goes down)
        if (d.y < 0.0) {
            return vec2(0.0);
        }
        way = vec2(at_base.x, at_top.x);
    } else if (start > top) {
        way = vec2(at_top.x, at_base.x > 0.0 ? at_base.x : at_top.y);
    } else {
        way = vec2(0.0, d.y < 0.0 && at_base.x > 0.0 ? at_base.x : at_top.x);
    }
    if (way.x < 0.0 || way.y < 0.0) {
        return vec2(0.0);
    }
    return vec2(way.x, min(way.y, min(limit, CLOUD_FAR)));
}

// The clouds along `d` up to `limit` meters: rgb their light, a what they let through of the light behind them; `where` is
// where they begin and their middle (m; CLOUD_FAR without any). `dither` from 0 to 1 moves the samples, `from`: air_before_cloud
vec4 clouds_along(vec3 d, float limit, float dither, float from, out vec2 where) {
    where = vec2(CLOUD_FAR);
    vec2 way = way_through(d, limit);
    if (params.layer.z <= 0.0 || way.y <= way.x) {
        return vec4(0.0, 0.0, 0.0, 1.0);
    }
    int most = int(params.amount.y);
    float layer_height = params.layer.y - params.layer.x;
    float least = max(layer_height * 1.6 / float(most), 12.0);

    // the light at the clouds' height: the sun's, or the moon's when that is more
    float mid = (params.layer.x + 0.5 * layer_height) / 1000.0;
    float r = GROUND_RADIUS + mid;
    vec3 sun = light_to(through, r, params.sun.y) * params.sun.w;
    vec3 moon = light_to(through, r, params.moon.y) * params.moon.w;
    bool by_day = sun.g >= moon.g;
    vec3 light = (by_day ? sun : moon) * params.star.rgb;
    vec3 to_light = by_day ? params.sun.xyz : params.moon.xyz;
    float turn = dot(d, to_light);
    vec3 from_sky = texelFetch(state, ivec2(22, 0), 0).rgb;
    vec3 from_ground = (from_sky + light * max(to_light.y, 0.0) / PI * (1.0 - 0.8 * params.layer.z)) * 0.12;

    float t = way.x;
    float stride = max(least, t * 0.011);
    t += stride * dither;
    float kept = 1.0;
    vec3 sum = vec3(0.0);
    float weighed = 0.0;
    float weight = 0.0;
    float depth = 0.0;                          // of cloud between a sample and the light: worked out for every second one
    int inside = 0;
    int empty = 3;                              // samples without cloud in a row; from 3 on the steps are long
    for (int i = 0; i < most && t < way.y; i++) {
        stride = max(least, t * 0.011);
        vec3 p = vec3(d.x * t, params.place.y + d.y * t + CLOUD_CURVE * (1.0 - d.y * d.y) * t * t, d.z * t);
        cloud_column c = column_over(p.xz);
        float mip = clamp(log2(stride / 60.0), 0.0, 3.0);
        float here = c.cover > 0.0 ? cloud_at(p, c, mip, clamp(1.6 - stride / 100.0, 0.0, 1.0)) : 0.0;
        if (here > 0.0) {
            if (empty >= 3) {
                // into a cloud with a long step: back to where it may have begun
                empty = 0;
                t = max(t - stride * 1.6, way.x);
                continue;
            }
            empty = 0;
            float left = exp(-here * stride);
            if ((inside & 1) == 0) {
                depth = cloud_towards(p, to_light, mip);
            }
            inside++;
            float h = clamp((p.y - params.layer.x) / layer_height, 0.0, 1.0);
            float over = here * max(c.top - h, 0.0) * layer_height * 0.5;
            float under = here * h * layer_height * 0.5;
            vec3 comes = light * scattered_on(depth, turn) + from_sky * (0.5 / (1.0 + 0.12 * over)) + from_ground * (0.5 / (1.0 + 0.12 * under));
            float taken = kept * (1.0 - left);
            sum += comes * taken;
            weighed += t * taken;
            weight += taken;
            where.x = min(where.x, t);
            kept *= left;
            if (kept < 0.01) {
                kept = 0.0;
                break;
            }
            t += stride;
        } else {
            empty++;
            t += empty >= 3 ? stride * 2.6 : stride;
        }
    }
    if (weight <= 0.0) {
        return vec4(0.0, 0.0, 0.0, 1.0);
    }
    where.y = weighed / weight;

    // the air in front of them, and its light: the share of the sky's that comes from before the cloud
    float over = params.place.y + d.y * where.y + CLOUD_CURVE * (1.0 - d.y * d.y) * where.y * where.y;
    vec3 clear = air_before_cloud(over, where.y, from);
    float eye = GROUND_RADIUS + params.haze.z;
    vec2 table = vec2(textureSize(through, 0));
    vec3 whole = textureLod(through, texel_middles(through_place(eye, max(d.y, horizon_from(eye) + 0.002)), table), 0.0).rgb;
    vec2 place = sky_place(eye, d);
    vec3 sky = textureLod(seen, vec2(place.x, texel_middles(place, vec2(textureSize(seen, 0))).y), 0.0).rgb;
    // (under a closed deck the air has the deck's light)
    vec3 under_deck = dot(texelFetch(state, ivec2(5, 0), 0).rgb, vec3(0.2126, 0.7152, 0.0722)) * vec3(params.clouds.y);
    sky = mix(sky, under_deck, params.clouds.x);
    vec3 before = sky * clamp((1.0 - clear) / max(1.0 - whole, vec3(1e-3)), 0.0, 1.0);
    // (the furthest ones fade into the sky)
    float faint = smoothstep(0.65 * CLOUD_FAR, CLOUD_FAR, where.y);
    float a = mix(kept, 1.0, faint);
    return vec4((sum * clear + before * (1.0 - kept)) * (1.0 - faint), a);
}

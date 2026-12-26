// The clouds: how much of them there is at a point, how their light gets to the camera. After air.glsl, in passes with the
// textures cloud_shape, cloud_detail, cloud_map, weather_clouds, weather_air, through, seen and state and the parameters of
// src/clouds. Lengths are meters here; a point is relative to the camera across, its height is over the ground.
//
// What clouds there are is a vec4: from where to where they reach (m over the ground), the share of the sky they cover, their
// kind. With weather areas it differs by place (clouds_over)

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

// Where the maps of the weather (weather_map.comp) have the place `at`: the near one is the left half, the far one the right.
// x below 0: beyond them, or no area has another weather
vec2 weather_place(vec2 at) {
    if (params.falling.w < 0.5) {
        return vec2(-1.0);
    }
    vec2 off = at - params.maps.xy;
    float away = max(abs(off.x), abs(off.y));
    if (away * params.maps.z < 0.498) {
        return (off * params.maps.z + 0.5) * vec2(0.5, 1.0);
    }
    if (away * params.maps.w < 0.499) {
        return (off * params.maps.w + 0.5) * vec2(0.5, 1.0) + vec2(0.5, 0.0);
    }
    return vec2(-1.0);
}

// How far the edge of an area's clouds bulges out and in (m; src/clouds and weather_map.comp have the same)
const float BULGE = 300.0;

// The clouds there are at a place. Near an area's edge it is another place that is asked for, so that its clouds end in the heads
// and hollows of a growing cloud and not in the area's smooth line; `fine`: the small ones too
vec4 clouds_over(vec3 p, bool fine) {
    vec2 there = weather_place(p.xz);
    if (there.x < 0.0) {
        return params.layer;
    }
    float share = textureLod(weather_air, there, 0.0).a;
    if (share > 0.0 && share < 0.999) {
        vec3 at = TURNED_ONCE * (p + vec3(params.place.x, params.place.w, params.place.z));
        vec2 far_off = vec2(textureLod(cloud_shape, at / (CLOUD_MAP / 20.0), 1.0).r, textureLod(cloud_shape, at.zxy / (CLOUD_MAP / 20.0), 1.0).r) - 0.5;
        vec2 off = far_off * 1.5;
        if (fine) {
            off += 0.5 * vec2(textureLod(cloud_shape, at / (CLOUD_MAP / 50.0), 1.0).r, textureLod(cloud_shape, at.zxy / (CLOUD_MAP / 50.0), 1.0).r) - 0.25;
        }
        there = weather_place(p.xz + off * BULGE);
        if (there.x < 0.0) {
            return params.layer;
        }
    }
    return textureLod(weather_clouds, there, 0.0);
}

cloud_column column_over(vec3 p, vec4 w) {
    vec2 m = textureLod(cloud_map, (p.xz + params.place.xz) / CLOUD_MAP, 0.0).rg;
    float cover = w.z;
    vec2 there = weather_place(p.xz);
    if (there.x >= 0.0 && cover < 1.0) {
        // where an area's clouds end the map is too coarse to say it: they end in lobes, a storm's towers are narrower than what
        // they stand on and spread out at their top
        float share = smoothstep(0.0, 0.25, textureLod(weather_air, there, 0.0).a);
        float h = clamp((p.y - w.x) / (w.y - w.x), 0.0, 1.0);
        vec3 at = TURNED_ONCE * (p + vec3(params.place.x, params.place.w, params.place.z));
        float lobes = textureLod(cloud_shape, at / CLOUD_SHAPE, 2.5).r * 0.45 + textureLod(cloud_shape, at / (CLOUD_MAP / 5.0), 1.5).r * 0.55;
        m.r = mix(m.r, smoothstep(0.15, 0.85, lobes), share);
        cover = clamp(cover - share * w.w * (0.8 * smoothstep(0.05, 0.4, h) - 1.0 * smoothstep(0.6, 0.85, h)) * cover * (1.0 - cover), 0.0, 1.0);
    }
    // (from the edge of a cloud to its middle over a third of the map's values, over none of them when all is covered)
    float edge = 0.34;
    cloud_column c;
    c.cover = clamp((m.r - (1.0 - cover * (1.0 + edge))) / edge, 0.0, 1.0);
    float kind = w.w;
    float heaped = mix(0.3, 1.0, clamp(0.25 + 0.75 * m.g, 0.0, 1.0) * sqrt(c.cover));
    float towering = mix(0.45, 1.0, smoothstep(0.2, 0.7, m.g + 0.4 * c.cover));
    if (there.x >= 0.0) {
        // (an area is smaller than the map's towers: it gets some of its own, or its storm had a flat top)
        float high = textureLod(cloud_map, (p.xz + params.place.xz) / (CLOUD_MAP / 12.0), 0.0).g;
        towering = mix(towering, towering * mix(0.6, 1.0, smoothstep(0.2, 0.75, high)), smoothstep(0.0, 0.25, textureLod(weather_air, there, 0.0).a));
    }
    c.top = mix(mix(0.92, heaped, smoothstep(0.1, 0.4, kind)), towering, smoothstep(0.6, 1.0, kind));
    return c;
}

// The share of the shape that is cloud at the height `h` (0 to 1 in the layer) of a column
float filled_at(cloud_column c, float kind, float h) {
    float round_top = 1.0 - smoothstep(c.top * mix(0.8, 0.35, smoothstep(0.1, 0.45, kind)), c.top, h);
    float flat_base = smoothstep(0.0, 0.07, h);
    // a storm's tower spreads out under the top of the layer
    float spread = smoothstep(0.7, 1.0, kind) * smoothstep(0.65, 0.9, h);
    return mix(c.cover, sqrt(c.cover), spread) * round_top * flat_base;
}

// How much light a meter of the cloud takes at `p` (its y: over the ground), a column known to have some there. `mip` for the
// shape; `fine`: how much of the edges' detail
float cloud_at(vec3 p, cloud_column c, vec4 w, float mip, float fine) {
    float thick = w.y - w.x;
    float h = (p.y - w.x) / thick;
    float filled = filled_at(c, w.w, h);
    if (filled <= 0.01) {
        return 0.0;
    }
    vec3 at = vec3(p.x + params.place.x, p.y + params.place.w, p.z + params.place.z);
    // (the tops lean with the wind: their shape is the one from further ahead of it)
    at.xz += params.lean.xy * (h * min(thick * 0.25, 600.0));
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
    // (thick clouds are thinner: air::cloud_density)
    return d * mix(0.55, 1.0, h) * 0.055 * pow(max(thick / 1000.0, 1.0), -0.2);
}

// How much cloud lies between `p` and the light, in clouds that reach up to `top`: a few steps, each longer than the one before
float cloud_towards(vec3 p, vec3 to_light, float top, float mip) {
    float reach = clamp((top - p.y) / max(to_light.y, 0.12), 60.0, 3500.0);
    int steps = int(params.amount.z);
    float sum = 0.0;
    float before = 0.0;
    for (int i = 1; i <= steps; i++) {
        float share = float(i) / float(steps);
        float next = reach * share * share;
        vec3 q = p + to_light * mix(before, next, 0.55);
        vec4 w = clouds_over(q, false);
        cloud_column c = column_over(q, w);
        if (c.cover > 0.0) {
            sum += cloud_at(q, c, w, mip + share, 0.0) * (next - before);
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

// The part of a view between two heights: from, to (to <= from: none)
vec2 way_through(vec3 d, float base, float top, float limit) {
    float start = params.place.y;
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

// The parts of a view that can have clouds or thick air: the world's layer, and the areas with another weather
vec2 parts[13];
int part_count;
bool part_thick[13];                            // an area's whose air is thicker than the camera's

bool in_thick_part(float t) {
    for (int i = 0; i < part_count; i++) {
        if (part_thick[i] && t >= parts[i].x && t < parts[i].y) {
            return true;
        }
    }
    return false;
}

void find_parts(vec3 d, float limit) {
    part_count = 0;
    if (params.layer.z > 0.0) {
        vec2 way = way_through(d, params.layer.x, params.layer.y, limit);
        if (way.y > way.x) {
            part_thick[part_count] = false;
            parts[part_count++] = way;
        }
    }
    int count = int(params.falling.w);
    float flat_way = dot(d.xz, d.xz);
    for (int i = 0; i < count; i++) {
        // (the area's middle, how far it reaches and from which height on it has anything)
        vec4 area = params.areas[i];
        float along = dot(d.xz, area.xy);
        float outside = dot(area.xy, area.xy) - area.z * area.z;
        float under_root = along * along - flat_way * outside;
        if (under_root <= 0.0 || (outside > 0.0 && along <= 0.0)) {
            continue;
        }
        vec2 across = flat_way > 1e-8 ? (along + vec2(-1.0, 1.0) * sqrt(under_root)) / flat_way : vec2(0.0, 1e9);
        vec2 way = way_through(d, area.w, params.heights.y, limit);
        way = vec2(max(way.x, max(across.x, 0.0)), min(way.y, across.y));
        if (way.y > way.x) {
            // (it reaches down to the ground then)
            part_thick[part_count] = area.w < params.heights.x - 1.0;
            parts[part_count++] = way;
        }
    }
}

// The first place from `t` on that is in one of the parts (none: further than any view)
float first_part_from(float t) {
    float next = 1e9;
    for (int i = 0; i < part_count; i++) {
        if (t < parts[i].y) {
            next = min(next, max(t, parts[i].x));
        }
    }
    return next;
}

// How much light a meter of the air at `p` takes that is thicker than the air around the camera, which the renderer's fog has:
// an area's haze, and its rain and snow under its clouds `w`, in curtains the wind slants
float thick_air_at(vec3 p, vec4 w) {
    vec2 there = weather_place(p.xz);
    if (there.x < 0.0) {
        return 0.0;
    }
    // (what it takes per meter at the ground, the height it thins in, the share of it that falls)
    vec3 air = textureLod(weather_air, there, 0.0).rgb;
    float more = air.x - params.falling.z;
    if (more <= 0.0) {
        return 0.0;
    }
    float height = max(p.y, 0.0);
    float haze = (1.0 - air.z) * exp(-height / air.y);
    float falls = 0.0;
    float under = 1.0 - smoothstep(w.x, w.x + 0.12 * (w.y - w.x), height);
    if (air.z > 0.0 && under > 0.0) {
        vec2 from = p.xz + params.place.xz + params.falling.xy * max(w.x - height, 0.0);
        float curtain = textureLod(cloud_map, from / (CLOUD_MAP / 9.0), 0.0).r * 0.6 + textureLod(cloud_map, from.yx / (CLOUD_MAP / 28.0), 0.0).r * 0.4;
        falls = air.z * under * (0.2 + 1.6 * smoothstep(0.25, 0.75, curtain));
    }
    return more * (haze + falls);
}

// The clouds along `d` up to `limit` meters: rgb their light, a what they let through of the light behind them; `where` is
// where they begin and their middle (m; CLOUD_FAR without any). `dither` from 0 to 1 moves the samples, `from`: air_before_cloud
vec4 clouds_along(vec3 d, float limit, float dither, float from, out vec2 where) {
    where = vec2(CLOUD_FAR);
    find_parts(d, limit);
    if (part_count == 0) {
        return vec4(0.0, 0.0, 0.0, 1.0);
    }
    bool by_place = params.falling.w > 0.5;
    int most = int(params.amount.y);
    float effort = float(most);
    most += by_place ? most / 2 : 0;

    // the light at the clouds' height: the sun's, or the moon's when that is more
    float mid = 0.5 * (params.heights.x + params.heights.y) / 1000.0;
    float r = GROUND_RADIUS + mid;
    vec3 sun = light_to(through, r, params.sun.y) * params.sun.w;
    vec3 moon = light_to(through, r, params.moon.y) * params.moon.w;
    bool by_day = sun.g >= moon.g;
    vec3 light = (by_day ? sun : moon) * params.star.rgb;
    vec3 to_light = by_day ? params.sun.xyz : params.moon.xyz;
    float turn = dot(d, to_light);
    vec3 from_sky = texelFetch(state, ivec2(22, 0), 0).rgb;
    vec3 on_deck = texelFetch(state, ivec2(5, 0), 0).rgb;

    float t = first_part_from(0.0);
    t += max(max((params.layer.y - params.layer.x) * 1.6 / effort, 12.0), t * 0.011) * dither;
    float kept = 1.0;
    vec3 sum = vec3(0.0);
    float weighed = 0.0;
    float weight = 0.0;
    float depth = 0.0;                          // of cloud between a sample and the light: worked out for every second one
    int inside = 0;
    float air_depth = 0.0;                      // the same for the thick air: for every fourth
    int in_air = 0;
    int empty = 3;                              // samples without cloud in a row; from 3 on the steps are long
    float found = -1.0;                         // where a long step met a cloud, and the steps its edge is looked for with up to there
    float search = 0.0;
    for (int i = 0; i < most; i++) {
        if (empty >= 3 && t >= found) {
            t = first_part_from(t);
        }
        if (t >= limit || t >= CLOUD_FAR) {
            break;
        }
        vec3 p = vec3(d.x * t, params.place.y + d.y * t + CLOUD_CURVE * (1.0 - d.y * d.y) * t * t, d.z * t);
        vec4 w = clouds_over(p, t < 25000.0);
        float layer_height = w.y - w.x;
        float stride = max(max(layer_height * 1.6 / effort, 12.0), t * 0.011);
        float mip = clamp(log2(stride / 60.0), 0.0, 3.0);
        float here = 0.0;
        cloud_column c = cloud_column(0.0, 0.0);
        if (w.z > 0.0 && p.y > w.x && p.y < w.y) {
            c = column_over(p, w);
            here = c.cover > 0.0 ? cloud_at(p, c, w, mip, clamp(1.6 - stride / 100.0, 0.0, 1.0)) : 0.0;
        }
        float air = by_place ? thick_air_at(p, w) : 0.0;
        if (here > 0.0 && empty >= 3 && t > found + 0.5 * stride) {
            // into a cloud with a long step: back to where it may have begun
            empty = 0;
            found = t;
            search = max(stride * 0.4, min(stride, 45.0));
            t = max(t - stride * 1.6, first_part_from(0.0));
            continue;
        }
        // (far away a step is longer than a cloud's lit skin: its edge is looked for, and gone into, in shorter ones)
        float closer = max(stride * 0.4, min(stride, 45.0));
        float next = stride;
        if (here > 0.0) {
            next = kept > 0.3 ? clamp(1.0 / here, closer, stride) : stride;
            empty = 0;
        } else {
            empty++;
            next = t < found ? search : empty >= 3 ? stride * 2.6 : stride;
            // (straight on to the height the lowest clouds begin at)
            if (empty >= 3 && t >= found && abs(d.y) > 0.01) {
                float off = d.y > 0.0 ? params.heights.x - p.y : p.y - params.heights.y;
                next = max(next, by_place && in_thick_part(t) ? min(0.7 * off / abs(d.y), max(t * 0.03, 90.0)) : 0.7 * off / abs(d.y));
            }
        }
        if (air > 0.0) {
            next = min(next, max(clamp(w.x * 0.3 / max(abs(d.y), 0.05), 60.0, 500.0), t * 0.011));
        }
        float takes = here + air;
        if (takes > 0.0) {
            float left = exp(-takes * next);
            vec3 comes = vec3(0.0);
            float h = clamp((p.y - w.x) / layer_height, 0.0, 1.0);
            if (here > 0.0) {
                if ((inside & 1) == 0) {
                    // (what is far away shows its lit and its dark folds as one)
                    depth = cloud_towards(p, to_light, w.y, mip) * clamp(180.0 / stride, 0.35, 1.0);
                }
                inside++;
                float over = here * max(c.top - h, 0.0) * layer_height * 0.5;
                float under = here * h * layer_height * 0.5;
                vec3 from_ground = (from_sky + light * max(to_light.y, 0.0) / PI * (1.0 - 0.8 * w.z)) * 0.12;
                comes = here * (light * scattered_on(depth, turn) + from_sky * (0.5 / (1.0 + 0.12 * over)) + from_ground * (0.5 / (1.0 + 0.12 * under)));
            }
            if (air > 0.0) {
                if ((in_air & 3) == 0) {
                    air_depth = cloud_towards(p, to_light, w.y, 2.0);
                }
                in_air++;
                // under a deck: its light, and what comes in from the sides
                float closed = smoothstep(0.4, 1.0, w.z) * (1.0 - h);
                vec3 from_deck = vec3(dot(on_deck, vec3(0.2126, 0.7152, 0.0722)) * 0.156 / (1.0 + 0.1 * layer_height / 1000.0));
                vec3 from_around = mix(from_sky, from_deck + 0.12 * from_sky, closed);
                comes += air * (light * (towards_phase(turn, 0.6) * 0.6 + 0.4 / (4.0 * PI)) * exp(-0.35 * air_depth - air * 500.0) + from_around);
            }
            comes /= takes;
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
        }
        t += next;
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

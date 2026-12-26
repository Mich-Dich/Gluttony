// The spray a gale blows off the crests ("water:spindrift"): sheets of fine drops that leave the wave tips and fly downwind. Its text
// is put together by src/spindrift: a material block of its own, then water.material's parameters and wave functions (so the crests
// are the drawn sea's, wave for wave), then this. One mesh of quads whose vertices carry four random numbers of their own: each
// quad looks for a crest near a place of its own around the camera, leaves it when its turn comes and is gone after a second

// About the angle a pixel covers: no quad is drawn smaller
const float SPRAY_FINEST = 0.004;

float spray_chance(vec3 p) {
    p = fract(p * vec3(0.1031, 0.1030, 0.0973));
    p += dot(p, p.yzx + 33.33);
    return fract((p.x + p.y) * p.z);
}

float spray_noise(vec2 p) {
    vec2 cell = floor(p);
    vec2 f = fract(p);
    f = f * f * (3.0 - 2.0 * f);
    return mix(mix(spray_chance(vec3(cell, 1.0)), spray_chance(vec3(cell + vec2(1.0, 0.0), 1.0)), f.x),
        mix(spray_chance(vec3(cell + vec2(0.0, 1.0), 1.0)), spray_chance(vec3(cell + vec2(1.0, 1.0), 1.0)), f.x), f.y);
}

void vertex(inout vertex_data v) {
    vec4 own = v.color;
    vec2 corner = v.uv;
    vec3 camera = v.camera_world;
    vec3 square = square_of(camera, v.camera_tile);
    v.world_position = vec3(0.0, -1e5, 0.0);        // (every corner at one point: nothing to draw)
    v.world_normal = vec3(0.0, 1.0, 0.0);
    v.color = vec4(0.0);

    // when it left its crest: a second or so each, then it starts somewhere else
    float lives = 0.9 + 0.9 * own.z;
    float turn = v.time / lives + own.w * 7.0;
    float age = fract(turn) * lives;
    float which = floor(turn);
    // near the camera many small ones, further out fewer, larger ones
    float far = own.w < 0.45 ? 0.0 : own.w < 0.8 ? 1.0 : 2.0;
    float side = far < 0.5 ? 110.0 : far < 1.5 ? 300.0 : 760.0;
    vec2 picked = vec2(spray_chance(vec3(own.xy * 91.0, which)), spray_chance(vec3(own.yx * 57.0, which + 3.0)));
    vec2 at = mod(picked * side - camera.xz - v.camera_tile.xz * mod(WORLD_TILE, side), side) - 0.5 * side;
    if (any(greaterThan(abs(at - square.xz), vec2(params.area.z)))) {
        return;
    }
    sea_here(at, camera, v.camera_tile);
    float gale = sea_spray;
    if (gale <= 0.01 || own.z > gale * 1.2) {
        return;
    }

    // the highest of a few places along the wind, a step of the usual waves apart
    vec2 wind = normalize(params.foam_shape.xy + vec2(1e-4, 0.0));
    float apart = clamp(sea_usual * 5.0, 2.0, 14.0);
    land_point land = land_at(shore_at(at, square.xz), at, square.xz);
    sea_age = age;                                  // (the waves as they were when it left)
    vec3 best = vec3(0.0);
    vec2 from = at;
    float folds = 0.0;
    for (int i = 0; i < 5; i++) {
        vec2 there = at + wind * (float(i) - 2.0) * apart;
        vec3 drawn;
        vec2 rises;
        vec3 moved = swell(land, there, vec2(0.0), camera, 0.8, 1e9, drawn, rises);
        if (i == 0 || moved.y > best.y) {
            best = moved;
            from = there;
            folds = -(drawn.x + drawn.y);
        }
    }
    // only where a crest is high and sharp: the wind has nothing to hold on to elsewhere
    float crest = smoothstep(0.3, 0.85, best.y / max(sea_usual, 0.05)) * smoothstep(0.06, 0.32, folds / max(sea_choppiness, 0.05));
    if (crest <= 0.02) {
        return;
    }
    float speed = params.spray.y * (0.55 + 0.35 * own.x);
    float gone = age / lives;
    vec3 p = vec3(from.x + best.x, square.y + best.y, from.y + best.z);
    p.xz += wind * speed * age;
    p.y += 0.25 + (1.1 + 1.6 * own.y) * age - 1.5 * age * age;
    float away = length(p);
    float size = max((0.9 + 1.9 * own.y) * (1.0 + far * 0.8) * (0.35 + 1.2 * gone), away * SPRAY_FINEST);
    vec3 to_camera = -p / max(away, 1e-3);
    vec3 along = normalize(vec3(wind.x, 0.06, wind.y));
    vec3 across = cross(along, to_camera);
    float wide = length(across);
    // (seen along the wind it is a round puff)
    across = wide > 0.2 ? across / wide : normalize(cross(vec3(0.0, 1.0, 0.0), to_camera));
    vec3 up = wide > 0.2 ? across : normalize(cross(to_camera, across));
    vec3 lengthwise = wide > 0.2 ? along : across;
    v.world_position = p + lengthwise * (corner.x - 0.7) * size * (wide > 0.2 ? 2.8 : 1.2) + up * (corner.y - 0.5) * size;
    // (lit from above, as the foam it comes from is)
    v.world_normal = vec3(0.0, 1.0, 0.0);
    float faint = smoothstep(1.5, 7.0, away) * (1.0 - smoothstep(0.36, 0.5, max(abs(at.x), abs(at.y)) / side));
    v.color = vec4(own.x * 37.0, own.y * 53.0, gone, crest * mix(0.65, 1.0, gale) * faint * smoothstep(0.0, 0.12, gone) * (1.0 - smoothstep(0.45, 1.0, gone)));
}

void surface(surface_input i, inout surface_output o) {
    vec2 at = i.uv * 2.0 - 1.0;
    float gone = i.color.z;
    // torn along the wind, more the longer it flies
    vec2 q = vec2(i.uv.x * 3.0, i.uv.y * 7.0) + i.color.xy;
    float torn = spray_noise(q - vec2(gone * 2.0, 0.0)) * 0.6 + spray_noise(q * 2.7 + 5.0) * 0.4;
    float edge = (1.0 - at.x * at.x) * (1.0 - at.y * at.y);
    float shape = edge * smoothstep(0.4 + 0.24 * gone, 0.9, torn + 0.3 * edge);
    // (drops in the air send more light on than a surface: white water, as the foam's)
#ifdef PATH_TRACED
    o.base_color = vec3(0.92, 0.95, 0.97);
#else
    o.base_color = vec3(1.75, 1.8, 1.85);
#endif
    o.roughness = 1.0;
    o.specular = 0.0;
    o.translucency = 0.6;
    o.opacity = clamp(shape * i.color.a * 0.5, 0.0, 1.0);
}

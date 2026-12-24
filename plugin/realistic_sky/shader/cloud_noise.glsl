// The noise clouds are made of: every kind repeats, so its textures do

uint cloud_hash(uvec3 p) {
    p = p * uvec3(1597334677u, 3812015801u, 2798796415u);
    uint h = p.x ^ p.y ^ p.z;
    h ^= h >> 15;
    h *= 2246822519u;
    h ^= h >> 13;
    return h * 3266489917u;
}

vec3 cloud_random(ivec3 cell, int around, uint seed) {
    uvec3 c = uvec3(((cell % around) + around) % around);
    uint h = cloud_hash(c + seed * 101u);
    return vec3(float(h & 1023u), float((h >> 10) & 1023u), float((h >> 20) & 1023u)) / 1023.0;
}

// 1 at the points strewn one per cell, 0 a cell away: round lumps. `p` from 0 to 1 over the texture, `around` cells to it
float lumps(vec3 p, int around, uint seed) {
    vec3 at = p * float(around);
    ivec3 cell = ivec3(floor(at));
    vec3 f = at - vec3(cell);
    float nearest = 1.0;
    for (int z = -1; z <= 1; z++) {
        for (int y = -1; y <= 1; y++) {
            for (int x = -1; x <= 1; x++) {
                ivec3 o = ivec3(x, y, z);
                vec3 there = vec3(o) + cloud_random(cell + o, around, seed) - f;
                nearest = min(nearest, dot(there, there));
            }
        }
    }
    return 1.0 - sqrt(nearest);
}

float lumps_of_lumps(vec3 p, int around, uint seed) {
    return lumps(p, around, seed) * 0.625 + lumps(p, around * 2, seed + 1u) * 0.25 + lumps(p, around * 4, seed + 2u) * 0.125;
}

float slope_at(ivec3 cell, vec3 away, int around, uint seed) {
    return dot(cloud_random(cell, around, seed) * 2.0 - 1.0, away);
}

// Smooth ups and downs, about -0.7 to 0.7 (gradient noise)
float swells(vec3 p, int around, uint seed) {
    vec3 at = p * float(around);
    ivec3 c = ivec3(floor(at));
    vec3 f = at - vec3(c);
    vec3 u = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
    vec4 low = vec4(slope_at(c, f, around, seed), slope_at(c + ivec3(1, 0, 0), f - vec3(1.0, 0.0, 0.0), around, seed),
        slope_at(c + ivec3(0, 1, 0), f - vec3(0.0, 1.0, 0.0), around, seed), slope_at(c + ivec3(1, 1, 0), f - vec3(1.0, 1.0, 0.0), around, seed));
    vec4 high = vec4(slope_at(c + ivec3(0, 0, 1), f - vec3(0.0, 0.0, 1.0), around, seed), slope_at(c + ivec3(1, 0, 1), f - vec3(1.0, 0.0, 1.0), around, seed),
        slope_at(c + ivec3(0, 1, 1), f - vec3(0.0, 1.0, 1.0), around, seed), slope_at(c + ivec3(1, 1, 1), f - vec3(1.0, 1.0, 1.0), around, seed));
    vec4 between = mix(low, high, u.z);
    vec2 across = mix(between.xz, between.yw, u.x);
    return mix(across.x, across.y, u.y);
}

float swells_of_swells(vec3 p, int around, int octaves, uint seed) {
    float sum = 0.0;
    float share = 1.0;
    for (int i = 0; i < octaves; i++) {
        sum += swells(p, around << i, seed + uint(i)) * share;
        share *= 0.5;
    }
    return sum;
}

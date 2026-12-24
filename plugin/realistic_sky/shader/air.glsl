// The air: how it scatters and takes light, and how its tables are laid out. The passes and the material
// (atmosphere.material) both have this text. Lengths are kilometers; a point is given by its height over the ground and
// directions have y up. The numbers are src/air's (Hillaire 2020; red at 640 nm in place of 680, where the ozone takes
// more of it: the usual numbers make dusk purple, where the real one is blue)

const float GROUND_RADIUS = 6360.0;
const float TOP_RADIUS = 6460.0;
const vec3 AIR_SCATTERS = vec3(0.00745, 0.013558, 0.0331);
const vec3 OZONE_TAKES = vec3(0.0021, 0.001881, 0.000085);
const float HAZE_TAKES = 0.11;          // of what the haze scatters
const float HAZE_FORWARD = 0.8;         // how much it scatters onwards (Henyey-Greenstein's g)
const float GROUND_ALBEDO = 0.2;

// What the haze is now: its scattering per km at the ground, and the height it thins in
struct haze_now {
    float density;
    float height;
};

// What scatters light at `height`, and what takes it away
void air_at(haze_now haze, float height, out vec3 by_air, out float by_haze, out vec3 lost) {
    by_air = AIR_SCATTERS * exp(-height / 8.0);
    by_haze = haze.density * exp(-height / haze.height);
    lost = by_air + vec3(by_haze * (1.0 + HAZE_TAKES)) + OZONE_TAKES * max(1.0 - abs(height - 25.0) / 15.0, 0.0);
}

// How far from a point at radius `r` a ray that climbs by `up` (its y) goes until it meets the sphere `around` from
// inside, and until it meets the ground (-1: it doesn't)
float way_out(float r, float up, float around) {
    return max(-r * up + sqrt(max(r * r * (up * up - 1.0) + around * around, 0.0)), 0.0);
}

float way_to_ground(float r, float up) {
    float inside = r * r * (up * up - 1.0) + GROUND_RADIUS * GROUND_RADIUS;
    return up < 0.0 && inside >= 0.0 ? max(-r * up - sqrt(inside), 0.0) : -1.0;
}

// The sine of the angle the horizon is at, seen from radius `r` (below 0: it dips as one climbs)
float horizon_from(float r) {
    float s = GROUND_RADIUS / r;
    return -sqrt(max(1.0 - s * s, 0.0));
}

// Where the table of light through the air has (r, up): x how far the way out is between the shortest and the longest
// one, y the height (Bruneton 2017)
vec2 through_place(float r, float up) {
    float most = sqrt(TOP_RADIUS * TOP_RADIUS - GROUND_RADIUS * GROUND_RADIUS);
    float rho = sqrt(max(r * r - GROUND_RADIUS * GROUND_RADIUS, 0.0));
    float least_way = TOP_RADIUS - r;
    float most_way = rho + most;
    return vec2((way_out(r, up, TOP_RADIUS) - least_way) / max(most_way - least_way, 1e-4), rho / most);
}

void through_of_place(vec2 place, out float r, out float up) {
    float most = sqrt(TOP_RADIUS * TOP_RADIUS - GROUND_RADIUS * GROUND_RADIUS);
    float rho = most * place.y;
    r = sqrt(rho * rho + GROUND_RADIUS * GROUND_RADIUS);
    float least_way = TOP_RADIUS - r;
    float way = least_way + place.x * (rho + most - least_way);
    up = way <= 0.0 ? 1.0 : clamp((most * most - rho * rho - way * way) / (2.0 * r * way), -1.0, 1.0);
}

// A place from 0 to 1 in a table of `size` texels as its texture coordinate: the first texel's middle to the last one's
vec2 texel_middles(vec2 place, vec2 size) {
    return (clamp(place, 0.0, 1.0) * (size - 1.0) + 0.5) / size;
}

// How much of a disc of a quarter of a degree is over the horizon at radius `r` when its middle climbs by `up`
float over_horizon(float r, float up) {
    return smoothstep(-0.0047, 0.0047, up - horizon_from(r));
}

// Where the table of the sky has `direction`, seen from radius `r`: x around, y from straight down (0) to straight up
// (1), the horizon in the middle with most of the texels around it
vec2 sky_place(float r, vec3 direction) {
    float horizon = asin(horizon_from(r));
    float over = asin(clamp(direction.y, -1.0, 1.0)) - horizon;
    float range = over >= 0.0 ? 0.5 * PI - horizon : 0.5 * PI + horizon;
    float up = sqrt(clamp(abs(over) / range, 0.0, 1.0));
    float around = abs(direction.x) + abs(direction.z) > 1e-6 ? atan(direction.z, direction.x) / (2.0 * PI) : 0.0;
    return vec2(fract(around), over >= 0.0 ? 0.5 + 0.5 * up : 0.5 - 0.5 * up);
}

vec3 direction_of_sky_place(float r, vec2 place) {
    float horizon = asin(horizon_from(r));
    float side = place.y * 2.0 - 1.0;
    float range = side >= 0.0 ? 0.5 * PI - horizon : 0.5 * PI + horizon;
    float height = horizon + sign(side) * side * side * range;
    float around = place.x * 2.0 * PI;
    return vec3(cos(height) * cos(around), sin(height), cos(height) * sin(around));
}
// The share of the light from outside that gets to radius `r` when it climbs by `up`; `through` is the table of it
vec3 light_to(sampler2D through, float r, float up) {
    vec2 size = vec2(textureSize(through, 0));
    return textureLod(through, texel_middles(through_place(r, up), size), 0.0).rgb * over_horizon(r, up);
}

// How much of the light a scatterer sends where the cosine of the turn is `c`: the air, and the haze (Cornette-Shanks)
float air_phase(float c) {
    return 3.0 / (16.0 * PI) * (1.0 + c * c);
}

float haze_phase(float c) {
    float g = HAZE_FORWARD;
    float d = 1.0 + g * g - 2.0 * g * c;
    return 3.0 / (8.0 * PI) * (1.0 - g * g) * (1.0 + c * c) / ((2.0 + g * g) * d * sqrt(d));
}

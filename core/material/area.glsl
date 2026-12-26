// How much each area of a GLT::area::field counts at a point, on the GPU: what GLT::area::shares_at works out, from the numbers
// GLT::area::pack writes. A pass that uses it has in its parameters
//
//     vec4 areas[144];             AREA_ROWS for each of AREA_MOST layers
//     vec4 area_corners[512];      the outlines' corners, two each
//     vec4 area_count;             how many layers there are (x)
//
// Points are relative to the origin the numbers were packed for

const int AREA_MOST = 16;
const int AREA_ROWS = 9;                        // its place, its edge, its corners, four of values, two of who agrees with it

float area_value(int layer, int which) {
    return params.areas[layer * AREA_ROWS + 3 + which / 4][which % 4];
}

float area_smooth(float from, float to, float x) {
    float t = clamp((x - from) / max(to - from, 1e-6), 0.0, 1.0);
    return t * t * (3.0 - 2.0 * t);
}

vec2 area_corner(int which) {
    vec4 two = params.area_corners[which / 2];
    return which % 2 == 0 ? two.xy : two.zw;
}

// How much the layer gives at `at` where nothing lies over it
float area_alone(int layer, vec2 at) {
    vec4 place = params.areas[layer * AREA_ROWS];
    vec4 edge = params.areas[layer * AREA_ROWS + 1];
    vec2 p = at - place.xy;
    if (dot(p, p) >= place.w * place.w) {
        return 0.0;
    }
    float away = length(p) - place.z;
    int count = int(params.areas[layer * AREA_ROWS + 2].y);
    if (count > 0) {
        int first = int(params.areas[layer * AREA_ROWS + 2].x);
        float nearest = 1e18;
        bool inside = false;
        vec2 a = area_corner(first + count - 1);
        for (int i = 0; i < count; i++) {
            vec2 b = area_corner(first + i);
            vec2 along = b - a;
            vec2 from = p - a;
            vec2 off = from - along * clamp(dot(from, along) / max(dot(along, along), 1e-6), 0.0, 1.0);
            nearest = min(nearest, dot(off, off));
            if ((a.y > p.y) != (b.y > p.y) && p.x < (b.x - a.x) * (p.y - a.y) / (b.y - a.y) + a.x) {
                inside = !inside;
            }
            a = b;
        }
        away = sqrt(nearest) * (inside ? -1.0 : 1.0);
    }
    if (edge.x < 0.5) {
        away = abs(away) - edge.y;
    }
    return edge.w * (1.0 - area_smooth(0.0, edge.z, away));
}

// How far the layer agrees with one that lies over it (two shares of 0 to 255 in a number)
float area_agrees(int layer, int other) {
    vec4 row = params.areas[layer * AREA_ROWS + 7 + other / 8];
    uint two = uint(row[(other % 8) / 2]);
    return float(other % 2 == 0 ? two & 255u : two >> 8) / 255.0;
}

// The share of every layer at `at`; gives what is left for what is there without areas
float area_shares(vec2 at, out float shares[AREA_MOST]) {
    int count = int(params.area_count.x);
    float left = 1.0;
    for (int i = AREA_MOST - 1; i >= 0; i--) {
        shares[i] = 0.0;
        if (i >= count) {
            continue;
        }
        float here = area_alone(i, at);
        if (here <= 0.0) {
            continue;
        }
        float covered = 0.0;
        float given = 0.0;
        for (int j = i + 1; j < count; j++) {
            if (shares[j] > 0.0) {
                float one = area_agrees(i, j);
                given += shares[j] * one;
                covered += shares[j] * (1.0 - one);
            }
        }
        shares[i] = max(here * (1.0 - covered) - given, 0.0);
        left -= shares[i];
    }
    return max(left, 0.0);
}

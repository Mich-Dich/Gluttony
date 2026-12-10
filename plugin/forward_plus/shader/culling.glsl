// What the instance and the cluster culling share (instances.comp, clusters.comp): the records, instances, groups,
// commands, infos and counters, the frustum test and the projected sizes and errors (std::geometry's formulas).

const uint RECORD_CLUSTERS = 1u;    // drawn by the cluster culling
const uint RECORD_CONE = 2u;        // backface cones may cull its clusters
const uint RECORD_FIXED = 4u;       // its command at the group's base + slot, written even when culled
const uint RECORD_NO_SHADOW = 8u;   // casts no shadow (blended surfaces)

const uint SHADOW_CULLING = 1u;     // instance_constants.depth of a shadow view's culling: its phase is the view's range

// GLT::render::cluster: 80 bytes
struct mesh_cluster {
    vec4 sphere;
    vec4 cone;
    vec4 own;
    vec4 parent;
    float own_error;
    float parent_error;
    uint first_index;
    uint packed;            // index count (low 16 bits), level (high 16 bits)
};

layout(buffer_reference, std430, buffer_reference_align = 16) readonly buffer cluster_list {
    mesh_cluster items[];
};

// GLT::render::cluster_node: 32 bytes
struct cluster_node {
    vec4 sphere;
    float error;
    uint first;
    uint count;
    uint leaf;
};

layout(buffer_reference, std430, buffer_reference_align = 16) readonly buffer node_list {
    cluster_node items[];
};

struct draw_record {
    vec4 sphere;                    // in the mesh's space; w < 0: never culled
    uint instance;
    uint group;
    uint level_count;
    uint mode;
    int vertex_offset;
    float cull_size;
    cluster_list clusters;          // its clusters (virtual geometry)
    uint slot;
    uint debug_base;
    float threshold;
    float error_scale;
    uvec4 first_index[2];
    uvec4 index_count[2];
    vec4 screen_size[2];
    node_list nodes;                // its mesh's cluster hierarchy (0: none)
    uint root;                      // its part's root node
    uint visible_base;              // its clusters' first entry in the visibility
    uint shadow_first;              // cluster records: the indices a shadow view draws (the part's level 0)
    uint shadow_count;
    uvec2 record_padding;
};

layout(buffer_reference, std430, buffer_reference_align = 16) readonly buffer record_list {
    draw_record items[];
};

struct culled_instance {
    mat4 model;
    uvec2 material;
    uint flags;
    float alpha_cutoff;
    uvec4 skin;                 // draw.glsl's skin and its padding (the same 96 bytes)
};

layout(buffer_reference, std430, buffer_reference_align = 16) readonly buffer culled_instances {
    culled_instance items[];
};

struct group_info {
    uint base;
    uint capacity;
};

layout(buffer_reference, std430, buffer_reference_align = 8) readonly buffer group_list {
    group_info items[];
};

layout(buffer_reference, std430, buffer_reference_align = 4) buffer count_list {
    uint items[];
};

// VkDrawIndexedIndirectCommand
struct draw_command {
    uint index_count;
    uint instance_count;
    uint first_index;
    int vertex_offset;
    uint first_instance;
};

layout(buffer_reference, std430, buffer_reference_align = 4) writeonly buffer command_list {
    draw_command items[];
};

struct written_info {
    uint instance;
    uint debug;
};

layout(buffer_reference, std430, buffer_reference_align = 8) writeonly buffer written_infos {
    written_info items[];
};

layout(buffer_reference, std430, buffer_reference_align = 4) buffer counter_data {
    uint drawn;
    uint culled;
    uint triangles;
    uint records;
    uint clusters;
    uint lod_draws;
    uint nodes;
    uint occluded;
};

struct cluster_work {
    uint record;
    uint first;
    uint count;
    uint padding;
};

layout(buffer_reference, std430, buffer_reference_align = 16) buffer work_list {
    cluster_work items[];
};

// forward_plus::hierarchy_header, then the queues' entries (record, node)
layout(buffer_reference, std430, buffer_reference_align = 16) buffer hierarchy_data {
    uvec4 dispatch[16];             // per depth: workgroups x, y, z, entries
    uvec4 work_dispatch;            // the cluster culling: work items (as workgroups), 1, 1
    uvec2 segments[16];             // per depth: its first entry, its capacity
    uint work_capacity;
    uint overflow;
    uvec2 head_padding;
    uvec2 entries[];
};

// The depth pyramid (std::geometry::depth_pyramid): level 0 the depth image, each next level half the size (rounded
// up) with the farthest depth under it, level after level
layout(buffer_reference, std430, buffer_reference_align = 4) buffer hzb_data {
    float depths[];
};

// Per record, then per cluster of the cluster records: whether it was seen (written in phase 1)
layout(buffer_reference, std430, buffer_reference_align = 4) buffer visibility_list {
    uint items[];
};

layout(push_constant, std430) uniform instance_constants {
    frame_data frame;
    record_list records;
    culled_instances instances;
    group_list groups;
    count_list counts;
    command_list commands;
    written_infos infos;
    counter_data counters;
    work_list work;
    hierarchy_data hierarchy;
    hzb_data hzb;
    visibility_list visibility;
    uint count;
    uint compact;
    uint depth;
    uint phase;
    uint hzb_width;
    uint hzb_height;
    uint hzb_levels;
    uint group_count;
} pc;

// Whether the sphere at `center` with `radius` (world space) touches the frustum of `m` (projection times view, depth
// from 0 to 1): the planes are sums and differences of its rows
bool in_frustum(mat4 m, vec3 center, float radius) {
    vec4 row0 = vec4(m[0][0], m[1][0], m[2][0], m[3][0]);
    vec4 row1 = vec4(m[0][1], m[1][1], m[2][1], m[3][1]);
    vec4 row2 = vec4(m[0][2], m[1][2], m[2][2], m[3][2]);
    vec4 row3 = vec4(m[0][3], m[1][3], m[2][3], m[3][3]);
    vec4 planes[6] = vec4[6](row3 + row0, row3 - row0, row3 + row1, row3 - row1, row2, row3 - row2);
    for (int i = 0; i < 6; i++) {
        vec4 p = planes[i];
        float len = length(p.xyz);
        if (len <= 0.0) {
            continue;
        }
        if (dot(p.xyz, center) + p.w < -radius * len) {
            return false;
        }
    }
    return true;
}

// The same without the near plane: a shadow view draws what is between the light and its view too (depth clamped)
bool in_frustum_far(mat4 m, vec3 center, float radius) {
    vec4 row0 = vec4(m[0][0], m[1][0], m[2][0], m[3][0]);
    vec4 row1 = vec4(m[0][1], m[1][1], m[2][1], m[3][1]);
    vec4 row2 = vec4(m[0][2], m[1][2], m[2][2], m[3][2]);
    vec4 row3 = vec4(m[0][3], m[1][3], m[2][3], m[3][3]);
    vec4 planes[5] = vec4[5](row3 + row0, row3 - row0, row3 + row1, row3 - row1, row3 - row2);
    for (int i = 0; i < 5; i++) {
        vec4 p = planes[i];
        float len = length(p.xyz);
        if (len <= 0.0) {
            continue;
        }
        if (dot(p.xyz, center) + p.w < -radius * len) {
            return false;
        }
    }
    return true;
}

// The largest scale of a model matrix's axes, and whether the scale is the same along all three
float max_scale(mat4 model) {
    return max(length(model[0].xyz), max(length(model[1].xyz), length(model[2].xyz)));
}

bool uniform_scale(mat4 model) {
    float a = length(model[0].xyz);
    float b = length(model[1].xyz);
    float c = length(model[2].xyz);
    return abs(a - b) <= a * 0.001 && abs(a - c) <= a * 0.001;
}

// std::geometry::projected_size: the sphere's diameter as a fraction of the height (r · P11 / d)
float projected_size(vec3 center, float radius) {
    float d = max(length(center - pc.frame.camera_position.xyz), pc.frame.depth_slicing.x);
    return radius * abs(pc.frame.projection[1][1]) / d;
}

// std::geometry::projected_error: an error at the sphere as a fraction of the height
float projected_error(vec3 center, float radius, float error) {
    if (error >= 3.0e38) {
        return 3.0e38;
    }
    float d = max(length(center - pc.frame.camera_position.xyz) - radius, pc.frame.depth_slicing.x);
    return error / d * (abs(pc.frame.projection[1][1]) * 0.5);
}

// A command of the record's group in `phase`'s range: the next free one (compact) or the record's own
uint take_command_in(draw_record r, uint phase) {
    group_info g = pc.groups.items[r.group];
    if (pc.compact == 0u || (r.mode & RECORD_FIXED) != 0u) {
        return g.base + r.slot;
    }
    uint at = atomicAdd(pc.counts.items[phase * pc.group_count + r.group], 1u);
    return at < g.capacity ? g.base + phase * g.capacity + at : 0xffffffffu;
}

// The same in the pass's phase (phase 1's in the group's second range)
uint take_command(draw_record r) {
    return take_command_in(r, pc.phase);
}

// The depth pyramid: the size of a level, where it starts and a texel of it
uvec2 hzb_size(uint level) {
    uvec2 size = uvec2(pc.hzb_width, pc.hzb_height);
    for (uint i = 0u; i < level; i++) {
        size = (size + 1u) / 2u;
    }
    return max(size, uvec2(1u));
}

uint hzb_offset(uint level) {
    uint start = 0u;
    for (uint i = 0u; i < level; i++) {
        uvec2 s = hzb_size(i);
        start += s.x * s.y;
    }
    return start;
}

float hzb_at(uint level, uint offset, uvec2 size, uint x, uint y) {
    return pc.hzb.depths[offset + min(y, size.y - 1u) * size.x + min(x, size.x - 1u)];
}

// std::geometry::depth_pyramid::hides: whether the sphere (world space) is behind the pyramid's depths
bool hzb_hides(vec3 center, float radius) {
    if (pc.hzb_levels == 0u || length(center - pc.frame.camera_position.xyz) < radius + pc.frame.depth_slicing.x) {
        return false;
    }
    vec2 low = vec2(1.0e30);
    vec2 high = vec2(-1.0e30);
    float nearest = 1.0;
    for (uint corner = 0u; corner < 8u; corner++) {
        vec3 d = vec3((corner & 1u) != 0u ? radius : -radius, (corner & 2u) != 0u ? radius : -radius, (corner & 4u) != 0u ? radius : -radius);
        vec4 clip = pc.frame.view_projection * vec4(center + d, 1.0);
        if (clip.w <= 0.000001) {
            return false;
        }
        vec2 ndc = clip.xy / clip.w;
        low = min(low, ndc);
        high = max(high, ndc);
        nearest = min(nearest, clip.z / clip.w);
    }
    if (nearest <= 0.0) {
        return false;
    }
    vec2 size0 = vec2(float(pc.hzb_width), float(pc.hzb_height));
    vec2 p0 = min(clamp(low * 0.5 + 0.5, 0.0, 1.0) * size0, size0 - 1.0);
    vec2 p1 = min(clamp(high * 0.5 + 0.5, 0.0, 1.0) * size0, size0 - 1.0);
    float span = max(max(p1.x - p0.x, p1.y - p0.y), 1.0);
    uint level = min(uint(ceil(log2(span))), pc.hzb_levels - 1u);
    float scale = exp2(float(level));
    uvec2 t0 = uvec2(p0 / scale);
    uvec2 t1 = uvec2(p1 / scale);
    uvec2 size = hzb_size(level);
    uint offset = hzb_offset(level);
    float far = max(max(hzb_at(level, offset, size, t0.x, t0.y), hzb_at(level, offset, size, t1.x, t0.y)),
                    max(hzb_at(level, offset, size, t0.x, t1.y), hzb_at(level, offset, size, t1.x, t1.y)));
    return nearest > far;
}

// Two-phase occlusion culling of something in the frustum with visibility entry `entry`: phase 0 draws what was seen
// last frame; phase 1 tests everything against the pyramid made of phase 0's depth, keeps what it sees for the next
// frame and draws what phase 0 didn't. Without occlusion culling (hzb_width 0) phase 0 draws everything
bool draw_in_phase(uint entry, vec3 center, float radius) {
    if (pc.hzb_width == 0u) {
        return pc.phase == 0u;
    }
    if (pc.phase == 0u) {
        return pc.visibility.items[entry] != 0u;
    }
    bool hidden = hzb_hides(center, radius);
    uint seen = pc.visibility.items[entry];
    pc.visibility.items[entry] = hidden ? 0u : 1u;
    if (hidden) {
        atomicAdd(pc.counters.occluded, 1u);
    }
    return !hidden && seen == 0u;
}

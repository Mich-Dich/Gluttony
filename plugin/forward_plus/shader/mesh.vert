// Every geometry's vertex shader: a position (any float format of up to 3 components) and, when the mesh has them, a
// normal (HAS_NORMAL), a colour (HAS_COLOR), texture coordinates (HAS_UV), tangents (HAS_TANGENT) and four joints with
// their weights (HAS_SKIN: placed by the instance's skin, the weighted sum of its joints' matrices, before the model).
// A material with vertex() moves the vertex in world space first. The depth prepass and the forward pass use the same
// module, so their depths are equal.

layout(location = 0) in vec3 position;
#ifdef HAS_NORMAL
layout(location = 1) in vec3 normal;
#endif
#ifdef HAS_COLOR
layout(location = 2) in vec4 color;
#endif
#ifdef HAS_UV
layout(location = 3) in vec2 uv;
#endif
#ifdef HAS_TANGENT
layout(location = 4) in vec4 tangent;
#endif
#ifdef HAS_SKIN
layout(location = 5) in uvec4 joints;
layout(location = 6) in vec4 weights;
#endif

layout(location = 0) out vec3 v_world;
layout(location = 1) out vec3 v_normal;
layout(location = 2) out vec4 v_color;
layout(location = 3) out vec2 v_uv;
layout(location = 4) out vec4 v_tangent;
layout(location = 5) flat out uint v_instance;
layout(location = 6) flat out uint v_debug;

invariant gl_Position;

void main() {
    draw_info info = pc.infos.items[gl_InstanceIndex];
    draw_instance self = pc.instances.items[info.instance];
    mat4 model = self.model;
    params = self.material;
    v_instance = info.instance;
    v_debug = info.debug;
    vec3 local_position = position;
#ifdef HAS_NORMAL
    vec3 local_normal = normal;
#endif
#ifdef HAS_TANGENT
    vec3 local_tangent = tangent.xyz;
#endif
#ifdef HAS_SKIN
    if ((self.flags & DRAW_SKINNED) != 0u) {
        // the weighted sum of the joints' matrices (rows), applied to the position; normals by its cofactors (the
        // inverse transpose up to a factor), tangents by its linear part
        vec4 r0 = vec4(0.0);
        vec4 r1 = vec4(0.0);
        vec4 r2 = vec4(0.0);
        for (int k = 0; k < 4; ++k) {
            float w = weights[k];
            if (w != 0.0) {
                uint at = joints[k] * 3u;
                r0 += w * self.skin.rows[at];
                r1 += w * self.skin.rows[at + 1u];
                r2 += w * self.skin.rows[at + 2u];
            }
        }
        vec4 p = vec4(position, 1.0);
        local_position = vec3(dot(r0, p), dot(r1, p), dot(r2, p));
        mat3 linear = transpose(mat3(r0.xyz, r1.xyz, r2.xyz));
#ifdef HAS_NORMAL
        mat3 cofactors = mat3(cross(linear[1], linear[2]), cross(linear[2], linear[0]), cross(linear[0], linear[1]));
        local_normal = cofactors * normal * (determinant(linear) < 0.0 ? -1.0 : 1.0);
#endif
#ifdef HAS_TANGENT
        local_tangent = linear * tangent.xyz;
#endif
    }
#endif
    vertex_data v;
    v.world_position = (model * vec4(local_position, 1.0)).xyz;
    v.world_normal = vec3(0.0);
    v.world_tangent = vec4(0.0);
    v.uv = vec2(0.0);
    v.color = vec4(1.0);
    v.time = pc.frame.time;
    v.camera_world = pc.frame.camera_world.xyz;
    v.camera_tile = pc.frame.camera_tile.xyz;
    v.object_position = model[3].xyz;
    v.object_axes = mat3(model);
    v.viewer = pc.frame.viewer;
#ifdef HAS_NORMAL
    vec3 n = transpose(inverse(mat3(model))) * local_normal;
    v.world_normal = dot(n, n) > 1e-12 ? normalize(n) : vec3(0.0);
#endif
#ifdef HAS_TANGENT
    vec3 t = mat3(model) * local_tangent;
    v.world_tangent = dot(t, t) > 1e-12 ? vec4(normalize(t), tangent.w < 0.0 ? -1.0 : 1.0) : vec4(0.0);
#endif
#ifdef HAS_UV
    v.uv = uv;
#endif
#ifdef HAS_COLOR
    v.color = color;
#endif
#ifdef MATERIAL_HAS_VERTEX
    vertex(v);
#endif
    v_world = v.world_position;
    v_normal = v.world_normal;
    v_color = v.color;
    v_uv = v.uv;
    v_tangent = v.world_tangent;
    gl_Position = pc.frame.view_projection * vec4(v.world_position, 1.0);
    gl_PointSize = 3.0;
}

// Every geometry's vertex shader: a position (any float format of up to 3 components), with HAS_NORMAL a normal and
// with HAS_COLOR a colour. The depth prepass and the forward pass use the same one, so their depths are equal.

layout(location = 0) in vec3 position;
#ifdef HAS_NORMAL
layout(location = 1) in vec3 normal;
#endif
#ifdef HAS_COLOR
layout(location = 2) in vec4 color;
#endif

layout(location = 0) out vec3 v_world;
layout(location = 1) out vec3 v_normal;
layout(location = 2) out vec4 v_color;

invariant gl_Position;

void main() {
    vec4 world = pc.model * vec4(position, 1.0);
    v_world = world.xyz;
    gl_Position = pc.frame.view_projection * world;
    gl_PointSize = 3.0;
#ifdef HAS_NORMAL
    v_normal = transpose(inverse(mat3(pc.model))) * normal;
#else
    v_normal = vec3(0.0);
#endif
#ifdef HAS_COLOR
    v_color = color;
#else
    v_color = vec4(1.0);
#endif
}

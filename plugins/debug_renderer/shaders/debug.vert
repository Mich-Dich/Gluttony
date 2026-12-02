#version 450
// The debug renderer's vertex shader: a position (any float format of up to 3 components), and with HAS_COLOR a
// colour (any normalized or float format; missing components read as 0, alpha as 1). Compiled while the renderer
// attaches (std::graphics::shaders), once without and once with HAS_COLOR.

layout(location = 0) in vec3 position;
#ifdef HAS_COLOR
layout(location = 1) in vec4 color;
#endif

layout(push_constant) uniform constants {
    mat4  mvp;
    vec4  tint;
    float point_size;
} pc;

layout(location = 0) out vec4 v_color;

void main() {
    gl_Position  = pc.mvp * vec4(position, 1.0);
    gl_PointSize = pc.point_size;
#ifdef HAS_COLOR
    v_color = color * pc.tint;
#else
    v_color = pc.tint;
#endif
}

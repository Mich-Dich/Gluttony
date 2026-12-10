// Debug lines (GLT::render::debug_draw): points relative to the eye, with their colour as shown.

layout(location = 0) in vec4 in_position;
layout(location = 1) in vec4 in_color;

layout(push_constant, std430) uniform line_constants {
    mat4 view_projection;
    uint tested;
} pc;

layout(location = 0) out vec4 v_color;
layout(location = 1) out vec3 v_position;

void main() {
    v_color = in_color;
    v_position = in_position.xyz;
    gl_Position = pc.view_projection * vec4(in_position.xyz, 1.0);
}

// Debug lines (GLT::render::debug_draw): points relative to the eye, with their colour as shown.

layout(location = 0) in vec4 in_position;
layout(location = 1) in vec4 in_color;

layout(push_constant) uniform constants {
    mat4 view_projection;
} pc;

layout(location = 0) out vec4 v_color;

void main() {
    v_color = in_color;
    gl_Position = pc.view_projection * vec4(in_position.xyz, 1.0);
}

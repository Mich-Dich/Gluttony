// The frame's depth (drawn smaller than the image) scaled up to the image's size, the nearest texel each, for what is
// drawn over the finished image and tested against its depth (the debug lines). Binding 0 of the tonemap's set

layout(set = 0, binding = 0) uniform sampler2D frame_depth;

layout(location = 0) in vec2 v_uv;

void main() {
    gl_FragDepth = texture(frame_depth, v_uv).r;
}

// The Wireframe view's edges: the triangles drawn as lines (a pipeline with VK_POLYGON_MODE_LINE, pulled a little
// towards the camera) in one bright colour over the lit image of the forward pass.

layout(location = 0) out vec4 out_color;

void main() {
    out_color = vec4(1.0, 0.55, 0.12, 1.0);
}

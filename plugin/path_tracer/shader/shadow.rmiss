// A shadow ray that hit nothing: the light reaches the point

layout(location = 1) rayPayloadInEXT shadow_payload shadow;

void main() {
    shadow.visible = 1u;
}

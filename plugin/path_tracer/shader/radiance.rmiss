// A radiance ray that hit nothing: the sky (the ray generation shader works out its light)

layout(location = 0) rayPayloadInEXT radiance_payload payload;

void main() {
    payload.t = -1.0;
}

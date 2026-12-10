// What meter.comp and finish.frag share: the exposure's state, kept on the GPU from frame to frame (forward_plus's
// metering: the image's average log2 luminance brought to a key brightness)

layout(buffer_reference, std430, buffer_reference_align = 16) buffer exposure_data {
    float exposure;             // what the image is multiplied by (0: not metered yet)
    float average_ev;           // the scene's metered brightness (log2 of the average luminance)
    float target_ev;
    uint frames;
};

float exposure_luminance(vec3 c) {
    return dot(c, vec3(0.2126, 0.7152, 0.0722));
}

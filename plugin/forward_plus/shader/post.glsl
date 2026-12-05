// What the post-processing passes share (histogram.comp, adapt.comp, bloom_down.comp, bloom_up.comp, tonemap.frag):
// the exposure's state, kept on the GPU from frame to frame, and the histogram's range.

// The histogram's bins cover log2 luminance from HISTOGRAM_MIN to HISTOGRAM_MIN + HISTOGRAM_RANGE; bin 0 counts black
const float HISTOGRAM_MIN = -16.0;
const float HISTOGRAM_RANGE = 32.0;

// The exposure: the histogram of this frame (cleared by adapt.comp), the exposure the image is multiplied by and the
// scene's metered brightness (log2 of the average luminance). exposure 0: not metered yet
layout(buffer_reference, std430, buffer_reference_align = 16) buffer exposure_data {
    uint bins[256];
    float exposure;
    float average_ev;
    float target_ev;
    uint frames;
};

float luminance(vec3 c) {
    return dot(c, vec3(0.2126, 0.7152, 0.0722));
}

// The log2 luminance in the middle of bin `b` (1 to 255)
float bin_ev(uint b) {
    return HISTOGRAM_MIN + (float(b) - 0.5) / 255.0 * HISTOGRAM_RANGE;
}

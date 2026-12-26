// Put before the code of the plugin's materials: the texels of "sky:state" (a parameter `state` of each, filter = nearest) and
// what they say about falling rain and snow. src/feature.ed fills them (sky_parameters), shader/state.comp writes them
//
//     0 to 5      the sun, the moon, the stars' pole and zero meridian, the clouds (the share of the sky behind an even deck, the
//                 light through it, 1: "sky:clouds" has clouds), the light on a deck of clouds
//     6           which way it falls, the clock (s, wrapped at 4096)
//     7           how much of the drops and of the flakes there is (0 to 1), the water's level relative to the camera, the
//                 share of the sky's rain there is far off
//     8 to 11     the drops' four layers: how far they came (m, wrapped at 128), their speed (m/s)
//     12, 13      the flakes' two
//     14 to 16    the near cover: a point relative to the camera to its texture's u, its v, and the meters along the view
//     17 to 19    the far cover, the same way
//     20          the camera across the falling direction (m along the near cover's u and v, wrapped at 32), the meters the
//                 covers see, how much drips from edges (0 to 1)
//     21          the colour of the sun's light, how large the moon looks (degrees)
//     22          the light of the open sky from above, on average
//     23          the high clouds: the camera in their maps (m along them, across them), how much there is of them
//     24, 25      lightning in the clouds: where from the camera (m), how bright (0: none)

const float STATE_TEXELS = 26.0;

vec4 state_of(int which) {
    return sample_texture_level(params.state, vec2((float(which) + 0.5) / STATE_TEXELS, 0.5), 0.0);
}

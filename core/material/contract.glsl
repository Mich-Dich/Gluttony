// The material contract: what a material's code can use and what it writes, the same in every renderer
// (core: render/material.edh). A renderer puts this text after its own declarations and before the material's
// parameter block and code, and defines the texture functions declared at the end.
//
// A material's code defines
//     void surface(surface_input i, inout surface_output o)      the surface at a point: always
//     void vertex(inout vertex_data v)                           moves vertices (wind, waves): optional
// A background material (`domain = background;` in its material block) defines only
//     void background(background_input i, inout background_output o)   the colour seen in a direction
// The renderers draw it into a cube when it changes (not every frame), so it can't animate, and they add the sun's
// disc and the fog on top of it.
// A sky material (`domain = sky`) defines only
//     void sky(sky_input i, inout sky_output o)                       the light arriving from a direction, now
// The renderers ask it every frame, and its light replaces the environment's ambient colours: it reaches every surface,
// and smooth ones reflect it. They add the sun's disc and the fog.
// and reads its parameters through `params` (params.roughness, params.base_color_map), its switches as constants
// (`if (use_detail)` is decided when the shader is compiled). The path tracer defines PATH_TRACED, for materials that
// fake in their own code what it does by itself (reflections, light through water): `#ifdef PATH_TRACED`.
// A renderer that asks a surface only what it lets through of a light's rays (a ray traced shadow) defines SHADOW_RAY
// there: opacity, transmission, base_color, ior, absorption and scattering are all it reads, so a material whose
// normal or colours cost much can leave them out (`#ifdef SHADOW_RAY`); the normal it leaves alone is the mesh's.
// A path tracer that only lights another renderer's picture (forward_plus's ray traced shadows and reflections) defines
// LIGHTING_RAY: a surface that lets light through is asked there for its normal and its transmission alone (where does it
// mirror to).

const float PI = 3.14159265358979;

// The parameter `number` places after the vec4 or color parameter `first`, for parameters written one after another (wave_0,
// wave_1, ...): parameter_at(wave_0, i). To go through many of them in a loop, instead of copying them into an array first: a
// large array of a shader's own doesn't fit into a GPU's registers and is kept in slow memory
#define parameter_at(first, number) (parameter_vectors(params).items[first##_at + (number)])

// The world is cut into tiles of this many meters on each axis for the materials: camera_world is where the camera is in
// its tile, camera_tile which tile (the camera is at camera_tile * WORLD_TILE + camera_world). Positions in the shaders
// are relative to the camera, so camera_world + world_position is a world position that stays precise however far from
// the origin the camera is, for anything that repeats every WORLD_TILE meters or a fraction of it (waves, tiling)
const float WORLD_TILE = 4096.0;

// A texture parameter: an image and a sampler of the renderer's tables. Read it with sample_texture
struct texture_slot {
    uint image;
    uint sampling;               // which of the renderer's samplers (the parameter's wrap and filter)
};

// What surface() knows about the point it shades
struct surface_input {
    vec3  world_position;
    vec3  world_normal;         // the mesh's normal, normalized; on a two-sided material's back face it faces the viewer
    vec4  world_tangent;        // xyz the tangent, w the bitangent's sign; vec4(0.0) when the mesh has none
    vec2  uv;                   // the mesh's "uv"; (0, 0) when it has none
    vec4  color;                // the mesh's "color"; white when it has none
    vec3  view_direction;       // from the point to the camera, normalized
    vec2  screen_uv;            // where on the screen, 0 to 1 from the top left
    float time;                 // seconds since the renderer started
    bool  front_facing;
    vec3  camera_world;         // where the camera is in its tile of the world (0 to WORLD_TILE on each axis)
    vec3  camera_tile;          // which tile (whole numbers)
};

// What surface() decides. The renderer fills in the defaults before it calls surface()
struct surface_output {
    vec3  base_color;           // linear RGB; white
    float metallic;             // 0
    float roughness;            // 0.5
    float specular;             // 0.5: how much non-metals reflect head-on (0.5 is 4 %)
    vec3  emissive;             // light of its own, linear RGB, may be over 1; black
    float opacity;              // 1; translucent and additive materials blend by it, masked ones compare it with the cutoff
    vec3  normal;               // in tangent space: (0, 0, 1) is the mesh's own normal
    float occlusion;            // 1; how much ambient light reaches the point
    float transmission;         // 0; how much of the light it doesn't reflect goes through it, bent by `ior` (glass and
                                // water: 1). The path tracer refracts it; forward_plus ignores it (it blends by opacity)
    float ior;                  // 1.5; the index of refraction behind the surface (water 1.33, glass 1.5, diamond 2.4)
    vec3  absorption;           // black; what the inside takes of the light going through it, per metre and channel
    vec3  scattering;           // black; what the inside sends off in other directions, per metre and channel (water's
                                // blue, milk, smoke): the path tracer's light inside lit by the sun through the surface
    float translucency;         // 0; how much of its diffuse light a thin surface (a leaf, paper, a curtain) sends out of
                                // its other side instead, tinted by its colour: lit from behind it glows (path tracer).
                                // On a blended material it makes specks in the air (rain, snow): the path tracer lays them
                                // over the image as they are this frame, lit by the lights and the sky over them
    float thickness;            // 0; a flat card that stands for something thick (a tree's picture): how far in front of it or
                                // behind it (m) the thing itself may be. It doesn't stand in its own shadow, and takes the
                                // light rays found on the thing itself
};

// What background() knows: the direction it is asked about (world space, normalized: +y is up), the angle a texel of
// the cube it is drawn into covers (radians: what is smaller blinks and aliases; a star a texel wide is that size) and
// where the camera is, as in surface_input
struct background_input {
    vec3  direction;
    float texel_angle;
    vec3  camera_world;
    vec3  camera_tile;
};

// What background() decides: linear HDR light, may be over 1 (it blooms); black before it is called
struct background_output {
    vec3  color;
};

// What sky() knows: the direction it is asked about and the angle a texel there covers (as in background_input), the
// seconds since the renderer started, where the camera is, and the first directional light: where it is (normalized) and
// its light on a surface that faces it (black without one)
struct sky_input {
    vec3  direction;
    float texel_angle;
    float time;
    vec3  camera_world;
    vec3  camera_tile;
    vec3  to_sun;
    vec3  sunlight;
    bool  laid_over;            // true: what a render feature lays over the picture (clouds) comes on top of this by itself
};

// What sky() decides: linear HDR light, black before it is called, and how much of the sun's own disc is seen there (1; 0
// where something of the sky's is in front of it)
struct sky_output {
    vec3  color;
    float sun;
};

// What vertex() may change before the vertex is projected, in world space
struct vertex_data {
    vec3  world_position;
    vec3  world_normal;
    vec4  world_tangent;
    vec2  uv;
    vec4  color;
    float time;
    vec3  camera_world;         // as in surface_input (read only)
    vec3  camera_tile;
    vec3  object_position;      // where the object's origin is (as world_position: relative to the camera; read only)
    mat3  object_axes;          // its x, y and z axes with their sizes: object_axes * p + object_position places a point of the mesh
    vec4  viewer;               // who looks: w 1: a camera or a lamp (its shadow map) at xyz; w 0: from far away (the sun's shadow map), xyz the direction there
};

// A texel of `t` at `uv`, filtered with the parameter's sampler. sample_texture picks the mip level from the screen
// (fragments only); sample_texture_level takes it, so vertex() can read textures too
vec4 sample_texture(texture_slot t, vec2 uv);
vec4 sample_texture_level(texture_slot t, vec2 uv, float level);

// The mip level sample_texture reads there (0: the image as it is, one more halves it)
float texture_level(texture_slot t, vec2 uv);

// The size of `t`'s first mip level in texels
vec2 texture_size(texture_slot t);

// The same for the textures of render features (core: render/feature.edh) that are not flat: a volume at `at` (0 to 1 on
// each axis), a cube in the direction `direction`. A material's parameter names such a texture as any other
// (`texture density = "sky:density" { usage = linear; }`) and has to know its shape
vec4 sample_volume(texture_slot t, vec3 at, float level);
vec4 sample_cube(texture_slot t, vec3 direction, float level);

// What the renderer traced for this fragment of glass or water (o.transmission > 0 in the path tracer's eyes): the light
// of the surface its mirror reflection meets (the boat, the coast: lit, not the sky or other water), when forward_plus's
// ray traced reflections are on and this fragment is the surface traced. False otherwise (the reflection meets the sky
// or a wave; the path tracer reflects by itself; vertex(); other renderers): the material shows its own idea of what it
// reflects then
bool traced_reflection(surface_input i, out vec3 light);

// The same, weighed: how much of this fragment's mirror reflection meets a surface (0 to 1) and that surface's light,
// both taken over the traced reflections of the same glass or water around the fragment. A material mixes its own
// reflection with `light` by it (mix(own, light, share)), so the edge of what is reflected fades over a few pixels and
// rippled water shows a steady, soft reflection where single pixels would flicker between it and the sky. 0 where
// traced_reflection is false
float traced_reflection_share(surface_input i, out vec3 light);

// The world's wind as a renderer hands it to wind_over: GLT::wind::shader_field of the camera's place in the world. A
// renderer that takes it into its frame's data has `wind_field wind;` there and defines
//     vec3 wind_at(vec3 world_position) { return wind_over(<its frame>.wind, world_position); }
struct wind_field {
    vec4 flow;                   // the large wind at 10 m (x, z in m/s), the share gusts add and take, how far they turn it (rad)
    vec4 ground;                 // the ground's height relative to the camera, its roughness (m), 1 / ln(10 / roughness)
    vec4 strength[6];            // the gusts' waves: whole crests per WORLD_TILE along x and z, share, where the wave is at
    vec4 turning[6];             // the camera (in turns)
};

// The world's wind at `world_position` (surface_input's, vertex_data's) now, in m/s along the world's axes: what
// GLT::wind::at gives the bodies and the particles there, gusts included, so grass bends under the same gust that pushes
// the boat. vec3(0.0) in a world without a wind and in background(). It costs twelve sines: vertex() is the place for it
vec3 wind_at(vec3 world_position);

// What a set of gust waves adds up to at `p` (relative to the camera): -1 to 1
float gusts_over(vec4 waves[6], vec2 p) {
    float sum = 0.0;
    for (int n = 0; n < 6; n++) {
        sum += waves[n].z * sin(2.0 * PI * fract(dot(waves[n].xy, p) / WORLD_TILE + waves[n].w));
    }
    return clamp(2.0 * sum, -1.0, 1.0);
}

// wind_at for the wind `w` (wind/wind.ed's `at`, the same math)
vec3 wind_over(wind_field w, vec3 world_position) {
    if (w.flow.x == 0.0 && w.flow.y == 0.0) {
        return vec3(0.0);
    }
    float over = max(world_position.y - w.ground.x, max(0.5, 2.0 * w.ground.y));
    float share = clamp(log(over / w.ground.y) * w.ground.z, 0.0, 2.0);
    float speed = share * max(1.0 + w.flow.z * gusts_over(w.strength, world_position.xz), 0.0);
    float turn = w.flow.w * gusts_over(w.turning, world_position.xz);
    vec2 blown = mat2(cos(turn), sin(turn), -sin(turn), cos(turn)) * w.flow.xy * speed;
    return vec3(blown.x, 0.0, blown.y);
}

// The light the sky sends from `direction`, blurred over as many directions as a surface of `roughness` reflects (0: as
// it is seen; 1: from all around that direction): for materials with reflections of their own (water). False when the
// world's sky is no sky material (the material shows its own idea of a sky then) and in vertex()
bool sky_light(vec3 direction, float roughness, out vec3 light);

// What rain leaves on the world, as a renderer hands it to make_wet (GLT::render::wet_world; a render feature says it,
// frame_builder::wet_surfaces). How far something solid is from where the rain comes is in two textures around the camera, a near
// and a far one: a point p relative to the camera is at (dot(place[0], p), dot(place[1], p)) and dot(place[2], p) meters along it
struct wet_world {
    vec4  amount;               // how wet what the rain gets to is, how full its puddles are, how hard it rains now (0 to 1), 1: there is any
    vec4  place[6];             // the near texture's, then the far one's
    uvec4 images;               // both in the renderer's tables, and the sampler
};

float puddle_noise(vec2 at, float size) {
    vec2 cells = at / size;
    vec2 cell = floor(cells);
    vec2 f = fract(cells);
    f = f * f * (3.0 - 2.0 * f);
    float sum = 0.0;
    for (int i = 0; i < 4; i++) {
        vec2 corner = vec2(float(i & 1), float(i >> 1));
        vec3 p = fract(vec3(mod(cell + corner, WORLD_TILE / size).xyx) * vec3(0.1031, 0.1030, 0.0973));
        p += dot(p, p.yzx + 33.33);
        vec2 share = mix(1.0 - f, f, corner);
        sum += fract((p.x + p.y) * p.z) * share.x * share.y;
    }
    return sum;
}

// The noise as a pixel `spot` meters long sees it: its average where that is longer than the noise's own size (`blurred` 1), so that
// it doesn't break up into strips far off
float puddle_noise_far(vec2 at, float size, float spot, out float blurred) {
    blurred = smoothstep(0.25, 1.0, spot / size);
    return blurred >= 1.0 ? 0.5 : mix(puddle_noise(at, size), 0.5, blurred);
}

// How much of the rain gets to `p` (relative to the camera), 0 where something solid is over it; soft at the edge. `slack` meters of
// something don't count (a steep surface covers itself between the texels)
float rain_gets_to(wet_world w, vec3 p, float slack) {
    for (int which = 0; which < 2; which++) {
        vec4 one = vec4(p, 1.0);
        vec2 at = vec2(dot(w.place[which * 3], one), dot(w.place[which * 3 + 1], one));
        float edge = which == 0 ? 0.01 : 0.0;
        if (all(greaterThan(at, vec2(edge))) && all(lessThan(at, vec2(1.0 - edge)))) {
            texture_slot cover = texture_slot(which == 0 ? w.images.x : w.images.y, w.images.z);
            float along = dot(w.place[which * 3 + 2], one) - (which == 0 ? 0.12 : 0.6) - slack;
            vec2 texel = 1.0 / texture_size(cover);
            float reached = 0.0;
            for (int i = 0; i < 4; i++) {
                reached += along <= sample_texture_level(cover, at + (vec2(float(i & 1), float(i >> 1)) - 0.5) * texel * 1.6, 0.0).x ? 0.25 : 0.0;
            }
            return reached;
        }
    }
    return 1.0;
}

// Makes the surface `o` at `p` (surface_input's world_position) as wet as `w` has it there: darker and glossier, with puddles where
// it is level, drops ringing in them. For renderers, after surface(), on what is opaque. `n`: the shading normal, `mesh`: the
// mesh's; `moves`: the thing moves, so no puddles stand on it
void make_wet(wet_world w, inout surface_output o, inout vec3 n, vec3 mesh, vec3 p, vec3 camera_world, float time, bool moves) {
    if (w.amount.w < 0.5) {
        return;
    }
    // (what faces down stays dry, an upright wall gets some)
    float faces = smoothstep(-0.35, 0.7, mesh.y);
    if (faces <= 0.0) {
        return;
    }
    float film = w.amount.x * faces * rain_gets_to(w, p + mesh * 0.03, 0.25 * (1.0 - abs(mesh.y)));
    if (film <= 0.004) {
        return;
    }
    vec2 at = camera_world.xz + p.xz;
    // (how much of the ground a pixel takes, along the view: about a thousandth of a radian)
    float away = max(length(p), 1e-3);
    float spot = 0.0012 * away / max(abs(dot(p, mesh)) / away, 0.004);
    // (uneven while it gets wet and dries)
    float blur_small;
    float blur;
    float spots = puddle_noise_far(at, 2.0, spot, blur);
    film = clamp(film * 1.6 - (1.0 - film) * spots * 0.9, 0.0, 1.0);
    // water fills the pores of what is rough: light goes in and doesn't come out again
    float pores = (1.0 - o.metallic) * smoothstep(0.15, 0.65, o.roughness);
    vec3 soaked = o.base_color * mix(vec3(0.45), vec3(0.8), o.base_color);
    float puddle = 0.0;
    if (!moves && w.amount.y > 0.0 && mesh.y > 0.96) {
        float level = puddle_noise_far(at + 17.0, 2.0, spot, blur) * 0.3 + puddle_noise_far(at, 0.5, spot, blur_small) * 0.15
            + puddle_noise_far(at, 8.0, spot, blur) * 0.55;
        float fills = 1.0 - 0.52 * w.amount.y;
        puddle = smoothstep(fills - 0.25 * blur, fills + 0.07 + 0.2 * blur, level + 0.12 * (1.0 - n.y)) * smoothstep(0.96, 0.992, mesh.y) * film;
    }
    o.base_color = mix(o.base_color, soaked, max(film, puddle) * pores);
    o.base_color *= 1.0 - 0.35 * puddle * (1.0 - o.metallic);
    o.roughness = mix(o.roughness, min(o.roughness, mix(0.42, 0.14, 1.0 - pores)), film * 0.85);
    o.specular = mix(o.specular, max(o.specular, 0.5), film);
    if (puddle > 0.0) {
        // the puddle's own surface: level, but for the drops' rings and a breath of wind
        vec2 slope = 0.012 * (1.0 - blur) * vec2(sin(at.x * 5.1 + at.y * 2.3 + time * 2.7), sin(at.y * 5.7 - at.x * 1.9 + time * 3.1));
        float near = 1.0 - smoothstep(6.0, 16.0, away);
        if (w.amount.z > 0.0 && near > 0.0) {
            for (int layer = 0; layer < 2; layer++) {
                vec2 q = at / 0.25 + vec2(0.37, 0.61) * float(layer);
                vec2 cell = mod(floor(q), 4096.0);
                vec3 own = fract(vec3(cell.xyx) * vec3(0.1031, 0.1030, 0.0973) + float(layer) * 0.31);
                own += dot(own, own.yzx + 33.33);
                float age = time / 0.6 + fract((own.x + own.y) * own.z);
                vec3 drop = fract(vec3((cell + floor(age) * vec2(17.0, 59.0)).xyx) * vec3(0.1031, 0.1030, 0.0973));
                drop += dot(drop, drop.yzx + 33.33);
                drop = fract((drop.xxy + drop.yzz) * drop.zyx);
                if (drop.z < w.amount.z) {
                    float life = fract(age);
                    vec2 from = (fract(q) - 0.35 - 0.3 * drop.xy) * 0.25;
                    float ring = length(from) - 0.09 * sqrt(life);
                    slope += from / max(length(from), 1e-3) * cos(ring * 330.0) * exp(-ring * ring * 6000.0) * (1.0 - life) * (1.0 - life) * 0.7 * near;
                }
            }
        }
        n = normalize(mix(n, vec3(-slope.x, 1.0, -slope.y), puddle));
        o.roughness = mix(o.roughness, 0.05, puddle);
        o.occlusion = mix(o.occlusion, 1.0, puddle);
    }
}

// A tangent-space normal from a normal map's texel (0 to 1 becomes -1 to 1), its slope scaled by `strength`
vec3 unpack_normal(vec4 texel, float strength) {
    vec3 n = texel.xyz * 2.0 - 1.0;
    n.xy *= strength;
    return normalize(vec3(n.xy, max(n.z, 1e-3)));
}

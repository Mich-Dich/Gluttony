# Audio roadmap

> **For:** the water racer (`game_idea/water_racer`): a boat's engine that follows the throttle, water against the hull, splashes, wind with speed, the muffled world under water. Later the Beacon game: huge halls that ring, machines powering up, the Shell's breathing in a suit.
>
> **Where:** components and events in core (`core/src/audio/`, as `core/src/physics/`), an `audio` plugin that fills the engine's "audio" target with `std::audio`. The standard library's part is planned in `edax/docs/design/drafts/36-audio-roadmap.md` (milestones A0-A9); this page names them where the engine waits for one.
>
> **Why std and not a library:** the C++ engine played sound through an external library in a plugin. Here the plugin stays (audio is a target like physics, so a project could still swap in FMOD or Wwise through C++ interop), but the default one is plain Edax on `std::audio`: no C library to build, ship or wrap.

## Status

| Milestone | State | Needs from std |
| --- | --- | --- |
| S1 First sound: the audio target, sounds as assets | done (see below) | A1, A2, A3 (WAV) |
| S2 Sources in the world | planned | A4 |
| S3 Mixing: buses, settings, the editor | planned | A4, A5 |
| S4 3-D sound | planned | A6 |
| S5 The water racer's sounds | planned | A5, A6 |
| S6 Music | planned | A8 |
| S7 Spaces: reverb zones, occlusion | planned | A5, A6 |
| S8 Ray traced sound (optional) | planned | A5 (per-band reverb, convolution), A6 (paths per voice) |

## S1 First sound: the audio target, sounds as assets

- **Core:** `GLT::audio` (`core/src/audio/`): the `sound` asset kind (`std::asset::@kind`: a cooked `std::audio::sound` plus its import settings), the target "audio" in `GLT::catalog::targets`, and the interface the plugin implements (`GLT::api::audio : GLT::api::module`: start, stop, the frame's extract).
- **Importer:** WAV, FLAC and Ogg Vorbis files in the content folder become `sound` assets; the import settings choose what is kept (QOA for short sounds, Vorbis for long ones, PCM for tiny UI clicks), mono or stereo, the rate, loop points (from the file or set by hand), and normalization.
- **The `audio` plugin:** starts `std::audio::system` and a mixer when a project acquires the target, follows the default device, keeps running (silent) when there is no device, so a machine without sound still runs the game.
- Hot reload: a sound changed on disk replaces the playing one at its next start (`asset_changes`).
- **Done when:** a test plugin plays a sound from the content folder on a key, and the engine runs on a machine with no sound card.
- **State:**
  - Core: `core/src/audio/sound.edh` holds `GLT::audio::sound_asset` (glt.sound, `.gsound`: an encoded file and its `sound_info`), `make_sound` (the import's conversion and storage rules), `decode_sound`, `open_sound`, and the requests `play_sound` and `stop_sounds`. It is registered by `GLT::game::services`, and the "audio" target is in the catalog.
  - The importer is `engine_factory::sound_factory`: WAV, QOA, FLAC, Ogg Vorbis and MP3, with the options above.
  - The plugin is `plugin/audio`. It starts std::audio (PipeWire, else ALSA, else the null system), plays requests from the engine's router and every session's, and handles asset reloads.
  - Following the default device is std::audio's own: the stream reopens a lost device every half second. The engine plays silently without one.
  - Tests: `core` `sounds_test`, `engine_factory_test`, `plugin/audio` `audio_test` (an offline mixer). Not yet tried: the whole engine on a desktop, playing on a key.

## S2 Sources in the world

- Components (core, editable and saved like the others): `GLT::audio::listener` (usually on the camera; the session's player view), `GLT::audio::source` (a `std::asset::ref<sound>`, bus, volume, pitch, loop, play on start, spatial or not, priority).
- One-shot sounds through the router: `play_sound{ sound, at, volume, pitch }` from gameplay code and scripts, so a weapon or a door doesn't need an entity per sound.
- Scripts: `play`, `stop`, `fade`, parameters per source; a source follows its entity's transform (written in the plugin's extract, as the renderer reads transforms).
- Physics: `contact_began` with an impact speed plays the bodies' impact sounds (a `GLT::audio::impact_sounds` component: sounds by speed, a minimum speed, a cooldown).
- Game time: pausing the game pauses world sounds but not the UI bus; slow motion lowers their pitch if the game says so.
- **Done when:** a level with a looping source and physics boxes that clack when they fall works in the editor's play mode and in a built game.

## S3 Mixing: buses, settings, the editor

- **Buses** from the project's settings (`content/config/audio.cfg`): master, music, effects, ambience, voice, UI by default, each with volume and effects; the player's volume sliders are buses.
- **Settings** through `GLT::settings::settings_registry`: the output device, master and bus volumes, mute when the window loses focus.
- **Editor:**
  - the Content browser plays a sound on hover or click, with its waveform in the preview;
  - the inspector shows a source's parameters (from reflection) and a play button;
  - a **Mixer** panel: buses with meters, mute and solo, their effect chains (sliders from the effects' fields);
  - gizmos: a source's minimum and maximum distance as spheres.
- **Done when:** the volume of the effects bus is set in the editor's settings and heard in play mode, and the mixer panel's meters move with the sound.

## S4 3-D sound

- Sources marked spatial are placed by `std::audio`'s emitters: attenuation curve and distances per source, Doppler (off by default, on for vehicles), a cone, spread for large sources (a waterfall, the sea along a coast).
- Positions relative to the listener in `f64`, so nothing jitters far from the origin (the renderer's tile scheme).
- **Under water:** when the listener is under a body of water (`GLT::render::water_volumes`, as the renderer and path tracer read it), world buses get a low-pass and a little reverb, sources above the surface are muffled more.
- **Done when:** a boat passing the camera pans, fades and changes pitch believably, and diving under the water muffles the world.

## S5 The water racer's sounds

- **Engine:** a few recorded loops at different speeds, crossfaded and pitched by the engine's rate (rpm from the boat's script), a load layer when the throttle is open, a distortion effect for the cheap boats.
- **Water:** the hull's slap from the buoyancy plugin's submerged area changing, spray when planing, splashes on landing from a jump (the impact speed), the wake behind.
- **Wind** by speed, **ambience** of the sea and the coast (spread sources along the shore).
- **Done when:** the boat can be heard and understood with the eyes closed: speed, throttle, airborne, landing.

## S6 Music

- Streaming music on the music bus (`std::audio` streaming voices): a playlist per level, crossfades between tracks.
- Adaptive layers: stems that fade in with race position or speed, transitions on the next bar.
- Ducking: music lowers under voice lines and big moments.
- **Done when:** a race's music builds as the player catches up, and changing levels crossfades without a gap.

## S7 Spaces: reverb zones, occlusion

- **The acoustics provider:** whatever tells the audio plugin how the world changes a sound fills one resource each frame, `GLT::audio::acoustics` (per audible source: gain and a low/mid/high filter for what is in the way, a direction to hear it from, reverb sends; for the listener: the reverb's decay per band, pre-delay, size, how much it is a room or outside). The plugin only reads it. S7's provider is the one that always works; S8 adds others behind the same resource, so the game never knows which one ran.
- `GLT::audio::reverb_zone` (a box or sphere with a reverb preset or its own parameters, a blend distance): sounds inside send to its reverb; the listener's zone sets what the world sounds like. Beacon's cathedral halls ring, its corridors don't.
- Occlusion: rays from the listener to audible sources through the physics plugin's queries (a few per frame, spread over frames); a source behind a wall is quieter and duller.
- **Done when:** walking from a corridor into a hall changes the reverb smoothly, and a machine behind a closed door is muffled until it opens.

## S8 Ray traced sound (optional)

Allowed, never required, as the renderer's R10: a project and a player can turn it on; off, or on a machine that can't, S7's zones and physics rays do the job and the game sounds as designed. Nothing of it is made while it is off.

- **Setting** (the audio plugin's, group "Acoustics"): `acoustics = zones | traced_cpu | traced_gpu`, plus a ray budget. Default `zones`. `traced_gpu` falls back to `traced_cpu` without ray tracing hardware, `traced_cpu` to `zones` if the physics plugin can't answer queries. Each fallback is logged once and shown in the settings window.
- **Two tracers, one result:** both fill `GLT::audio::acoustics` (S7), so mixing and the game are the same whichever runs.
  - **CPU** (`traced_cpu`): the physics plugin's ray queries on a worker thread (`std::thread_pool`), a few hundred rays per frame. Works on every machine; coarse but real geometry.
  - **GPU** (`traced_gpu`): the path tracer's scene (its acceleration structures, already built for the renderer's optional ray traced lighting) in a hosted mode of its own (`attach_hosted` + a `record_acoustics(frame, acoustics_request)` beside `record_lighting`, a ray generation shader built with `HOSTED_ACOUSTICS`). Thousands of rays, results read back a frame or two later (sound parameters may lag 30 ms unheard). The renderer that owns the device records it; without a ray traced renderer, GPU tracing isn't offered.
- **What the rays find** (both tracers, the GPU one more of it):
  - **Direct path:** rays from each audible source (the loudest N, the rest keep last frame's) to the listener, through what is in the way with its transmission per band: a wooden door passes more than concrete, low frequencies pass more than high.
  - **Around corners:** when the direct path is blocked, rays bouncing off walls and passing near edges find the paths that do reach the listener; the shortest one gives the direction to hear the source from (the door it comes through, not the wall), its length the extra delay.
  - **The room:** rays from the listener bouncing a few times give how long sound lingers per band (decay), how far the first walls are (pre-delay, early reflections), how open it is (rays that escape to the sky: outside). These set the listener's reverb, smoothed over frames, instead of a zone's preset.
  - **Early reflections** (GPU only, optional): the strongest few reflection paths per important source as delayed, filtered copies (`std::audio` paths per voice, A6).
  - **Impulse responses** (GPU only, optional, for cutscenes or a hero room): an impulse response traced once and played through a convolution reverb (A5) instead of the parametric one.
- **Acoustic materials:** per material asset an `acoustic` block (absorption and scattering per band, transmission per band), presets (concrete, metal, wood, glass, cloth, water, foliage), and a guess from the visual material when a material has none (metallic → metal, rough dielectric → concrete). The path tracer's instance data carries the acoustic index; the CPU tracer reads it from the hit body's entity.
- **Designers stay in charge:** a reverb zone can say "override" (its preset wins over what was traced: a cave that must sound bigger than it is) or "blend"; a source can opt out of occlusion (music, narration); the traced values can be clamped per bus.
- **Water:** the underwater muffle (S4) stays the rule; traced paths stop at the water's surface for the listener above it (the path tracer's refracting instances are skipped by sound rays, as the caustics rays skip the rest).
- **Debug views:** the editor draws the rays, the found paths and the measured room per band; an A/B key flips between `zones` and traced while listening.
- **Done when:** in a test level with a hall, a corridor and a door, the traced reverb's decay is within 20 % of the hall's designed one, a source behind the door is heard from the doorway, `traced_gpu` costs under 1 ms of GPU per frame on the user's machine, `traced_cpu` under 1 ms of one worker, and turning it off changes nothing else.

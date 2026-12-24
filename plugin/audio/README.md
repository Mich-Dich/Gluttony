# Audio plugin

Plays the engine's sounds through Edax's `std::audio`: a mixer on PipeWire, else ALSA (`EDAX_AUDIO=pipewire|alsa|null`
chooses). It fills the engine's "audio" target. Without a sound card it plays on the null system: every sound plays
and ends as it would, silently, so a machine without sound still runs the game.

## Sounds as assets

Sound files in the content folder (WAV, QOA, FLAC, Ogg Vorbis, MP3) are imported as `.gsound` assets by the
engine_factory plugin (`GLT::audio::sound_asset`, `core/src/audio/sound.edh`). The import options choose:

- **Kept as:**
  - *Automatic* means PCM under half a second, the file's own bytes for long compressed files, and QOA otherwise.
  - The other choices are PCM, QOA, or the file's own Ogg Vorbis, FLAC or MP3 bytes. The file's own bytes can't be kept when the samples change, so those sounds become QOA.
- **Streamed:** *Automatic* streams sounds of 10 seconds and more from their bytes; the others are decoded once, the first time they play.
- **Channels** (as the file, mono, stereo), **rate** (0: as the file) and **normalize** (the loudest sample at -1 dBFS).
- **Loop:** the file's own loop points (WAV `smpl`, Vorbis and FLAC comments), none, the whole sound, or from a start to an end in seconds.

## Playing them

Post a request on the engine's router or a session's:

```edax
ctx.events.poster().post(GLT::audio::play_sound{ .sound = std::string::from("sound/door.gsound"), .volume = 0.8 });
ctx.events.poster().post(GLT::audio::stop_sounds{ .sound = std::string::from("music/theme.gsound"), .seconds = 1.0 });
```

- `play_sound` takes a volume, a pan (-1 to 1), a pitch, and `loop`.
- `stop_sounds` stops every voice of a sound, or every voice when `sound` is empty, fading over `seconds`.
- A sound changed on disk is reloaded by the asset registry. Voices that are playing go on with the old samples; the next start plays the new ones.
- Streamed sounds play at their own pitch: a stream can't change it. A streamed sound loops between its file's own loop points, or over the whole sound. Loop points set in the import options reach a streamed sound only when it is kept as PCM; a streamed QOA sound loops whole, and one kept as the file's own bytes keeps the file's loop.

## The wind

In a world with a wind (`GLT::wind`) the wind at the camera is heard while the session runs: std's wind synth, its
strength following the wind there, gusts included (silent under 1 m/s, as loud as it gets at 30 m/s). The wind's `sound`
(0 to 1) says how loud; under water there is none. Walls don't shelter from it yet.

`GLT_AUDIO_VERBOSE=1` prints what plays and how many voices play every second.

## Tests

`edaxc test` here plays assets through the plugin's player into an offline mixer, with no sound card involved:
playing, volume, stopping, streaming, reloading, the wind. `core`'s `sounds_test` checks the assets and `engine_factory_test`
checks the import.

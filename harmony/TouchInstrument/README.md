# Touch Instrument for HarmonyOS

This is a native HarmonyOS port scaffold for the existing Touch Instrument app.

The port keeps the same product shape as the Android/iPadOS versions:

- 3 x 7 touch pads mapped to major-scale notes.
- 12 major keys.
- 8 GM instrument presets.
- Hold/Sustain behavior.
- TinySoundFont-based synthesis in native C++.
- ArkTS/ArkUI shell with a native OHAudio renderer.

## Local Setup

1. Open this directory in DevEco Studio:

   ```text
   harmony/TouchInstrument
   ```

2. Install a HarmonyOS SDK/NDK that matches the target device. The project is set to
   `compileSdkVersion: 23` for the HarmonyOS 6.1 generation. If your DevEco installation
   exposes a different installed SDK number, update `build-profile.json5`.

3. Make sure the SoundFont exists:

   ```text
   entry/src/main/resources/rawfile/piano.sf2
   ```

   The root setup copies the Android asset there for local testing. The `.sf2` file is
   intentionally ignored by git because it is a large binary sample file.

4. Build and run the `entry` module on the HarmonyOS device.

## Porting Notes

- ArkTS owns interaction state and pad hit-testing.
- Native C++ owns the real-time audio stream and SoundFont synthesis.
- `entry/src/main/cpp/audio_engine.cpp` is adapted from the Android Oboe engine.
- `entry/src/main/cpp/napi_bridge.cpp` replaces the Android JNI bridge.

If the app launches but stays silent, check the DevEco log for the native library load,
rawfile read, and OHAudio renderer creation messages first.

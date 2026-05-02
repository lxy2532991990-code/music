# Android Baseline Before iPadOS Migration

Recorded on 2026-05-02 from `c:\Users\LXY\Documents\code\music`.

## Verification

```text
testDebugUnitTest assembleDebug: BUILD SUCCESSFUL
```

The generated Android debug APK remains at:

```text
app/build/outputs/apk/debug/app-debug.apk
```

## Behavior Source

- Single landscape full-screen instrument surface.
- 3 rows by 7 columns of circular pads.
- Rows: HIGH starts at MIDI 72, MID at 60, LOW at 48.
- 12 major keys: C, C#, D, D#, E, F, F#, G, G#, A, A#, B.
- Instruments: Piano, E.Piano, Organ, Guitar, Bass, Strings, Sax, Flute.
- Hold/Sustain is handled in the control layer, not by MIDI CC64.
- Velocity falls back to 0.6 when pressure is unavailable, then clamps to 0.35...1.0.

## Visual Reference

Current Android screenshot:

```text
debug-screenshot.png
```

## SoundFont

The iPadOS project references the same SoundFont:

```text
app/src/main/assets/piano.sf2
```

The bundled iPadOS license resource is copied to:

```text
ios/TouchInstrument/TouchInstrument/GeneralUser-GS-LICENSE.txt
```

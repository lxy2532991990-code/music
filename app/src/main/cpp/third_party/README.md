# third_party

This directory holds vendored single-header libraries that ship with the build. These are not
checked into git source control — drop them in here manually before building.

## TinySoundFont (required)

Download `tsf.h` from https://github.com/schellingb/TinySoundFont and save it as:

```
app/src/main/cpp/third_party/tsf.h
```

That single header is the only thing the audio engine needs. It is licensed under the MIT
license and is ~1500 lines of C/C++ that handle SoundFont (.sf2) parsing, polyphony, ADSR,
sample interpolation, and channel state.

The build will fail with a clear error if `tsf.h` is missing.

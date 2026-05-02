# assets

The app loads its SoundFont from this path at startup:

```text
app/src/main/assets/piano.sf2
```

`piano.sf2` is intentionally not checked into Git because it is a large binary sample asset.

## Download a SoundFont

Recommended:

- GeneralUser GS official page: https://www.schristiancollins.com/generaluser.php

After downloading and extracting the archive, find the `.sf2` file, rename it to `piano.sf2`, and put it in this directory.

Any standard `.sf2` SoundFont can work. The app loads GM bank 0 / program 0 by default and uses the configured GM program numbers for the other instrument buttons.

## Other Options

| File | Approx. size | Notes |
|---|---:|---|
| GeneralUser GS | ~30 MB | Small full GM/GS sound bank, good default for this project. |
| FluidR3 Mono GM | ~140 MB | Larger GM bank with different character. |
| Piano-only SF2s | varies | Useful if you only care about piano, but non-piano presets may not work. |

If the file is missing, Android will keep showing the loading state and log a `MainActivity` asset loading error. The iPadOS version will also report that `piano.sf2` was not found in the app bundle.

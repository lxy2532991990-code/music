# Touch Instrument for iPadOS

Native iPadOS migration of the Android Touch Instrument prototype.

## What Is Implemented

- iPad-only SwiftUI app shell with a UIKit drawing/touch surface for reliable multi-touch.
- `AVAudioEngine` + `AVAudioUnitSampler` audio path that loads the existing `piano.sf2`.
- 12-key major scale selector, 8 GM instrument presets, 3x7 pad grid, Hold/Sustain behavior, pressure-to-velocity fallback, lifecycle/interruption clean-up.
- XCTest coverage for the Swift `NoteMapper`, mirroring the Android unit tests.
- App icon placeholders, launch screen, landscape-only full-screen iPad configuration, and bundled GeneralUser GS license text.

## Open in Xcode

Open:

```text
ios/TouchInstrument/TouchInstrument.xcodeproj
```

The project references the shared SoundFont at:

```text
../../app/src/main/assets/piano.sf2
```

That file is not stored in Git. Download a SoundFont first, then place it at that path before building.

Recommended download:

- GeneralUser GS official page: https://www.schristiancollins.com/generaluser.php

After downloading and extracting the archive, rename the `.sf2` file to `piano.sf2`. Do not move the file after that unless you also update the Xcode file reference.

## Local Mac Verification

From macOS with Xcode installed:

```bash
cd ios/TouchInstrument
xcodebuild -project TouchInstrument.xcodeproj -scheme TouchInstrument -destination 'platform=iOS Simulator,name=iPad Pro (13-inch) (M4)' test
```

For real iPad testing, open the project in Xcode, set a development team on the app and test targets, select a connected iPad, then run. The first run should log the actual `AVAudioSession` sample rate and I/O buffer duration.

## TestFlight Notes

- Set `DEVELOPMENT_TEAM` in Xcode before archiving.
- Replace the generated placeholder App Icon before public TestFlight or App Store review if you want a polished listing.
- Archive with Xcode Organizer and upload to App Store Connect.
- The first external TestFlight build may require beta app review.

## Audio Fallback Criteria

Stay on `AVAudioUnitSampler` if:

- `piano.sf2` loads reliably.
- Program changes load the expected GM presets.
- Touch-to-sound latency is acceptable on speaker and wired output.

Move to a TSF/Core Audio fallback only if the sampler path fails those checks.

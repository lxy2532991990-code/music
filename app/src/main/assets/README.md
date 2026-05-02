# assets

The app loads its piano voice from `piano.sf2` in this directory at startup. The file is not
checked into source control — drop your own SoundFont here before building.

## Where to get a SoundFont

Any standard SF2 file works. The app picks the first preset at GM bank 0, program 0 (Acoustic
Grand Piano) and falls back to the very first preset if that lookup fails.

A few common free options:

| File | Approx. size | Notes |
|---|---|---|
| **GeneralUser GS** | ~30 MB | Decent piano, full GM set. http://schristiancollins.com/generaluser.php |
| **FluidR3 Mono GM** | ~140 MB | Better piano, larger download. |
| **Piano-only SF2s** | 3–10 MB | Search "free piano sf2" — many community-made packs are in this size range and sound noticeably better than the GM piano in GeneralUser. |

Save the file as `piano.sf2` (exactly that name and extension). The build does not copy or
rename — whatever you place here is what gets shipped.

The app gracefully shows "Loading piano" forever if the file is missing or unreadable; check
logcat for `MainActivity` errors.

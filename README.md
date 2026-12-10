# jumpy-videos-on-mac

Find and fix MP4/MOV files that play jumpy (frames go back and forth) in Safari and QuickTime, but play fine in VLC/mpv/Chrome.

## Cause

The video is H.264 with B-frames, so frames are stored out of display order. The `ctts` box tells the player the display order. In broken files it is missing: every frame has PTS == DTS. AVFoundation trusts the container and shows frames in decode order. Other players reorder from the H.264 stream and hide the problem.

## Fix

Two scripts:

| Script | Method | Speed | Quality |
|---|---|---|---|
| `jumpy.sh` | Lossless remux with MP4Box, which rebuilds `ctts` from the stream | Fast (disk speed) | Unchanged |
| `jumpy-reencode.sh` | Re-encode with ffmpeg/x264, which keeps the real timestamps | Slow (about 1 h per 2 h video on M2) | Small loss (CRF 19) |

Use `jumpy.sh` first. Use `jumpy-reencode.sh` only for the files it reports as `FAIL`.

## Usage

```sh
brew install ffmpeg gpac
./jumpy.sh scan ~/Movies                # list broken files
./jumpy.sh fix ~/Movies                 # write NAME.fixed.mp4 next to each broken file
./jumpy.sh fix --in-place ~/Movies      # replace the originals
```

`jumpy.sh fix` writes a file only when it has the same video and audio frame counts, the same video duration (±0.2 s) and correct PTS. Otherwise it prints `FAIL` with the numbers, for example `FAIL v:0 frames 212548 -> 212516; try jumpy-reencode.sh`, and keeps the original. Without `--in-place`, a file whose `.fixed` copy already exists is skipped.

A `FAIL` usually means gaps in the timestamps or damaged frames. MP4Box writes a constant frame rate, so after a gap the audio would go out of sync. Re-encode those files:

```sh
./jumpy-reencode.sh "~/Movies/clip.mp4"              # write clip.fixed.mp4
./jumpy-reencode.sh --in-place "~/Movies/clip.mp4"   # replace the original
```

`jumpy-reencode.sh` writes a file only when the audio frame count is the same and PTS is correct. It does not compare video frame counts or duration: frames cut by an edit list or damaged frames can make them differ, and that is expected.

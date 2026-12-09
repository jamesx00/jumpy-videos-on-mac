# jumpy-videos-on-mac

Find and fix MP4/MOV files that play jumpy (frames go back and forth) in Safari and QuickTime, but play fine in VLC/mpv/Chrome.

## Cause

The video is H.264 with B-frames, so frames are stored out of display order. The `ctts` box tells the player the display order. In broken files it is missing: every frame has PTS == DTS. AVFoundation trusts the container and shows frames in decode order. Other players reorder from the H.264 stream and hide the problem.

## Fix

Lossless remux with MP4Box, which rebuilds `ctts` from the stream. No re-encode.

## Usage

```sh
brew install ffmpeg gpac
./jumpy.sh scan ~/Movies        # list broken files
./jumpy.sh fix  ~/Movies        # fix them in place
```

`fix` replaces a file only when the new file has the same video and audio frame counts, the same duration (±0.2 s) and correct PTS. Otherwise it prints `FAIL` or `SKIP` and keeps the original.

A file that fails the duration check usually has gaps in its timestamps. MP4Box writes constant frame rate, so the audio would go out of sync. Re-encode it instead:

```sh
ffmpeg -i in.mp4 -map 0:v:0 -map 0:a:0 -c:v libx264 -crf 19 -fps_mode passthrough -c:a copy -movflags +faststart out.mp4
```

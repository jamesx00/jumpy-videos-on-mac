#!/bin/bash
# Re-encode files that jumpy.sh cannot fix losslessly (timestamp gaps, damaged frames).
# Slow (CPU encode), small quality loss. ffmpeg keeps the real timestamps, so gaps and sync stay correct.
#
# Usage: ./jumpy-reencode.sh [--in-place] FILE...
#   writes NAME.fixed.EXT next to each file, or with --in-place replaces the original.
# Output is verified (audio frame count, PTS) before it is written.
# Needs: brew install ffmpeg
set -u

die() { echo "$*" >&2; exit 1; }
inplace=0
[ "${1:-}" = --in-place ] && { inplace=1; shift; }
[ $# -ge 1 ] || die "usage: $0 [--in-place] FILE..."
command -v ffmpeg >/dev/null || die "ffmpeg missing: brew install ffmpeg"

probe() { ffprobe -v error -of default=nw=1:nk=1 "$@"; }

has_offset() {
  ffprobe -v error -select_streams v:0 -read_intervals '%+#60' \
    -show_entries packet=pts,dts -of csv=p=0 -- "$1" | awk -F, '$1!=$2{f=1} END{exit !f}'
}

reencode() {
  local f=$1 out a b  # tmp global: EXIT trap reads it
  [ -f "$f" ] || { echo "SKIP not a file"; return; }
  out=$f; [ $inplace = 1 ] || out="${f%.*}.fixed.${f##*.}"
  [ $inplace = 1 ] || [ ! -e "$out" ] || { echo "SKIP $(basename "$out") exists"; return; }
  tmp="$(dirname "$f")/.jumpy-reencode.mp4"
  trap 'rm -f "$tmp"' EXIT  # runs in a subshell
  ffmpeg -nostdin -hide_banner -loglevel error -stats -y -i "$f" -map 0:v:0 -map '0:a?' \
    -c:v libx264 -preset medium -crf 19 -fps_mode passthrough -c:a copy \
    -movflags +faststart "$tmp" </dev/null >&2 || { echo "FAIL ffmpeg"; return; }
  a=$(probe -select_streams a:0 -show_entries stream=nb_frames -- "$f")
  b=$(probe -select_streams a:0 -show_entries stream=nb_frames -- "$tmp")
  [ "$a" = "$b" ] || { echo "FAIL audio frames $a -> $b"; return; }
  has_offset "$tmp" || { echo "FAIL still broken"; return; }
  mv -f "$tmp" "$out" && echo "FIXED -> $(basename "$out")"
}

for f in "$@"; do
  echo "re-encoding: $f" >&2
  printf '%s\t%s\n' "$(reencode "$f")" "$f"
done

#!/bin/bash
# Find and fix MP4/MOV files that play jumpy in Safari/QuickTime.
# Cause: H.264 with B-frames but PTS == DTS (missing ctts box), so frames show in decode order.
# Fix: lossless remux with MP4Box, which rebuilds ctts from the stream. Replaces files in place.
#
# Usage: ./jumpy.sh scan DIR...   list broken files
#        ./jumpy.sh fix  DIR...   fix broken files in place (verified before replace)
# Needs: brew install ffmpeg gpac
set -u

die() { echo "$*" >&2; exit 1; }
[ $# -ge 2 ] || die "usage: $0 scan|fix DIR..."
mode=$1; shift
case $mode in scan|fix) ;; *) die "usage: $0 scan|fix DIR..." ;; esac
command -v ffprobe >/dev/null || die "ffprobe missing: brew install ffmpeg"
[ "$mode" = scan ] || command -v MP4Box >/dev/null || die "MP4Box missing: brew install gpac"

probe() { ffprobe -v error -of default=nw=1:nk=1 "$@"; }

# Returns 0 if video has B-frames but no PTS/DTS offset in the first 60 packets.
is_broken() {
  local b
  b=$(probe -select_streams v:0 -show_entries stream=has_b_frames -- "$1" | head -1)
  [ "${b:-0}" -gt 0 ] || return 1
  ! has_offset "$1"
}

has_offset() {
  ffprobe -v error -select_streams v:0 -read_intervals '%+#60' \
    -show_entries packet=pts,dts -of csv=p=0 -- "$1" | awk -F, '$1!=$2{f=1} END{exit !f}'
}

count() { probe -select_streams "$1" -show_entries stream=index -- "$2" | wc -l | tr -d ' '; }
frames() { probe -select_streams "$1" -show_entries stream=nb_frames -- "$2" | head -1; }
duration() { probe -show_entries format=duration -- "$1"; }

fix() {
  local f=$1 dir fps na  # h264, tmp global: EXIT trap reads them
  dir=$(dirname "$f")
  h264="$dir/.jumpy.h264"; tmp="$dir/.jumpy.mp4"
  trap 'rm -f "$h264" "$tmp"' EXIT  # runs in a subshell
  [ "$(count v "$f")" = 1 ] || { echo "SKIP not one video stream"; return; }
  na=$(count a "$f")
  [ "$na" -le 1 ] || { echo "SKIP more than one audio stream"; return; }
  fps=$(probe -select_streams v:0 -show_entries stream=r_frame_rate -- "$f" | head -1)
  ffmpeg -nostdin -hide_banner -loglevel error -y -i "$f" -map 0:v:0 -c copy \
    -bsf:v h264_mp4toannexb "$h264" || { echo "FAIL extract"; return; }
  local args=(-add "$h264:fps=$fps")
  [ "$na" = 1 ] && args+=(-add "$f#audio")
  MP4Box -quiet "${args[@]}" -new "$tmp" >/dev/null 2>&1 || { echo "FAIL MP4Box"; return; }
  [ "$(frames v:0 "$f")" = "$(frames v:0 "$tmp")" ] || { echo "FAIL video frame count differs"; return; }
  [ "$(frames a:0 "$f")" = "$(frames a:0 "$tmp")" ] || { echo "FAIL audio frame count differs"; return; }
  awk -v a="$(duration "$f")" -v b="$(duration "$tmp")" 'BEGIN{d=a-b; exit !(d<0.2 && d>-0.2)}' \
    || { echo "FAIL duration differs (timestamp gaps?)"; return; }
  has_offset "$tmp" || { echo "FAIL still broken"; return; }
  mv -f "$tmp" "$f" && echo "FIXED"
}

find "$@" -type f \( -iname '*.mp4' -o -iname '*.m4v' -o -iname '*.mov' \) ! -name '.*' -print0 |
while IFS= read -r -d '' f; do
  is_broken "$f" || continue
  if [ "$mode" = scan ]; then echo "$f"; else printf '%s\t%s\n' "$(fix "$f")" "$f"; fi
done

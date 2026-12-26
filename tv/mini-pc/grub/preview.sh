#!/usr/bin/env bash
# Render a 1280x720 visual preview using the same PNGs and theme coordinates.
set -euo pipefail
d=$(cd "$(dirname "$0")" && pwd)
out=$(realpath "$1")
mode=${2:-single}
icons=(arc-tv arc-more); y=271
panel=help-panel.png
if [[ $mode == dual ]]; then
    icons=(arc-tv arc-fullscreen arc-more); y=184
    panel=help-panel-dual.png
fi
args=("$d/night.png" "$d/focus_c.png" -geometry "+479+$y" -composite)
for i in "${!icons[@]}"; do
    args+=("$d/icons/${icons[$i]}.png" -geometry "+479+$((y+94*i))" -composite)
done
magick "${args[@]}" \
  -fill '#101C30' -stroke '#789CB5' -strokewidth 1 -draw 'rectangle 470,472 809,495' \
  -fill '#31546A' -stroke none -draw 'rectangle 471,473 718,494' \
  -font DejaVu-Sans-Mono -pointsize 16 -fill '#F0FBFF' -gravity north -annotate +0+475 'Starting Android TV in 11 s' \
  -gravity northwest "$d/$panel" -geometry +240+510 -composite \
  -strip "$out"

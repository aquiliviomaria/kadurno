#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
# Requires ImageMagick; the SVG remains the editable source of the notebook icon.
if command -v magick >/dev/null 2>&1; then renderer=magick; else renderer=convert; fi
"$renderer" -background none assets/branding/kadurno.svg -resize 512x512 assets/branding/kadurno.png
for entry in mdpi:48 hdpi:72 xhdpi:96 xxhdpi:144 xxxhdpi:192; do
  density="${entry%:*}"
  size="${entry#*:}"
  "$renderer" -background none assets/branding/kadurno.svg -resize "${size}x${size}" \
    "android/app/src/main/res/mipmap-${density}/ic_launcher.png"
done

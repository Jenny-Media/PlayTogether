#!/bin/bash
# Produce the still artwork locally. This script never contacts App Store Connect.
set -euo pipefail
cd "$(dirname "$0")"

shasum -a 256 -c SHA256SUMS.txt
mkdir -p Release

export_image() {
  local source=$1 dimensions=$2 file="Release/$3" actual
  magick "$source" -filter Lanczos -resize "$dimensions!" -depth 8 -strip \
    -profile '/System/Library/ColorSync/Profiles/sRGB Profile.icc' \
    -interlace none -define png:compression-level=9 "PNG24:$file"
  actual=$(magick identify -format '%m %wx%h %z %[colorspace] %[opaque]' "$file")
  if [[ $actual != "PNG $dimensions 8 sRGB True" ]]; then
    echo "Unexpected image format in $file ($actual)" >&2
    exit 1
  fi
  shasum -a 256 "$file"
}

export_image originals/header-c-v2.png 3840x1646 BoardGames-Header-C-v2.png
export_image originals/header-c-v1.png 3840x1646 BoardGames-Header-C.png
export_image originals/search-a.png 3840x2560 BoardGames-Search-A.png

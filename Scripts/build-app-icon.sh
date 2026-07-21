#!/bin/zsh

set -euo pipefail

script_dir="${0:A:h}"
project_root="${script_dir:h}"
cd "$project_root"

src="${project_root}/Support/AppBundle/AppIcon-1024.png"
out_dir="${project_root}/Support/AppBundle"
iconset="${out_dir}/AppIcon.iconset"
icns="${out_dir}/AppIcon.icns"

if [[ ! -f "$src" ]]; then
    print -u2 "FAIL: missing master icon $src"
    exit 1
fi

rm -rf "$iconset"
mkdir "$iconset"

sips -z 16 16     "$src" --out "$iconset/icon_16x16.png" >/dev/null
sips -z 32 32     "$src" --out "$iconset/icon_16x16@2x.png" >/dev/null
sips -z 32 32     "$src" --out "$iconset/icon_32x32.png" >/dev/null
sips -z 64 64     "$src" --out "$iconset/icon_32x32@2x.png" >/dev/null
sips -z 128 128   "$src" --out "$iconset/icon_128x128.png" >/dev/null
sips -z 256 256   "$src" --out "$iconset/icon_128x128@2x.png" >/dev/null
sips -z 256 256   "$src" --out "$iconset/icon_256x256.png" >/dev/null
sips -z 512 512   "$src" --out "$iconset/icon_256x256@2x.png" >/dev/null
sips -z 512 512   "$src" --out "$iconset/icon_512x512.png" >/dev/null
sips -z 1024 1024 "$src" --out "$iconset/icon_512x512@2x.png" >/dev/null

iconutil -c icns "$iconset" -o "$icns"
rm -rf "$iconset"

print "PASS: rebuilt $icns"

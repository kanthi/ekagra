#!/bin/bash
# Export the approved Relay artwork with Apple's macOS icon mask and appearances.
set -euo pipefail
cd "$(dirname "$0")/../.."
resources="$PWD/apple/Resources"
dock="$PWD/apple/Sources/Ekagra/DockIcons"
options="$PWD/design/icon-options"
tool="$(xcode-select -p)/../Applications/Icon Composer.app/Contents/Executables/ictool"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
mkdir -p "$dock" "$tmp/Relay.iconset" "$PWD/apple/build/relay"

# The approved studies are sprite sheets. Each frame is centered on the housing,
# excluding the white gutters. Icon Composer supplies the platform mask.
frame() {
    local src=$1 x=$2 y=$3 side=$4 dest=$5
    sips --cropToHeightWidth "$side" "$side" --cropOffset "$((y-side/2))" "$((x-side/2))" \
        "$src" --out "$tmp/frame.png" >/dev/null
    sips -z 1024 1024 "$tmp/frame.png" --out "$dest" >/dev/null
}

render() {
    "$tool" "$1" --export-image --platform macOS --rendition "$2" --scale 1 \
        --width "$3" --height "$3" --output-file "$4" >/dev/null
}

icon="$resources/Relay.icon"
frame "$options/studies/concepts.png" 270 762 478 "$icon/Assets/relay.png"
render "$icon" Default 1024 "$resources/Relay-1024.png"
for mode in Default Dark ClearLight ClearDark TintedLight TintedDark; do
    render "$icon" "$mode" 256 "$PWD/apple/build/relay/$mode.png"
done

for size in 16 32 128 256 512; do
    file="$tmp/Relay.iconset/icon_${size}x${size}"
    sips -Z "$size" "$resources/Relay-1024.png" --out "$file.png" >/dev/null
    sips -Z "$((size * 2))" "$resources/Relay-1024.png" --out "$file@2x.png" >/dev/null
done
iconutil -c icns "$tmp/Relay.iconset" -o "$resources/Relay.icns"

# Static overrides for the running app only. Keep the original art in the same
# preview format, but let AppKit display the system icon when it is selected.
render "$icon" Default 256 "$dock/relay.png"
render "$resources/AppIcon.icon" Default 256 "$dock/dial.png"
cp -R "$icon" "$tmp/Finish.icon"
while read -r name x y; do
    frame "$options/relay-original/materials.png" "$x" "$y" 404 "$tmp/Finish.icon/Assets/relay.png"
    render "$tmp/Finish.icon" Default 256 "$dock/$name.png"
done <<'FRAMES'
crystal 668 220
studio 1109 220
porcelain 1549 220
carbon 230 662
signal 668 662
ghost 1109 662
walnut 1549 662
FRAMES

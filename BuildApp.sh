#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
destination="${1:-$PWD/dist}"
if [[ $# -gt 0 ]]; then shift; fi
mkdir -p "$destination"
destination="$(cd "$destination" && pwd)"
app="$destination/Wes.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
if [[ "${UNIVERSAL:-0}" == 1 ]]; then
    for architecture in arm64 x86_64; do
        options=(--build-system native -c release --arch "$architecture" --scratch-path "$PWD/.build-$architecture")
        swift build "${options[@]}" "$@"
    done
    arm_dir="$(swift build --build-system native -c release --arch arm64 --scratch-path "$PWD/.build-arm64" --show-bin-path "$@")"
    intel_dir="$(swift build --build-system native -c release --arch x86_64 --scratch-path "$PWD/.build-x86_64" --show-bin-path "$@")"
    /usr/bin/lipo -create "$arm_dir/Wes" "$intel_dir/Wes" -output "$app/Contents/MacOS/Wes"
else
    swift build --build-system native -c release "$@"
    binary_dir="$(swift build --build-system native -c release --show-bin-path "$@")"
    cp "$binary_dir/Wes" "$app/Contents/MacOS/Wes"
fi
cp Resources/Info.plist "$app/Contents/Info.plist"
cp LICENSE "$app/Contents/Resources/LICENSE"
cp Resources/AppIcon.icns "$app/Contents/Resources/AppIcon.icns"
cp Resources/WesLogo.png Resources/GeneralUser-GS.sf2 Resources/GeneralUser-LICENSE.txt Resources/TinySoundFont-LICENSE.txt "$app/Contents/Resources/"
/usr/bin/codesign --force --sign - --entitlements Resources/Audio.entitlements "$app"
/usr/bin/codesign --verify --strict "$app"
echo "Built $app"

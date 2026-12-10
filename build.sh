#!/bin/bash
# Builds build/YTGrab.app.
#   --install  also copies it to /Applications and launches it
#   --release  builds a universal app (Apple Silicon + Intel) and packs it into
#              build/YTGrab.zip and build/YTGrab.dmg
set -euo pipefail
cd "$(dirname "$0")"

mode="${1:-}"
app=build/YTGrab.app
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"

if [[ "$mode" == "--release" ]]; then
    slices=()
    for triple in arm64-apple-macosx13.0 x86_64-apple-macosx13.0; do
        swift build -c release --product YTGrab --triple "$triple"
        slices+=("$(swift build -c release --triple "$triple" --show-bin-path)/YTGrab")
    done
    lipo -create -output "$app/Contents/MacOS/YTGrab" "${slices[@]}"
else
    swift build -c release --product YTGrab
    cp "$(swift build -c release --show-bin-path)/YTGrab" "$app/Contents/MacOS/"
fi
cp Resources/Info.plist "$app/Contents/"
cp -R Resources/AppIcon.icns Resources/en.lproj Resources/ru.lproj "$app/Contents/Resources/"
install -m 755 Resources/ytgrab "$app/Contents/Resources/ytgrab"

# An ad-hoc signature's requirement is its cdhash, so every update would lose the USB drive
# permission. Pinning the requirement to the bundle id keeps it across builds.
codesign --force --sign - -r '=designated => identifier "io.github.orhan17.YTGrab"' "$app"
echo "built: $app"

if [[ "$mode" == "--release" ]]; then
    rm -f build/YTGrab.zip build/YTGrab.dmg
    ditto -c -k --keepParent "$app" build/YTGrab.zip
    echo "packed: build/YTGrab.zip"

    stage=build/dmg
    rm -rf "$stage"
    mkdir -p "$stage"
    cp -R "$app" "$stage/"
    ln -s /Applications "$stage/Applications"
    hdiutil create -quiet -volname YTGrab -srcfolder "$stage" -fs HFS+ -format UDZO -ov build/YTGrab.dmg
    rm -rf "$stage"
    echo "packed: build/YTGrab.dmg"
fi

if [[ "$mode" == "--install" ]]; then
    osascript -e 'quit app "YTGrab"' 2>/dev/null || true
    # `quit` returns immediately; opening the new copy before the old one exits fails with -600.
    for _ in {1..50}; do
        pgrep -xq YTGrab || break
        sleep 0.1
    done
    pkill -x YTGrab 2>/dev/null || true
    rm -rf /Applications/YTGrab.app
    cp -R "$app" /Applications/
    open /Applications/YTGrab.app
    echo "installed and launched: /Applications/YTGrab.app"
fi

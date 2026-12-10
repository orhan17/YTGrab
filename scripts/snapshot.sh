#!/bin/bash
# Renders docs/panel.png: opens the panel with sample downloads in a window for a moment
# and captures that window. Needs Screen Recording permission for the terminal.
set -euo pipefail
cd "$(dirname "$0")/.."

bin=build/YTGrab.app/Contents/MacOS/YTGrab
[[ -x "$bin" ]] || ./build.sh
out="$(mktemp)"
"$bin" --demo-window -AppleLanguages '(en)' > "$out" &
pid=$!
trap 'kill "$pid" 2>/dev/null; rm -f "$out"' EXIT

for _ in {1..50}; do
    grep -q '^window ' "$out" && break
    sleep 0.1
done
sleep 1
screencapture -x -l "$(awk '/^window /{print $2}' "$out")" docs/panel.png
echo "wrote docs/panel.png"

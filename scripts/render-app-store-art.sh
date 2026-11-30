#!/usr/bin/env bash
# Renders the drawn iPhone App Store screenshots (Design/AppStoreScreenshots/iphone.html, screens #1–#6)
# with headless Chrome at 402 × 874 CSS px × 3 = 1206 × 2622, the required 6.3" iPhone size.
# Output: build/app-store-screenshots/drawn/iphone-6.3/01.png … 06.png. See docs/release/app-store.md §6.
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
page="$root/Design/AppStoreScreenshots/iphone.html"
out="$root/build/app-store-screenshots/drawn/iphone-6.3"
chrome="${CHROME:-/Applications/Google Chrome.app/Contents/MacOS/Google Chrome}"

if [[ ! -x "$chrome" ]]; then
    echo "error: Chrome not found at $chrome (set CHROME to its binary)" >&2
    exit 1
fi

mkdir -p "$out"
for screen in 1 2 3 4 5 6; do
    file="$out/0$screen.png"
    "$chrome" --headless=new --disable-gpu --hide-scrollbars --force-device-scale-factor=3 \
        --window-size=402,874 --virtual-time-budget=2000 \
        --screenshot="$file" "file://$page#$screen" >/dev/null 2>&1
    size="$(sips -g pixelWidth -g pixelHeight "$file" | awk '/pixel/ {print $2}' | paste -sd x -)"
    if [[ "$size" != "1206x2622" ]]; then
        echo "error: $file is $size, expected 1206x2622" >&2
        exit 1
    fi
    echo "$file ($size)"
done

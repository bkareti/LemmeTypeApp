#!/usr/bin/env bash
# Renders the App Store art in Design/AppStoreScreenshots with headless Chrome and checks each size:
#   iphone.html #1–#6 → drawn/iphone-6.3/01–06.png   1206 × 2622 (6.3" iPhone, required)
#   ipad.html   #1–#5 → drawn/ipad-13/01–05.png      2064 × 2752 (13" iPad; frames the real iPad screens,
#                                                     so run scripts/make-app-store-screenshots.sh first)
#   art.html    #header → drawn/header.png           3840 × 1646 (product page header)
#               #search → drawn/search.png           3840 × 2560 (search results)
# Output goes to build/app-store-screenshots/drawn/. See docs/release/app-store.md §6.
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
design="$root/Design/AppStoreScreenshots"
out="$root/build/app-store-screenshots/drawn"
chrome="${CHROME:-/Applications/Google Chrome.app/Contents/MacOS/Google Chrome}"

if [[ ! -x "$chrome" ]]; then
    echo "error: Chrome not found at $chrome (set CHROME to its binary)" >&2
    exit 1
fi

# render <page#hash> <css width> <css height> <scale> <file> <expected WxH>
render() {
    local page="$1" width="$2" height="$3" scale="$4" file="$5" expected="$6" size
    mkdir -p "$(dirname "$file")"
    "$chrome" --headless=new --disable-gpu --hide-scrollbars --allow-file-access-from-files \
        --force-device-scale-factor="$scale" --window-size="$width,$height" --virtual-time-budget=2000 \
        --screenshot="$file" "file://$design/$page" >/dev/null 2>&1
    size="$(sips -g pixelWidth -g pixelHeight "$file" | awk '/pixel/ {print $2}' | paste -sd x -)"
    if [[ "$size" != "$expected" ]]; then
        echo "error: $file is $size, expected $expected" >&2
        exit 1
    fi
    echo "$file ($size)"
}

for screen in 1 2 3 4 5 6; do
    render "iphone.html#$screen" 402 874 3 "$out/iphone-6.3/0$screen.png" 1206x2622
done
for screen in 1 2 3 4 5; do
    render "ipad.html#$screen" 1032 1376 2 "$out/ipad-13/0$screen.png" 2064x2752
done
render "art.html#header" 1920 823 2 "$out/header.png" 3840x1646
render "art.html#search" 1920 1280 2 "$out/search.png" 3840x2560

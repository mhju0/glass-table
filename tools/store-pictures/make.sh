#!/usr/bin/env bash
# Makes the App Store pictures: captures every screen of captions.json in both languages on a
# medium and a large iPhone, then composes them into docs/store-assets/{medium,large}/.
# Run through a machine-wide Xcode queue if there is one. Needs Python 3 with Pillow.
set -euo pipefail
cd "$(dirname "$0")/../.."
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

screens=()
while read -r name; do screens+=(--screen "$name"); done < <(
  python3 -c 'import json; [print(c["screen"]) for c in json.load(open("tools/store-pictures/captions.json"))]')

capture() { # capture <size> <simulator> <language> [--no-build]
  local size=$1 simulator=$2 language=$3 run
  shift 3
  run=$(GT_SIM="$simulator" GT_APPEARANCE=light GT_CONTENT_SIZE=large GT_LANGUAGE="$language" \
    tools/uisweep.sh "$@" "${screens[@]}" | tail -1)
  mkdir -p "$work/$size/$language"
  find "$run" -name '*.png' -exec cp {} "$work/$size/$language/" \;
}

capture medium "iPhone 17" ko
capture medium "iPhone 17" en --no-build
capture large "iPhone 17 Pro Max" ko --no-build
capture large "iPhone 17 Pro Max" en --no-build

for size in medium large; do
  python3 tools/store-pictures/compose.py "$work/$size" "docs/store-assets/$size"
done
ls docs/store-assets/*/

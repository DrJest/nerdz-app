#!/usr/bin/env bash
# Takes the screenshots of the tour of the wide layout (assets/tour) from the app itself, with
# made up users: to run again when the layout changes. It needs cwebp.
set -euo pipefail
cd "$(dirname "$0")/.."
source tool/flutter_env.sh

out="$(mktemp -d)"
trap 'rm -rf "$out"' EXIT
TOUR_SHOTS="$out" flutter test tool/tour_shots.dart
mkdir -p assets/tour
for png in "$out"/*.png; do
  cwebp -quiet -q 88 -m 6 -sharp_yuv "$png" -o "assets/tour/$(basename "$png" .png).webp"
done

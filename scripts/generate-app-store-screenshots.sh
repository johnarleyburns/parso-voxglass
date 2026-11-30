#!/usr/bin/env bash
#
# Generate reproducible App Store iPad screenshots from a Debug build.
#
# The app accepts three DEBUG-only launch arguments used here:
#   -VoxglassScreenshotSeed 1
#   -VoxglassScreenshotSearch "Alice in Wonderland"
#   -VoxglassScreenshotNowPlaying "Alice"
#
# Usage:
#   scripts/generate-app-store-screenshots.sh [--device NAME] [--output DIR]
#       [--search QUERY] [--now-playing TITLE]
#
# Defaults: iPad Pro 13-inch (M4), ./AppStoreScreenshots, "Alice in Wonderland",
# and "Alice".
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

device_name="${VOXGLASS_SCREENSHOT_DEVICE:-iPad Pro 13-inch (M4)}"
output_dir="${VOXGLASS_SCREENSHOT_OUTPUT:-$ROOT/AppStoreScreenshots}"
search_query="Alice in Wonderland"
now_playing_title="Alice"
derived_data="${VOXGLASS_SCREENSHOT_DERIVED_DATA:-$ROOT/.build/app-store-screenshots}"

usage() {
  sed -n '2,20p' "$0" | sed 's/^# \{0,1\}//'
}

while [ "$#" -gt 0 ]; do
  case "$1" in
    --device) device_name="$2"; shift 2 ;;
    --output) output_dir="$2"; shift 2 ;;
    --search) search_query="$2"; shift 2 ;;
    --now-playing) now_playing_title="$2"; shift 2 ;;
    -h|--help) usage; exit 0 ;;
    *) echo "unknown argument: $1" >&2; usage >&2; exit 2 ;;
  esac
done

mkdir -p "$output_dir"
rm -f "$output_dir"/*.png

echo "Selecting an iPad simulator matching: $device_name"
destinations="$(mktemp)"
if ! xcodebuild \
  -project Voxglass.xcodeproj \
  -scheme Voxglass \
  -showdestinations > "$destinations" 2> "$destinations.err"; then
  cat "$destinations.err" >&2
  exit 1
fi

simulator_id="$(grep 'platform:iOS Simulator' "$destinations" \
  | grep "name:$device_name" \
  | head -1 \
  | sed -E 's/.*id:([0-9A-F-]+).*/\1/' || true)"
if [ -z "$simulator_id" ]; then
  simulator_id="$(grep 'platform:iOS Simulator' "$destinations" \
    | grep 'iPad Pro 13-inch' \
    | head -1 \
    | sed -E 's/.*id:([0-9A-F-]+).*/\1/' || true)"
fi
if [ -z "$simulator_id" ]; then
  echo "No matching iPad simulator found. Available destinations:" >&2
  cat "$destinations" >&2
  exit 1
fi
echo "Simulator UDID: $simulator_id"

xcrun simctl boot "$simulator_id" 2>/dev/null || true
xcrun simctl bootstatus "$simulator_id" -b

echo "Building Voxglass for the simulator"
xcodebuild build \
  -project Voxglass.xcodeproj \
  -scheme Voxglass \
  -destination "platform=iOS Simulator,id=$simulator_id" \
  -derivedDataPath "$derived_data" \
  CODE_SIGNING_ALLOWED=NO

app="$derived_data/Build/Products/Debug-iphonesimulator/Voxglass.app"
test -d "$app"

echo "Resetting Voxglass app data"
xcrun simctl uninstall "$simulator_id" guru.parso.voxglass >/dev/null 2>&1 || true
xcrun simctl install "$simulator_id" "$app"

xcrun simctl status_bar "$simulator_id" override \
  --time "9:41" \
  --batteryState charged \
  --batteryLevel 100 \
  --wifiBars 3 \
  --cellularBars 4 2>/dev/null || true

capture() {
  local name="$1"; shift
  local delay="$1"; shift
  xcrun simctl terminate "$simulator_id" guru.parso.voxglass >/dev/null 2>&1 || true
  xcrun simctl launch "$simulator_id" guru.parso.voxglass "$@" >/dev/null
  sleep "$delay"
  xcrun simctl io "$simulator_id" screenshot "$output_dir/$name.png" >/dev/null
  echo "Captured $output_dir/$name.png"
}

echo "Seeding library, covers, listening progress, and recent history"
xcrun simctl launch "$simulator_id" guru.parso.voxglass -VoxglassScreenshotSeed 1 >/dev/null
container="$(xcrun simctl get_app_container "$simulator_id" guru.parso.voxglass data)"
marker="$container/Documents/VoxglassScreenshotsSeeded"
for _ in $(seq 1 240); do
  [ -f "$marker" ] && break
  sleep 1
done
if [ ! -f "$marker" ]; then
  echo "Timed out waiting for the screenshot seed to finish." >&2
  exit 1
fi
echo "Seed complete"

capture "ipad-my-books" 5 -VoxglassInitialTab library
capture "ipad-find" 25 -VoxglassInitialTab find -VoxglassScreenshotSearch "$search_query"
capture "ipad-listen" 6 -VoxglassInitialTab listen
capture "ipad-now-playing" 8 -VoxglassInitialTab listen -VoxglassScreenshotNowPlaying "$now_playing_title"

xcrun simctl terminate "$simulator_id" guru.parso.voxglass >/dev/null 2>&1 || true

cat > "$output_dir/manifest.txt" <<EOF
device=$device_name
search=$search_query
nowPlaying=$now_playing_title
generatedAt=$(date -u +"%Y-%m-%dT%H:%M:%SZ")
EOF

sips -g pixelWidth -g pixelHeight "$output_dir"/*.png
echo
echo "Screenshots written to $output_dir"

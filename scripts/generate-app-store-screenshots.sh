#!/usr/bin/env bash
#
# Generate reproducible App Store screenshots from a Debug build.
#
# The app accepts DEBUG-only launch arguments used here:
#   -VoxglassScreenshotSeed 1
#   -VoxglassScreenshotSearch "Alice in Wonderland"
#   -VoxglassScreenshotNowPlaying "Art of War"
#   -VoxglassCarPlayScreenshot 1
#
# Each invocation runs ONE simulator only. Use separate macOS runners for
# iPhone, iPad, Apple Watch, and CarPlay; running multiple simulators on one
# standard runner can crash the simulator service.
#
# Usage:
#   scripts/generate-app-store-screenshots.sh \
#       --mode ipad|ipad-dark|iphone|iphone-dark|watch-light|watch-dark|carplay-light|carplay-dark \
#       [--output DIR] [--search QUERY] [--now-playing TITLE]
#
# The default output is the sibling `voxglass-screenshots` directory next to
# the repository, so generated images never land in the working tree.
#
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

mode="ipad"
output_dir="$(cd "$ROOT/.." && pwd)/voxglass-screenshots"
search_query="Alice in Wonderland"
now_playing_title="Art of War"
derived_data="${VOXGLASS_SCREENSHOT_DERIVED_DATA:-$ROOT/.build/app-store-screenshots}"

usage() {
  sed -n '2,22p' "$0" | sed 's/^# \{0,1\}//'
}

while [ "$#" -gt 0 ]; do
  case "$1" in
    --mode) mode="$2"; shift 2 ;;
    --output) output_dir="$2"; shift 2 ;;
    --search) search_query="$2"; shift 2 ;;
    --now-playing) now_playing_title="$2"; shift 2 ;;
    -h|--help) usage; exit 0 ;;
    *) echo "unknown argument: $1" >&2; usage >&2; exit 2 ;;
  esac
done

case "$mode" in
  ipad) base_mode="ipad"; appearance="light"; prefix="ipad" ;;
  ipad-dark) base_mode="ipad"; appearance="dark"; prefix="ipad-dark" ;;
  iphone) base_mode="iphone"; appearance="light"; prefix="iphone" ;;
  iphone-dark) base_mode="iphone"; appearance="dark"; prefix="iphone-dark" ;;
  watch-light) base_mode="watch"; appearance="light"; prefix="watch-light" ;;
  watch-dark) base_mode="watch"; appearance="dark"; prefix="watch-dark" ;;
  watch) base_mode="watch"; appearance="dark"; prefix="watch" ;;
  carplay-light) base_mode="carplay"; appearance="light"; prefix="carplay-light" ;;
  carplay-dark) base_mode="carplay"; appearance="dark"; prefix="carplay-dark" ;;
  carplay) base_mode="carplay"; appearance="light"; prefix="ipad" ;;
  *) echo "--mode must be ipad, ipad-dark, iphone, iphone-dark, watch-light, watch-dark, carplay-light, or carplay-dark" >&2; exit 2 ;;
esac
test -n "$output_dir"
mkdir -p "$output_dir"
# Keep screenshots from the other modes in the shared sibling directory.
if [ "$base_mode" = "carplay" ]; then
  rm -f "$output_dir/$prefix-carplay-full.png" "$output_dir/$prefix-preview.png"
else
  find "$output_dir" -maxdepth 1 -name "$prefix-*.png" -delete
fi

destinations="$(mktemp)"
select_simulator() {
  local scheme="$1" platform="$2" preferred="$3" fallback="$4"
  xcodebuild \
    -project Voxglass.xcodeproj \
    -scheme "$scheme" \
    -showdestinations > "$destinations" 2> "$destinations.err" || {
      cat "$destinations.err" >&2
      exit 1
    }
  pick_destination() {
    local needle="$1" matches id
    matches="$(grep "platform:$platform" "$destinations" \
      | grep "name:$needle" \
      | grep 'arch:arm64' || true)"
    if [ -z "$matches" ]; then
      matches="$(grep "platform:$platform" "$destinations" | grep "name:$needle" || true)"
    fi
    id="$(printf '%s\n' "$matches" \
      | sort -t: -k5,5V \
      | tail -1 \
      | sed -E 's/.*id:([0-9A-F-]+).*/\1/' || true)"
    printf '%s' "$id"
  }

  # `preferred` may list several device names, one per line, so the same
  # script works on runner images with different Xcode/iOS generations.
  local name id
  while IFS= read -r name; do
    [ -z "$name" ] && continue
    id="$(pick_destination "$name")"
    if [ -n "$id" ]; then
      echo "$id"
      return
    fi
  done <<< "$preferred"
  if [ -n "$fallback" ]; then
    id="$(pick_destination "$fallback")"
    if [ -n "$id" ]; then
      echo "$id"
      return
    fi
  fi
  echo "No matching simulator for $platform / $preferred. Available destinations:" >&2
  cat "$destinations" >&2
  exit 1
}

set_status_bar() {
  xcrun simctl status_bar "$1" override \
    --time "9:41" \
    --batteryState charged \
    --batteryLevel 100 \
    --wifiBars 3 \
    --cellularBars 4 2>/dev/null || true
}

boot() {
  xcrun simctl boot "$1" 2>/dev/null || true
  xcrun simctl bootstatus "$1" -b >/dev/null 2>&1 &
  local pid=$!
  local waited=0
  while kill -0 "$pid" 2>/dev/null; do
    if [ "$waited" -ge 180 ]; then
      kill "$pid" 2>/dev/null || true
      echo "Simulator $1 did not finish booting within 180s; continuing." >&2
      return 0
    fi
    sleep 2
    waited=$((waited + 2))
  done
  wait "$pid" || true
}

capture_ios() {
  local udid="$1" prefix="$2" name="$3" delay="$4"; shift 4
  xcrun simctl terminate "$udid" guru.parso.voxglass >/dev/null 2>&1 || true
  xcrun simctl launch "$udid" guru.parso.voxglass "$@" >/dev/null
  sleep "$delay"
  xcrun simctl io "$udid" screenshot "$output_dir/$prefix-$name.png" >/dev/null
  echo "Captured $output_dir/$prefix-$name.png"
}

# Wait for the app to write the debug-only readiness marker before taking the
# screenshot. A fixed delay can capture the underlying tab instead when the
# simulator is slow, producing two "Listen" images in the App Store set.
capture_ios_when_ready() {
  local udid="$1" prefix="$2" name="$3" marker="$4" timeout="$5"; shift 5
  local container marker_path waited=0
  container="$(xcrun simctl get_app_container "$udid" guru.parso.voxglass data)"
  marker_path="$container/Documents/$marker"
  rm -f "$marker_path"
  xcrun simctl terminate "$udid" guru.parso.voxglass >/dev/null 2>&1 || true
  xcrun simctl launch "$udid" guru.parso.voxglass "$@" >/dev/null
  while [ ! -f "$marker_path" ]; do
    if [ "$waited" -ge "$timeout" ]; then
      echo "Timed out after ${timeout}s waiting for $name marker: $marker_path" >&2
      exit 1
    fi
    sleep 1
    waited=$((waited + 1))
  done
  # Let the sheet settle after it reports itself on screen.
  sleep 2
  xcrun simctl io "$udid" screenshot "$output_dir/$prefix-$name.png" >/dev/null
  echo "Captured $output_dir/$prefix-$name.png"
}

seed_ios() {
  local udid="$1"
  xcrun simctl terminate "$udid" guru.parso.voxglass >/dev/null 2>&1 || true
  xcrun simctl launch "$udid" guru.parso.voxglass -VoxglassScreenshotSeed 1 >/dev/null
  local container marker
  container="$(xcrun simctl get_app_container "$udid" guru.parso.voxglass data)"
  marker="$container/Documents/VoxglassScreenshotsSeeded"
  for _ in $(seq 1 300); do
    [ -f "$marker" ] && return 0
    sleep 1
  done
  echo "Timed out waiting for screenshot seed on $udid" >&2
  exit 1
}

build_and_install_ios() {
  local udid="$1" label="$2"
  local device_name
  device_name="$(grep "platform:iOS Simulator" "$destinations" \
    | grep "id:$udid" \
    | head -1 \
    | sed -E 's/.*name:([^,}]+).*/\1/' | sed 's/[[:space:]]*$//')"
  echo "Building Voxglass for $label ($device_name)"
  xcodebuild build \
    -project Voxglass.xcodeproj \
    -scheme Voxglass \
    -destination "platform=iOS Simulator,id=$udid" \
    -derivedDataPath "$derived_data" \
    CODE_SIGNING_ALLOWED=NO
  local app="$derived_data/Build/Products/Debug-iphonesimulator/Voxglass.app"
  test -d "$app"
  xcrun simctl uninstall "$udid" guru.parso.voxglass >/dev/null 2>&1 || true
  xcrun simctl install "$udid" "$app"
}

case "$base_mode" in
  ipad|iphone|carplay)
    if [ "$base_mode" = "iphone" ]; then
      pref_device=$'iPhone 18 Pro Max\niPhone 17 Pro Max\niPhone 16 Pro Max\niPhone 17'
      fallback_device="iPhone"
    else
      pref_device=$'iPad Pro 13-inch (M5)\niPad Pro 13-inch (M4)\niPad Pro 13-inch'
      fallback_device="iPad Pro 13-inch"
    fi
    udid="$(select_simulator Voxglass "iOS Simulator" "$pref_device" "$fallback_device")"
    echo "Using simulator $udid ($appearance appearance)"
    boot "$udid"
    xcrun simctl ui "$udid" appearance "$appearance" 2>/dev/null || true
    set_status_bar "$udid"
    build_and_install_ios "$udid" "$prefix"
    echo "Seeding library and listening history"
    seed_ios "$udid"

    if [ "$base_mode" = "carplay" ]; then
      capture_ios "$udid" "$prefix" "carplay-full" 6 \
        -VoxglassInitialTab listen -VoxglassCarPlayScreenshot 1
      sips -c 1080 1920 "$output_dir/$prefix-carplay-full.png" \
        --out "$output_dir/$prefix-preview.png" >/dev/null
      echo "Captured $output_dir/$prefix-preview.png (1920x1080)"
    else
      capture_ios "$udid" "$prefix" "my-books" 5 -VoxglassInitialTab library
      capture_ios "$udid" "$prefix" "find" 25 \
        -VoxglassInitialTab find -VoxglassScreenshotSearch "$search_query"
      # The Listen shelf includes the generated "Your reading" summary; give
      # the on-device model enough time to replace its loading state before
      # the screenshot is taken.
      capture_ios "$udid" "$prefix" "listen" 30 -VoxglassInitialTab listen
      capture_ios_when_ready "$udid" "$prefix" "now-playing" \
        VoxglassScreenshotNowPlayingReady 45 \
        -VoxglassInitialTab listen -VoxglassScreenshotNowPlaying "$now_playing_title"
      capture_ios "$udid" "$prefix" "settings" 5 \
        -VoxglassInitialTab listen -VoxglassScreenshotSettings 1
      capture_ios "$udid" "$prefix" "purchase" 8 \
        -VoxglassInitialTab listen -VoxglassScreenshotSettings 1 -VoxglassScreenshotPurchase 1
    fi

    xcrun simctl terminate "$udid" guru.parso.voxglass >/dev/null 2>&1 || true
    ;;

  watch)
    watch_udid="$(select_simulator VoxglassWatch "watchOS Simulator" $'Apple Watch Series 12 (46mm)\nApple Watch Series 11 (46mm)\nApple Watch Series 10 (46mm)' "Apple Watch")"
    echo "Using watch simulator $watch_udid"
    boot "$watch_udid"
    xcrun simctl ui "$watch_udid" appearance "$appearance" 2>/dev/null || true
    echo "Building VoxglassWatch"
    xcodebuild build \
      -project Voxglass.xcodeproj \
      -scheme VoxglassWatch \
      -destination "platform=watchOS Simulator,id=$watch_udid" \
      -derivedDataPath "$derived_data" \
      CODE_SIGNING_ALLOWED=NO
    watch_app="$(find "$derived_data/Build/Products" -type d -name 'VoxglassWatch.app' -path '*watchsimulator*' | head -1)"
    test -n "$watch_app"
    xcrun simctl uninstall "$watch_udid" guru.parso.voxglass.watchkitapp >/dev/null 2>&1 || true
    xcrun simctl install "$watch_udid" "$watch_app"

    xcrun simctl terminate "$watch_udid" guru.parso.voxglass.watchkitapp >/dev/null 2>&1 || true
    xcrun simctl launch "$watch_udid" guru.parso.voxglass.watchkitapp \
      -VoxglassWatchScreenshotSeed 1 >/dev/null
    sleep 5
    xcrun simctl io "$watch_udid" screenshot "$output_dir/$prefix-home.png" >/dev/null
    echo "Captured $output_dir/$prefix-home.png"

    xcrun simctl terminate "$watch_udid" guru.parso.voxglass.watchkitapp >/dev/null 2>&1 || true
    xcrun simctl launch "$watch_udid" guru.parso.voxglass.watchkitapp \
      -VoxglassWatchScreenshotSeed 1 -VoxglassWatchScreenshotPlayer 1 >/dev/null
    sleep 6
    xcrun simctl io "$watch_udid" screenshot "$output_dir/$prefix-player.png" >/dev/null
    echo "Captured $output_dir/$prefix-player.png"
    xcrun simctl terminate "$watch_udid" guru.parso.voxglass.watchkitapp >/dev/null 2>&1 || true
    ;;
esac

cat > "$output_dir/manifest.txt" <<EOF
mode=$mode
appearance=$appearance
search=$search_query
nowPlaying=$now_playing_title
generatedAt=$(date -u +"%Y-%m-%dT%H:%M:%SZ")
EOF

echo
sips -g pixelWidth -g pixelHeight "$output_dir"/*.png
echo "Screenshots written to $output_dir"

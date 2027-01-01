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
#       --mode ipad|ipad-dark|ipad-dark-grid-all|ipad-light-grid-all|iphone|iphone-dark|watch-light|watch-dark|carplay-light|carplay-dark \
#       [--output DIR] [--search QUERY] [--now-playing TITLE] \
#       [--language LANG] [--languages LANG,LANG,...] [--localized-only]
#   Use --mode localized-all to capture all six localized modes in one job,
#   reusing the same derived data and simulator process. Use
#   --mode localized-pairs (or iphone-pair, ipad-pair, watch-pair) to capture
#   light and dark for one device in the same job.
#
# `--language` captures one app language into an output subdirectory. It also
# takes a comma-separated list: the app is built once and reinstalled for each
# language, so seeded libraries never mix. Without --search or --now-playing,
# each language uses `search` and `nowPlaying` from marketing/<locale>.json.
# `--localized-only` captures the four screens
# used by localized App Store listings (Now Playing, My Books, Find, Settings)
# and skips the Language-dependent "Your reading" summary.
#
# The default output is the sibling `voxglass-screenshots` directory next to
# the repository, so generated images never land in the working tree.
#
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

mode="ipad"
capture_add_book=0
output_dir="$(cd "$ROOT/.." && pwd)/voxglass-screenshots"
search_query="Alice in Wonderland"
now_playing_title="Art of War"
search_given=0
now_playing_given=0
language_list=""
localized_only=0
derived_data="${VOXGLASS_SCREENSHOT_DERIVED_DATA:-$ROOT/.build/app-store-screenshots}"
LAUNCH_LANGUAGE_ARGS=()

usage() {
  sed -n '2,27p' "$0" | sed 's/^# \{0,1\}//'
}

while [ "$#" -gt 0 ]; do
  case "$1" in
    --mode) mode="$2"; shift 2 ;;
    --output) output_dir="$2"; shift 2 ;;
    --search) search_query="$2"; search_given=1; shift 2 ;;
    --now-playing) now_playing_title="$2"; now_playing_given=1; shift 2 ;;
    --language) language_list="$2"; shift 2 ;;
    --languages) language_list="$2"; shift 2 ;;
    --localized-only) localized_only=1; shift ;;
    -h|--help) usage; exit 0 ;;
    *) echo "unknown argument: $1" >&2; usage >&2; exit 2 ;;
  esac
done

run_screenshot_mode() {
  local next_mode="$1"
  local args=(--mode "$next_mode" --output "$output_dir")
  if [ -n "$language_list" ]; then
    args+=(--language "$language_list")
  fi
  if [ "$search_given" = 1 ]; then args+=(--search "$search_query"); fi
  if [ "$now_playing_given" = 1 ]; then args+=(--now-playing "$now_playing_title"); fi
  if [ "$localized_only" = 1 ]; then
    args+=(--localized-only)
  fi
  "$0" "${args[@]}"
}

if [ "$mode" = "localized-all" ]; then
  for localized_mode in iphone iphone-dark ipad ipad-dark watch-light watch-dark; do
    run_screenshot_mode "$localized_mode"
  done
  exit 0
fi

if [ "$mode" = "localized-pairs" ]; then
  for localized_mode in iphone-pair ipad-pair watch-pair; do
    run_screenshot_mode "$localized_mode"
  done
  exit 0
fi

case "$mode" in
  iphone-pair)
    run_screenshot_mode iphone
    run_screenshot_mode iphone-dark
    exit 0
    ;;
  ipad-pair)
    run_screenshot_mode ipad
    run_screenshot_mode ipad-dark
    exit 0
    ;;
  watch-pair)
    run_screenshot_mode watch-light
    run_screenshot_mode watch-dark
    exit 0
    ;;
esac

apple_locale_for_language() {
  case "$1" in
    en) echo en_US ;;
    en-GB) echo en_GB ;;
    de) echo de_DE ;;
    fr) echo fr_FR ;;
    es) echo es_ES ;;
    it) echo it_IT ;;
    pt-BR) echo pt_BR ;;
    nl) echo nl_NL ;;
    ja) echo ja_JP ;;
    zh-Hans) echo zh_CN ;;
    zh-Hant) echo zh_TW ;;
    ru) echo ru_RU ;;
    pl) echo pl_PL ;;
    he) echo he_IL ;;
    fa) echo fa_IR ;;
    fi) echo fi_FI ;;
    el) echo el_GR ;;
    *) echo "" ;;
  esac
}

if [ -z "$language_list" ]; then
  language_list="__default__"
fi
IFS=',' read -r -a language_codes <<< "$language_list"

case "$mode" in
  ipad) base_mode="ipad"; appearance="light"; prefix="ipad" ;;
  ipad-dark) base_mode="ipad"; appearance="dark"; prefix="ipad-dark" ;;
  iphone) base_mode="iphone"; appearance="light"; prefix="iphone" ;;
  iphone-dark) base_mode="iphone"; appearance="dark"; prefix="iphone-dark" ;;
  add-book) base_mode="iphone"; appearance="dark"; prefix="iphone-dark"; capture_add_book=1 ;;
  add-book-localized) base_mode="iphone"; appearance="dark"; prefix="iphone-dark"; capture_add_book=1; capture_add_book_all=1 ;;
  ipad-dark-grid-all) base_mode="ipad"; appearance="dark"; prefix="ipad-dark"; capture_grid_all=1 ;;
  ipad-light-grid-all) base_mode="ipad"; appearance="light"; prefix="ipad"; capture_grid_all=1 ;;
  watch-light) base_mode="watch"; appearance="light"; prefix="watch-light" ;;
  watch-dark) base_mode="watch"; appearance="dark"; prefix="watch-dark" ;;
  watch) base_mode="watch"; appearance="dark"; prefix="watch" ;;
  carplay-light) base_mode="carplay"; appearance="light"; prefix="carplay-light" ;;
  carplay-dark) base_mode="carplay"; appearance="dark"; prefix="carplay-dark" ;;
  carplay) base_mode="carplay"; appearance="light"; prefix="ipad" ;;
  *) echo "--mode must be ipad, ipad-dark, ipad-dark-grid-all, ipad-light-grid-all, iphone, iphone-dark, add-book, add-book-localized, watch-light, watch-dark, carplay-light, or carplay-dark" >&2; exit 2 ;;
esac
test -n "$output_dir"
mkdir -p "$output_dir"
# Keep screenshots from the other modes in the shared sibling directory.
if [ "$base_mode" = "carplay" ]; then
  rm -f "$output_dir/$prefix-carplay-full.png" "$output_dir/$prefix-preview.png"
else
  find "$output_dir" -maxdepth 1 -name "$prefix-*.png" -delete
  find "$output_dir" -mindepth 2 -maxdepth 2 -name "$prefix-*.png" -delete
fi

capture_prefix_for() {
  local language="$1"
  if [ "$language" = "__default__" ]; then
    printf '%s' "$prefix"
  else
    printf '%s/%s' "$language" "$prefix"
  fi
}

set_language_args() {
  local language="$1"
  LAUNCH_LANGUAGE_ARGS=()
  if [ "$language" = "__default__" ]; then
    return
  fi
  local locale
  locale="$(apple_locale_for_language "$language")"
  if [ -z "$locale" ]; then
    echo "Unknown app language: $language" >&2
    exit 2
  fi
  LAUNCH_LANGUAGE_ARGS=(
    -VoxglassScreenshotLanguage "$language"
    -VoxglassWatchScreenshotLanguage "$language"
    -AppleLanguages "($language)"
    -AppleLocale "$locale"
  )
  # English searches every catalog, so Find shows My Books above the results.
  # Hebrew, Chinese and Persian search their own library. Every other language
  # browses LibriVox, which fills the screen without English text in the shot.
  case "$language" in
    en|en-GB|he|zh-Hans|zh-Hant|fa) ;;
    *) LAUNCH_LANGUAGE_ARGS+=( -VoxglassScreenshotFindLibriVoxOnly 1 ) ;;
  esac
}

# Prints `search` or `nowPlaying` for one app language.
store_value() {
  python3 - "$1" "$2" <<'PY'
import glob, json, sys
language, field = sys.argv[1:]
# The Persian site has no App Store listing of its own.
values = {"fa": {"search": "حافظ", "nowPlaying": "The Rubaiyat of Omar Khayyám (Whinfield)"}}
for path in glob.glob("marketing/*.json"):
    with open(path, encoding="utf-8") as handle:
        listing = json.load(handle)
    if "language" in listing:
        values[listing["language"]] = listing
print(values.get(language, {}).get(field, ""))
PY
}

set_store_queries() {
  local language="$1" value
  if [ "$language" = "__default__" ]; then return; fi
  if [ "$search_given" = 0 ]; then
    value="$(store_value "$language" search)"
    if [ -n "$value" ]; then search_query="$value"; fi
  fi
  if [ "$now_playing_given" = 0 ]; then
    value="$(store_value "$language" nowPlaying)"
    if [ -n "$value" ]; then now_playing_title="$value"; fi
  fi
}

set_simulator_language() {
  local udid="$1" language="$2"
  if [ "$language" = "__default__" ]; then
    language="en"
  fi
  local locale
  locale="$(apple_locale_for_language "$language")"
  echo "Setting simulator language to $language ($locale)"
  xcrun simctl spawn "$udid" defaults write .GlobalPreferences AppleLanguages \
    -array "$language" >/dev/null 2>&1 || true
  xcrun simctl spawn "$udid" defaults write .GlobalPreferences AppleLocale \
    "$locale" >/dev/null 2>&1 || true
  # The launch arguments below also force the app process's language. Do not
  # restart SpringBoard here: some simulator runtimes shut down instead of
  # respringing, which makes every later simctl command fail.
  sleep 2
}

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
  mkdir -p "$(dirname "$output_dir/$prefix-$name.png")"
  xcrun simctl terminate "$udid" guru.parso.voxglass >/dev/null 2>&1 || true
  xcrun simctl launch "$udid" guru.parso.voxglass ${LAUNCH_LANGUAGE_ARGS[@]+"${LAUNCH_LANGUAGE_ARGS[@]}"} "$@" >/dev/null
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
  mkdir -p "$(dirname "$output_dir/$prefix-$name.png")"
  xcrun simctl terminate "$udid" guru.parso.voxglass >/dev/null 2>&1 || true
  xcrun simctl launch "$udid" guru.parso.voxglass ${LAUNCH_LANGUAGE_ARGS[@]+"${LAUNCH_LANGUAGE_ARGS[@]}"} "$@" >/dev/null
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
  xcrun simctl launch "$udid" guru.parso.voxglass \
    ${LAUNCH_LANGUAGE_ARGS[@]+"${LAUNCH_LANGUAGE_ARGS[@]}"} -VoxglassScreenshotSeed 1 >/dev/null
  local container marker
  container="$(xcrun simctl get_app_container "$udid" guru.parso.voxglass data)"
  marker="$container/Documents/VoxglassScreenshotsSeeded"
  for _ in $(seq 1 600); do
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

    # Grid-only regeneration: one build, one language at a time, with a clean
    # app container between languages so seeded libraries never mix. This is
    # used to refresh the iPad My Books captures after a card-layout change.
    if [ "${capture_grid_all:-0}" = 1 ]; then
      build_and_install_ios "$udid" "$prefix"
      grid_app="$derived_data/Build/Products/Debug-iphonesimulator/Voxglass.app"
      test -d "$grid_app"
      for selected_language in "${language_codes[@]}"; do
        set_language_args "$selected_language"
        set_simulator_language "$udid" "$selected_language"
        xcrun simctl uninstall "$udid" guru.parso.voxglass >/dev/null 2>&1 || true
        xcrun simctl install "$udid" "$grid_app"
        seed_ios "$udid"
        capture_prefix="$(capture_prefix_for "$selected_language")"
        capture_ios "$udid" "$capture_prefix" "my-books" 15 -VoxglassInitialTab library
      done
      exit 0
    fi

    # The Add Audiobook sheet does not depend on catalog seeding, so one
    # build can capture it in every language without mixing seeded libraries.
    if [ "${capture_add_book_all:-0}" = 1 ]; then
      build_and_install_ios "$udid" "$prefix"
      for selected_language in "${language_codes[@]}"; do
        set_language_args "$selected_language"
        set_simulator_language "$udid" "$selected_language"
        capture_prefix="$(capture_prefix_for "$selected_language")"
        capture_ios "$udid" "$capture_prefix" "add-book" 15           -VoxglassInitialTab library -VoxglassScreenshotAddBook 1
      done
      exit 0
    fi

    if [ "$base_mode" = "carplay" ] && [ "${#language_codes[@]}" -gt 1 ]; then
      echo "CarPlay screenshots take one language per run." >&2
      exit 2
    fi

    build_and_install_ios "$udid" "$prefix"
    ios_app="$derived_data/Build/Products/Debug-iphonesimulator/Voxglass.app"
    installed_language=""
    for selected_language in "${language_codes[@]}"; do
      # A localized seed imports only that language. Start every language from a
      # clean app container so libraries never mix.
      if [ -n "$installed_language" ]; then
        xcrun simctl uninstall "$udid" guru.parso.voxglass >/dev/null 2>&1 || true
        xcrun simctl install "$udid" "$ios_app"
      fi
      installed_language="$selected_language"
      set_language_args "$selected_language"
      set_store_queries "$selected_language"
      if [ "$base_mode" != "carplay" ]; then
        set_simulator_language "$udid" "$selected_language"
      fi
      echo "Seeding library and listening history for $selected_language"
      seed_ios "$udid"

      if [ "$base_mode" = "carplay" ]; then
        capture_ios "$udid" "$prefix" "carplay-full" 6 \
          -VoxglassInitialTab listen -VoxglassCarPlayScreenshot 1
        sips -c 1080 1920 "$output_dir/$prefix-carplay-full.png" \
          --out "$output_dir/$prefix-preview.png" >/dev/null
        echo "Captured $output_dir/$prefix-preview.png (1920x1080)"
      elif [ "$capture_add_book" = 1 ]; then
        capture_prefix="$(capture_prefix_for "$selected_language")"
        capture_ios "$udid" "$capture_prefix" "add-book" 15 \
          -VoxglassInitialTab library -VoxglassScreenshotAddBook 1
      else
        capture_prefix="$(capture_prefix_for "$selected_language")"
        if [ "$localized_only" = 1 ]; then
          # A localized seed imports many catalog items. The library and
          # settings surfaces need longer than the old five-second delay to
          # finish their first paint after that import.
          capture_ios "$udid" "$capture_prefix" "my-books" 15 -VoxglassInitialTab library
          find_args=(-VoxglassInitialTab find)
          case " ${LAUNCH_LANGUAGE_ARGS[*]-} " in
            *" -VoxglassScreenshotFindLibriVoxOnly "*) ;;
            *) find_args+=(-VoxglassScreenshotSearch "$search_query") ;;
          esac
          capture_ios "$udid" "$capture_prefix" "find" 30 "${find_args[@]}"
          capture_ios_when_ready "$udid" "$capture_prefix" "now-playing" \
            VoxglassScreenshotNowPlayingReady 45 \
            -VoxglassInitialTab listen -VoxglassScreenshotNowPlaying "$now_playing_title"
          capture_ios "$udid" "$capture_prefix" "settings" 15 \
            -VoxglassInitialTab listen -VoxglassScreenshotSettings 1
        else
          capture_ios "$udid" "$capture_prefix" "my-books" 15 -VoxglassInitialTab library
          capture_ios "$udid" "$capture_prefix" "find" 30 \
            -VoxglassInitialTab find -VoxglassScreenshotSearch "$search_query"
          # The Listen shelf includes the generated "Your reading" summary; give
          # the on-device model enough time to replace its loading state before
          # the screenshot is taken.
          capture_ios "$udid" "$capture_prefix" "listen" 30 -VoxglassInitialTab listen
          capture_ios_when_ready "$udid" "$capture_prefix" "now-playing" \
            VoxglassScreenshotNowPlayingReady 45 \
            -VoxglassInitialTab listen -VoxglassScreenshotNowPlaying "$now_playing_title"
          capture_ios "$udid" "$capture_prefix" "settings" 15 \
            -VoxglassInitialTab listen -VoxglassScreenshotSettings 1
          capture_ios "$udid" "$capture_prefix" "purchase" 12 \
            -VoxglassInitialTab listen -VoxglassScreenshotSettings 1 -VoxglassScreenshotPurchase 1
        fi
      fi

    done

    xcrun simctl terminate "$udid" guru.parso.voxglass >/dev/null 2>&1 || true
    ;;

  watch)
    watch_udid="$(select_simulator VoxglassWatch "watchOS Simulator" $'Apple Watch Series 12 (46mm)\nApple Watch Series 11 (46mm)\nApple Watch Series 10 (46mm)' "Apple Watch")"
    echo "Using watch simulator $watch_udid"
    boot "$watch_udid"
    set_status_bar "$watch_udid"
    xcrun simctl ui "$watch_udid" appearance "$appearance" 2>/dev/null || true
    if [ "${#language_codes[@]}" -gt 1 ]; then
      echo "Localized screenshots require one language per run for language isolation." >&2
      exit 2
    fi
    selected_language="${language_codes[0]}"
    set_language_args "$selected_language"
    set_simulator_language "$watch_udid" "$selected_language"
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

    watch_prefix="$(capture_prefix_for "$selected_language")"
    mkdir -p "$(dirname "$output_dir/$watch_prefix-home.png")"
    xcrun simctl terminate "$watch_udid" guru.parso.voxglass.watchkitapp >/dev/null 2>&1 || true
    xcrun simctl launch "$watch_udid" guru.parso.voxglass.watchkitapp \
      ${LAUNCH_LANGUAGE_ARGS[@]+"${LAUNCH_LANGUAGE_ARGS[@]}"} -VoxglassWatchScreenshotSeed 1 >/dev/null
    sleep 5
    xcrun simctl io "$watch_udid" screenshot "$output_dir/$watch_prefix-home.png" >/dev/null
    echo "Captured $output_dir/$watch_prefix-home.png"

    xcrun simctl terminate "$watch_udid" guru.parso.voxglass.watchkitapp >/dev/null 2>&1 || true
    xcrun simctl launch "$watch_udid" guru.parso.voxglass.watchkitapp \
      ${LAUNCH_LANGUAGE_ARGS[@]+"${LAUNCH_LANGUAGE_ARGS[@]}"} -VoxglassWatchScreenshotSeed 1 -VoxglassWatchScreenshotPlayer 1 >/dev/null
    sleep 6
    xcrun simctl io "$watch_udid" screenshot "$output_dir/$watch_prefix-player.png" >/dev/null
    echo "Captured $output_dir/$watch_prefix-player.png"
    xcrun simctl terminate "$watch_udid" guru.parso.voxglass.watchkitapp >/dev/null 2>&1 || true
    ;;
esac

cat > "$output_dir/manifest.txt" <<EOF
mode=$mode
appearance=$appearance
language=${language_codes[0]}
search=$search_query
nowPlaying=$now_playing_title
generatedAt=$(date -u +"%Y-%m-%dT%H:%M:%SZ")
EOF

echo
find "$output_dir" -name '*.png' -exec sips -g pixelWidth -g pixelHeight {} +
echo "Screenshots written to $output_dir"

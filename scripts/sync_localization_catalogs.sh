#!/usr/bin/env bash
# Extracts every localizable string with the Swift compiler (SWIFT_EMIT_LOC_STRINGS)
# and syncs the String Catalogs, exactly as Xcode does when it builds.
#
# Run this after adding or changing UI text. New keys arrive with no
# translations; populate them for every supported locale with state `translated`
# (user-supplied translations are already approved; see CLAUDE.md).
# Never copy the English text into another language as a placeholder.
#
# Builds for a generic iOS device (no simulator), serialised like every other
# xcodebuild in this repository — do not run it while another build is active.
set -euo pipefail
cd "$(dirname "$0")/.."

derived_data="${VOXGLASS_L10N_DERIVED_DATA:-/tmp/voxglass-l10n}"
xcodebuild build -project Voxglass.xcodeproj -scheme Voxglass \
  -destination 'generic/platform=iOS' -derivedDataPath "$derived_data" \
  CODE_SIGNING_ALLOWED=NO -quiet

stringsdata() {
  local files
  files="$(find "$derived_data" -name '*.stringsdata' \
    \( -path "*/$1.build/*" -o -path "*/$1/*.build/*" \) 2>/dev/null || true)"
  if [ -z "$files" ]; then
    echo "No stringsdata found for target $1 under $derived_data" >&2
    find "$derived_data" -name '*.stringsdata' 2>/dev/null | head -20 >&2 || true
  fi
  printf '%s\n' "$files"
}

# shellcheck disable=SC2046 # one argument per .stringsdata file is intended
xcrun xcstringstool sync Voxglass/Resources/Localizable.xcstrings Voxglass/Resources/AppShortcuts.xcstrings \
  --skip-marking-strings-stale --stringsdata $(stringsdata Voxglass)
# shellcheck disable=SC2046
xcrun xcstringstool sync Voxglass/Core/Resources/Localizable.xcstrings \
  --skip-marking-strings-stale --stringsdata $(stringsdata VoxglassCore)
# shellcheck disable=SC2046
xcrun xcstringstool sync VoxglassWatch/Resources/Localizable.xcstrings \
  --skip-marking-strings-stale --stringsdata $(stringsdata VoxglassWatch)
# shellcheck disable=SC2046
xcrun xcstringstool sync VoxglassWidgets/Localizable.xcstrings \
  --skip-marking-strings-stale --stringsdata $(stringsdata VoxglassWidgets)
# shellcheck disable=SC2046
xcrun xcstringstool sync VoxglassWatchWidgets/Localizable.xcstrings \
  --skip-marking-strings-stale --stringsdata $(stringsdata VoxglassWatchWidgets)

echo "Catalogs synced. Existing keys are preserved; stale keys are not marked by this script."
